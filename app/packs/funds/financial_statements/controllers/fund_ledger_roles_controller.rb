# ① Assign one of the fund's statement accounts to a ledger role, or create the account for it (switch-on gap list).
# The role comes from the URL and must be one of FundLedgerRole::ROLES; the account must be the fund's own and of the
# role's type (validated in the model, X1 / X5).
# Worked examples H2, H22, X1, X5, X19 — openspec/changes/fund-ledger-derived/business-rules.md
class FundLedgerRolesController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_role
  after_action :verify_authorized

  def edit
    authorize @role, :update?
    @accounts = FinancialStatementAccount.where(fund_id: @fund.id, account_type: FundLedgerRole.required_type(@role.role)).order(:name)
    fund_breadcrumbs("Role: #{@role.label}")
  end

  def update
    authorize @role
    @role.financial_statement_account_id = params.dig(:fund_ledger_role, :financial_statement_account_id)
    if @role.save
      redirect_to fund_ledger_setting_path(fund_id: @fund.id), notice: "#{@role.label} → #{@role.account.name}."
    else
      @accounts = FinancialStatementAccount.where(fund_id: @fund.id, account_type: FundLedgerRole.required_type(@role.role)).order(:name)
      fund_breadcrumbs("Role: #{@role.label}")
      render :edit, status: :unprocessable_content
    end
  end

  # H22: creates an account of the role's type (standard name, editable) on the right statement and assigns it
  def create_account
    authorize @role, :update?
    name = params[:name].to_s.strip.presence || @role.label
    account = FinancialStatementAccount.new(fund: @fund, entity_id: @fund.entity_id, name:, account_type: FundLedgerRole.required_type(@role.role))
    saved = false
    ActiveRecord::Base.transaction do
      setup = FinancialStatementSetup.new(@fund)
      setup.ensure!
      saved = account.save
      # Placed under its section of the Balance Sheet, as when an account is added by hand
      setup.place_account(account) if saved
      saved &&= @role.update(account:)
      raise ActiveRecord::Rollback unless saved
    end
    if saved
      redirect_to fund_ledger_setting_path(fund_id: @fund.id), notice: "#{account.name} created and assigned to #{@role.label}."
    else
      redirect_to fund_ledger_setting_path(fund_id: @fund.id), alert: (account.errors.full_messages + @role.errors.full_messages).to_sentence
    end
  end

  private

  def set_role
    set_fund_from_params
    role = params[:role].to_s
    # Only the known roles (no arbitrary strings reach the database)
    raise ActiveRecord::RecordNotFound unless FundLedgerRole::ROLES.key?(role)

    @role = FundLedgerRole.find_or_initialize_by(fund_id: @fund.id, role:) { |r| r.entity_id = @fund.entity_id }
  end
end
