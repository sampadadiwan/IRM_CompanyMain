# ② → ③ Writes a loan's scheduled dues from its active terms and draws. Paid and part-paid dues, and charges, are never
# touched; unpaid scheduled dues after `from` are marked replaced and written again. The caller holds the loan's lock.
# Worked examples H6, H8, H9, H11, H13, E11, E2 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanDuesRebuilder
  # from — nil: everything unpaid (the first approval, the first draw)
  def self.call(loan, version, from: nil) = new(loan, version, from).call

  # What approval would leave the loan with, for the wizard: payments already fixed, then the new ones. Saves nothing
  def self.preview(loan, version) = new(loan, version, version.version_no == 1 ? nil : version.effective_from).preview

  def initialize(loan, version, from)
    @loan = loan
    @version = version
    # An uploaded list can't be built again, so payments before these terms took over stay as they are
    @from = [from, effective].max if from && effective && previous&.uploaded?
    @from ||= from
  end

  def call
    old, _kept, lines = plan
    LoanDue.where(id: old.map(&:id)).update_all(state: "replaced", updated_at: Time.current)
    LoanDue.insert_all!(lines.map { |l| row(l) }) if lines.any?
    @loan.loan_dues.reset
    @loan
  end

  def preview
    _old, kept, lines = plan
    kept + lines
  end

  private

  # [dues to replace, fixed payments as lines, new lines]
  def plan
    live = @loan.loan_dues.where(kind: "scheduled").live.reload.to_a
    # Money already received against a due fixes it, whatever its date
    old, fixed = live.partition { |d| replaceable?(d) }
    kept = fixed.map { |d| as_line(d) }
    lines = LoanSchedule.lines(@version, draws:, repayments: @loan.early_repayments, history:, effective:, kept:, from: @from)
    settled_on = fixed.to_set(&:original_on)
    [old, kept, lines.reject { |l| settled_on.include?(l.period_to) }]
  end

  def replaceable?(due)
    return false unless due.settled_cents.zero? && due.state.in?(%w[open waiting_for_rate])
    return true if @from.nil?

    # A list says what is due from its date on; built terms change interest earned after the date, so the due that
    # falls exactly on it is still the old one (H9)
    @version.uploaded? ? !due.fixed_before?(@from) : due.original_on > @from
  end

  def draws = @loan.loan_draws.reload.map { |d| [d.drawn_on, d.amount_cents] }

  # When these terms took over; the first version always applied
  def effective = @version.version_no == 1 ? nil : @version.effective_from

  def previous = @loan.versions.rfind { |v| v.approved && v.version_no < @version.version_no }

  # Earlier approved versions, with the date each applied from. An uploaded list has no rate to carry forward
  def history
    @loan.versions.select { |v| v.approved && v.version_no < @version.version_no && !v.uploaded? }
         .map { |v| [v.version_no == 1 ? nil : v.effective_from, v.terms] }
  end

  # original_on is the agreed date; due_on may have moved off a weekend, which would put it in the next period
  def as_line(due)
    LoanScheduleBuilder::Line.new(period_from: due.period_from, period_to: due.original_on, due_on: due.due_on, interest: due.interest_cents,
                                  principal: due.principal_cents, fee: due.fee_cents, pik: due.pik_cents)
  end

  def row(line)
    first = originals[line.due_on.iso8601]
    { entity_id: @loan.entity_id, loan_id: @loan.id, fund_id: @loan.fund_id, loan_terms_version_id: version_of(line).id, kind: "scheduled",
      period_from: line.period_from, due_on: line.due_on, original_on: line.period_to, interest_cents: line.interest,
      principal_cents: line.principal, fee_cents: line.fee, pik_cents: line.pik, original_total_cents: first || line.total,
      state: line.waiting ? "waiting_for_rate" : "open", estimated: line.estimated, earned_from: line.earned_from }
  end

  # The terms this payment follows: those in force on its last day
  def version_of(line)
    @loan.versions.select { |v| v.approved && v.version_no > 1 && v.effective_from && v.effective_from < line.period_to }.max_by(&:version_no) ||
      @loan.versions.find { |v| v.approved && v.version_no == 1 } || @version
  end

  # H11: what the first approved schedule promised for each date
  def originals
    @originals ||= Array(@loan.versions.first&.schedule_snapshot).to_h { |s| [s["due_on"], s["total_cents"]] }
  end
end
