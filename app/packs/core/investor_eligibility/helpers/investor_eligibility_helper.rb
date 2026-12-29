module InvestorEligibilityHelper
  # status => [theme colour, icon, words]
  ELIGIBILITY_BADGES = {
    "eligible" => %w[success ti-circle-check Eligible],
    "needs_review" => ["info", "ti-clock", "Needs review"],
    "blocked" => %w[danger ti-ban Blocked]
  }.freeze
  LIMIT_BADGES = { "near" => ["warning", "Near limit"], "over" => ["danger", "Over limit"] }.freeze

  def eligibility_badge(status)
    colour, icon, label = ELIGIBILITY_BADGES.fetch(status.to_s)
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour}") { tag.i(class: "ti #{icon} me-1") + label }
  end

  def limit_badge(level)
    colour, label = LIMIT_BADGES[level]
    tag.span(label, class: "badge bg-#{colour}-subtle text-#{colour}") if colour
  end

  # "Annual income over $200,000" for income
  def accredited_basis_label(basis)
    t("investor_eligibility.accredited_basis.#{basis}") if basis.present?
  end

  # "Income" for income: tables show this, with the full wording on hover
  def accredited_basis_cell(basis)
    return if basis.blank?

    tag.span(t("investor_eligibility.accredited_basis_short.#{basis}"), title: accredited_basis_label(basis), data: { bs_toggle: "tooltip" })
  end

  def qp_basis_label(basis)
    t("investor_eligibility.qp_basis.#{basis}") if basis.present?
  end

  # The one thing to do next about a member, for the fund: E8, E15 are recorded on the KYC page
  def eligibility_next_step(result)
    case result.status
    when :needs_review then result.declaration&.pending_review? ? "Accept or reject the declaration" : "Record the AML result on the KYC"
    when :blocked then "Ask the investor for a new declaration, or record one"
    else result.warnings.any? ? "Optional: clear the warnings" : "Nothing"
    end
  end
end
