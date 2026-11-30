# ⑩ Splits of a ledger fund: add, change or delete one (they are listed on the Ledger tab, "How each event is
# recorded"). The fund comes through policy_scope(Fund), the split through policy_scope (entity); every action is
# authorized by FundLedgerSplitPolicy, so a hidden button is also refused at the action (X28). The account must be the
# fund's own (validated in the model).
# Worked examples H30–H33, X28 — openspec/changes/fund-ledger-derived/business-rules.md#7-splits-and-event-checks--phase-6
class FundLedgerSplitsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_split, only: %i[edit update destroy]
  after_action :verify_authorized

  def new
    set_fund_from_params
    # The line comes from the event card's "Add split" button; a fee where a fee type feeds the line
    part = FundLedgerSplit::PARTS.key?(params[:part]) ? params[:part] : "distribution_deductions"
    @split = FundLedgerSplit.new(fund: @fund, entity_id: @fund.entity_id, part:,
                                 basis: FundLedgerSplit.part_info(part)[:fee_type] ? "fee" : "amount")
    authorize @split
    load_form
    fund_breadcrumbs("New adjustment")
  end

  def create
    @fund = policy_scope(Fund).find(params.dig(:fund_ledger_split, :fund_id))
    @split = FundLedgerSplit.new(fund: @fund, entity_id: @fund.entity_id)
    authorize @split
    @split.assign_attributes(split_params)
    if @split.save
      redirect_to ledger_tab, notice: "Adjustment saved: #{@split.rule_label} → #{@split.account.name}. Regenerate draft statements to see it."
    else
      load_form
      fund_breadcrumbs("New adjustment")
      render :new, status: :unprocessable_content
    end
  end

  def edit
    load_form
    fund_breadcrumbs("Edit adjustment")
  end

  def update
    if @split.update(split_params)
      redirect_to ledger_tab, notice: "Adjustment saved: #{@split.rule_label} → #{@split.account.name}. Regenerate draft statements to see it."
    else
      load_form
      fund_breadcrumbs("Edit adjustment")
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @split.destroy
    redirect_to ledger_tab, notice: "Adjustment deleted: the amount goes back to #{@split.info[:label].downcase}. Regenerate draft statements to see it."
  end

  private

  def set_split
    @split = policy_scope(FundLedgerSplit).find(params[:id])
    @fund = @split.fund
    authorize @split
  end

  # fund_id, entity_id never come from the form (X28)
  def split_params
    params.expect(fund_ledger_split: %i[part basis name value financial_statement_account_id])
  end

  # Back to How CapHive records events (fund-ledger-simplify K5), where adjustments are listed under the line they change
  def ledger_tab
    events_fund_ledger_setting_path(fund_id: @fund.id)
  end

  # The fund's accounts, and what the name can be: fee names of the fund (by fee type) and custom fields of the
  # record each line reads (one query each)
  def load_form
    @accounts = FinancialStatementAccount.where(fund_id: @fund.id).order(:account_type, :name)
    @fee_names = {
      "Other Fees" => CallFee.where(fund_id: @fund.id, fee_type: "Other Fees").distinct.pluck(:name),
      "Tax" => distribution_fee_names("Tax"), "Expense" => distribution_fee_names("Expense")
    }
    records = FundLedgerSplit::PARTS.values.pluck(:record).uniq
    @custom_fields = FormCustomField.joins(:form_type).where(form_types: { entity_id: @fund.entity_id, name: records })
                                    .where.not(field_type: %w[Header GridColumns File])
                                    .pluck(Arel.sql("form_types.name"), :name, :label, :field_type, :meta_data)
                                    .group_by(&:first)
  end

  # A distribution fee's audit name, when it has one, is the name its amounts are kept under
  def distribution_fee_names(fee_type)
    DistributionFee.where(fund_id: @fund.id, fee_type:).distinct.pluck(:audit_name, :name).map { |audit, name| audit.presence || name }.uniq
  end
end
