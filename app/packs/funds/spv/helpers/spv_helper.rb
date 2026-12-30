# The "Immediate Actions" cards of the Create SPV and Undo popups (action-summary, as KYC "Request Updates").
module SpvHelper
  # The creation an SPV came from, or nil. Asked by its details card and by the Actions menu (Undo): read once
  def spv_conversion_of(fund)
    @spv_conversion_of ||= {}
    @spv_conversion_of.fetch(fund.id) do |id|
      @spv_conversion_of[id] = SpvConversion.completed.includes(:investment_opportunity).find_by(fund_id: id)
    end
  end

  # cards: [tint, icon, title, line]; tints are the stylesheet's (blue, green, red…). Built with tag, so escaped
  def spv_action_summary(cards, action:)
    intro = tag.div(class: "action-summary__intro") do
      tag.div("Immediate Actions", class: "fw-bold text-dark") +
        tag.div(safe_join(["The following will happen when you click ", tag.strong(action), ":"]), class: "text-muted")
    end
    items = cards.map do |tint, icon, title, line|
      tag.div(class: "action-summary__item action-summary__item--#{tint}") do
        tag.span(tag.i(class: "ti #{icon}"), class: "action-summary__icon") +
          tag.div(tag.div(title, class: "action-summary__title") + tag.div(line, class: "action-summary__desc"))
      end
    end
    intro + tag.div(safe_join(items), class: "action-summary__list")
  end

  # May this user add a login for a member of an SPV? InvestorAccessPolicy decides. Company admins only: for them it
  # runs no query per member, and an employee's rights would need one each
  def can_invite_spv_member?(investor)
    current_user.has_cached_role?(:company_admin) && policy(InvestorAccess.new(investor:)).create?
  end
end
