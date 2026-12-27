# ⑥ What needs attention on a fund's loans, most urgent first. One list behind the Overview, its count and the morning email.
# Late payments are read from the dues themselves, so this list, the Overdue card and the Dues screen always agree.
# Worked examples H35, E19, E24, E31, E34 — openspec/changes/debt-fund-management/business-rules.md#3-monitoring-screens--phase-2
# H54, H59, E50, X34 — business-rules.md#5-credit-covenants-and-ratios--phase-4
# H64 — business-rules.md#6-period-close-and-the-books--phase-5
# E63 — business-rules.md#7-fund-borrowing-and-compliance--phase-6
class LoanAttentionList
  # kind: a key of RANKS; action: { label:, path: }, always a full page.
  # date: the day the item is about. Kept apart from the texts, because a screen and an email write dates differently
  # key: tells two items of one kind on one loan apart, such as two breached covenants
  # borrowing: the fund's own draw the item is about, instead of a loan
  Item = Struct.new(:kind, :rank, :loan, :title, :detail, :amount_cents, :currency, :action, :date, :key, :borrowing, keyword_init: true)
  Late = Struct.new(:cents, :since, :payments, :days, keyword_init: true)

  # The design's order (design.md, card ⑥). period_close is about the fund: it has no loan.
  # The fund's own debt comes after a breach and before anything that waits for a decision
  RANKS = { "in_default" => 1, "overdue" => 2, "covenant_breach" => 3, "borrowing_late" => 3.5, "borrowing_due" => 3.5, "suggestion" => 4, "approval" => 5, "waiting_for_rate" => 6, "covenant_missing" => 6,
            "covenant_untestable" => 6, "covenant_warning" => 7, "period_close" => 7, "due_soon" => 8 }.freeze
  SOON_DAYS = 7
  OWED = "loan_dues.interest_cents + loan_dues.principal_cents + loan_dues.fee_cents".freeze
  # Past its date and not fully paid. Due today is not late (E24)
  OVERDUE = "loan_dues.state IN ('open', 'part') AND loan_dues.due_on < :on AND #{OWED} > loan_dues.settled_cents".freeze

  def self.call(fund, user:, on: Time.zone.today) = new(fund, user, on).call

  # Loans money was lent on: before that, the dues are only a plan and nothing is owed
  def self.lent(loans) = loans.where(id: LoanDraw.select(:loan_id))

  attr_reader :fund, :on

  def initialize(fund, user, on)
    @fund = fund
    @user = user
    @on = on
  end

  # @return [Array<Item>]
  def call = @call ||= sorted(in_default + overdue + covenants + borrowings + suggestions + approvals + decisions_waiting + waiting_for_rate + period_close + due_soon)

  # Every loan of the fund this user may see
  def loans = @loans ||= loan_scope.order(:borrower_name, :id).to_a

  # { loan id => Late }, grace or not: figures count from the due date
  def late
    @late ||= dues.select { |d| d.state != "waiting_for_rate" && d.due_on < on }.group_by(&:loan_id).transform_values do |list|
      since = list.map(&:due_on).min
      Late.new(cents: list.sum(&:unpaid_cents), since:, payments: list.size, days: (on - since).to_i)
    end
  end

  # E19: late, but the terms give the borrower a few days before anyone is reminded
  def in_grace = loans.select { |loan| late[loan.id] && !loan.in_default? && !past_grace?(loan) }

  # The terms each loan runs on, one query for all
  def terms_of(loan) = versions.fetch(loan.investment_instrument_id, []).find { |v| v.status == "active" }

  def currencies = @currencies ||= LoanFundCurrency.new(fund, on:)

  private

  def loan_scope = Pundit.policy_scope!(@user, Loan).where(fund_id: fund.id)

  # Decided already: what is left is getting the money back. Instead of an overdue row, never as well. The page adds
  # ", since <date>" to the detail: the oldest unpaid payment's, or when interest stopped counting if nothing is overdue
  def in_default
    loans.select { |loan| loan.in_default? && loan.status != "closed" }.map do |loan|
      row = late[loan.id]
      item("in_default", loan, title: row ? "#{days(row.days)} overdue" : "In default", detail: row ? "Interest isn't counted; payments unpaid" : "Nothing is overdue, but interest isn't counted",
                               amount_cents: row ? row.cents : 0, date: row&.since || loan.non_accrual_from || on, action: credit_action(loan, "Review recovery"))
    end
  end

  def overdue
    loans.filter_map do |loan|
      next unless late[loan.id] && !loan.in_default? && past_grace?(loan)

      row = late[loan.id]
      item("overdue", loan, title: "#{days(row.days)} overdue", detail: "#{row.payments} #{'payment'.pluralize(row.payments)} unpaid",
                            amount_cents: row.cents, date: row.since, action: receipt_action(loan))
    end
  end

  # H59: a breach nobody has waived, a test with no answer, and a figure close to its limit
  def covenants
    covenant_results.filter_map do |test|
      covenant = test.loan_covenant
      loan = running[covenant.loan_id]
      next if loan.nil?

      # Listed until it is dealt with, by the day it must be fixed
      date = test.result == "breach" && test.fix_by ? test.fix_by : test.test_on
      label = test.result.in?(%w[missing untestable]) && editor? ? "Record result" : "Review covenant"
      item("covenant_#{test.result}", loan, title: covenant_title(test, covenant, loan), detail: covenant_detail(test, covenant), amount_cents: 0, date:, action: credit_action(loan, label), key: test.id)
    end
  end

  # E63: what the fund itself must pay back within a week, or should have already
  def borrowings
    return [] unless FundFacility.any_for?(fund)

    # The date is told apart by `date`, as screens and emails write dates differently
    Pundit.policy_scope!(@user, FundBorrowing).outstanding.where(fund_id: fund.id, due_on: ..(on + SOON_DAYS)).includes(:fund_facility).map do |draw|
      left = (draw.due_on - on).to_i
      title = if left.negative? then "Repayment to the lender is #{days(-left)} late"
              else left.zero? ? "Borrowing due today" : "Borrowing due in #{days(left)}"
              end
      Item.new(kind: left.negative? ? "borrowing_late" : "borrowing_due", rank: RANKS.fetch("borrowing_due"), borrowing: draw, title:, detail: "The fund borrowed it from #{draw.lender_name}",
               amount_cents: draw.owed_cents, currency: draw.currency, date: draw.due_on,
               action: { label: editor? ? "Record repayment" : "Open borrowing", path: routes.fund_fund_facilities_path(fund, anchor: "fund_borrowing_#{draw.id}") })
    end
  end

  # H54: CapHive suggests, a person decides
  def suggestions
    decisions.select(&:suggested?).map do |decision|
      loan = running.fetch(decision.loan_id)
      item("suggestion", loan, title: "CapHive suggests #{decision.label}", detail: decision.reason.to_s.truncate(120).presence, amount_cents: 0, date: decision.effective_on,
                               action: credit_action(loan, "Review"), key: decision.id)
    end
  end

  def decisions_waiting
    decisions.select(&:requested?).map do |decision|
      loan = running.fetch(decision.loan_id)
      item("approval", loan, title: "#{decision.label} is waiting for approval", detail: ("Asked for by #{decision.requested_by.full_name}" if decision.requested_by),
                             amount_cents: decision.amount_cents || 0, date: (decision.requested_at || decision.updated_at).to_date, action: credit_action(loan, "Review"), key: decision.id)
    end
  end

  # New terms, and changes to a loan already running
  def approvals
    waiting = loans.filter_map { |loan| (v = versions.fetch(loan.investment_instrument_id, []).find(&:submitted?)) && [loan, v] }
    names = waiting.any? ? LoanTermsVersion.preparer_names(waiting.map { |_, v| v.id }) : {}
    waiting.map do |loan, version|
      item("approval", loan, title: version.version_no == 1 ? "New loan terms" : "Changed loan terms", detail: ("Prepared by #{names[version.id]}" if names[version.id].present?),
                             amount_cents: loan.commitment_cents, date: (version.submitted_at || version.updated_at).to_date, action: { label: "Review terms", path: routes.loan_path(loan) })
    end
  end

  # E8: the period has begun, and its payment can't be worked out until the rate is recorded
  def waiting_for_rate
    by_loan(dues.select { |d| d.state == "waiting_for_rate" && d.period_from <= on }) do |loan, list|
      benchmark = terms_of(loan)&.terms&.dig("interest", "benchmark")
      since = list.map(&:period_from).min
      action = editor? ? { label: "Record rate", path: routes.fund_benchmark_rates_path(fund, { benchmark:, rate_on: since.iso8601 }.compact) } : open_action(loan)
      item("waiting_for_rate", loan, title: "#{benchmark || 'Benchmark'} rate missing", detail: "The next payment can't be worked out until it is recorded",
                                     amount_cents: 0, date: since, action:)
    end
  end

  # The next payment, when it falls within a week
  def due_soon
    by_loan(dues.select { |d| d.state != "waiting_for_rate" && d.due_on >= on }) do |loan, list|
      due_on = list.map(&:due_on).min
      left = (due_on - on).to_i
      title = { 0 => "Due today", 1 => "Due tomorrow" }.fetch(left) { "Due in #{days(left)}" }
      item("due_soon", loan, title:, detail: (late[loan.id] ? "Earlier payments are still unpaid" : "Nothing is late"),
                             amount_cents: list.select { |d| d.due_on == due_on }.sum(&:unpaid_cents), date: due_on, action: receipt_action(loan))
    end
  end

  # H64: a period that has ended and isn't closed, or a close that waits for an approver. Only once the fund has started to
  # close periods: closing is a choice, and a fund that never does isn't told about it every morning
  def period_close
    # One query for a fund that has never closed a period
    closes = LoanPeriodClose.where(fund_id: fund.id).order(:period_to, :id).to_a
    return [] if closes.empty? || loans.empty?

    path = ->(date) { routes.fund_loan_period_closes_path(fund, period_to: date.iso8601) }
    waiting = closes.find { |close| close.status.in?(%w[submitted reopen_requested]) }
    if waiting
      asked_on = (waiting.submitted_at || waiting.updated_at).to_date
      return [fund_item("period_close", title: "#{waiting.reopen_requested? ? 'Reopening' : 'Closing'} #{waiting.label} is waiting for approval", detail: "All loans of this fund",
                                        date: waiting.reopen_requested? ? waiting.updated_at.to_date : asked_on, action: { label: "Review", path: path.call(waiting.period_to) })]
    end

    period = LoanPeriods.next(fund, last: closes.rfind(&:locked?), on:)
    return [] if period.last > on

    [fund_item("period_close", title: period.last == on ? "Period ends today" : "Period ended", detail: "#{LoanPeriodClose.label(period.first, period.last)}, all loans of this fund",
                               date: period.last, action: { label: editor? ? "Prepare close" : "Open", path: path.call(period.last) })]
  end

  # One query for the three kinds that come from payments
  def dues
    @dues ||= begin
      base = LoanDue.where(loan_id: LoanAttentionList.lent(loan_scope).unscope(:order).select(:id))
      owed = base.where(state: %w[open part], due_on: ..(on + SOON_DAYS)).where("#{OWED} > loan_dues.settled_cents")
      owed.or(base.where(state: "waiting_for_rate", period_from: ..on)).order(:due_on, :id).to_a
    end
  end

  # Loans that still have something to decide or test
  def running = @running ||= loans.reject { |loan| loan.status == "closed" }.index_by(&:id)

  # One query, the person who asked included
  def decisions
    @decisions ||= LoanCreditDecision.open.where(loan_id: running.keys).eager_load(:requested_by).order(:id).to_a
  end

  # One query with the covenants. A breach or a warning counts only while it is the latest result; a test without an
  # answer stays until it has one, as on the Credit screen (LoanCovenantList)
  def covenant_results
    @covenant_results ||= begin
      counting = LoanCovenantTest.counting.joins(:loan_covenant).where(loan_covenants: { loan_id: running.keys, ended_on: nil })
      latest = counting.newest
      latest.where(result: "breach").unwaived(on).or(latest.where(result: "warning")).or(counting.where(result: %w[missing untestable])).includes(:loan_covenant).references(:loan_covenant).to_a
    end
  end

  # "Net debt is 4.3x, the most allowed is 4.0x"
  def covenant_title(test, covenant, loan)
    show = ->(value) { LoanCovenantLimit.text(value, covenant.unit, loan.currency) }
    case test.result
    when "breach"
      return "#{covenant.name}: not kept" if test.value.nil? || test.limit_used.nil?

      "#{covenant.name} is #{show.call(test.value)}, the #{covenant.compare == 'at_least' ? 'least' : 'most'} allowed is #{show.call(test.limit_used)}"
    when "warning" then "#{covenant.name}: #{show.call((test.limit_used - test.value).abs)} of room left"
    when "missing" then "#{covenant.name}: result missing"
    else "#{covenant.name} can't be tested"
    end
  end

  def covenant_detail(test, covenant)
    case test.result
    when "breach" then "Not within what the borrower promised"
    when "warning" then "Still within the limit"
    when "untestable" then test.note.to_s.truncate(120).presence
    else covenant.plain_words.presence
    end
  end

  def versions
    @versions ||= LoanTermsVersion.where(investment_instrument_id: loans.map(&:investment_instrument_id), status: %w[active submitted])
                                  .order(:version_no).group_by(&:investment_instrument_id)
  end

  def past_grace?(loan) = late[loan.id].days > terms_of(loan)&.terms.to_h["grace_days"].to_i

  def by_loan(list)
    found = list.group_by(&:loan_id)
    loans.filter_map { |loan| yield(loan, found[loan.id]) if found[loan.id] }
  end

  def item(kind, loan, **rest) = Item.new(kind:, rank: RANKS.fetch(kind), loan:, currency: loan.currency, **rest)

  # About the fund, not one loan
  def fund_item(kind, **rest) = Item.new(kind:, rank: RANKS.fetch(kind), currency: fund.currency, amount_cents: 0, **rest)

  # The oldest or nearest date first within a kind, then the larger amount, the borrower's name, and the id so that the
  # order never changes between two visits. A currency without a rate sorts as nothing
  def sorted(items)
    items.sort_by { |i| [i.rank, i.date, -(currencies.convert(i.amount_cents, i.currency) || 0), (i.loan&.borrower_name || i.borrowing&.lender_name).to_s.downcase, (i.loan || i.borrowing)&.id.to_i] }
  end

  def receipt_action(loan) = editor? ? { label: "Record receipt", path: routes.loan_path(loan) } : open_action(loan)

  # The loan page, on its Credit tab
  def credit_action(loan, label) = { label:, path: routes.loan_path(loan, tab: "credit-tab") }

  def open_action(loan) = { label: "Open loan", path: routes.loan_path(loan) }

  # Every loan here is the fund's, so one check covers all rows
  def editor?
    return @editor if defined?(@editor)

    @editor = LoanPolicy.new(@user, Loan.new(fund:, entity_id: fund.entity_id)).record?
  end

  def days(count) = "#{count} #{'day'.pluralize(count)}"

  def routes = Rails.application.routes.url_helpers
end
