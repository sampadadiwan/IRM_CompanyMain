# Drawing filings on the list, the SPV's Filings tab and a filing's page (design › What users see).
module SpvFilingsHelper
  # state => [label, theme colour, icon]
  FILING_STATES = {
    "scheduled" => %w[Scheduled secondary ti-calendar], "due" => %w[Due info ti-clock], "overdue" => %w[Overdue danger ti-alert-triangle],
    "evidenced" => %w[Evidenced info ti-file-check], "verified" => %w[Verified success ti-shield-check],
    "differs" => %w[Differs danger ti-git-compare], "not_required" => ["Not required", "secondary", "ti-minus"]
  }.freeze
  CHECK_RESULTS = { "match" => %w[Matches success], "differs" => %w[Differs danger], "info" => %w[Information secondary],
                    "skipped" => ["Not compared", "secondary"] }.freeze

  def spv_badge(label, colour, icon = nil, tip: nil, id: nil)
    data = tip ? { bs_toggle: "tooltip", bs_title: tip } : {}
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour}", data:, id:) do
      safe_join([(tag.i(class: "ti #{icon} me-1") if icon), label].compact)
    end
  end

  def spv_state_badge(filing)
    label, colour, icon = FILING_STATES.fetch(filing.display_state)
    spv_badge(label, colour, icon, tip: filing.not_required_reason.presence)
  end

  # What a reader must know before trusting the date
  def spv_date_badges(filing)
    return if filing.status == "not_required"

    safe_join([
      (spv_badge("Provisional", "danger", "ti-hourglass", tip: "Dated from a first sale nobody has confirmed yet") if filing.provisional),
      (spv_badge("Assumed — check rule", "danger", "ti-alert-circle", tip: "CapHive does not know this state's rule, so it used #{UsStateFilingRule::DEFAULT_DAYS} days") if filing.due_assumed),
      (spv_legal_review_badge if filing.pending_legal_review?)
    ].compact, " ")
  end

  def spv_legal_review_badge
    spv_badge("Pending legal review", "secondary", "ti-gavel", tip: "This rule was researched but no lawyer has checked it yet")
  end

  # What started the clock, e.g. "First sale" or "2 investors in California". investors: SpvSale.placed_counts
  def spv_trigger(filing, investors)
    case filing.kind
    when "form_d" then "First sale"
    when "state_notice" then "#{pluralize(investors.to_h.fetch([filing.fund_id, filing.state], 0), 'investor')} in #{UsStateFilingRule.state_name(filing.state)}"
    when "form_d_amendment" then "One year after the last Form D"
    else "Renewal of the filing before it"
    end
  end

  # Opens a form in the modal. from: the screen to reload after saving ("list", "tab" or "page")
  def spv_modal_link(label, path, icon:, colour: "primary", **)
    link_to(path, class: "btn btn-outline-#{colour} d-inline-flex align-items-center", data: { turbo_frame: "spv_filing_modal" }, **) do
      safe_join([tag.i(class: "ti #{icon} me-1"), label])
    end
  end

  # The frame the action came from, empty but for its address: it loads itself again, so the new rows, cards and badges
  # come through that page's own checks and filter
  def spv_reload_frame(from, fund, filing = nil)
    id, src = if from == "page" && filing
                ["spv_filing_detail", spv_filing_path(filing)]
              elsif from == "tab"
                ["spv_filings_tab_frame", fund_spv_offering_path(fund)]
              else
                ["spv_filings_frame", spv_filings_path(spv_grid_params)]
              end
    turbo_stream.replace(id, turbo_frame_tag(id, src:, target: "_top"))
  end

  # The list's own filter, search and page, carried through the form as one query string
  def spv_grid_params
    Rack::Utils.parse_nested_query(params[:grid].to_s).slice("q", "search", "page", "per_page")
  rescue Rack::QueryParser::ParameterTypeError, Rack::QueryParser::InvalidParameterError
    {}
  end

  # Where the forms carry where they came from
  def spv_origin_fields
    safe_join([hidden_field_tag(:from, params[:from]), hidden_field_tag(:grid, params[:grid])])
  end

  def spv_days_left(date)
    days = (date - Time.zone.today).to_i
    return "today" if days.zero?

    days.positive? ? "#{pluralize(days, 'day')} left" : "#{pluralize(-days, 'day')} late"
  end

  def spv_check_badge(result)
    label, colour = CHECK_RESULTS.fetch(result, CHECK_RESULTS["skipped"])
    spv_badge(label, colour)
  end

  # One label and value of a detail card (capital_calls/_show)
  def spv_detail(label, value = nil, tip: nil, &block)
    tag.div(class: "col-md-6 col-xl-4") do
      help = tag.i(class: "ti ti-info-circle ms-1", data: { bs_toggle: "tooltip", bs_title: tip }) if tip
      tag.label(safe_join([label, help].compact), class: "text-muted text-uppercase fw-bold fs-1 mb-1") +
        tag.div(block ? capture(&block) : (value.presence || "—"), class: "fs-4 fw-medium")
    end
  end
end
