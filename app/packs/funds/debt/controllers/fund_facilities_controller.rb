# ⑧ The Borrowing view of a fund's Loans screens: what the fund itself owes, facility by facility, and the popup that adds,
# changes or removes a facility.
# Worked examples H72, E64 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class FundFacilitiesController < ApplicationController
  include LoanContext
  include FundBorrowingContext

  # Repaid and reversed draws shown before "Show all"
  PAST = 20

  before_action :set_fund, only: %i[index new create]
  before_action(only: %i[edit change]) { load_facility(params[:id]) }
  after_action :verify_authorized

  def index
    authorize blank_facility, :index?
    @facilities = policy_scope(FundFacility).where(fund_id: @fund.id).order(:lender_name, :id).to_a
    # E64: nothing to show yet, or the last one was just removed
    return redirect_to(fund_loan_overview_path(@fund, **helpers.loan_screen_params.compact)) if @facilities.empty?

    @figures = FundBorrowingFigures.new(@fund, @facilities, past: params[:all].present? ? nil : PAST)
    loan_breadcrumbs("Borrowing")
  end

  def new
    @facility = blank_facility
    authorize @facility, :create?
  end

  def create
    @facility = blank_facility
    authorize @facility, :create?
    @facility.user = current_user
    @facility.assign_attributes(attrs)
    return redirect_to(borrowing_path, notice: "Facility added.") if @facility.save

    refuse_borrowing("fund_facility_form", "form", { facility: @facility }, @facility.errors.full_messages)
  end

  def edit; end

  # Save, or Remove from the same popup
  def change
    return remove if params[:remove].present?

    # Locked, so the limit can't be lowered while someone is drawing up to it
    saved = @facility.with_lock do
      @facility.assign_attributes(attrs)
      @facility.save
    end
    return redirect_to(borrowing_path, notice: "Facility changed.") if saved

    refuse_borrowing("fund_facility_form", "form", { facility: @facility }, @facility.errors.full_messages)
  end

  private

  # Only one nothing was ever drawn on; anything else is history
  def remove
    removed = @facility.with_lock { @facility.destroy }
    return redirect_to(borrowing_path, notice: "Facility removed.") if removed

    refuse_borrowing("fund_facility_form", "form", { facility: @facility.reload }, ["Money was drawn on this facility, so it is kept. To stop new draws, set the last day to draw"])
  end

  def attrs
    sent = params.require(:fund_facility).permit(:lender_name, :limit, :rate_pct, :ends_on, :currency)
    # What isn't a number becomes 0 or -1, which the model refuses
    rate = sent[:rate_pct].present? ? (LoanTerms.number(sent[:rate_pct]) || -1) : nil
    found = { lender_name: sent[:lender_name].to_s.strip, limit_cents: LoanTerms.cents(sent[:limit]), rate_pct: rate, ends_on: LoanTerms.date(sent[:ends_on]) }
    # Left out of the form once money was drawn. Only a currency the firm uses
    found[:currency] = sent[:currency].presence_in(helpers.fund_borrowing_currencies(@fund)) if sent.key?(:currency)
    found
  end
end
