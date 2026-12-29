# frozen_string_literal: true

# How large the next call can be before somebody is called more than they have left, and who that is (fund_cash_plan, view headroom).
#
# The shares and what each folio has left are the call preview's own (CapitalCallAllocation on an unsaved call), and so is the rule: a folio is capped
# when its share is more than its uncalled commitment, less the calls not yet approved. A share grows with the percentage, so one preview is enough:
# a folio is capped above  percentage previewed x left / share.  Nothing is saved.
class CallHeadroom < CallReview::Preview
  MAX_LISTED = 15
  # Previewed at 1%: any percentage gives the same answer
  PROBE = 1

  def initialize(user, fund) = super(user, fund, percentage: PROBE)

  # @return [Array<Hash>, Hash] the folios capped first, the first one first, or { error: }
  def call
    # Whether a call may be created is not asked, as the preview does: this only reads, and the caller has found the fund through the user's scope
    plan = nil
    # An exchange rate looked up on the way may be stored: undone, as in the preview
    ActiveRecord::Base.transaction(requires_new: true) do
      plan = CapitalCallAllocation.call(unsaved_call)
      raise ActiveRecord::Rollback
    end
    rows_of(plan)
  rescue FxRateResolver::MissingRate => e
    { error: "#{e.message}. Add the exchange rate for that day on the fund, then ask again" }
  end

  private

  def rows_of(plan)
    called = plan.participants.select { |row| row.base_cents.positive? }
    return { error: "No investor in this fund has a commitment to call" } if called.empty?

    limits = called.map { |row| [row, [PROBE * row.room_cents.to_d / row.base_cents, 0].max] }.sort_by { |row, percent| [percent, row.investor_name.to_s] }
    # Investors who have been called alike run out together: the first alone would be a name picked by a fraction of a paisa
    together = limits.take_while { |_, percent| percent.floor(2) == limits.first.last.floor(2) }.size
    limits.first(MAX_LISTED).each_with_index.map do |(row, percent), index|
      { investor: row.investor_name, folio_id: row.folio_id,
        # Rounded DOWN: a call of the percentage said must never cap them
        capped_above_percent: percent.floor(2).to_f, left_to_call: money(row.room_cents, currency),
        # Those capped before this one add only what they have left
        call_of_that_size: money(called.sum { |other| [other.base_cents * percent.floor(2) / PROBE, other.room_cents.to_d].min }, currency),
        capped_first: index < together, capped_together: (together if index.zero? && together > 1), view_link: commitment_link(row.commitment_id) }
    end
  end
end
