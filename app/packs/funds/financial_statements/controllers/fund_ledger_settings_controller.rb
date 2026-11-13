# ① The Ledger tab of Financial Statements: setup status, system accounts, go-live / fee / bank-statement settings, Switch on
# and off, and fixing switch-on conflicts. fund_id comes from the query string (only funds the user can see); the
# setting row is created on first save. Every action is authorized by FundLedgerSettingPolicy (permission + fund).
# Worked examples H4–H6, E1, E13, E14, X2–X4, X9, X19, X21 —
# openspec/changes/fund-ledger-derived/business-rules.md#1-availability-mode-and-switch-on--phase-1
class FundLedgerSettingsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_setting
  after_action :verify_authorized

  def show
    authorize @setting
    @check = FundLedgerSwitchCheck.new(@fund, @setting)
    @accounts = FinancialStatementAccount.where(fund_id: @fund.id).order(:name).to_a
    # Journal counts for the stats cards (one grouped query)
    @journal_counts = FundLedgerJournal.where(fund_id: @fund.id).group(:status).count
    # An any-name rule feeding Bank: the entry names it catches, to pick the bank statement balance from (H6).
    # Fund-level rows of one entry type only, de-duplicated in SQL (CLAUDE.md large-table hygiene)
    @conflict_names = @check.conflicts.select { |c| c[:bank] && c[:rule].name.blank? }.to_h do |c|
      names = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil, entry_type: c[:rule].entry_type)
                          .unscope(:order).distinct.limit(50).pluck(:name)
      [c[:rule].id, names.sort]
    end
    # ② Copy from fund: the entity's other funds this user can edit
    @copy_sources = policy(@setting).update? ? copy_sources : []
    # ⑩ "How each event is recorded": the fund's splits under the lines they split (one query)
    @splits = FundLedgerSplit.where(fund_id: @fund.id).includes(:account).order(:id).group_by(&:part)
    fund_breadcrumbs("Ledger")
  end

  def edit
    authorize @setting, :update?
    fund_breadcrumbs("Ledger settings")
  end

  def update
    authorize @setting
    if @setting.update(setting_params)
      redirect_to fund_ledger_setting_path(fund_id: @fund.id), notice: "Ledger settings saved."
    else
      # E3 / X9: invalid go-live re-renders with the message
      fund_breadcrumbs("Ledger settings")
      render :edit, status: :unprocessable_content
    end
  end

  # H5 / X2–X4: refused with every blocker listed; E13: a second click changes nothing
  def switch_on
    authorize @setting, :switch?
    result = FundLedgerSwitch.call(fund: @fund, user: current_user, on: true)
    if result.success?
      redirect_to fund_ledger_setting_path(fund_id: @fund.id),
                  notice: "The ledger is on from #{l(@fund.reload.fund_ledger_setting.go_live_date)}. Regenerate draft statements to see the derived figures."
    else
      redirect_to fund_ledger_setting_path(fund_id: @fund.id),
                  alert: "The ledger can't be switched on yet: #{Array(result[:blockers]).to_sentence}."
    end
  end

  # E14: locked statements keep their frozen figures; setup and journals are kept
  def switch_off
    authorize @setting, :switch?
    FundLedgerSwitch.call(fund: @fund, user: current_user, on: false)
    redirect_to fund_ledger_setting_path(fund_id: @fund.id),
                notice: "The ledger is off. Draft statements regenerate from mapped entries only; locked statements keep their figures."
  end

  # H6 / E10: fix one conflicting mapping rule — exclude it, or (for a rule feeding Bank) use it as the bank
  # statement balance for the cash check, which also excludes it
  def resolve_conflict
    authorize @setting, :update?
    rule = FinancialStatementMappingRule.where(fund_id: @fund.id).find(params[:rule_id])
    bank_statement = params[:resolution] == "bank_statement"
    # The rule's own name, or the one picked for an any-name rule
    name = rule.name.presence || params[:entry_name].to_s.strip
    return redirect_to fund_ledger_setting_path(fund_id: @fund.id), alert: "Pick the entry name that holds the bank balance." if bank_statement && name.blank?

    ActiveRecord::Base.transaction do
      @setting.update!(bank_statement_entry_type: rule.entry_type, bank_statement_entry_name: name) if bank_statement
      rule.update!(excluded: true, financial_statement_account_id: nil)
    end
    redirect_to fund_ledger_setting_path(fund_id: @fund.id), notice: "#{rule.key_label} no longer feeds the ledger's accounts."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to fund_ledger_setting_path(fund_id: @fund.id), alert: e.record.errors.full_messages.to_sentence
  end

  # ② H20 / E30–E33: create the template's accounts the fund doesn't have yet, with system accounts and rules
  def apply_template
    authorize @setting, :update?
    result = FundLedgerChartBuilder.apply_template(fund: @fund, key: params[:template])
    redirect_to fund_ledger_setting_path(fund_id: @fund.id), notice: chart_notice(result)
  rescue ArgumentError
    # E33: only the known templates
    raise ActiveRecord::RecordNotFound
  end

  # ② H21 / X15 / X16: copy from another fund of the same entity that the user can edit
  def copy_chart
    authorize @setting, :update?
    source = policy_scope(Fund).where(entity_id: @fund.entity_id).find(params[:source_fund_id])
    authorize source, :update?
    result = FundLedgerChartBuilder.copy_from(source:, target: @fund)
    redirect_to fund_ledger_setting_path(fund_id: @fund.id), notice: "Copied from #{source.name}: #{chart_notice(result)}"
  end

  private

  # X15: only funds of the same entity the user can update
  def copy_sources
    policy_scope(Fund).where(entity_id: @fund.entity_id).where.not(id: @fund.id).order(:name).select { |fund| policy(fund).update? }
  end

  def chart_notice(result)
    rules = result.key?(:rules_copied) ? " · #{result[:rules_copied]} mapping rules copied, #{result[:rules_skipped]} skipped (already there, or no matching account)" : ""
    "#{result[:created]} accounts created, #{result[:skipped]} skipped (already there) · #{result[:system_accounts_set]} system accounts set#{rules}."
  end

  def set_setting
    set_fund_from_params
    @setting = FundLedgerSetting.find_or_initialize_by(fund_id: @fund.id) { |s| s.entity_id = @fund.entity_id }
  end

  # fund_id, entity_id and enabled are never taken from the form (enabled only via switch_on / switch_off)
  def setting_params
    params.expect(fund_ledger_setting: %i[go_live_date drawdown_fee_treatment bank_statement_entry_type bank_statement_entry_name])
  end
end
