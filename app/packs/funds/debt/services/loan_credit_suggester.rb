# ⑤ Suggests a credit status and never sets one: a person agrees or dismisses it.
#   Default     — the oldest payment is late by the fund's number of days (90 unless changed; day 90 counts)
#   Watch       — 30 days late, a covenant is breached, or its last two results were early warnings
#   Performing  — the loan is in default and nothing is overdue any more
# Each suggestion has a cause, such as "overdue:2026-09-12". A cause is suggested once: dismissed or rejected, it stays
# away. When a cause has gone, its suggestion is withdrawn and History says why. One already sent for approval is left for
# the approver, who sees today's figures.
#
# Run by the morning job, and after receipts, reversals, covenant results and status changes. Safe to run any number of
# times. Don't call it while holding the loan's lock: withdrawing locks the decision before the loan.
# Worked examples H48, H54, E47, E48, E49 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditSuggester
  KINDS = %w[watch default performing].freeze
  WATCH_DAYS = 30
  # A cause that had been approved and ended, and is true again, gets a number: "overdue:2026-09-12#2"
  REPEAT = "#".freeze

  Cause = Struct.new(:key, :reason, keyword_init: true)

  def self.call(loan, on:) = new(loan, on).call

  # After a decision has changed the loan's status: once it is committed and the locks are gone. The decision stands
  # whatever happens here, so a failure is reported and not shown to the person who decided
  def self.after_decision(loan)
    ActiveRecord.after_all_transactions_commit do
      call(loan, on: Time.zone.today)
    rescue StandardError => e
      ErrorReport.notify(e, entity_id: loan.entity_id, loan_id: loan.id)
    end
  end

  def initialize(loan, on)
    @loan = loan
    @on = on
  end

  def call
    open = LoanCreditDecision.open.where(loan_id: @loan.id, kind: KINDS).to_a
    # Most loans: nothing late, nothing breached, nothing suggested
    causes = KINDS.index_with { |kind| @loan.status == "active" ? send(:"#{kind}_causes") : [] }
    withdraw_stale(open, causes)
    waiting = open.reject(&:withdrawn?).map(&:kind)
    # With a default to decide, Watch would only be a second question about the same payment
    return if waiting.include?("default") || suggest("default", causes["default"])

    (KINDS - waiting - %w[default]).each { |kind| suggest(kind, causes[kind]) }
  end

  private

  # For the first cause nobody has answered yet. @return [Boolean] whether one was suggested
  def suggest(kind, causes)
    causes.any? { |cause| LoanCreditDecider.suggest(@loan, kind:, cause: numbered(kind, cause.key), on: @on, reason: cause.reason) }
  end

  # E48: gone as soon as its cause is, whatever happens next
  def withdraw_stale(open, causes)
    open.select(&:suggested?).each do |decision|
      next if causes[decision.kind].map(&:key).include?(decision.cause.to_s.split(REPEAT).first)

      decision.status = "withdrawn" if LoanCreditDecider.withdraw(decision, user: nil, note: gone(decision)).ok?
    end
  end

  # The loan returned to Performing only because everything was paid, so if a payment is late again (its receipt was
  # reversed), that is a new default even though the date is the same
  def numbered(kind, key)
    return key unless kind == "default"

    approved = LoanCreditDecision.where(loan_id: @loan.id, kind:, status: "approved").pluck(:cause).count { |cause| cause.to_s.split(REPEAT).first == key }
    approved.zero? ? key : "#{key}#{REPEAT}#{approved + 1}"
  end

  # H54, E47: grace days hold back the reminder, not this
  def default_causes
    return [] if @loan.in_default? || @loan.interest_stopped? || late_since.nil? || days_late < default_days

    [late_cause]
  end

  def watch_causes
    return [] unless @loan.credit_status == "performing"

    [(late_cause if late_since && days_late >= WATCH_DAYS), *covenant_causes].compact
  end

  # E49. Named after the default and the last late payment, so a later default and its cure are asked about again
  def performing_causes
    # Restructured while in default: it goes back in the same way (E-G, E-H)
    return [] unless @loan.credit_status.in?(%w[default restructured])
    return [] if late_since || in_default_from.nil?

    # Forgiving or adding a late payment isn't money: only money shows that the borrower pays again
    last_paid = @loan.loan_receipts.live.cash.maximum(:received_on)
    # Nothing came in, so nothing was cured
    return [] if last_paid.nil? || last_paid < in_default_from

    # The latest payment that was paid late: money for a payment on time doesn't ask again after a Dismiss
    late = @loan.loan_dues.live.where(state: "paid").where("settled_on > due_on").maximum(:settled_on) || in_default_from
    [Cause.new(key: "caught_up:#{in_default_from.iso8601}:#{late.iso8601}", reason: "Nothing is overdue any more. The last money arrived on #{I18n.l(last_paid)}")]
  end

  def late_since = @loan.oldest_unpaid_on

  def days_late = (@on - late_since).to_i

  def in_default_from = @loan.non_accrual_from

  # The date in the text keeps it true on later days
  def late_cause
    @late_cause ||= Cause.new(key: "overdue:#{late_since.iso8601}",
                              reason: "#{days_late} days overdue on #{I18n.l(@on)}, unpaid since #{I18n.l(late_since)}: #{FundLedgerFormat.money(@loan.overdue_cents, @loan.currency)}")
  end

  def default_days = @default_days ||= LoanSetting.for(@loan.fund).non_accrual_days

  # H48: the latest answered result of each covenant still tested. A missing or untestable result answers nothing, so it
  # neither makes a cause nor ends one
  def covenant_causes
    @covenant_causes ||= begin
      answered = LoanCovenantTest.counting.joins(:loan_covenant).where(loan_covenants: { loan_id: @loan.id, ended_on: nil }, result: %w[pass warning breach])
      answered.includes(:loan_covenant).order(test_on: :desc, id: :desc).to_a.group_by(&:loan_covenant_id).values.filter_map { |tests| covenant_cause(*tests.first(2)) }
    end
  end

  def covenant_cause(latest, before = nil)
    name = latest.loan_covenant.name
    if latest.result == "breach" && !LoanCovenantList.waived?(latest, on: @on)
      Cause.new(key: "breach:#{latest.id}", reason: "Covenant breached on #{I18n.l(latest.test_on)}: #{name}")
    elsif latest.result == "warning" && before&.result == "warning"
      Cause.new(key: "warnings:#{latest.id}", reason: "Two early warnings in a row, the last on #{I18n.l(latest.test_on)}: #{name}")
    end
  end

  # For History and the decision's own record
  def gone(decision)
    return "The loan is closed" if @loan.status == "closed"

    kind = decision.cause.to_s.split(":").first
    if @loan.credit_status == "default" && decision.kind != "performing" then "The loan is in default"
    elsif kind == "overdue" then late_since ? "The payment it was about was received" : "All overdue payments were received"
    elsif kind == "breach" then "The covenant is no longer in breach, or was waived"
    elsif kind == "warnings" then "The covenant is no longer at early warning"
    elsif decision.kind == "performing" then @loan.interest_stopped? ? "A payment is overdue again" : "The loan is no longer in default"
    else "The reason for it has gone"
    end
  end
end
