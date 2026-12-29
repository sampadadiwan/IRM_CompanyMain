# The Expressions of Interest list's rich cells, called by the column keys of ExpressionOfInterest::LIST_COLUMNS /
# GRID_COLUMNS through RansackTableRow (openspec/changes/grid-columns-inline-settings — D21), and the same cells on
# the Allocations page.
class ExpressionOfInterestDecorator < ApplicationDecorator
  # Who created the expression of interest
  def created_by_name
    object.user&.full_name
  end

  # The name typed on the EOI (an RM's client), else the investor's. It opens the interest; so does the plain
  # investor_name column, which a firm may have chosen
  def stakeholder_name
    h.link_to h.eoi_investor_name(object), h.expression_of_interest_path(object), data: { turbo_frame: "_top" }
  end

  def investor_name
    stakeholder_name if object.investor_name.present?
  end

  # The name, and under it who added the interest
  def investor_cell
    return stakeholder_name unless object.user

    rm = " (RM)" if object.user.has_cached_role?(:rm)
    h.safe_join([stakeholder_name, h.tag.br, h.tag.small("added by #{object.user.full_name}#{rm}", class: "text-muted")])
  end

  def status_badge
    h.eoi_status_badge(object)
  end

  def kyc_badge
    h.eoi_kyc_badge(object)
  end

  def verified_status
    h.eoi_verified_badge(object)
  end

  def data_room_status
    h.eoi_data_room_badge(object)
  end

  # Yes / No badges, as the list showed them
  def approved_badge
    display_boolean(object.approved)
  end

  def verified_badge
    display_boolean(object.verified)
  end

  def data_room_badge
    display_boolean(object.show_data_room)
  end

  # What the investor gets; "Set by hand" under it is for the firm only
  def allocated_cell
    return h.tag.span("Being worked out", class: "text-muted") unless h.eoi_allocation_shown?(object)

    amount = money_to_currency(object.allocation_amount, h.params)
    return amount unless object.allocation_manual && h.eoi_firm_view?(object)

    h.safe_join([amount, h.tag.br, h.render("expression_of_interests/manual_allocation_badge")])
  end

  def share_label
    h.io_percent(object.allocation_percentage) if h.eoi_allocation_shown?(object)
  end

  # The plain allocation columns a firm may have chosen: blank for an investor until the allocation is settled
  def allocation_amount
    object.allocation_amount if h.eoi_allocation_shown?(object)
  end

  def allocation_percentage
    object.allocation_percentage if h.eoi_allocation_shown?(object)
  end

  # "12.5 %"
  def allocation_percentage_label
    "#{object.allocation_percentage} %" if h.eoi_allocation_shown?(object)
  end
end
