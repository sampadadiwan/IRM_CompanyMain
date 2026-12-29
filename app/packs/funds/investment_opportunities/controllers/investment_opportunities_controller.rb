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
    @investment_opportunities = policy_scope(InvestmentOpportunity)

    @investment_opportunities = @investment_opportunities.where(entity_id: params[:entity_id]) if params[:entity_id].present?
    @investment_opportunities = @investment_opportunities.where("investment_opportunities.tag_list like ?", "%#{params[:tag]}%") if params[:tag].present?
    @pagy, @investment_opportunities = pagy(@investment_opportunities)
  end

  def search
    query = params[:query]
    if query.present?
      @investment_opportunities = InvestmentOpportunityIndex.filter(term: { entity_id: current_user.entity_id })
                                                            .query(simple_query_string: { fields: InvestmentOpportunityIndex::SEARCH_FIELDS,
                                                                                          query:, default_operator: 'and' })

      @pagy, @investment_opportunities = pagy(@investment_opportunities.page(params[:page]).objects)
      render "index"
    else
      redirect_to investment_opportunities_path
    end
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
        job_started_flash("Allocation")
        redirect_to investment_opportunity_url(@investment_opportunity)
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
      format.html { redirect_to investment_opportunity_url(@investment_opportunity), notice: "Investment opportunity was successfully updated." }
      format.json { render :show, status: :ok, location: @investment_opportunity }
    end
  end

  def send_notification
    InvestmentOpportunitySender.send(@investment_opportunity, params, current_user)
    respond_to do |format|
      format.html { redirect_to investment_opportunity_url(@investment_opportunity), notice: "Notification will be sent to the email addresses as requested." }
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
    @expression_of_interests = policy_scope(@investment_opportunity.expression_of_interests)

    @expression_of_interests = @expression_of_interests.where(approved: params[:approved] == "true") if params[:approved].present?
    @expression_of_interests = @expression_of_interests.where(verified: params[:verified]) if params[:verified].present?
    @expression_of_interests = @expression_of_interests.includes(:user, :eoi_entity, :investment_opportunity, :entity)

    @pagy, @expression_of_interests = pagy(@expression_of_interests.page(params[:page]))
    render "finalize_allocation"
  end

  def show_email_list
    @notification_users = []
    @investment_opportunity.investors.each do |investor|
      @notification_users += investor.notification_users(with_tag: 'InvestmentOpportunity')
    end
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
    params.require(:investment_opportunity).permit(:entity_id, :company_name, :fund_raise_amount, :valuation, :min_ticket_size, :last_date, :currency, :logo, :tag_list, :details, :shareable, :show_key_metrics, :show_express_interest, :form_type_id, documents_attributes: Document::NESTED_ATTRIBUTES, properties: {})
  end
end
