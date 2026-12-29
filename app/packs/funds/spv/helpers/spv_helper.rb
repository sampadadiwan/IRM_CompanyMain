# The "Immediate Actions" cards of the Create SPV and Undo popups (action-summary, as KYC "Request Updates").
module SpvHelper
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
end
