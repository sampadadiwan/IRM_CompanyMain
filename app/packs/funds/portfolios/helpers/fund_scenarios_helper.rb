# Formatting for Scenario Studio screens. Metric keys: irr (percent) and moic/dpi/rvpi/tvpi (multiples).
module FundScenariosHelper
  SCENARIO_METRIC_LABELS = { "irr" => "Fund IRR", "moic" => "MOIC", "dpi" => "DPI", "rvpi" => "RVPI", "tvpi" => "TVPI" }.freeze
  SCENARIO_METRIC_ICONS = {
    "irr" => "ti-percentage", "moic" => "ti-coins", "dpi" => "ti-cash-banknote", "rvpi" => "ti-briefcase", "tvpi" => "ti-chart-pie"
  }.freeze
  # Stat-card accent colour (Bootstrap theme colour) per direction of change
  SCENARIO_DIR_COLORS = { "up" => "success", "down" => "danger", "flat" => "secondary" }.freeze
  SCENARIO_DIR_ICONS = { "up" => "ti-trending-up", "down" => "ti-trending-down", "flat" => "ti-minus" }.freeze
  SCENARIO_KIND_CLASSES = {
    "exit" => "fs-kind--exit", "revalue" => "fs-kind--revalue", "follow_on" => "fs-kind--follow",
    "write_off" => "fs-kind--writeoff", "distribute" => "fs-kind--distribute", "time" => "fs-kind--time"
  }.freeze

  SCENARIO_KIND_ICONS = {
    "revalue" => "ti-adjustments-horizontal", "exit" => "ti-door-exit", "follow_on" => "ti-circle-plus",
    "write_off" => "ti-circle-x", "distribute" => "ti-cash-banknote", "time" => "ti-clock-hour-4"
  }.freeze

  # What each assumption type does, in the words shown on the form, the list and the bridge
  SCENARIO_KIND_HELP = {
    "revalue" => "Changes what a holding is worth without buying or selling, e.g. a new funding round, a markdown or a market move.",
    "exit" => "Sells part or all of a holding on a date. The money goes into fund cash, and that part of the holding leaves the portfolio.",
    "follow_on" => "Invests more in a company on a date, paid from fund cash or by calling capital from investors.",
    "write_off" => "Takes a holding's value to zero, as if the company failed.",
    "distribute" => "Pays money from the exits listed above it out to investors. DPI goes up; TVPI stays the same.",
    "time" => "Values are held flat from the as-of date to the latest date an assumption reaches. The same value received later means a lower IRR."
  }.freeze

  # Example questions on the empty Scenario Studio. Each one starts a new scenario with this name and
  # opens the matching assumption form once it is created (new -> create -> show?add=1&kind=).
  SCENARIO_STARTERS = {
    "exit" => { kind: "exit", question: "What if we sell our biggest holding at 3× cost next June?",
                name: "Sell biggest holding at 3×", shows: "IRR, TVPI and DPI" },
    "markdown" => { kind: "revalue", question: "What if two companies are marked down 25%?",
                    name: "Two companies marked down 25%", shows: "TVPI and RVPI" },
    "distribute" => { kind: "distribute", question: "How does DPI change if we pay the exit money out within 60 days?",
                      name: "Distribute exit proceeds", shows: "DPI" },
    "follow_on" => { kind: "follow_on", question: "What does a capital call for a follow-on do to IRR?",
                     name: "Follow-on funded by a capital call", shows: "IRR and MOIC" }
  }.freeze

  SCENARIO_METRIC_HELP = {
    "irr" => "Annualised return on the fund's cash flows: capital calls, distributions and what the fund holds at the end. Gross of fees and carry.",
    "moic" => FundRatio::RATIO_HELP["MOIC"],
    "dpi" => FundRatio::RATIO_HELP["DPI"],
    "rvpi" => FundRatio::RATIO_HELP["RVPI"],
    "tvpi" => FundRatio::RATIO_HELP["TVPI"]
  }.freeze

  # Small (i) icon with a tooltip, reachable by keyboard. Needs a data-controller="tooltip" ancestor.
  def scenario_help(text, placement: "top")
    tag.i(class: "ti ti-info-circle fs-help", tabindex: 0, role: "img", 'aria-label': text,
          data: { bs_toggle: "tooltip", bs_title: text, bs_placement: placement })
  end

  def scenario_kind_icon(kind)
    tag.i(class: "ti #{SCENARIO_KIND_ICONS[kind] || 'ti-point'}", 'aria-hidden': "true")
  end

  def scenario_metric(key, value)
    return "—" if value.nil?

    key.to_s == "irr" ? "#{number_with_precision(value, precision: 1)}%" : "#{number_with_precision(value, precision: 2)}×"
  end

  def scenario_delta_value(base, scen)
    return nil if base.nil? || scen.nil?

    scen.to_f - base.to_f
  end

  # "up" / "down" / "flat" for a base -> scenario move. Changes too small to show at display precision are flat;
  # neutral metrics (RVPI: lower can be good or bad) are always flat-coloured.
  def scenario_delta_dir(key, base, scen, neutral: false)
    d = scenario_delta_value(base, scen)
    return "flat" if d.nil? || neutral || d.abs < scenario_delta_threshold(key)

    d.positive? ? "up" : "down"
  end

  def scenario_delta_threshold(key)
    key.to_s == "irr" ? 0.05 : 0.005
  end

  # "+2.0 pts" / "−0.07×" coloured by direction; RVPI moves are neutral (a distribution lowers it)
  def scenario_delta(key, base, scen, neutral: false)
    d = scenario_delta_value(base, scen)
    return tag.span("—", class: "fs-delta fs-delta--flat") if d.nil?

    sign = if d.abs < scenario_delta_threshold(key) then "±"
           else
             d.positive? ? "+" : "−"
           end
    text = key.to_s == "irr" ? "#{sign}#{number_with_precision(d.abs, precision: 1)} pts" : "#{sign}#{number_with_precision(d.abs, precision: 2)}×"
    tag.span(text, class: "fs-delta fs-delta--#{scenario_delta_dir(key, base, scen, neutral:)}")
  end

  def scenario_kind_badge(kind, label = nil, tooltip: true)
    label ||= FundScenarioAssumption::KINDS[kind] || kind.to_s.humanize
    data = tooltip && SCENARIO_KIND_HELP[kind] ? { bs_toggle: "tooltip", bs_title: SCENARIO_KIND_HELP[kind] } : {}
    tag.span(safe_join([scenario_kind_icon(kind), " ", label]), class: "fs-kind #{SCENARIO_KIND_CLASSES[kind]}", data:)
  end

  # Status chip for the results panel
  def scenario_status_chip(fund_scenario, result)
    label, cls, help =
      if result.nil?
        ["Out of date", "warn", "The assumptions changed since these figures were computed. Use Compute now."]
      elsif result.pending?
        ["Recomputing…", "busy", "Working out the new figures. This panel updates by itself when they are ready, usually in a few seconds."]
      elsif result.status == "failed"
        ["Couldn't compute", "bad", "Something in the assumptions or the fund's data stopped the calculation. The reason is shown below."]
      elsif fund_scenario.changed_since_publish?
        ["Changed since publish", "warn", "The figures are current, but differ from the ratios published earlier. Publish again to replace them."]
      elsif fund_scenario.published?
        ["Published", "pub", "These figures are saved as fund ratios labelled with this scenario's name."]
      else
        ["Results current", "ok", "The figures match the assumptions shown. Nothing is saved as fund ratios until you publish."]
      end
    tag.span(safe_join([tag.i(class: "fs-dot"), " #{label}"]), class: "fs-chip fs-chip--#{cls}", tabindex: 0,
                                                               data: { bs_toggle: "tooltip", bs_title: help })
  end

  # Rows for the horizontal bridge: [{label:, kind:, from:, to:, type: base|step|scenario}] plus the axis domain
  def scenario_bridge(result, key)
    base = result.base_fund[key]
    return nil if base.nil?

    rows = [{ label: "Base", kind: nil, from: nil, to: base, type: :base }]
    prev = base
    (result.steps || []).each do |s|
      v = s.dig("fund", key)
      next if v.nil? || (v - prev).abs < (key == "irr" ? 0.005 : 0.0005)

      label = s["kind"] == "time" && result.horizon_date ? "Hold value to #{l(result.horizon_date)}" : s["label"]
      rows << { label:, kind: s["kind"], from: prev, to: v, type: :step }
      prev = v
    end
    rows << { label: "Scenario", kind: nil, from: nil, to: prev, type: :scenario }

    values = rows.flat_map { |r| [r[:from], r[:to]] }.compact
    lo = values.min
    hi = values.max
    span = [hi - lo, key == "irr" ? 2.0 : 0.2].max
    min = [lo - (span * 0.5), key == "irr" ? -100 : 0].max
    min = 0 if key != "irr" && lo >= 0 && lo < span
    max = hi + (span * 0.15)
    { rows:, min:, max: }
  end

  def scenario_bar_style(row, min, max)
    range = (max - min).nonzero? || 1
    a = row[:type] == :step ? row[:from] : min
    b = row[:to]
    left = ((([a, b].min - min) / range) * 100).clamp(0, 100)
    width = (((a - b).abs / range) * 100).clamp(0.6, 100 - left)
    "left: #{left.round(2)}%; width: #{width.round(2)}%"
  end

  SCENARIO_SOURCE_HELP = {
    actual: ["Actual", "From the fund's records: capital calls, distributions, investments and sales up to the as-of date."],
    scenario: ["Scenario", "Added by an assumption in this scenario."],
    terminal: ["Terminal value", "What the fund still holds on the measuring date (investments at value, cash, other assets), counted as if received then."]
  }.freeze

  def scenario_flow_source(source)
    label, help = SCENARIO_SOURCE_HELP[source.to_sym]
    tag.span(label, class: "fs-src fs-src--#{source}", data: { bs_toggle: "tooltip", bs_title: help })
  end

  # Row heading of the sensitivity grid, in the basis the exit was priced in
  def scenario_sensitivity_row_label(basis, value, fund)
    case basis
    when "price_per_share" then "#{scenario_money((value.to_f * 100).round, fund)}/sh"
    when "proceeds" then scenario_money((value.to_f * 100).round, fund)
    else "#{number_with_precision(value, precision: 2, strip_insignificant_zeros: true)}×"
    end
  end

  # Cell background of the grid: green above the reference IRR, red below, stronger when further away
  def scenario_sensitivity_color(value, reference)
    diff = value.nil? ? 0 : value - reference
    color = diff >= 0 ? "var(--bs-success)" : "var(--bs-danger)"
    "color-mix(in srgb, #{color} #{[diff.abs * 10, 45].min.round}%, var(--bs-body-bg, #fff))"
  end

  def scenario_money(cents, fund)
    Money.new(cents, fund.currency).format(no_cents_if_whole: false)
  rescue StandardError
    number_with_precision(cents.to_f / 100, precision: 2, delimiter: ",")
  end
end
