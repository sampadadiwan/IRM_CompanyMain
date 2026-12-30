class InvestmentOpportunitiesController < ApplicationController
  before_action :authenticate_user!, except: %i[no_password_show]
  before_action :set_investment_opportunity, only: %i[show edit update destroy toggle allocate send_notification finalize_allocation show_email_list]

  skip_after_action :verify_authorized, only: [:no_password_show]

  # M10 — the preview templates under investment_opportunities/templates/. Any other ?template= value
  # renders the default preview, never a partial path built from the request (M10-X5, M10-H5)
  PREVIEW_TEMPLATES = %w[light_simple].freeze
  helper_method :preview_template
  # GET /investment_opportunities or /investment_opportunities.json
  def index
    @bread_crumbs = { Opportunities: investment_opportunities_path }
    authorize(InvestmentOpportunity)
    # By id: the access joins of the policy scope can repeat an opportunity (e.g. access by name and by category)
    @all_opportunities = InvestmentOpportunity.where(id: policy_scope(InvestmentOpportunity).select(:id))
    @all_opportunities = @all_opportunities.where(entity_id: params[:entity_id]) if params[:entity_id].present?

    opportunities = @all_opportunities.quick_filter(params[:filter]).search_text(params[:search])
    opportunities = opportunities.where("investment_opportunities.tag_list like ?", "%#{InvestmentOpportunity.sanitize_sql_like(params[:tag])}%") if params[:tag].present?
    # Newest first; the entity (whose firm it is) is read for every row by the access checks
    @pagy, @investment_opportunities = pagy(opportunities.order(id: :desc).preload(:entity))
  end

  # GET /investment_opportunities/1 or /investment_opportunities/1.json
  def show
    # Only a known preview template is rendered bare (no layout); anything else is the normal page
    render layout: false if preview_template
  end

  # Called when advisors share a link to the IO, the IO is shared without a password
  def no_password_show
    @investment_opportunity = InvestmentOpportunity.find_signed(params[:signed_id], purpose: "shared_by_#{params[:shared_by]}")
    if @investment_opportunity&.shareable
      render "show"
    else
      redirect_to root_path, alert: "You are not authorized to view this page"
    end
  end

  # GET /investment_opportunities/new
  def new
    @bread_crumbs = { Opportunities: investment_opportunities_path, New: nil }
    @investment_opportunity = InvestmentOpportunity.new
    @investment_opportunity.entity_id = current_user.entity_id
    @investment_opportunity.currency = current_user.entity.currency
    @investment_opportunity.last_date = Time.zone.today + 1.month
    authorize @investment_opportunity
    setup_custom_fields(@investment_opportunity)
  end

  # GET /investment_opportunities/1/edit
  def edit
    @bread_crumbs[:Edit] = nil
    setup_custom_fields(@investment_opportunity)
  end

  # POST /investment_opportunities or /investment_opportunities.json
  def create
    @investment_opportunity = InvestmentOpportunity.new(investment_opportunity_params)
    authorize(@investment_opportunity)

    respond_to do |format|
      if @investment_opportunity.save
        format.html { redirect_to investment_opportunity_url(@investment_opportunity), notice: "Investment opportunity was successfully created." }
        format.json { render :show, status: :created, location: @investment_opportunity }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @investment_opportunity.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /investment_opportunities/1 or /investment_opportunities/1.json
  def update
    respond_to do |format|
      if @investment_opportunity.update(investment_opportunity_params)
        format.html { redirect_to investment_opportunity_url(@investment_opportunity), notice: "Investment opportunity was successfully updated." }
        format.json { render :show, status: :ok, location: @investment_opportunity }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @investment_opportunity.errors, status: :unprocessable_entity }
      end
    end
  end

  def allocate
    return refuse_allocation if @investment_opportunity.manual_allocation_cents > @investment_opportunity.fund_raise_amount_cents

    InvestmentOpportunityJob.perform_later(@investment_opportunity.id)

    respond_to do |format|
      format.html do
        job_started_flash("Allocation", detail: "Refresh to see the amounts.")
        # Asked from the opportunity or from its Allocations page
        redirect_back_or_to investment_opportunity_url(@investment_opportunity), status: :see_other
      end
      format.json { render :show, status: :ok, location: @investment_opportunity }
    end
  end

  def toggle
    # X17 — unlocking allocations is refused while the opportunity has an SPV; locking EOIs is not affected
    authorize @investment_opportunity, :toggle_lock_allocations? if params[:lock_allocations]
    @investment_opportunity.lock_eoi = !@investment_opportunity.lock_eoi if params[:lock_eoi]
    @investment_opportunity.lock_allocations = !@investment_opportunity.lock_allocations if params[:lock_allocations]
    @investment_opportunity.save

    respond_to do |format|
      format.html { redirect_back_or_to investment_opportunity_url(@investment_opportunity), notice: "Investment opportunity was successfully updated.", status: :see_other }
      format.json { render :show, status: :ok, location: @investment_opportunity }
    end
  end

  def send_notification
    # In a job: one notice is made for each contact, and there can be hundreds
    notice = params.permit(:notification, :custom_notification_id, :email_method).to_h
    OpportunityNoticeJob.perform_later(@investment_opportunity.id, notice)
    respond_to do |format|
      format.html { redirect_to investment_opportunity_url(@investment_opportunity), notice: "The notice is being sent to the investors' contacts.", status: :see_other }
      format.json { render :show, status: :ok, location: @investment_opportunity }
    end
  end

  # DELETE /investment_opportunities/1 or /investment_opportunities/1.json
  def destroy
    @investment_opportunity.destroy

    respond_to do |format|
      format.html { redirect_to investment_opportunities_url, notice: "Investment opportunity was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  def finalize_allocation
    @bread_crumbs[:Allocations] = nil
    @shown_interests = @investment_opportunity.expression_of_interests.quick_filter(params[:filter]).search_investor(params[:search])
    # ?edit= (Set allocation, on the opportunity page) opens that interest's row for editing, at the top
    @edit_id = params[:edit].to_i
    first = Arel.sql("CASE WHEN expression_of_interests.id = #{@edit_id} THEN 0 ELSE 1 END")
    @pagy, @expression_of_interests = pagy(@shown_interests.preload(:entity, :investor, :investor_kyc, investment_opportunity: :entity, user: [:roles]).order(first, :id))
  end

  def show_email_list
    @bread_crumbs["Who gets notified"] = nil
    @contacts = @investment_opportunity.contacts.by_investor
  end

  private

  # X24 — the raise was lowered below what was set by hand, so nothing can be shared out
  def refuse_allocation
    msg = "Allocations set by hand are more than the fund raise amount. Change or clear some under View Allocations, then allocate again."
    respond_to do |format|
      format.html { redirect_to finalize_allocation_investment_opportunity_path(@investment_opportunity), alert: msg }
      format.json { render json: { errors: [msg] }, status: :unprocessable_entity }
    end
  end

  # M10 — the allowlisted preview template the request asked for, or nil
  def preview_template
    PREVIEW_TEMPLATES.find { |name| name == params[:template].to_s }
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_investment_opportunity
    @investment_opportunity = InvestmentOpportunity.find(params[:id])
    authorize @investment_opportunity
    @bread_crumbs = { Opportunities: investment_opportunities_path, "#{@investment_opportunity.company_name}": investment_opportunity_path(@investment_opportunity) }
  end

  # Only allow a list of trusted parameters through.
  def investment_opportunity_params
    fields = params.require(:investment_opportunity).permit(:entity_id, :company_name, :fund_raise_amount, :valuation, :min_ticket_size, :last_date, :currency, :logo, :tag_list, :details, :shareable, :show_key_metrics, :show_express_interest, :ask_for_kyc, *KycFormSettings::PARAMS, :form_type_id, documents_attributes: Document::NESTED_ATTRIBUTES, properties: {})
    # Optional on the form: left blank it is none, not "not a number"
    fields[:valuation] = 0 if fields[:valuation] == ""
    fields
  end
end
