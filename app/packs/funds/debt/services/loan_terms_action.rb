# ② Every change to a loan's terms, in one place, as FundLedgerJournalAction does for journals. Each step runs in one
# transaction under the version's row lock and checks the status again there. Who may act is LoanTermsVersionPolicy's
# job.
# Worked examples H6, H7, H9, H13, H16, X3 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
module LoanTermsAction
  Result = Struct.new(:version, :errors, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end

  module_function

  # E5: a half-filled draft is kept; only submit needs complete terms
  def save(version, attributes, user:)
    saved = false
    LoanTermsVersion.transaction do
      # Someone may have sent or approved it since this page was opened
      version.lock! if version.persisted?
      return Result.new(version:, errors: ["These terms are #{version.status_label.downcase}, so they can't be changed"]) unless version.editable?

      version.assign_attributes(attributes)
      saved = version.save
      raise ActiveRecord::Rollback unless saved

      # Kept so the page can say who prepared it
      version.record_preparer!(user, role: version.previously_new_record? ? :created : :edited)
    end
    Result.new(version:, errors: saved ? [] : version.errors.full_messages)
  end

  # A loan made by one fund lends the whole amount, so its limit follows the terms until they are approved
  def keep_commitment(version, loan)
    return unless version.version_no == 1 && loans_of(version).where.not(id: loan.id).none?

    loan.update!(commitment_cents: [LoanTerms.cents(version.terms.dig("principal", "face_value")), 0].max, partly_modelled: version.partly_modelled?)
  end

  def submit(version, user:)
    transition(version, from: "draft", announce: "submitted", user:) do
      problems = restructure_problems(version) + problems_for(version)
      next problems if problems.any?

      version.record_preparer!(user, role: :submitted)
      version.update!(status: "submitted", submitted_at: Time.current, rejection_reason: nil)
      # The first version moves the loan along; a later one changes a loan that is already running
      loans_of(version).where(status: "draft").find_each { |l| l.update!(status: "submitted") }
      []
    end
  end

  def approve(version, user:)
    transition(version, from: "submitted", announce: "approved", user:) do
      problems = restructure_problems(version) + problems_for(version)
      next problems if problems.any?

      activate(version, user)
      []
    end
  end

  # The preparer takes the terms back to change them
  def withdraw(version, user:)
    transition(version, from: "submitted") do
      version.record_preparer!(user, role: :edited)
      version.update!(status: "draft")
      loans_of(version).where(status: "submitted").find_each { |l| l.update!(status: "draft") }
      []
    end
  end

  def reject(version, user:, reason:)
    reason = reason.to_s.strip
    return Result.new(version:, errors: ["Give a reason (5–500 characters)"]) unless reason.length.between?(5, 500)

    transition(version, from: "submitted", announce: "rejected", user:) do
      # The reason is kept in the audit trail with the person who rejected
      version.audit_comment = "Rejected by #{user.full_name}"
      version.update!(status: "draft", rejection_reason: reason)
      loans_of(version).where(status: "submitted").find_each { |l| l.update!(status: "draft") }
      []
    end
  end

  # Everything that stops these terms from being submitted or approved
  def problems_for(version)
    return uploaded_problems(version) if version.uploaded?

    problems = LoanTermsValidator.call(version.terms)
    face = LoanTerms.cents(version.terms.dig("principal", "face_value"))
    problems << "Loan amount can't be less than what is already lent" if loans_of(version).any? { |l| l.drawn_cents > face }
    problems + effective_problems(version)
  end

  # X-E: one change at a time. Checked under the loans' locks, which a restructure takes too
  def restructure_problems(version)
    waiting = LoanCreditDecision.exists?(loan_id: loans_of(version).select(:id), kind: "restructure", status: "requested")
    waiting ? ["A restructure is waiting for approval. Decide on that first"] : []
  end

  def uploaded_problems(version)
    problems = []
    problems << "Upload a payment list" if Array(version.terms["lines"]).empty?
    problems << "First lent on is missing" unless LoanTerms.date(version.terms["issue_on"])
    # A list assumes the whole loan is lent (X13)
    face = LoanTerms.cents(version.terms.dig("principal", "face_value"))
    part_lent = version.version_no > 1 && loans_of(version).any? { |l| l.loan_draws.any? && l.drawn_cents != face }
    problems << "Lend the whole loan before using a payment list" if part_lent
    problems + effective_problems(version)
  end

  # A change needs the date it applies from
  def effective_problems(version)
    return [] if version.version_no == 1

    from = version.effective_from
    maturity = version.maturity_on
    return ["Choose the date the change applies from"] if from.nil?

    return ["The change must apply before maturity"] if maturity && from >= maturity

    # Two funds can share the terms, so any of them may have closed the date
    closed = loans_of(version).filter_map { |loan| LoanReceiptPoster.period_refusal(loan, from) }.first
    return [closed] if closed

    previous = LoanTermsVersion.where(investment_instrument_id: version.investment_instrument_id, status: "active").first
    # Every payment date is counted from it, so moving it would lose the payments in between
    return ["The first lending date can't change once terms are approved"] if previous && previous.terms["issue_on"] != version.terms["issue_on"]
    return waiting_problems(version, from) if version.uploaded?
    return [] if previous.nil? || from_payment_date?(previous, version, from)

    ["A change like this must apply from a payment date of the current terms"]
  end

  # A list can't work out the payments before it, so those must already have their rates
  def waiting_problems(version, from)
    waiting = LoanDue.live.exists?(loan_id: loans_of(version).select(:id), kind: "scheduled", estimated: true, original_on: ..from)
    waiting ? ["Record the benchmark rate for the payments before this date first. After it, a payment list can't work them out"] : []
  end

  # Two fixed rates can share a period (H9's kind of change). Anything else — a floating rate, another frequency or
  # method — can't be split, so it starts on a payment date
  def from_payment_date?(previous, version, from)
    interest = [previous, version].map { |v| v.terms["interest"].to_h }
    same = interest.map { |i| i.slice("frequency", "method", "charged_on", "pik_rate_pct") }.uniq.one? && interest.all? { |i| i["type"] == "fixed" }
    same || LoanSchedule.lines(previous).any? { |l| l.period_to == from }
  end

  def activate(version, user)
    LoanTermsVersion.where(investment_instrument_id: version.investment_instrument_id, status: "active").find_each { |v| v.update!(status: "superseded") }
    first = version.version_no == 1
    # H11: the first approved schedule is the Original for good
    version.schedule_snapshot = LoanSchedule.snapshot(LoanSchedule.lines(version)) if first
    version.update!(status: "active", approved_by: user, approved_at: Time.current)

    # Lock order everywhere: the version, then its loans by id
    loans_of(version).order(:id).lock.each do |loan|
      loan.status = "approved" if loan.status.in?(%w[draft submitted])
      loan.commitment_cents = LoanTerms.cents(version.terms.dig("principal", "face_value"))
      loan.partly_modelled = version.partly_modelled?
      loan.save!
      # Another fund's loan on these terms may have been written off: nothing of it is owed again
      LoanDuesRebuilder.call(loan, version, from: first ? nil : version.effective_from) unless loan.closed_by_write_off?
      LoanPositionRefresher.call(loan)
    end
  end

  def loans_of(version) = Loan.where(investment_instrument_id: version.investment_instrument_id)

  # Runs the block under the version's lock while it is still in the expected status; the block returns its problems.
  # announce: what LoanApprovalNotifier tells people once the change is committed
  def transition(version, from:, announce: nil, user: nil)
    errors = []
    version.with_lock do
      # Before any plain read: under MySQL's default isolation, a draw saved while waiting would otherwise be missed
      loans_of(version).order(:id).lock.load
      errors = version.status == from ? yield : ["These terms are #{version.status_label.downcase}, so this action is no longer available"]
    end
    ActiveRecord.after_all_transactions_commit { LoanApprovalNotifier.announce(version, announce, by: user) } if announce && errors.empty?
    Result.new(version:, errors:)
  rescue ActiveRecord::RecordInvalid => e
    version.reload
    Result.new(version:, errors: e.record.errors.full_messages)
  end
end
