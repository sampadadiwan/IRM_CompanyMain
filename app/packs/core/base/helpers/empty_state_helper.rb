# The one "nothing here" pattern used across screens: a muted icon, the message, and an optional hint line
# saying what to do next. First built on the KYC page's AML Reports tab; every list, tab and widget that can be
# empty uses it so an empty screen looks the same everywhere.
#
# Callers must decide "empty" from data they have already loaded (an array, or a relation they iterate) — the
# helper itself never queries. The JS twin for DataTables / ag-Grid is app/javascript/custom/empty_state.js.
module EmptyStateHelper
  # message  - what is missing ("No AML reports found.")
  # hint:    - optional next step ("Use KYC Actions → Generate AML Report to screen this KYC.")
  # icon:    - a Tabler icon name without the "ti-" prefix
  # compact: - true when the caller already sits inside a card (widget, tab panel, card body): no outer card,
  #            less padding, so there is no card-in-a-card
  # data:    - extra data attributes for the wrapper (tests use data-insight-empty-state etc.)
  # id:      - an id for the wrapper, when JS removes the block once a first row arrives (documents_empty)
  def empty_state(message, hint: nil, icon: "inbox", compact: false, data: {}, id: nil)
    # The icon, message and hint: identical in both variants
    body = safe_join([
      content_tag(:i, nil, class: "ti ti-#{icon} fs-7 text-muted", aria: { hidden: true }),
      content_tag(:p, message, class: "mb-1 mt-2"),
      (content_tag(:p, hint, class: "text-muted mb-0") if hint.present?)
    ].compact)

    # Compact: just the centred block, the surrounding card is the caller's
    return content_tag(:div, body, class: "text-center py-4", id: id, data: data.merge(empty_state: true)) if compact

    # Full: the AML Reports card
    content_tag(:div, class: "card mb-0", id: id, data: data.merge(empty_state: true)) do
      content_tag(:div, body, class: "card-body text-center py-5")
    end
  end
end
