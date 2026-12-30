class ExpressionOfInterestsController < ApplicationController
  before_action :set_expression_of_interest, only: %i[show edit update destroy approve allocation_form allocate clear_manual_allocation generate_documentation
                                                      data_room verify link_kyc withdraw]
  # The firm's own investors, for the interest form's lists
  before_action :set_form_choices, only: %i[new edit]

  # GET /expression_of_interests or /expression_of_interests.json
  def index
    @bread_crumbs = { Opportunities: investment_opportunities_path }
    # An investor cannot filter by what the firm keeps to itself
    @q = ExpressionOfInterest.ransack(params[:q], auth_object: (:investor unless policy(ExpressionOfInterest).firm_side?))
    # preload :investment_opportunity (each row's money columns take its currency) and :investor_kyc (the
    # Approve item checks it) - each was one query per row. By id: the policy scope's access joins can repeat a row.
    @all_interests = ExpressionOfInterest.where(id: policy_scope(ExpressionOfInterest).select(:id))
    @all_interests = @all_interests.where(investment_opportunity_id: params[:investment_opportunity_id]) if params[:investment_opportunity_id].present?
    # Set by hand is the firm's own word, so an investor cannot filter by it either
    filter = params[:filter] if policy(ExpressionOfInterest).firm_side? || %w[waiting approved].include?(params[:filter])
    @expression_of_interests = @all_interests.merge(@q.result).quick_filter(filter).order(:id)
                                             .preload(:entity, :investor, :investor_kyc, investment_opportunity: :entity, user: [:roles])
  end

  # GET /expression_of_interests/1 or /expression_of_interests/1.json
  def show; end

  # GET /expression_of_interests/new
  def new
    @expression_of_interest = ExpressionOfInterest.new(expression_of_interest_params)
    @bread_crumbs = { Opportunities: investment_opportunities_path }
    @bread_crumbs[@expression_of_interest.investment_opportunity.company_name.to_s] = investment_opportunity_path(@expression_of_interest.investment_opportunity) if @expression_of_interest.investment_opportunity.present?
    @bread_crumbs["New interest"] = nil

    # No such opportunity: a page that is not there, not an error
    raise ActiveRecord::RecordNotFound if @expression_of_interest.investment_opportunity.nil?

    @expression_of_interest.entity_id = @expression_of_interest.investment_opportunity.entity_id
    if current_user.entity_id != @expression_of_interest.entity_id
      @expression_of_interest.eoi_entity_id = @expression_of_interest.investment_opportunity.entity_id
      @expression_of_interest.investor = @expression_of_interest.entity.investors.where(investor_entity_id: current_user.entity_id).first
    end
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
    # X31 — the investor and the KYC it names must be this user's to use
    authorize @expression_of_interest, :own_links?
    @expression_of_interest.sent_by_investor = own_interest?

    with_kyc = OwnInterestWithKyc.new(@expression_of_interest, user: current_user, kyc_type: params[:kyc_type])
    result = with_kyc.call { EoiCreate.wtf?(expression_of_interest: @expression_of_interest) }
    NewInterestNotifier.announce(@expression_of_interest, submitted_by: current_user) if result.success?
    respond_to do |format|
      if result.success?
        format.html do
          # A KYC made with it is filled in next
          redirect_to with_kyc.new_kyc ? investor_kyc_url(with_kyc.new_kyc) : expression_of_interest_url(@expression_of_interest),
                      notice: "Expression of interest was successfully created.#{' Please fill in your KYC.' if with_kyc.new_kyc}"
        end
        format.json { render :show, status: :created, location: @expression_of_interest }
      else
        format.html do
          set_form_choices
          render :new, status: :unprocessable_entity
        end
        format.json { render json: @expression_of_interest.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /expression_of_interests/1 or /expression_of_interests/1.json
  def update
    respond_to do |format|
      if save_changes
        format.html { redirect_to expression_of_interest_url(@expression_of_interest), notice: "Expression of interest was successfully updated.", status: :see_other }
        format.json { render :show, status: :ok, location: @expression_of_interest }
      else
        format.html do
          set_form_choices
          render :edit, status: :unprocessable_entity
        end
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

    # The page again, not only the row: the cards, the filters and the other rows' popups all count this interest
    back_with("The interest of #{helpers.eoi_investor_name(@expression_of_interest)} is #{@expression_of_interest.approved ? 'approved' : 'no longer approved'}.")
  end

  # Lets this investor open the opportunity's data room, or stops it. ?open=true/false
  def data_room
    @expression_of_interest.show_data_room = params[:open] == "true"
    save_mark("The data room is now #{@expression_of_interest.show_data_room ? 'open' : 'closed'} for #{helpers.eoi_investor_name(@expression_of_interest)}.")
  end

  # The firm's own check of the interest. ?verified=true/false
  def verify
    @expression_of_interest.verified = params[:verified] == "true"
    save_mark("The interest of #{helpers.eoi_investor_name(@expression_of_interest)} is #{@expression_of_interest.verified ? 'marked as verified' : 'no longer marked as verified'}.")
  end

  # Links a KYC, also after approval
  def link_kyc
    # Only one of the investor's own: the id comes from the request
    kyc = @expression_of_interest.linkable_kycs.find_by(id: params[:investor_kyc_id])
    return redirect_to(expression_of_interest_url(@expression_of_interest), alert: "Choose a KYC of this investor.", status: :see_other) if kyc.nil?

    @expression_of_interest.investor_kyc = kyc
    save_mark("The KYC of #{kyc.full_name} is linked to this interest.")
  end

  # The investor takes back an interest that is not approved yet. The firm keeps the record, with its notes,
  # documents and tasks (E28)
  def withdraw
    opportunity = @expression_of_interest.investment_opportunity
    @expression_of_interest.withdraw!

    respond_to do |format|
      format.html { redirect_to investment_opportunity_url(opportunity), notice: "Your interest was withdrawn.", status: :see_other }
      format.json { head :no_content }
    end
  end

  # DELETE /expression_of_interests/1 or /expression_of_interests/1.json
  def destroy
    @expression_of_interest.destroy

    respond_to do |format|
      format.html { redirect_to investment_opportunity_url(@expression_of_interest.investment_opportunity), notice: "Expression of interest was successfully deleted.", status: :see_other }
      format.json { head :no_content }
    end
  end

  # The row of the Allocations page, open for editing (?cancel=: as it was)
  def allocation_form
    respond_to do |format|
      format.turbo_stream { render turbo_stream: allocation_row(params[:cancel] ? "final_expression_of_interest" : "allocation_form") }
      format.html { redirect_to finalize_allocation_investment_opportunity_path(@expression_of_interest.investment_opportunity, edit: @expression_of_interest.id) }
    end
  end

  def allocate
    changes = expression_of_interest_params.slice(:allocation_amount, :comment, :verified)
    # Sent only for an approver: anyone else's tick is dropped and the rest is saved (H19-6). Never for an approved one:
    # unapproving also hands an RM's KYC back, which only the Unapprove action does
    changes[:approved] = expression_of_interest_params[:approved] if expression_of_interest_params.key?(:approved) && !@expression_of_interest.approved
    @expression_of_interest.assign_attributes(changes)

    respond_to do |format|
      if save_with_allocation
        # The saved row, and the figures above and below that total it
        format.turbo_stream { render turbo_stream: [allocation_row("final_expression_of_interest"), *allocation_totals] }
        format.html { redirect_to expression_of_interest_url(@expression_of_interest), notice: "EOI was successfully updated." }
        format.json { render :show, status: :ok, location: @expression_of_interest }
      else
        # The same row form again, with its errors
        format.turbo_stream { render turbo_stream: allocation_row("allocation_form"), status: :unprocessable_entity }
        format.html { redirect_to finalize_allocation_investment_opportunity_path(@expression_of_interest.investment_opportunity), alert: @expression_of_interest.errors.full_messages.to_sentence }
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

  # Back to the page it was asked from (the opportunity, the Allocations page or the interest), with what was done
  def back_with(notice)
    respond_to do |format|
      format.any(:turbo_stream, :html) { redirect_back_or_to expression_of_interest_url(@expression_of_interest), notice:, status: :see_other }
      format.json { render :show, status: :ok, location: @expression_of_interest }
    end
  end

  # One of the firm's marks. Without validation: it changes no amount, and an interest that no longer passes (a minimum
  # ticket raised since) must still take it
  def save_mark(notice)
    @expression_of_interest.save!(validate: false)
    back_with(notice)
  end

  # The interest's row on the Allocations page
  def allocation_row(partial)
    turbo_stream.replace("tf_expression_of_interest_#{@expression_of_interest.id}", partial: "expression_of_interests/#{partial}",
                                                                                    locals: { expression_of_interest: @expression_of_interest })
  end

  # The Allocations page's header (cards, filters, popups) and total row again; ?filter= and ?search= are the page's
  def allocation_totals
    # Read again: the approved total is a counter in the database
    opportunity = InvestmentOpportunity.find(@expression_of_interest.investment_opportunity_id)
    shown = opportunity.expression_of_interests.quick_filter(params[:filter]).search_investor(params[:search])
    [turbo_stream.replace("allocations_header", partial: "investment_opportunities/allocations_header", locals: { investment_opportunity: opportunity }),
     turbo_stream.replace("allocations_total", partial: "investment_opportunities/allocations_total", locals: { investment_opportunity: opportunity, totals: EoiTotals.for(shown) })]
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
    # X31 — again after assigning: only a changed investor or KYC is asked about, so older interests stay editable
    authorize @expression_of_interest, :own_links? if @expression_of_interest.investor_id_changed? || @expression_of_interest.investor_kyc_id_changed?
    @expression_of_interest.sent_by_investor = own_interest?
    if @expression_of_interest.amount_cents_changed? && !policy(@expression_of_interest).change_amount?
      @expression_of_interest.errors.add(:amount, "cannot be changed: expressions of interest are closed")
      return false
    end

    save_with_allocation
  end

  # Sent or changed by the investor themselves: not the firm's staff, nor an RM, who sends one for each client
  def own_interest?
    current_user.curr_role_investor? && !current_user.has_cached_role?(:rm)
  end

  # The interest form's choices: the investors staff can see, and the KYCs of the one chosen (names and ids only)
  def set_form_choices
    entity_id = @expression_of_interest&.entity_id || InvestmentOpportunity.where(id: params.dig(:expression_of_interest, :investment_opportunity_id)).pick(:entity_id)
    @investors = policy(ExpressionOfInterest).firm_side? ? policy_scope(Investor).where(entity_id:).order(:investor_name).distinct.pluck(:investor_name, :id) : []
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_expression_of_interest
    @expression_of_interest = ExpressionOfInterest.find(params[:id])
    authorize @expression_of_interest
    @bread_crumbs = { Opportunities: investment_opportunities_path }
    @bread_crumbs[@expression_of_interest.investment_opportunity.company_name.to_s] = investment_opportunity_path(@expression_of_interest.investment_opportunity) if @expression_of_interest.investment_opportunity.present?
    @bread_crumbs[helpers.eoi_investor_name(@expression_of_interest).to_s] = expression_of_interest_path(@expression_of_interest)
  end

  # H19: only the fields this user's role may send (ExpressionOfInterestPolicy#permitted_attributes).
  # Investors and RMs lose approved / verified / show_data_room / allocation; the policy is asked with
  # the saved EOI on update / allocate and with the class on new / create.
  def expression_of_interest_params
    record = @expression_of_interest&.persisted? ? @expression_of_interest : ExpressionOfInterest
    permitted = params.require(:expression_of_interest).permit(policy(record).permitted_attributes)
    # Kept beside the custom fields, but set only by withdrawing
    permitted[:properties]&.delete(:withdrawn_at)
    permitted
  end
end
