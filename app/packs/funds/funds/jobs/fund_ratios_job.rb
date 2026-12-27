require 'csv'

class FundRatiosJob < ApplicationJob
  include Rails.application.routes.url_helpers
  include ApplicationHelper

  queue_as :low
  sidekiq_options retry: 1

  # This is idempotent, we should be able to call it multiple times for the same CapitalCommitment
  def perform(fund_id, capital_commitment_id, end_date, user_id, generate_for_commitments, return_cash_flows: false)
    fund, capital_commitment = _setup_job(fund_id, capital_commitment_id)

    # One run values the same holdings, prices and FX pairs over and over (RVPI, TVPI, XIRR, per company,
    # tracking currency...) and writes only ratio rows: reuse each price and rate answer for the run, as the
    # other bulk FX jobs do (Valuation / ExchangeRate writes would clear or bypass them)
    FxRateResolver.with_cache do
      PriceResolver.with_cache do
        Chewy.strategy(:sidekiq) do
          _calculate_and_touch(fund, capital_commitment, end_date, return_cash_flows, user_id)
          _generate_ratios_for_commitments(fund, end_date, user_id, return_cash_flows) if generate_for_commitments
          fund.update_latest_fund_ratios(end_date)
          _handle_success_notification(fund, end_date, user_id)
        rescue StandardError => e
          _handle_error_notification(e, user_id)
        end
      end
    end
  end

  private

  def _setup_job(fund_id, capital_commitment_id)
    fund = Fund.find(fund_id)
    capital_commitment = capital_commitment_id ? CapitalCommitment.find(capital_commitment_id) : nil
    [fund, capital_commitment]
  end

  def _calculate_and_touch(fund, capital_commitment, end_date, return_cash_flows, user_id)
    calc_fund_ratios(fund, capital_commitment, end_date, return_cash_flows, user_id)
    capital_commitment&.touch
    fund.touch
  end

  def _generate_ratios_for_commitments(fund, end_date, user_id, return_cash_flows)
    fund.capital_commitments.each do |capital_commitment|
      # skip if fund is configured for kyc level data gen and the commitment is marked to skip doc gen (which also implies skipping ratio gen)
      # we assume one of the KYC's commitment will have data gen enabled and will have ratios generated
      next if fund.kyc_level_data_gen? && capital_commitment.skip_doc_gen?

      calc_fund_ratios(fund, capital_commitment, end_date, return_cash_flows, user_id)
      notify("Folio #{capital_commitment.folio_id} calculations are now complete.", user_id)
    rescue StandardError => e
      notify("Error in fund ratios: #{e.message}", user_id, level: "danger")
      raise e
    end
  end

  def _handle_success_notification(fund, end_date, user_id)
    h = ActionController::Base.helpers
    badge_class = 'mb-1 badge bg-primary-subtle text-primary'
    links_html = [
      h.link_to('View Generated Ratios',
                fund_ratios_path(fund_id: fund.id, filter: true,
                                 q: ransack_query_params_multiple([[:end_date, :eq, end_date]])),
                class: badge_class, target: '_blank', rel: 'noopener'),
      h.link_to('View All Ratios',
                fund_ratios_path(fund_id: fund.id, filter: true),
                class: badge_class, target: '_blank', rel: 'noopener')
    ].join
    notify("#{fund.name} ratio calculations are now complete.<br> #{links_html}", user_id)
  end

  def _handle_error_notification(error, user_id)
    notify("Error in fund ratios: #{error.message}", user_id, level: "danger")
    raise error
  end

  def calc_fund_ratios(fund, capital_commitment, end_date, return_cash_flows, user_id)
    _delete_previous_fund_ratios(fund, capital_commitment, end_date)
    # Before the ratios below, so the loan ratios are kept when one of those stops on a missing valuation (E53). The switch
    # is read from the fund in memory: a fund without loans runs nothing extra
    _create_loan_ratios(fund, end_date) if capital_commitment.nil? && fund.feature_enabled?(:enable_loans)
    # Use factory here to initialize the appropriate calculator based on whether we're calculating for a fund or capital commitment or KYC
    calc, owner = FundRatioCalcInitializer.call(fund, capital_commitment, end_date)
    # Every folio's calc reads the same formulas: look each one up once per run
    calc.static_formula_cache = (@static_formula_cache ||= {})
    # FP-G1: this owner's input id lists (read once for all its ratios) and the workings waiting to be written
    @working_inputs = FundRatioWorkingRecorder::InputIds.new(calc)
    @pending_workings = []

    _create_xirr_ratios(calc, owner, fund, capital_commitment, end_date, return_cash_flows, user_id)
    _create_moic_ratios(calc, owner, fund, capital_commitment, end_date, return_cash_flows, user_id)
    _create_rvpi_ratio(calc, owner, fund, capital_commitment, end_date)
    _create_dpi_ratio(calc, owner, fund, capital_commitment, end_date)
    _create_tvpi_ratio(calc, owner, fund, capital_commitment, end_date)

    if fund.has_tracking_currency?
      _create_rvpi_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: true)
      _create_dpi_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: true)
      _create_tvpi_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: true)
    end

    calc_only_fund(calc, fund, capital_commitment, end_date, owner, return_cash_flows:, user_id:) unless capital_commitment
  ensure
    # FP-G1: one insert for the owner's workings, also for the ratios made before an error
    _flush_workings
  end

  # The standard loan ratios of a debt fund (config/debt_ratios.yml), with the working of each. Whatever goes wrong here
  # is reported and never stops the fund's other ratios.
  # Worked examples H58, E53 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
  def _create_loan_ratios(fund, end_date)
    return unless LoanPolicy.enabled?(fund)

    @pending_workings = []
    DebtRatioCalcs.call(fund, end_date).each { |result| _create_loan_ratio(fund, end_date, result) }
  rescue StandardError => e
    ErrorReport.notify(e, job: self, entity_id: fund.entity_id, fund_id: fund.id)
  ensure
    # Written now: the ratios that follow start their own list
    _flush_workings
  end

  # The value stays empty, not 0, when there is none; notes then says what is missing. The label is what hides it from investors
  def _create_loan_ratio(fund, end_date, result)
    ratio = FundRatio.create!(owner: fund, entity_id: fund.entity_id, fund:, end_date:, name: result.definition.name, value: result.value,
                              display_value: result.text, notes: result.reason, label: DebtRatioDefinitions::LABEL)
    @pending_workings << { fund_ratio_id: ratio.id, working: result.working, inputs_fingerprint: nil, version: FundRatioWorking::CURRENT_VERSION }
  rescue StandardError => e
    ErrorReport.notify(e, job: self, entity_id: fund.entity_id, fund_id: fund.id, ratio: result.definition.key)
  end

  def _delete_previous_fund_ratios(fund, capital_commitment, end_date)
    # FP-G1: the workings of the ratios about to go, first (delete_all runs no callbacks; the MySQL foreign key would
    # cascade, SQLite does not enforce it)
    FundRatioWorking.where(fund_ratio_id: FundRatio.where(fund:, capital_commitment:, end_date:).select(:id)).delete_all
    FundRatio.where(fund:, capital_commitment:, end_date:).delete_all
  end

  # FP-G1: runs the block (which asks the calculator for one ratio) with a recorder on the calculator, so the working
  # is collected from the very computation that makes the value
  # @return [Array] the block's value, the recorder
  def _with_working(calc)
    recorder = FundRatioWorkingRecorder.new(calc, @working_inputs)
    calc.working_recorder = recorder
    [yield, recorder]
  ensure
    calc.working_recorder = nil
  end

  # FP-G1: queues the working of a ratio just created; written by _flush_workings. A working is a record of how the
  # value came about, never a reason to fail the run: a problem building one is logged and the ratio stays.
  def _keep_working(ratio, recorder, base:, label: nil, tracking: false)
    built = recorder.build(base:, label:, tracking:, value: ratio.value)
    if built
      @pending_workings << { fund_ratio_id: ratio.id, working: built[:working], inputs_fingerprint: built[:inputs_fingerprint],
                             version: FundRatioWorking::CURRENT_VERSION }
    end
  rescue StandardError => e
    Rails.logger.warn { "FundRatiosJob: no working for #{ratio.name} (#{ratio.id}): #{e.class}: #{e.message}" }
  end

  def _flush_workings
    return if @pending_workings.blank?

    FundRatioWorking.insert_all(@pending_workings)
  rescue StandardError => e
    # Review finding 1: runs from `ensure`; a working is a record, never a reason to fail the run or mask the original
    # error (e.g. an FK error when two runs for the same fund and date overlap)
    Rails.logger.warn { "FundRatiosJob: workings not stored (#{@pending_workings.size}): #{e.class}: #{e.message}" }
  ensure
    @pending_workings = []
  end

  # The labels the fund's formulas use for one ratio and level, plus nil for unlabeled formulas: one
  # FundRatio is created per label. Read once per run — every folio asks the same question, and
  # nothing changes the formulas while ratios are computed. Frozen because it is shared.
  def formula_labels(fund, ratio, level)
    @formula_labels ||= {}
    @formula_labels[[fund.id, ratio, level]] ||= (fund.ratio_formulas.where(ratio:, level:).pluck(:label).uniq.compact_blank + [nil]).freeze
  end

  def _create_xirr_ratios(calc, owner, fund, capital_commitment, end_date, return_cash_flows, user_id)
    # fetch relevant labels
    labels = formula_labels(fund, "XIRR", calc.ratio_formula_level)
    # create FundRatio records for each label
    labels.each do |label|
      # FP-G3: not_defined_as_nil: money only one way has no IRR; stored as value NULL + "Not defined", not 0.0 %
      (xirr, cash_flows), recorder = _with_working(calc) { calc.xirr(return_cash_flows:, label: label, not_defined_as_nil: true) }
      name = label.presence || "XIRR"
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value: xirr, display_value: _irr_display(xirr))
      _keep_working(fr, recorder, base: "XIRR", label:)
      fr.create_cashflow_document(cash_flows, user_id) if return_cash_flows && cash_flows.present?

      next unless fund.has_tracking_currency?

      (tracking_xirr, cash_flows), recorder = _with_working(calc) { calc.xirr(return_cash_flows:, use_tracking_currency: true, label: label, not_defined_as_nil: true) }
      name = label.presence || "XIRR"
      name += " (#{fund.tracking_currency})"
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value: tracking_xirr, display_value: _irr_display(tracking_xirr))
      _keep_working(fr, recorder, base: "XIRR", label:, tracking: true)
      fr.create_cashflow_document(cash_flows, user_id) if return_cash_flows && cash_flows.present?
    end
  end

  def _create_moic_ratios(calc, owner, fund, capital_commitment, end_date, return_cash_flows, user_id)
    # we only compute MOIC for FundPortfolioCalcs, not for others - confirm why
    return unless calc.is_a?(FundPortfolioCalcs)

    # fetch relevant labels
    labels = formula_labels(fund, "MOIC", calc.ratio_formula_level)

    # create FundRatio records for each label
    labels.each do |label|
      (moic, cash_flows), recorder = _with_working(calc) { calc.moic(return_cash_flows:, label: label) }
      name = label.presence || "MOIC"
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value: moic, display_value: "#{moic} x")
      _keep_working(fr, recorder, base: "MOIC", label:)
      fr.create_cashflow_document(cash_flows, user_id) if return_cash_flows && cash_flows.present?

      next unless fund.has_tracking_currency?

      (tracking_moic, cash_flows), recorder = _with_working(calc) { calc.moic(return_cash_flows:, use_tracking_currency: true, label: label) }
      name = label.presence || "MOIC"
      name += " (#{fund.tracking_currency})"
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value: tracking_moic, display_value: "#{tracking_moic} x")
      _keep_working(fr, recorder, base: "MOIC", label:, tracking: true)
      fr.create_cashflow_document(cash_flows, user_id) if return_cash_flows && cash_flows.present?
    end
  end

  def _create_rvpi_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: false)
    labels = formula_labels(fund, "RVPI", calc.ratio_formula_level)
    # create FundRatio records for each label
    labels.each do |label|
      value, recorder = _with_working(calc) { calc.rvpi(use_tracking_currency:, label: label) }
      display_value = value ? "#{value.round(2)}x" : nil
      name = label.presence || "RVPI"
      name += " (#{fund.tracking_currency})" if use_tracking_currency
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value:, display_value:)
      _keep_working(fr, recorder, base: "RVPI", label:, tracking: use_tracking_currency)
    end
  end

  def _create_dpi_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: false)
    labels = formula_labels(fund, "DPI", calc.ratio_formula_level)
    # create FundRatio records for each label
    labels.each do |label|
      value, recorder = _with_working(calc) { calc.dpi(use_tracking_currency:, label: label) }
      display_value = value ? "#{value.round(2)}x" : nil
      name = label.presence || "DPI"
      name += " (#{fund.tracking_currency})" if use_tracking_currency
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value:, display_value:)
      _keep_working(fr, recorder, base: "DPI", label:, tracking: use_tracking_currency)
    end
  end

  def _create_tvpi_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: false)
    labels = formula_labels(fund, "TVPI", calc.ratio_formula_level)
    # create FundRatio records for each label
    labels.each do |label|
      value, recorder = _with_working(calc) { calc.tvpi(use_tracking_currency:, label: label) }
      display_value = value ? "#{value.round(2)}x" : nil
      name = label.presence || "TVPI"
      name += " (#{fund.tracking_currency})" if use_tracking_currency
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value:, display_value:)
      _keep_working(fr, recorder, base: "TVPI", label:, tracking: use_tracking_currency)
    end
  end

  def calc_only_fund(calc, fund, capital_commitment, end_date, owner, return_cash_flows:, user_id:)
    _create_portfolio_value_to_cost_ratio(calc, owner, fund, capital_commitment, end_date)
    _create_paid_in_to_committed_capital_ratio(calc, owner, fund, capital_commitment, end_date)

    if fund.has_tracking_currency?
      _create_portfolio_value_to_cost_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: true)
      _create_paid_in_to_committed_capital_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: true)
    end
    _create_portfolio_company_irr_ratios(calc, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    _create_api_irr_ratios(calc, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    _create_portfolio_company_moic_ratios(calc, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    _create_api_moic_ratios(calc, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    _create_gross_portfolio_irr_ratios(calc, owner, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
  end

  def _create_portfolio_value_to_cost_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: false)
    value, recorder = _with_working(calc) { calc.portfolio_value_to_cost(use_tracking_currency:) }
    display_value = value ? "#{value.round(2)}x" : nil
    name = use_tracking_currency ? "Portfolio Value to Cost (#{fund.tracking_currency})" : "Portfolio Value to Cost"
    fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value:, display_value:)
    _keep_working(fr, recorder, base: "Portfolio Value to Cost", tracking: use_tracking_currency)
  end

  def _create_paid_in_to_committed_capital_ratio(calc, owner, fund, capital_commitment, end_date, use_tracking_currency: false)
    labels = formula_labels(fund, "PIC", calc.ratio_formula_level)
    labels.each do |label|
      value, recorder = _with_working(calc) { calc.paid_in_to_committed_capital(use_tracking_currency:, label: label) }
      display_value = value ? "#{value.round(2)}x" : nil
      name = label.presence || "Paid In to Committed Capital"
      name += " (#{fund.tracking_currency})" if use_tracking_currency
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name:, value:, display_value:)
      _keep_working(fr, recorder, base: "Paid In to Committed Capital", label:, tracking: use_tracking_currency)
    end
  end

  def _create_portfolio_company_irr_ratios(calc, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    labels = formula_labels(fund, "XIRR", "PortfolioCompany")
    labels.each do |label|
      calc.portfolio_company_irr(return_cash_flows:, label: label).each do |portfolio_company_id, values|
        name = label.presence || "IRR"
        fr = FundRatio.create!(owner_id: portfolio_company_id, owner_type: "Investor", entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: name, value: values[:xirr], display_value: "#{values[:xirr]} %")
        fr.create_cashflow_document(values[:cash_flows], user_id) if return_cash_flows && values[:cash_flows].present?
      end

      next unless fund.has_tracking_currency?

      calc.portfolio_company_irr_map = {}
      calc.portfolio_company_irr(return_cash_flows:, use_tracking_currency: true, label: label).each do |portfolio_company_id, values|
        name = label.presence || "IRR"
        name += " (#{fund.tracking_currency})"
        fr = FundRatio.create!(owner_id: portfolio_company_id, owner_type: "Investor", entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: name, value: values[:xirr], display_value: "#{values[:xirr]} %")
        fr.create_cashflow_document(values[:cash_flows], user_id) if return_cash_flows && values[:cash_flows].present?
      end
    end
  end

  def _create_api_irr_ratios(calc, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    calc.api_irr(return_cash_flows:).each do |api_id, values|
      value = values[:xirr]
      cash_flows = values[:cash_flows]
      fr = FundRatio.create!(owner_id: api_id, owner_type: "AggregatePortfolioInvestment", entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: "IRR", value:, display_value: "#{value} %")
      fr.create_cashflow_document(cash_flows, user_id) if return_cash_flows && cash_flows.present?
    end

    if fund.has_tracking_currency?
      calc.api_irr_map = {}
      calc.api_irr(return_cash_flows:, use_tracking_currency: true).each do |api_id, values|
        fr = FundRatio.create!(owner_id: api_id, owner_type: "AggregatePortfolioInvestment", entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: "IRR (#{fund.tracking_currency})", value: values[:xirr], display_value: "#{values[:xirr]} %")
        fr.create_cashflow_document(values[:cash_flows], user_id) if return_cash_flows && values[:cash_flows].present?
      end
    end
  end

  def _create_portfolio_company_moic_ratios(calc, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    labels = formula_labels(fund, "MOIC", "PortfolioCompany")
    labels.each do |label|
      calc.portfolio_company_metrics(return_cash_flows:, label: label).each do |portfolio_company_id, values|
        name = label.presence || "MOIC"
        fr = FundRatio.create!(owner_id: portfolio_company_id, owner_type: "Investor", entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: name, value: values[:moic], display_value: "#{values[:moic]&.round(2)} x")
        fr.create_cashflow_document(values[:cash_flows], user_id) if return_cash_flows && values[:cash_flows].present?
      end

      next unless fund.has_tracking_currency?

      calc.portfolio_company_metrics_map = {}
      calc.portfolio_company_metrics(return_cash_flows:, use_tracking_currency: true, label: label).each do |portfolio_company_id, values|
        name = label.presence || "MOIC"
        name += " (#{fund.tracking_currency})"
        fr = FundRatio.create!(owner_id: portfolio_company_id, owner_type: "Investor", entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: name, value: values[:moic], display_value: "#{values[:moic]&.round(2)} x")
        fr.create_cashflow_document(values[:cash_flows], user_id) if return_cash_flows && values[:cash_flows].present?
      end
    end
    # TODO: do we need moic for tracking currency?
  end

  def _create_api_moic_ratios(calc, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    calc.api_cost_to_value(return_cash_flows:).each do |api_id, values|
      fr = FundRatio.create!(owner_id: api_id, owner_type: "AggregatePortfolioInvestment", entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: "MOIC", value: values[:moic], display_value: "#{values[:moic]&.round(2)} x")
      fr.create_cashflow_document(values[:cash_flows], user_id) if return_cash_flows && values[:cash_flows].present?
    end
  end

  def _create_gross_portfolio_irr_ratios(calc, owner, fund, capital_commitment, end_date, return_cash_flows:, user_id:)
    labels = formula_labels(fund, "Gross Portfolio IRR", "Fund")
    labels.each do |label|
      result, recorder = _with_working(calc) { calc.gross_portfolio_irr(return_cash_flows:, label: label) }
      xirr_value = result[:xirr]
      cash_flows = result[:cash_flows]
      display_value = "#{xirr_value} %"
      name = label.presence || "Gross Portfolio IRR"
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: name, value: xirr_value, display_value:)
      _keep_working(fr, recorder, base: "Gross Portfolio IRR", label:)
      fr.create_cashflow_document(cash_flows, user_id) if return_cash_flows && cash_flows.present?

      next unless fund.has_tracking_currency?

      result, recorder = _with_working(calc) { calc.gross_portfolio_irr(return_cash_flows:, use_tracking_currency: true, label: label) }
      xirr_value = result[:xirr]
      cash_flows = result[:cash_flows]
      display_value = "#{xirr_value} %"
      name = label.presence || "Gross Portfolio IRR"
      name += " (#{fund.tracking_currency})"
      fr = FundRatio.create!(owner:, entity_id: fund.entity_id, fund:, capital_commitment:, end_date:, name: name, value: xirr_value, display_value:)
      _keep_working(fr, recorder, base: "Gross Portfolio IRR", label:, tracking: true)
      fr.create_cashflow_document(cash_flows, user_id) if return_cash_flows && cash_flows.present?
    end
  end

  # FP-G3: an IRR that is not defined (nil) shows "Not defined"; otherwise "12.34 %" as before
  def _irr_display(irr)
    irr.nil? ? "Not defined" : "#{irr} %"
  end

  def notify(message, user_id, level: "success")
    UserAlert.new(user_id:, message:, level:).broadcast
  end
end
