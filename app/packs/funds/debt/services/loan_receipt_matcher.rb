# ③ Splits an amount over the payments a borrower owes. Pure: reads the dues given, saves nothing, so the popup's
# preview and the save always agree. Oldest first, and inside a due fee, then interest, then principal.
# Worked examples H18, H21, E22, E23, E25–E27 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanReceiptMatcher
  # A payment that arrives a few days early settles the due it was meant for (E27)
  EARLY_DAYS = 7

  Match = Struct.new(:due, :fee, :interest, :principal, keyword_init: true) do
    def total = fee + interest + principal
  end
  Result = Struct.new(:matches, :excess, keyword_init: true)

  # chosen — ids of the dues the user picked; nil matches the oldest first
  def self.call(dues, amount_cents, chosen: nil)
    dues = dues.select { |d| chosen.map(&:to_i).include?(d.id) } if chosen.present?
    left = amount_cents.to_d
    matches = dues.sort_by { |d| [d.due_on, d.id] }.filter_map do |due|
      parts = due.left_by_part.transform_values do |owed|
        [owed, left].min.tap { |paid| left -= paid }
      end
      Match.new(due:, **parts) if parts.values.sum.positive?
    end
    Result.new(matches:, excess: left)
  end

  # What a receipt on this date may settle without being asked: everything due by then, and the next due when it is
  # days away. A due waiting for its rate has no amount yet
  def self.payable(dues, on:)
    owed = dues.select { |d| d.state.in?(%w[open part]) && d.unpaid_cents.positive? }.sort_by { |d| [d.due_on, d.id] }
    due, later = owed.partition { |d| d.due_on <= on }
    due + later.select { |d| d.due_on == later.first.due_on && d.due_on <= on + EARLY_DAYS }
  end
end
