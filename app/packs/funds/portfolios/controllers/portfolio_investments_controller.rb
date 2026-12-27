class PortfolioInvestmentsController < ApplicationController
  include WithCustomFieldFilter

  before_action :set_portfolio_investment, only: %i[show edit update destroy]

  # GET /portfolio_investments or /portfolio_investments.json
  def index
    if params[:show_grouped].present? && params[:show_grouped] == "true"
      params[:agg_type] ||= "sum"
      params[:group_by_column] ||= "portfolio_company_name"
    end

    result = PortfolioInvestmentList.call(current_user, params) { |relation| policy_scope(relation) }

    @q = result.q
    @portfolio_investments = result.portfolio_investments
    @data_frame = result.data_frame
    @adhoc_json = result.adhoc_json
    @time_series = result.time_series
    @fields = result.fields
    template = result.template

    @pagy, @portfolio_investments = pagy(@portfolio_investments, limit: params[:per_page]) if params[:group_fields].blank? && params[:time_series].blank? && params[:all].blank? && params[:ag].blank? && !request.format.xlsx?

    respond_to do |format|
      format.html do
        render template
      end

      format.turbo_stream { render partial: 'portfolio_investments/index', locals: { portfolio_investments: @portfolio_investments } }

      format.xlsx { render_xlsx(@portfolio_investments) }

      format.json do
        # The nested valuations/_valuation partial reads valuation.investment_instrument (via
        # Valuation#currency) and valuation.owner for every row — two N+1s found by Prosopite.
        # JSON-only: the HTML table never renders valuations, so preloading them there would be
        # unused eager loading (see the PortfolioInvestment :valuation entry in Bullet's safelist).
        @portfolio_investments = @portfolio_investments.preload(valuation: %i[investment_instrument owner])
      end
    end
  end

  # GET /portfolio_investments/1 or /portfolio_investments/1.json
  def show; end

  # GET /portfolio_investments/new
  def new
    # Every link passes portfolio_investment[fund_id]; without it the form raised on nil fund.currency
    # (500) - 400 instead
    params.require(:portfolio_investment).require(:fund_id)
    @portfolio_investment = params[:portfolio_investment].present? ? PortfolioInvestment.new(portfolio_investment_params) : PortfolioInvestment.new
    @portfolio_investment.entity_id = current_user.entity_id
    @portfolio_investment.investment_date ||= Time.zone.today

    authorize @portfolio_investment

    # we want to select the last used instrument for the same portfolio company if the instrument is not already set
    if @portfolio_investment.investment_instrument_id.blank? && @portfolio_investment.portfolio_company
      last_pi = PortfolioInvestment.where(entity_id: @portfolio_investment.entity_id, portfolio_company_id: @portfolio_investment.portfolio_company_id).last
      @portfolio_investment.investment_instrument = last_pi&.investment_instrument
    end

    setup_custom_fields(@portfolio_investment)
  end

  def base_amount_form
    @portfolio_investment = PortfolioInvestment.new
    @portfolio_investment.entity_id = current_user.entity_id
    @portfolio_investment.fund_id = params[:fund_id]
    @portfolio_investment.investment_instrument_id = params[:investment_instrument_id]
    authorize @portfolio_investment
  end

  # POST /portfolio_investments/check_duplicate_sell
  # Called by the duplicate-PI confirmation modal (portfolio_investment_duplicate_check_controller.js)
  # right before a new sell PI is submitted, so the user can be warned instead of
  # silently saving a second sell with the same date/quantity/amount as an existing one.
  def check_duplicate_sell
    # Building a real (unsaved) PortfolioInvestment — rather than hand-computing cents —
    # lets the monetize-generated ex_expenses_base_amount= setter apply the correct
    # currency subunit conversion, same as the real create/update path does.
    candidate = PortfolioInvestment.new(
      entity_id: current_user.entity_id,
      portfolio_company_id: params[:portfolio_company_id],
      investment_instrument_id: params[:investment_instrument_id],
      fund_id: params[:fund_id],
      investment_date: params[:investment_date],
      quantity: params[:quantity],
      ex_expenses_base_amount: params[:ex_expenses_base_amount]
    )
    authorize candidate

    # distinct + pluck dedups in SQL rather than loading matching rows into Ruby
    used_ref_ids = PortfolioInvestment.matching_sells(candidate).distinct.pluck(:ref_id)

    render json: { duplicate: used_ref_ids.any?, used_ref_ids: used_ref_ids }
  end

  # GET /portfolio_investments/1/edit
  def edit
    setup_custom_fields(@portfolio_investment)
  end

  # POST /portfolio_investments or /portfolio_investments.json
  def create
    @portfolio_investment = PortfolioInvestment.new(portfolio_investment_params)
    return refuse_loan_entry(:new) if policy(@portfolio_investment).loan_entry?

    authorize @portfolio_investment

    respond_to do |format|
      if PortfolioInvestmentCreate.call(portfolio_investment: @portfolio_investment).success?
        format.html { redirect_to portfolio_investment_url(@portfolio_investment), notice: "Portfolio investment was successfully created." }
        format.json { render :show, status: :created, location: @portfolio_investment }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @portfolio_investment.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /portfolio_investments/1 or /portfolio_investments/1.json
  def update
    @portfolio_investment.assign_attributes(portfolio_investment_params)
    # Asked again with the new values, which could move an ordinary entry onto a loan's holding (X20 — debt-fund-management)
    return refuse_loan_entry(:edit) if policy(@portfolio_investment).loan_entry?

    respond_to do |format|
      if PortfolioInvestmentUpdate.call(portfolio_investment: @portfolio_investment).success?
        format.html { redirect_to portfolio_investment_url(@portfolio_investment), notice: "Portfolio investment was successfully updated." }
        format.json { render :show, status: :ok, location: @portfolio_investment }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @portfolio_investment.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /portfolio_investments/1 or /portfolio_investments/1.json
  def destroy
    @portfolio_investment.destroy

    respond_to do |format|
      format.html { redirect_to fund_path(@portfolio_investment.fund, tab: "portfolio-investments-tab"), notice: "Portfolio investment was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  private

  # The form again, saying why and where to go instead, rather than a bare "Access Denied" (X20 — debt-fund-management)
  def refuse_loan_entry(template)
    authorize @portfolio_investment, :check_duplicate_sell?
    @portfolio_investment.errors.add(:base, @portfolio_investment.quantity.to_d.negative? ? LoanMadeRows::SALE_REFUSED : LoanMadeRows::PURCHASE_REFUSED)
    respond_to do |format|
      format.html { render template, status: :unprocessable_entity }
      format.json { render json: @portfolio_investment.errors, status: :unprocessable_entity }
    end
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_portfolio_investment
    @portfolio_investment = PortfolioInvestment.include_proforma.with_snapshots.find(params[:id])
    authorize @portfolio_investment

    @bread_crumbs = { Funds: funds_path,
                      "#{@portfolio_investment.fund.name}": fund_path(@portfolio_investment.fund),
                      'Portfolio Investments': fund_path(@portfolio_investment.fund, tab: "portfolio-investments-tab"),
                      Aggregate: aggregate_portfolio_investment_path(@portfolio_investment.aggregate_portfolio_investment_id),
                      "#{@portfolio_investment}": nil }
  end

  # Only allow a list of trusted parameters through.
  def portfolio_investment_params
    params.require(:portfolio_investment).permit(:entity_id, :fund_id, :portfolio_company_id, :investment_date, :ex_expenses_base_amount, :quantity, :notes, :form_type_id, :investment_instrument_id, :capital_commitment_id, :capital_distribution_id, :folio_id, :proforma, :ref_id, excused_folio_ids: [], documents_attributes: Document::NESTED_ATTRIBUTES, properties: {})
  end
end
