# The "Key concepts" popup: three slides of diagrams that show someone new how the ideas of an area fit together (loans, compliance).
# Why: the user guides explain every rule, but a first-time user needs the whole picture before the rules mean anything.
#
# The words are in config/locales/key_concepts.en.yml; each slide is a partial that only places them. A page adds the popup with:
#   <%= key_concepts_button(:loans) %>                                  beside its title
#   <%= render "shared/key_concepts", deck: :loans, slides: { … } %>    outside any card, tab pane or frame that is drawn again
# The popup opens on click only, never by itself (user, 2026-12-28).
module KeyConceptsHelper
  def key_concepts_button(deck)
    # The tooltip is on the inner span: the button's own data-bs-toggle opens the popup
    tag.button(type: "button", id: "key_concepts_btn_#{deck}", class: "btn btn-sm btn-outline-primary d-inline-flex align-items-center text-nowrap",
               data: { bs_toggle: "modal", bs_target: "#key_concepts_#{deck}" }) do
      tag.span(safe_join([tag.i(class: "ti ti-bulb me-1"), t("key_concepts.button")]), data: { bs_title: t("key_concepts.button_tip") })
    end
  end

  # One concept as a tinted card (the action-summary look): icon, name with its ⓘ, a few words, and a status badge if it has one
  def kc_card(deck, key, icon, tint, badge: nil)
    item = kc_item(deck, key)
    tag.div(class: "action-summary__item action-summary__item--#{tint} h-100", data: { concept: key }) do
      safe_join([kc_icon(icon), tag.div(safe_join([kc_title(item, class: "action-summary__title"), tag.div(item[:desc], class: "action-summary__desc small"),
                                                   (tag.span(item[:badge], class: "badge bg-#{badge}-subtle text-#{badge} mt-2") if badge)].compact))])
    end
  end

  # One step of a chain: as a card, but upright, with where it happens or who acts at the foot
  def kc_step(deck, key, icon, tint)
    item = kc_item(deck, key)
    tag.div(class: "key-concepts__step border rounded p-3 text-center d-flex flex-column align-items-center gap-2", data: { concept: key }) do
      safe_join([tag.span(kc_icon(icon), class: "action-summary__item--#{tint} rounded-circle"), kc_title(item, class: "fw-semibold"),
                 tag.div(item[:desc], class: "small text-muted"), tag.span(item[:where], class: "badge bg-primary-subtle text-primary text-wrap mt-auto")])
    end
  end

  # Steps with an arrow between them: across on a wide screen, down on a phone
  def kc_chain(*steps)
    arrow = tag.i(class: "ti ti-arrow-right text-primary fs-6 align-self-center key-concepts__arrow", 'aria-hidden': true)
    tag.div(safe_join(steps, arrow), class: "d-flex flex-column flex-lg-row gap-2")
  end

  # What leads from one row of a diagram to the next
  def kc_down(deck, key)
    tag.div(safe_join([tag.i(class: "ti ti-arrow-down text-primary", 'aria-hidden': true), " ", kc_words(deck, key)]), class: "text-center text-muted my-2")
  end

  # The one idea to take away from a slide. Its words hold <strong>; they come from the locale file only, never from a user
  def kc_note(deck, words, key)
    tag.div(class: "action-summary__item action-summary__item--amber mt-3", data: { concept: key }) do
      safe_join([kc_icon("bulb"), tag.div(safe_join([kc_words(deck, words), kc_tip(kc_item(deck, key)[:tip])]), class: "align-self-center")])
    end
  end

  # The name of a concept followed by its ⓘ
  def kc_title(item, **)
    tag.div(safe_join([item[:title], kc_tip(item[:tip])]), **)
  end

  # tabindex: it opens with the keyboard, and on a tap
  def kc_tip(text)
    tag.i(class: "ti ti-info-circle text-muted ms-1", tabindex: 0, role: "img", data: { bs_toggle: "tooltip", bs_custom_class: "key-concepts-tip", bs_title: text }, aria: { label: text })
  end

  def kc_words(deck, key) = t("key_concepts.#{deck}.words.#{key}")
  def kc_item(deck, key) = t("key_concepts.#{deck}.items.#{key}")

  private

  def kc_icon(name) = tag.span(tag.i(class: "ti ti-#{name}", 'aria-hidden': true), class: "action-summary__icon")
end
