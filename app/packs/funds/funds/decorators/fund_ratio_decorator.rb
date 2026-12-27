class FundRatioDecorator < ApplicationDecorator
  def owner_name
    h.link_to object.owner if object.owner
  end

  def fund_name
    h.link_to object.fund.name, h.fund_path(object.fund)
  end

  def name
    link = h.link_to object.name, h.fund_ratio_path(object)
    # What the ratio measures, next to its name (FP-P1/P2: the wording follows the owner - fund or folio)
    help = FundRatio.help_for(object.name, owner_type: object.owner_type, scenario_row: object.scenario_row?)
    parts = [link]
    parts += [" ", h.tag.i(class: "ti ti-info-circle text-muted", data: { bs_toggle: "tooltip" }, title: help, aria: { label: help })] if help
    # FP-P2: a folio's DPI and TVPI are net - badge in the muted variant of the scenario badge below
    parts += [" ", h.tag.span("net", class: "badge bg-secondary-subtle text-secondary", data: { bs_toggle: "tooltip" }, title: "#{FundRatio::FOLIO_NET_NOTE}.")] if FundRatio.net_for_folio?(object.name, object.owner_type)
    # FP-P3: a tracking-currency multiple is the base-currency figure, not a conversion (fund is preloaded by FundRatioList)
    base_currency = object.fund&.currency
    parts += [" ", h.tag.small("same as #{base_currency}", class: "text-muted")] if FundRatio.unconverted_in(object.name, base_currency, object.fund) && base_currency
    # An IRR with no number: say why, in the grey small line of the headline cards (FundRatio::NOT_DEFINED_NOTE)
    parts += [h.tag.small(FundRatio::NOT_DEFINED_NOTE, class: "d-block text-muted")] if FundRatio.not_defined?(object.value, object.display_value, object.name)
    # E53: a loan ratio without a number says what is missing
    parts += [h.tag.small(object.notes, class: "d-block text-muted")] if object.value.nil? && object.notes.present? && DebtRatioDefinitions.loan_ratio?(object)
    h.safe_join(parts)
  end

  def scenario
    case object.computation_context_type
    when "PortfolioScenario"
      h.link_to(
        object.scenario,
        h.portfolio_scenario_path(object.computation_context_id),
        class: 'mb-1 badge bg-primary-subtle text-primary'
      )
    when "FundRatioRun"
      h.link_to(
        object.computation_context.to_s,
        h.fund_ratio_run_path(object.computation_context_id),
        class: 'mb-1 badge bg-primary-subtle text-primary'
      )
    else
      object.scenario
    end
  end

  def dt_actions
    links = []
    links << h.link_to('Show', h.fund_ratio_path(object), class: "btn btn-outline-primary ti ti-eye")
    links << h.link_to('Edit', h.edit_fund_ratio_path(object), class: "btn btn-outline-success ti ti-trash") if object.import_upload_id.present?
    h.safe_join(links, '')
  end
end
