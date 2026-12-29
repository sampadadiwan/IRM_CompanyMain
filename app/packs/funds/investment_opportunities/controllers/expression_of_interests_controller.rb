class ExpressionOfInterestsController < ApplicationController
  before_action :set_expression_of_interest, only: %i[show edit update destroy approve allocation_form allocate clear_manual_allocation generate_documentation]

  # GET /expression_of_interests or /expression_of_interests.json
  def index
    @bread_crumbs = { Opportunities: investment_opportunities_path }
    @q = ExpressionOfInterest.ransack(params[:q])
    # preload :investment_opportunity (each row's money columns take its currency) and :investor_kyc (the
    # Approve item checks it) - each was one query per row. preload, not includes: the policy scope's
    # where on investment_opportunities would turn includes into a JOIN and change the list's row order.
    @expression_of_interests = policy_scope(@q.result).includes(:investor, user: [:roles])
                                                      .preload(:investment_opportunity, :investor_kyc)
    @expression_of_interests = @expression_of_interests.where(investment_opportunity_id: params[:investment_opportunity_id]) if params[:investment_opportunity_id].present?
  end

  # GET /expression_of_interests/1 or /expression_of_interests/1.json
  def show; end

  # GET /expression_of_interests/new
  def new
    @expression_of_interest = ExpressionOfInterest.new(expression_of_interest_params)
    @bread_crumbs = { Opportunities: investment_opportunities_path }
    @bread_crumbs[@expression_of_interest.investment_opportunity.company_name.to_s] = investment_opportunity_path(@expression_of_interest.investment_opportunity) if @expression_of_interest.investment_opportunity.present?
    @bread_crumbs[:New] = nil

    @expression_of_interest.entity_id = @expression_of_interest.investment_opportunity.entity_id
    if current_user.entity_id != @expression_of_interest.entity_id
      @expression_of_interest.eoi_entity_id = @expression_of_interest.investment_opportunity.entity_id
      @expression_of_interest.investor = @expression_of_interest.entity.investors.where(investor_entity_id: current_user.entity_id).first
    end
    @expression_of_interest.amount = @expression_of_interest.investment_opportunity.min_ticket_size
    authorize @expression_of_interest
    setup_custom_fields(@expression_of_interest)
  end

  # GET /expression_of_interests/1/edit
  def edit
    @bread_crumbs[:Edit] = nil
    setup_custom_fields(@expression_of_interest)
  end

  # POST /expression_of_interests or /expression_of_interests.json
  def create
    @expression_of_interest = ExpressionOfInterest.new(expression_of_interest_params)
    @expression_of_interest.eoi_entity_id = @expression_of_interest.investor&.investor_entity_id
    @expression_of_interest.entity_id = @expression_of_interest.investment_opportunity.entity_id
    @expression_of_interest.user_id = current_user.id

    authorize @expression_of_interest

    result = EoiCreate.wtf?(expression_of_interest: @expression_of_interest)
    NewInterestNotifier.announce(@expression_of_interest, submitted_by: current_user) if result.success?
    respond_to do |format|
      if result.success?
        format.html { redirect_to expression_of_interest_url(@expression_of_interest), notice: "Expression of interest was successfully created." }
        format.json { render :show, status: :created, location: @expression_of_interest }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @expression_of_interest.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /expression_of_interests/1 or /expression_of_interests/1.json
  def update
    respond_to do |format|
      if save_changes
        format.turbo_stream do
          render turbo_stream: [eoi_row_stream]
        end
        format.html { redirect_to expression_of_interest_url(@expression_of_interest), notice: "Expression of interest was successfully updated." }
        format.json { render :show, status: :ok, location: @expression_of_interest }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @expression_of_interest.errors, status: :unprocessable_entity }
      end
    end
  end

  def generate_documentation
    EoiDocJob.perform_later(@expression_of_interest.id, current_user.id)
    job_started_flash("Document generation")
    redirect_to expression_of_interest_url(@expression_of_interest)
  end

  def approve
    operation = @expression_of_interest.approved ? EoiUnapprove : EoiApprove
    result = operation.wtf?(expression_of_interest: @expression_of_interest)
    return approval_refused unless result.success?

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [eoi_row_stream]
      end
      format.html { redirect_to expression_of_interest_url(@expression_of_interest), notice: "EOI was successfully approved." }
      format.json { @expression_of_interest.to_json }
    end
  end

  # DELETE /expression_of_interests/1 or /expression_of_interests/1.json
  def destroy
    @expression_of_interest.destroy

    respond_to do |format|
      format.html { redirect_to expression_of_interests_url, notice: "Expression of interest was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  def allocation_form; end

  def allocate
    @expression_of_interest.allocation_amount = expression_of_interest_params[:allocation_amount]
    @expression_of_interest.comment = expression_of_interest_params[:comment]
    @expression_of_interest.verified = expression_of_interest_params[:verified]
    # Sent only for an approver: anyone else's tick is dropped and the rest is saved (H19-6)
    @expression_of_interest.approved = expression_of_interest_params[:approved] if expression_of_interest_params.key?(:approved)

    respond_to do |format|
      if save_with_allocation
        format.turbo_stream do
          render turbo_stream: [
            turbo_stream.replace("tf_expression_of_interest_#{@expression_of_interest.id}", partial: "expression_of_interests/final_expression_of_interest", locals: { expression_of_interest: @expression_of_interest })
          ]
        end
        format.html { redirect_to expression_of_interest_url(@expression_of_interest), notice: "EOI was successfully updated." }
        format.json { render :show, status: :ok, location: @expression_of_interest }
      else
        # The same row form again, with its errors: the edit page has no frame for the row
        format.html { render :allocation_form, status: :unprocessable_entity }
        format.json { render json: @expression_of_interest.errors, status: :unprocessable_entity }
      end
    end
  end

  # The amount stays as it is until Allocate is run again (H12). update_columns: a flag only, and an EOI that no
  # longer passes validation (a raised minimum ticket) must still be clearable
  def clear_manual_allocation
    @expression_of_interest.update_columns(allocation_manual: false, updated_at: Time.zone.now)
    respond_to do |format|
      format.html do
        redirect_to finalize_allocation_investment_opportunity_path(@expression_of_interest.investment_opportunity),
                    notice: "This allocation will be calculated the next time you run Allocate.", status: :see_other
      end
      format.json { render :show, status: :ok, location: @expression_of_interest }
    end
  end

  private

  # Nothing was saved: say why on the interest's page, also for the list's button, whose row has no place for it
  def approval_refused
    errors = @expression_of_interest.errors
    respond_to do |format|
      format.any(:turbo_stream, :html) do
        redirect_to expression_of_interest_url(@expression_of_interest), alert: errors.full_messages.to_sentence, status: :see_other
      end
      format.json { render json: errors, status: :unprocessable_entity }
    end
  end

  # An allocation changed here was set by hand, so re-running Allocate keeps it (H11). Under the opportunity's row
  # lock: two set together must not pass the raise, and the allocation job must not be half way
  def save_with_allocation
    @expression_of_interest.mark_manual_allocation
    return save_or_approve unless @expression_of_interest.allocation_amount_cents_changed?

    @expression_of_interest.investment_opportunity.with_lock { save_or_approve }
  end

  # Ticking Approved does all that the Approve button does, e.g. making an RM's client an investor and moving the KYC
  # to them (H19-7). A changed amount resets the approval (ExpressionOfInterest#update_approval), so that is a plain save
  def save_or_approve
    eoi = @expression_of_interest
    approving = eoi.approved && eoi.approved_changed? && !eoi.amount_cents_changed?
    approving ? EoiApprove.wtf?(expression_of_interest: eoi).success? : eoi.save
  end

  # update, but refusing a resized EOI from someone who may no longer resize it — with a message, since
  # silently keeping the old amount would look like success
  def save_changes
    @expression_of_interest.assign_attributes(expression_of_interest_params)
    if @expression_of_interest.amount_cents_changed? && !policy(@expression_of_interest).change_amount?
      @expression_of_interest.errors.add(:amount, "cannot be changed: expressions of interest are closed")
      return false
    end

    save_with_allocation
  end

  # The list row again after an update or approve, with the list's columns (the firm's chosen ones or
  # ExpressionOfInterest::LIST_COLUMNS) and the decorated record the row's cells read
  # (openspec/changes/grid-columns-inline-settings — D21)
  def eoi_row_stream
    columns = RansackTableHeader.new(ExpressionOfInterest, q: nil, turbo_frame: nil, default_columns_map: ExpressionOfInterest::LIST_COLUMNS,
                                                           current_user:, records: [@expression_of_interest]).columns
    turbo_stream.replace(@expression_of_interest, partial: "expression_of_interests/expression_of_interest",
                                                  locals: { expression_of_interest: @expression_of_interest.decorate, columns: })
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_expression_of_interest
    @expression_of_interest = ExpressionOfInterest.find(params[:id])
    authorize @expression_of_interest
    @bread_crumbs = { Opportunities: investment_opportunities_path }
    @bread_crumbs[@expression_of_interest.investment_opportunity.company_name.to_s] = investment_opportunity_path(@expression_of_interest.investment_opportunity) if @expression_of_interest.investment_opportunity.present?
    @bread_crumbs["EOI"] = expression_of_interest_path(@expression_of_interest)
  end

  # H19: only the fields this user's role may send (ExpressionOfInterestPolicy#permitted_attributes).
  # Investors and RMs lose approved / verified / show_data_room / allocation; the policy is asked with
  # the saved EOI on update / allocate and with the class on new / create.
  def expression_of_interest_params
    record = @expression_of_interest&.persisted? ? @expression_of_interest : ExpressionOfInterest
    params.require(:expression_of_interest).permit(policy(record).permitted_attributes)
  end
end
