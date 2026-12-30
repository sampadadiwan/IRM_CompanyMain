class InterestsController < ApplicationController
  before_action :set_interest, only: %i[show edit update destroy short_list allocate
                                        accept_spa generate_docs]

  # GET /interests or /interests.json
  def index
    @q = Interest.ransack(params[:q])
    @interests = policy_scope(@q.result).includes(:entity, :interest_entity, :user, :investor, :investor_kyc, secondary_sale: :entity)
    @secondary_sale = nil

    if params[:secondary_sale_id].present?
      # Only a sale this user can see (as allocations#index does, H11). An unscoped find printed another
      # firm's sale name in the breadcrumb; now it is "Access Denied" (SL-1 — secondaries_isolation.feature)
      @secondary_sale = policy_scope(SecondarySale).find(params[:secondary_sale_id])

      @interests = @interests.where(secondary_sale_id: params[:secondary_sale_id])
      @interests = @interests.order(allocation_quantity: :desc)

      @interests = @interests.short_listed if params[:short_listed].present? && params[:short_listed] == "true"
      @interests = @interests.not_short_listed if params[:short_listed].present? && params[:short_listed] == "false"

      @interest = @interests.pending if params[:short_listed_status] == "pending"
      @interest = @interests.rejected if params[:short_listed_status] == "rejected"
      @interest = @interests.short_listed if params[:short_listed_status] == "short_listed"

    end

    @interests = @interests.where(import_upload_id: params[:import_upload_id]) if params[:import_upload_id].present?

    @pagy, @interests = pagy(@interests) unless request.format.xlsx? || params[:all].present?

    if params[:secondary_sale_id].present?
      # The breadcrumb reuses the scoped sale found above (SL-1)
      @bread_crumbs = { Secondaries: secondary_sales_path,
                        "#{@secondary_sale.name}": secondary_sale_path(@secondary_sale) }
    end

    render "index"
  end

  # GET /interests/1 or /interests/1.json
  def show; end

  # GET /interests/new
  def new
    @interest = Interest.new(interest_params)
    @interest.user_id ||= current_user.id
    @interest.entity_id = @interest.secondary_sale.entity_id
    # Set the investor id
    @interest.investor_id ||= @interest.entity.investors.where(investor_entity_id: current_user.entity_id).first&.id

    @bread_crumbs = { Secondaries: secondary_sales_path }
    @bread_crumbs[@interest.secondary_sale.name.to_s] = secondary_sale_path(@interest.secondary_sale) if @interest.secondary_sale.present?
    @bread_crumbs[:New] = nil

    redirect_to secondary_sale_path(@interest.secondary_sale, notice: "Investor not set") if @interest.investor_id.blank?

    @interest.interest_entity_id ||= @interest.investor&.investor_entity_id || current_user.entity_id
    @interest.entity_id = @interest.secondary_sale.entity_id
    @interest.price = @interest.secondary_sale.final_price if @interest.secondary_sale.price_type == "Fixed Price"

    setup_custom_fields(@interest, force_form_type: @interest.secondary_sale.interest_form_type)
    authorize @interest
  end

  # GET /interests/1/edit
  def edit
    @bread_crumbs[:Edit] = nil
    setup_custom_fields(@interest, force_form_type: @interest.secondary_sale.interest_form_type)
  end

  # POST /interests or /interests.json
  def create
    @interest = Interest.new(interest_params)
    @interest.user_id ||= current_user.id
    @interest.interest_entity_id ||= @interest.investor&.investor_entity_id || current_user.entity_id
    @interest.entity_id = @interest.secondary_sale.entity_id
    authorize @interest

    setup_doc_user(@interest)
    with_kyc = OwnInterestWithKyc.new(@interest, user: current_user, kyc_type: params[:kyc_type])
    result = with_kyc.call { InterestCreate.call(interest: @interest) }
    respond_to do |format|
      if result.success?
        format.html do
          # A KYC made with it is filled in next
          redirect_to with_kyc.new_kyc ? investor_kyc_url(with_kyc.new_kyc) : interest_url(@interest),
                      notice: "Interest was successfully created.#{' Please fill in your KYC.' if with_kyc.new_kyc}"
        end
        format.json { render :show, status: :created, location: @interest }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @interest.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /interests/1 or /interests/1.json
  def update
    @interest.assign_attributes(interest_params)
    setup_doc_user(@interest)

    respond_to do |format|
      if InterestUpdate.call(interest: @interest).success?
        format.html { redirect_to interest_url(@interest), notice: "Interest was successfully updated." }
        format.json { render :show, status: :ok, location: @interest }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @interest.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH /interests/1/allocate: the selling firm sets the allocation quantity / verified flag.
  # HTML and JSON only. The turbo_stream responses and the allocation_form action went: they replaced
  # an "interests/final_interest" row of the per-interest allocation table that "Secondary allocations"
  # (#503) deleted along with that partial and the allocation_form view, so they raised MissingTemplate.
  # Tests F6-2, F6-2a, F6-2H — features/security/security_review_2026_10_followups.feature
  def allocate
    # Validate and save the allocation fields the policy lets this user send
    result = InterestAllocate.call(interest: @interest, interest_params:)

    respond_to do |format|
      if result.success?
        format.html { redirect_to interest_url(@interest), notice: "Interest was successfully updated." }
        format.json { render :show, status: :ok, location: @interest }
      else
        # Drop the rejected values and show the operation's errors in the comments field of the edit form
        @interest.reload
        @interest.comments = result[:errors]
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @interest.errors, status: :unprocessable_entity }
      end
    end
  end

  def short_list
    result = InterestShortList.call(
      interest: @interest,
      short_listed_status: params[:short_listed_status],
      current_user:
    )

    respond_to do |format|
      if result.success?
        @interest.reload
        format.turbo_stream do
          render turbo_stream: [
            turbo_stream.replace(@interest, partial: "interests/interest",
                                            locals: { interest: @interest, secondary_sale: @interest.secondary_sale })
          ]
        end
        format.html { redirect_to interest_url(@interest), notice: "Interest was successfully shortlisted." }
      else
        format.turbo_stream do
          @interest = @interest.reload
          render turbo_stream: [
            turbo_stream.replace(@interest, partial: "interests/interest",
                                            locals: { interest: @interest, secondary_sale: @interest.secondary_sale })
          ]
        end
        format.html { redirect_to interest_url(@interest), notice: ["Failed to shortlist.", result[:errors]].compact_blank.join(" ") }
      end
      format.json { @interest.to_json }
    end
  end

  def accept_spa
    result = InterestAcceptSpa.call(interest: @interest, current_user:)
    respond_to do |format|
      if result.success?
        format.turbo_stream do
          render turbo_stream: [
            turbo_stream.replace(@interest, partial: "interests/interest",
                                            locals: { interest: @interest, secondary_sale: @interest.secondary_sale })
          ]
        end
        format.html { redirect_to interest_url(@interest), notice: "Interest was successfully updated." }
        format.json { @interest.to_json }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @interest.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /interests/1 or /interests/1.json
  def destroy
    @interest.destroy

    respond_to do |format|
      format.html { redirect_to interests_url, notice: "Interest was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  def generate_docs
    InterestDocJob.perform_later(@interest.secondary_sale_id, @interest.id, current_user.id, template_id: params[:template_id])
    job_started_flash("Document generation")
    redirect_to interest_path(@interest)
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_interest
    @interest = Interest.find(params[:id])
    authorize @interest
    @bread_crumbs = { Secondaries: secondary_sales_path }
    @bread_crumbs[@interest.secondary_sale.name.to_s] = secondary_sale_path(@interest.secondary_sale, tab: "interests-tab") if @interest.secondary_sale.present?
    @bread_crumbs[@interest.to_s] = interest_path(@interest)
  end

  # H19: only the fields this user's role may send (InterestPolicy#permitted_attributes). Buyers and
  # RMs lose the firm's workflow flags (verified, final_agreement, escrow_deposited,
  # allocation_quantity, user_id, entity_id); the policy is asked with the saved interest on update
  # and with the class on new / create.
  def interest_params
    params.require(:interest).permit(policy(@interest&.persisted? ? @interest : Interest).permitted_attributes)
  end
end
