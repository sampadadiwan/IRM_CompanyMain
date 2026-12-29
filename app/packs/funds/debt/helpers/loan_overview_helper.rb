# ⑥ What the Overview and Dues screens say: ratios, the badge and wording of each row, and the chart.
# Worked examples H35, H36, E32, E35 — openspec/changes/debt-fund-management/business-rules.md#3-monitoring-screens--phase-2
module LoanOverviewHelper
  # The button of a row under Needs attention. For a loan in default the list says "Review recovery", but on the screens
  # recovery is money received after a write-off, so the button names the page it opens. The morning email keeps the list's words
  def loan_attention_button(item) = item.kind == "in_default" ? "Open Credit" : item.action[:label]

  ATTENTION_BADGES = { "overdue" => %w[danger ti-clock-exclamation Overdue], "approval" => ["info", "ti-hourglass", "Waiting for approval"],
                       "waiting_for_rate" => ["warning", "ti-chart-line", "Rate missing"], "due_soon" => ["info", "ti-calendar-due", "Due soon"],
                       "in_default" => ["danger", "ti-alert-octagon", "In default"], "covenant_breach" => ["danger", "ti-file-alert", "Covenant breached"],
                       "suggestion" => %w[info ti-bulb Suggested], "covenant_missing" => ["warning", "ti-file-unknown", "Result missing"],
                       "covenant_untestable" => ["warning", "ti-file-unknown", "Can’t be tested"], "covenant_warning" => ["warning", "ti-alert-triangle", "Early warning"],
                       "borrowing_late" => ["danger", "ti-building-bank", "Borrowing overdue"], "borrowing_due" => ["warning", "ti-building-bank", "Borrowing due"],
                       "period_close" => ["info", "ti-lock-check", "Period close"] }.freeze
  ATTENTION_PILLS = { "payments" => "Payments", "credit" => "Credit", "approvals" => "Approvals", "rates" => "Rates", "close" => "Period close" }.freeze
  # What the item's date means, in the line under it
  ATTENTION_DATES = { "overdue" => "since", "approval" => "sent", "waiting_for_rate" => "needed for", "due_soon" => "due on",
                      "in_default" => "since", "covenant_breach" => "to be fixed by", "suggestion" => "as of", "covenant_missing" => "tested on",
                      "covenant_untestable" => "tested on", "covenant_warning" => "tested on",
                      "borrowing_late" => "due on", "borrowing_due" => "due on", "period_close" => "on" }.freeze

  # The feeder fund whose page shows these loans, or nil. Its master owns them, so here they are read-only (E35)
  def loan_feeder
    return @loan_feeder if defined?(@loan_feeder)

    @loan_feeder = params[:feeder_id].present? ? policy_scope(Fund).find_by(id: params[:feeder_id].to_s, master_fund_id: @fund.id) : nil
  end

  # What every link between the Loans screens carries along
  def loan_screen_params = { embedded: params[:embedded].presence, feeder_id: loan_feeder&.id }

  # A frame that keeps its own address, so a receipt can have it drawn again in place with the pill and filters the user
  # chose (reload_frame). `complete` tells Turbo it is already loaded; an answer to the frame's own request has no
  # address, as Turbo refuses a frame that names itself
  def loan_screen_frame(id, src, &)
    own = turbo_frame_request_id == id ? {} : { src:, complete: "" }
    turbo_frame_tag(id, target: "_top", **own, &)
  end

  # Record, add or change from these screens: one check for all rows, since every loan is this fund's
  def loan_editor?
    return @loan_editor if defined?(@loan_editor)

    @loan_editor = loan_feeder.nil? && policy(Loan.new(fund: @fund, entity_id: @fund.entity_id)).record?
  end

  # "45%"; n/a when there was nothing to divide by (E32). Never rounded to 0% or 100% when it is neither
  def loan_share(value, precision: 0)
    return "n/a" if value.nil?
    return "<1%" if precision.zero? && value.positive? && value < 1
    return ">99%" if precision.zero? && value > 99 && value < 100

    number_to_percentage(value, precision:)
  end

  def loan_attention_badge(item)
    colour, icon, label = ATTENTION_BADGES.fetch(item.kind)
    tag.span(safe_join([tag.i(class: "ti #{icon} me-1"), label]), class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # "3 payments unpaid, since 12/09/2026"
  def loan_attention_detail(item) = [item.detail, "#{ATTENTION_DATES.fetch(item.kind)} #{l(item.date)}"].compact.join(", ")

  # Opens the receipt popup (loan_receipts/_modal); return_to names the screen to redraw after saving
  def loan_receipt_button(loan, return_to:, due: nil)
    link_to new_loan_loan_receipt_path(loan, { return_to:, due_id: due&.id }.compact), class: "btn btn-sm btn-outline-primary d-inline-flex align-items-center gap-1 text-nowrap",
                                                                                       data: { turbo_frame: "loan_receipt_frame" } do
      safe_join([tag.i(class: "ti ti-cash"), "Record receipt"])
    end
  end

  def loan_days_late(loan) = loan.oldest_unpaid_on ? [(Time.zone.today - loan.oldest_unpaid_on).to_i, 0].max : 0

  def loans_counted(count) = pluralize(count, "loan")

  # What a payment is for: "Interest and principal", or the kind of charge
  def loan_due_for(due)
    return due.charge_type.to_s.humanize.presence || "Charge" if due.kind == "charge"

    { "Interest" => due.interest_cents, "Principal" => due.principal_cents, "Fee" => due.fee_cents }.select { |_, cents| cents.positive? }.keys.to_sentence.capitalize.presence || "Interest"
  end

  def loan_due_state(due, on)
    late = due.state.in?(%w[open part]) && due.due_on < on && due.unpaid_cents.positive?
    label = late ? ["Overdue", ("part paid" if due.state == "part")].compact.join(", ") : loan_due_label(due)
    colour = late ? "danger" : LoansHelper::DUE_BADGES.fetch(due.state, "secondary")
    tag.span(label, class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # Anything with a known amount still owed; the popup opens on that payment
  def loan_due_payable?(due) = due.state.in?(%w[open part]) && due.unpaid_cents.positive?

  # Same look as the capital call charts (CapitalCallDashboardHelper#call_collection_efficiency_chart)
  def loan_months_chart(figures)
    month = ->(m) { l(m.starts_on, format: :chart_abbr_month_year) }
    data = [{ name: "Expected", data: figures.months.map { |m| [month.call(m), m.expected.to_f / 100] } },
            { name: "Received", data: figures.months.map { |m| [month.call(m), m.received.to_f / 100] } }]
    # Due and Received keep the colours of the Dues cards. No animation, as the chart is drawn again after every receipt
    column_chart data, id: "loan_months_chart", height: "300px", colors: ["var(--bs-primary)", "var(--bs-success)"], prefix: "#{figures.fund.currency} ",
                       library: { plotOptions: { series: { animation: false } }, **chart_theme_color }
  end
end
