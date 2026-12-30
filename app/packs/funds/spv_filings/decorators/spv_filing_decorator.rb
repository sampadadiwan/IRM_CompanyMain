# Filings grid cells (SpvFiling::STANDARD_COLUMNS keys). context[:investors] is SpvSale.placed_counts for the page.
class SpvFilingDecorator < ApplicationDecorator
  def fund_name
    h.link_to(object.fund.name, h.fund_path(object.fund, tab: "spv-filings-tab"), data: { turbo_frame: "_top" })
  end

  def kind
    h.safe_join([h.tag.span(object.name, class: "fw-semibold"), h.spv_date_badges(object)].compact_blank, " ")
  end

  def triggered_on
    started = object.triggered_on ? h.l(object.triggered_on) : "—"
    h.safe_join([h.spv_trigger(object, context[:investors]), h.tag.div(started, class: "small text-muted")])
  end

  def due_on
    object.due_on ? h.l(object.due_on) : "—"
  end

  def filed_by
    return "—" if object.filed_on.nil?

    h.safe_join([SpvFiling::FILED_BY.fetch(object.filed_by, "Found on the SEC record"), h.tag.div(h.l(object.filed_on), class: "small text-muted")])
  end

  def status
    h.spv_state_badge(object)
  end
end
