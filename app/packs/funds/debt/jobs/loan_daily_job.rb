# ④ Every morning: brings each loan's stored position up to date (a payment became overdue, a day's interest was earned,
# a floating period began), suggests a credit status where one is due and lists missed covenant tests, then sends the firm's staff one summary email when something needs attention.
# Running it again the same day gives the same figures and no second email: loan_daily_runs has one row per firm and day.
# Worked examples H20, H24, E19, E24, E29, E30 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
# H54, E47, E50 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanDailyJob < ApplicationJob
  queue_as :low
  sidekiq_options retry: 3

  BATCH = 200
  # Loans whose position can move by itself: nothing is owed before approval, and a closed loan has nothing left
  STATUSES = %w[approved active].freeze

  # @param entity_id [Integer, nil] nil (the cron run) starts one job per firm with loans
  # @param date [String, Date, nil] the day the positions are for; today by default
  def perform(entity_id = nil, date = nil)
    @on = date.present? ? Date.parse(date.to_s) : Time.zone.today
    return start_firms if entity_id.nil?

    @entity = Entity.find(entity_id)
    # Switched off since the job was queued
    return unless @entity.permissions.enable_debt_funds?

    funds = loan_funds
    run = LoanDailyRun.find_or_create_by!(entity_id: @entity.id, run_on: @on)
    failed = refresh(funds)
    monitor_covenants(funds)
    run.update!(finished_at: Time.current, failed_loan_ids: failed)
    send_summary(run, funds)
  end

  private

  # The date travels with each job, so one retried after midnight still counts as the same day's run
  def start_firms
    Entity.where_permissions(:enable_debt_funds).where(id: Loan.select(:entity_id)).select(:id).find_each { |entity| self.class.perform_later(entity.id, @on.iso8601) }
  end

  # The firm's funds that have loans, with loans still switched on
  def loan_funds
    Fund.where(entity_id: @entity.id, id: Loan.where(entity_id: @entity.id).select(:fund_id))
        .includes(:entity, :evergreen_fund_setting).select { |fund| LoanPolicy.enabled?(fund) }
  end

  # @return [Array<Integer>] ids of the loans that couldn't be worked out
  def refresh(funds)
    failed = []
    Loan.where(fund_id: funds.map(&:id), status: STATUSES).find_in_batches(batch_size: BATCH) do |loans|
      from = rebuild_dates(loans)
      loans.each { |loan| failed << loan.id unless refresh_loan(loan, from[loan.id]) }
    end
    failed
  end

  # One loan that fails is reported and the rest carry on
  def refresh_loan(loan, from)
    # Locked, so a receipt being saved at the same moment is not overwritten with older figures
    loan.with_lock do
      LoanDuesRebuilder.call(loan, loan.active_version, from:) if from
      LoanPositionRefresher.call(loan, on: @on)
    end
    suggest(loan)
    true
  rescue StandardError => e
    ErrorReport.notify(e, job: self, entity_id: @entity.id, loan_id: loan.id)
    false
  end

  # H54, E47: Default or Watch, for a person to decide. After the loan's lock is let go, because a decision is locked
  # before its loan. The position is right whatever happens here, so a failure isn't one of the loan's
  def suggest(loan)
    LoanCreditSuggester.call(loan, on: @on) if loan.status == "active"
  rescue StandardError => e
    ErrorReport.notify(e, job: self, entity_id: @entity.id, loan_id: loan.id)
  end

  # E50: tests whose date passed without a result. The summary goes out even when this fails
  def monitor_covenants(funds)
    LoanCovenantMonitor.call(funds, on: @on)
  rescue StandardError => e
    ErrorReport.notify(e, job: self, entity_id: @entity.id)
  end

  # Floating loans only: { loan id => the start of its first period that can be worked out better than when it was saved }.
  # Usually empty, as recording a rate already rebuilds the loans that use it (LoanRateApplier)
  def rebuild_dates(loans)
    # Each payment follows the benchmark of its own terms, which may have been replaced since
    benchmarks = LoanTermsVersion.where(entity_id: @entity.id, investment_instrument_id: loans.map(&:investment_instrument_id), status: %w[active superseded], rate_type: "floating")
                                 .to_h { |version| [version.id, version.terms.dig("interest", "benchmark")] }
    return {} if benchmarks.empty?

    estimates(loans.map(&:id)).each_with_object({}) do |due, from|
      benchmark = benchmarks[due.loan_terms_version_id]
      from[due.loan_id] ||= due.period_from if benchmark && outdated?(due, series(benchmark))
    end
  end

  # Unpaid payments that wait for a rate or use an estimated one, earliest first
  def estimates(loan_ids)
    LoanDue.where(loan_id: loan_ids, kind: "scheduled", settled_cents: 0, state: %w[open waiting_for_rate], estimated: true)
           .order(:period_from).select(:id, :loan_id, :loan_terms_version_id, :period_from, :state)
  end

  def outdated?(due, rates)
    # Its rate is known: the last one published in the week up to its first day, as LoanScheduleBuilder picks it
    return true if rates.any? { |on, _| on.between?(due.period_from - 7, due.period_from) }

    begun = due.period_from <= @on
    # Waiting: a later period can at least be estimated once any rate exists. Estimated: no longer allowed once it began (E8)
    due.state == "waiting_for_rate" ? !begun && rates.any? : begun
  end

  # One query per benchmark for the whole firm
  def series(benchmark)
    @series ||= {}
    @series[benchmark] ||= BenchmarkRate.series(@entity.id, benchmark)
  end

  # H24: one email per person for the firm. E30: none when nothing needs attention
  def send_summary(run, funds)
    return if run.summary_sent_at

    people = readers(funds).map { |user, theirs| [user, *attention(user, theirs, run)] }.select { |_, count, _| count.positive? }
    return if people.empty?
    # E29: marked before sending, and only one run can mark it, so a retry can't email twice
    return if LoanDailyRun.where(id: run.id, summary_sent_at: nil).update_all(summary_sent_at: Time.current).zero?

    people.each { |user, count, fund_ids| notify(run, user, count, fund_ids) }
  end

  # { user => funds they can see }: the firm's own staff tagged FundOps or FundAccounting, never an investor or advisor
  def readers(funds)
    funds.each_with_object({}) do |fund, people|
      recipients = EvergreenRecipients.new(fund)
      tagged = recipients.tagged(EvergreenRecipients::OPS) | recipients.tagged(EvergreenRecipients::ACCOUNTING)
      tagged.reject { |user| LoanPolicy.outsider?(user) }.each { |user| (people[user] ||= []) << fund }
    end
  end

  # [items, ids of the funds that have them]; none when it could not be worked out for this person
  def attention(user, funds, run)
    counts = funds.to_h { |fund| [fund.id, LoanAttentionList.call(fund, user:, on: run.run_on).size] }.select { |_, count| count.positive? }
    [counts.values.sum, counts.keys]
  rescue StandardError => e
    ErrorReport.notify(e, job: self, entity_id: @entity.id, user_id: user.id)
    [0, []]
  end

  def notify(run, user, count, fund_ids)
    LoanSummaryNotifier.with(record: run, entity_id: run.entity_id, count:, fund_ids:).deliver(user)
  rescue StandardError => e
    # The others still get theirs
    ErrorReport.notify(e, job: self, entity_id: @entity.id, user_id: user.id)
  end
end
