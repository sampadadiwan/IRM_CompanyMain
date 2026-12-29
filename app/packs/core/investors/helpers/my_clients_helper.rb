# My Clients (MyClientsReport): how its values are shown
module MyClientsHelper
  STATUS_BADGES = {
    "Waiting for approval" => "bg-info", "Pending" => "bg-warning text-dark", "Overdue" => "bg-danger", "Declined" => "bg-secondary",
    "Rejected" => "bg-danger", "Withdrawn" => "bg-secondary", "No interest sent" => "bg-secondary",
    "Approved" => "bg-success", "Paid" => "bg-success", "Overpaid" => "bg-success", "Short listed" => "bg-success", "Active" => "bg-success"
  }.freeze

  def my_clients_status_badge(status)
    tag.span(status, class: "badge #{STATUS_BADGES.fetch(status, 'bg-info')}")
  end

  # One value of a row. data-order: the table sorts on the plain figure / ISO date, not on the formatted text
  def my_clients_cell(value)
    case value
    when Money then tag.td(money_to_currency(value), class: "text-end text-nowrap", data: { order: value.to_f })
    when Date then tag.td(l(value), class: "text-nowrap", data: { order: value.iso8601 })
    when true then tag.td("Yes")
    when false then tag.td("No")
    when Integer then tag.td(number_with_delimiter(value), class: "text-end", data: { order: value })
    else tag.td(value.presence || "—")
    end
  end
end
