# ⑤ ⑥ What the screens say about a loan ratio: the two Overview cards, and How it's worked out on a ratio's page.
# Worked examples H60–H62, E32, E53 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanRatiosHelper
  # On an Overview card. Before anything is lent there is no result, and nothing to measure (E32)
  def loan_ratio_text(figures, result)
    return result.text if result

    figures.lent.any? ? DebtRatioCalcs::UNKNOWN : DebtRatioCalcs::NOTHING
  end

  # The card's sum in words, or what stops it. The date is there because a saved ratio is for its own date
  def loan_ratio_tip(figures, result, rule, opens)
    if result.nil?
      return figures.lent.any? ? "Something went wrong working this out. It has been reported. #{opens}" : "Nothing is lent yet. #{opens}"
    end

    part = ->(side, cents) { "#{side.label} (#{loan_money(cents, figures.fund.currency)})" }
    sum = "#{part.call(result.definition.top, result.top_cents)} divided by #{part.call(result.definition.bottom, result.bottom_cents).downcase_first}, on #{l(figures.on)}."
    # With a figure missing, the totals would be wrong ones
    sum = "Can't be calculated on #{l(figures.on)}: #{result.reason}." if result.unknown?
    [sum, rule, opens].join(" ")
  end

  # The result line on the ratio's page: "13.6%", or the whole sentence when a figure is missing (E53)
  def loan_ratio_result(fund_ratio) = [fund_ratio.display_value, fund_ratio.notes.presence].compact.join(": ")

  # Whether a loan counts, and why
  def loan_ratio_counted(row)
    counted = row.counted?
    badge = tag.span(safe_join([tag.i(class: "ti #{counted ? 'ti-check' : 'ti-minus'} me-1"), counted ? "Counted" : "Not counted"]),
                     class: "badge #{counted ? 'bg-success-subtle text-success' : 'bg-secondary-subtle text-secondary'}")
    row.note ? safe_join([badge, tag.div(row.note, class: "text-muted mt-1")]) : badge
  end

  def loan_ratio_amount(cents, currency) = cents ? loan_money(cents, currency) : tag.span("Not known", class: "text-danger")
end
