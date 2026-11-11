# Statement accounts: add, edit, delete. Saving a fund's first account sets the fund up (core
# statements, settings, statement formula) and places the account on its default statement.
# Worked examples H1, H21, X5, X6 — openspec/changes/fund-financial-statements/design.md#worked-examples
class FinancialStatementAccountsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_account, only: %i[edit update destroy]
  after_action :verify_authorized

  def new
    @fund = policy_scope(Fund).find(params[:fund_id])
    # Pre-selects a type when opened from a section ("+ Add" next to Assets)
    @account = FinancialStatementAccount.new(fund: @fund, entity_id: @fund.entity_id, account_type: params[:account_type].presence || "expense")
    authorize @account
    fund_breadcrumbs("New account")
  end

  def create
    # Only funds the user can see; fund and entity are never taken from the form
    @fund = policy_scope(Fund).find(params.dig(:financial_statement_account, :fund_id))
    @account = FinancialStatementAccount.new(account_params.merge(fund: @fund, entity_id: @fund.entity_id))
    authorize @account
    saved = false
    ActiveRecord::Base.transaction do
      # H1/H21: the first account sets the fund up
      setup = FinancialStatementSetup.new(@fund)
      setup.ensure!
      saved = @account.save
      # Placed under its section of the Balance Sheet / P&L unless the user opted out
      setup.place_account(@account) if saved && params[:place] != "0"
      # Fund ledger: settles against / tax type (only when the entity offers the ledger)
      saved &&= save_ledger_setting
      raise ActiveRecord::Rollback unless saved
    end
    # Back to the tab the form came from (keeps the preview period)
    if saved
      redirect_to return_path(financial_statement_mappings_path(fund_id: @fund.id)), notice: "Account #{@account.name} added."
    else
      # X5: a duplicate name (or other invalid input) re-renders the form with the error
      fund_breadcrumbs("New account")
      render :new, status: :unprocessable_content
    end
  end

  def edit
    fund_breadcrumbs("Edit #{@account.name}")
  end

  def update
    # Type / behaviour / sign changes show up in the next preview and the next generation
    saved = false
    ActiveRecord::Base.transaction do
      saved = @account.update(account_params) && save_ledger_setting
      raise ActiveRecord::Rollback unless saved
    end
    if saved
      redirect_to return_path(financial_statement_mappings_path(fund_id: @fund.id)), notice: "Account #{@account.name} saved."
    else
      fund_breadcrumbs("Edit #{@account.name}")
      render :edit, status: :unprocessable_content
    end
  end

  # X6: refused while a rule or a statement row uses it, naming them
  def destroy
    # X6: before_destroy refuses (with the rule names) while anything uses the account
    if @account.destroy
      redirect_to return_path(financial_statement_mappings_path(fund_id: @fund.id)), notice: "Account #{@account.name} deleted."
    else
      redirect_to return_path(financial_statement_mappings_path(fund_id: @fund.id)), alert: @account.errors.full_messages.to_sentence
    end
  end

  private

  def set_account
    @account = policy_scope(FinancialStatementAccount).find(params[:id])
    @fund = @account.fund
    authorize @account
  end

  # Fund ledger (openspec/changes/fund-ledger-derived, ①): the account's settles-against account and tax type, saved
  # with the account. Only when the entity offers the ledger and the form sent the fields; errors land on the account
  # so the form shows them (X6, E43). Worked examples H3, X6, X7, E43.
  def save_ledger_setting
    return true unless @fund.entity.permissions.enable_fund_ledger? && params.key?(:fund_ledger_account_setting)

    attrs = params.expect(fund_ledger_account_setting: %i[settles_against_account_id tax_type])
    # Nothing chosen and nothing saved before: no empty settings row
    return true if @account.ledger_setting.nil? && attrs[:settles_against_account_id].blank? && attrs[:tax_type].blank?

    setting = @account.ledger_setting || @account.build_ledger_setting(fund: @fund, entity_id: @fund.entity_id)
    setting.assign_attributes(settles_against_account_id: attrs[:settles_against_account_id].presence, tax_type: attrs[:tax_type].presence)
    return true if setting.save

    setting.errors.full_messages.each { |m| @account.errors.add(:base, m) }
    false
  end

  # fund_id, entity_id are set server-side
  def account_params
    params.expect(financial_statement_account: %i[name account_type behaviour flip_sign])
  end
end
