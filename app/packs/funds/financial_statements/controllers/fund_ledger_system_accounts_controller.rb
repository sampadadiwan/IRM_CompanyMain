# ① Set one of the fund's statement accounts as a system account (Bank, TDS payable…), or create the account for it
# (switch-on gap list). The kind comes from the URL and must be one of FundLedgerSystemAccount::KINDS; the account
# must be the fund's own and of the kind's type (validated in the model, X1 / X5).
# Worked examples H2, H22, X1, X5, X19 — openspec/changes/fund-ledger-derived/business-rules.md
class FundLedgerSystemAccountsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_system_account
  after_action :verify_authorized

  def edit
    authorize @system_account, :update?
    @accounts = eligible_accounts
    fund_breadcrumbs("System account: #{@system_account.label}")
  end

  def update
    authorize @system_account
    @system_account.financial_statement_account_id = params.dig(:fund_ledger_system_account, :financial_statement_account_id)
    if @system_account.save
      redirect_to fund_ledger_setting_path(fund_id: @fund.id), notice: "#{@system_account.label} → #{@system_account.account.name}."
    else
      @accounts = eligible_accounts
      fund_breadcrumbs("System account: #{@system_account.label}")
      render :edit, status: :unprocessable_content
    end
  end

  # H22: creates an account of the kind's type (standard name, editable) on the right statement and sets it
  def create_account
    authorize @system_account, :update?
    name = params[:name].to_s.strip.presence || @system_account.label
    account = FinancialStatementAccount.new(fund: @fund, entity_id: @fund.entity_id, name:,
                                            account_type: FundLedgerSystemAccount.required_type(@system_account.kind))
    saved = false
    ActiveRecord::Base.transaction do
      setup = FinancialStatementSetup.new(@fund)
      setup.ensure!
      saved = account.save
      # Placed under its section of the Balance Sheet, as when an account is added by hand
      setup.place_account(account) if saved
      saved &&= @system_account.update(account:)
      raise ActiveRecord::Rollback unless saved
    end
    if saved
      redirect_to fund_ledger_setting_path(fund_id: @fund.id), notice: "#{account.name} created and set as the #{@system_account.label} system account."
    else
      redirect_to fund_ledger_setting_path(fund_id: @fund.id), alert: (account.errors.full_messages + @system_account.errors.full_messages).to_sentence
    end
  end

  private

  # The fund's accounts of the type this system account needs (Bank: assets only)
  def eligible_accounts
    FinancialStatementAccount.where(fund_id: @fund.id, account_type: FundLedgerSystemAccount.required_type(@system_account.kind)).order(:name)
  end

  def set_system_account
    set_fund_from_params
    kind = params[:kind].to_s
    # Only the known kinds (no arbitrary strings reach the database)
    raise ActiveRecord::RecordNotFound unless FundLedgerSystemAccount::KINDS.key?(kind)

    @system_account = FundLedgerSystemAccount.find_or_initialize_by(fund_id: @fund.id, kind:) { |r| r.entity_id = @fund.entity_id }
  end
end
