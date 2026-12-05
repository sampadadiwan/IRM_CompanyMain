class CapitalCommitmentsController < ApplicationController
  include DocumentHelper
  include WithCustomFieldFilter
  include HasWorkflowable

  before_action :set_capital_commitment, only: %i[show statement edit update destroy generate_documentation
                                                  report generate_soa generate_soa_form transfer_fund_units performance_chart preview workflow_tab]
  before_action :set_workflowable, only: [:show]  # runs after set_capital_commitment so @capital_commitment is available

  after_action :verify_authorized, only: %i[show edit update destroy generate_documentation
                                            report generate_soa generate_soa_form performance_chart workflow_tab]

  # GET /capital_commitments or /capital_commitments.json
  def index
    service = CapitalCommitmentList.call(current_user, params) { |relation| policy_scope(relation) }
    @q = service.q
    @capital_commitments = service.capital_commitments
    @data_frame = service.data_frame
    @adhoc_json = service.adhoc_json
    template = service.template

    # Step 5: Apply pagination unless 'all' records requested
    @pagy, @capital_commitments = pagy(@capital_commitments, limit: params[:per_page]) if params[:group_fields].blank? && params[:all].blank?

    # Step 6: Final response formatting
    respond_to do |format|
      format.html { render template }
      format.xlsx
      format.json
    end
  end

  def documents
    capital_commitment_ids = policy_scope(CapitalCommitment).pluck(:id)
    kyc_ids = policy_scope(InvestorKyc).joins(:investor).pluck(:id)
    @documents = Document.where(owner_id: capital_commitment_ids, owner_type: "CapitalCommitment").or(Document.where(owner_id: kyc_ids, owner_type: "InvestorKyc"))

    @documents = @documents.where(owner_tag: "Generated", approved: true).or(@documents.where.not(owner_tag: "Generated")).or(@documents.where(owner_tag: nil)).not_template if current_user.curr_role_investor?

    @documents = @documents.order(id: :desc)
    @entity = params[:entity_id].present? ? Entity.find(params[:entity_id]) : current_user.entity

    @no_folders = false
    render "documents"
  end

  def transfer_fund_units
    if request.post?
      from_commitment = @capital_commitment
      to_commitment   = @capital_commitment.fund.capital_commitments.find_by(folio_id: params[:to_folio_id])

      if to_commitment.blank?
        redirect_to transfer_fund_units_capital_commitment_path(@capital_commitment, **params.permit!.to_h), alert: "Invalid folio #{params[:to_folio_id]}"
      else
        authorize to_commitment, :transfer_fund_units?
        result = nil

        begin
          from_commitment.transaction do
            # Re-load with a write lock so concurrent transfers on the same folio are
            # serialised. Rails raises ActiveRecord::StaleObjectError if another request
            # has already incremented lock_version since this request loaded the record.
            from_commitment.reload.lock!

            transfer = FundUnitTransfer.new(
              entity_id: @capital_commitment.entity_id,
              fund_id: @capital_commitment.fund_id,
              from_commitment_id: @capital_commitment.id,
              to_commitment_id: to_commitment.id,
              transfer_ratio: params[:transfer_ratio].to_i,
              transfer_date: Date.local_parse(params[:transfer_date]),
              price: BigDecimal(params[:price].presence || "0"),
              premium: BigDecimal(params[:premium].presence || "0"),
              transfer_account_entries: params[:transfer_account_entries] == "1",
              account_entries_excluded: params[:account_entries_excluded]
            )

            result = FundUnitTransferService.call(transfer:)
            raise ActiveRecord::Rollback if result.failure?
          end
        rescue ActiveRecord::StaleObjectError
          redirect_to transfer_fund_units_capital_commitment_path(@capital_commitment, **params.permit!.to_h),
                      alert: "Another transfer is in progress for this commitment. Please try again."
          return
        end

        if result.success?
          redirect_to capital_commitment_url(@capital_commitment, tab: "fund-units-tab"), notice: "Units transferred successfully"
        else
          redirect_to transfer_fund_units_capital_commitment_path(@capital_commitment, **params.permit!.to_h), alert: result[:error]
        end
      end
    end
  end

  # M10 — the only report the commitment page links to. Any other value is a 404, never a render of a
  # template named by the request (M10-X1, M10-H1)
  ALLOWED_REPORTS = %w[lp_statement].freeze

  def report
    report = ALLOWED_REPORTS.find { |name| name == params[:report].to_s }
    return head(:not_found) unless report

    render report
  end

  # GET /capital_commitments/1 or /capital_commitments/1.json
  def show
    # Evergreen folios open on the evergreen folio page (open-ended-funds B2)
    return redirect_to(evergreen_folio_path(@capital_commitment.fund_id, @capital_commitment)) if request.format.html? && @capital_commitment.fund.evergreen?

    respond_to do |format|
      format.html
      format.json
      format.pdf do
        FerrumPdf.browser(timeout: 60)
        pdf = render_pdf
        send_data pdf, disposition: :inline, filename: "#{@capital_commitment.folio_id}.pdf"
      end
    end
  end

  # The Workflow tab's contents, fetched by the tab's lazy frame only when the tab is opened (_manager_details)
  def workflow_tab; end

  def performance_chart
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(
          "performance_chart_container_#{@capital_commitment.id}",
          partial: "capital_commitments/performance_chart",
          locals: { capital_commitment: @capital_commitment, period: params[:chart_period] }
        )
      end
    end
  end

  def generate_documentation
    CapitalCommitmentDocJob.perform_later(@capital_commitment.fund_id, @capital_commitment.id, current_user.id, template_id: params[:template_id])

    job_started_flash("Document generation")
    redirect_to capital_commitment_url(@capital_commitment)
  end

  # Only for generating Investor Statement form for the selected commitment
  def generate_soa_form; end

  # Generate the for the selected commitment, based on the start and end dates
  def generate_soa
    if params[:start_date].present? &&
       params[:end_date].present? &&
       Date.local_parse(params[:start_date]) <= Date.local_parse(params[:end_date])

      # Blocker rules (e.g. investor_statement_date_out_of_range) stop both statement jobs below
      blockers = investor_statement_blockers
      return redirect_to(request.referer, alert: blockers.map(&:message).join(" ")) if blockers.any?

      if params[:for] == "Investing Entity"
        # Generate Investor Statement combining all the commitments of the investing entity
        KycDocGenJob.perform_later(@capital_commitment.investor_kyc_id, params[:template_id], params[:start_date], params[:end_date], current_user.id, entity_id: @capital_commitment.entity_id, options: { fund_id: @capital_commitment.fund_id, capital_commitment_id: @capital_commitment.id })
      else
        # Generate Investor Statement for the selected commitment only
        CapitalCommitmentSoaJob.perform_later(@capital_commitment.fund_id, @capital_commitment.id, params[:start_date], params[:end_date], current_user.id, template_id: params[:template_id])
      end

      # All done, redirect back to the capital commitment
      job_started_flash("Document generation")
      redirect_to capital_commitment_url(@capital_commitment)
    else
      redirect_to request.referer, alert: "Please provide valid start and end dates"
    end
  end

  # GET /capital_commitments/1/statement.json — one folio's calls, payments, distributions and ledger
  # totals (funds-json-api-hardening ⑦ H9; set_capital_commitment authorises statement?)
  def statement
    @statement = CommitmentStatement.call(@capital_commitment)
    render :statement, formats: [:json]
  end

  # GET /capital_commitments/new
  # Opened from a fund, the form is for that fund. Opened from a stakeholder's Commitments tab there is
  # no fund: the form starts on the first fund the user may create a commitment in, and its Fund select
  # switches to another (reloading this page with it: fund closes, unit types and currency come from it).
  def new
    @capital_commitment = CapitalCommitment.new(capital_commitment_params)
    if @capital_commitment.fund.nil?
      @capital_commitment.entity_id = current_user.entity_id
      authorize @capital_commitment, :new_without_fund?
      @capital_commitment.fund = policy(@capital_commitment).creatable_funds.first
    end

    fund = @capital_commitment.fund
    @capital_commitment.entity_id = fund.entity_id
    @bread_crumbs = { Funds: funds_path, "#{fund.name}": fund_path(fund), New: nil }
    authorize @capital_commitment
    setup_custom_fields(@capital_commitment)
  end

  # GET /capital_commitments/1/edit
  def edit
    @bread_crumbs[:Edit] = nil
    setup_custom_fields(@capital_commitment)
  end

  # POST /capital_commitments or /capital_commitments.json
  def create
    @capital_commitment = CapitalCommitment.new(capital_commitment_params)
    # The fund-less form has only the Fund select to submit, but don't raise if it is submitted anyway
    if @capital_commitment.fund.nil?
      @capital_commitment.entity_id = current_user.entity_id
      authorize @capital_commitment, :new_without_fund?
      return redirect_to new_capital_commitment_path(capital_commitment: capital_commitment_params.slice(:investor_id, :form_type_id)), alert: "Select a fund for the commitment."
    end

    @capital_commitment.entity_id = @capital_commitment.fund.entity_id
    authorize @capital_commitment
    setup_doc_user(@capital_commitment)

    respond_to do |format|
      if CapitalCommitmentCreate.call(capital_commitment: @capital_commitment).success?
        notice = "Capital commitment was successfully created."
        # Question 6 (docs/user_guides/capital_call_actions_and_notifications_matrix.md): the
        # proactive "nobody is subscribed to Capital Call notifications" check, run through the
        # rule engine (CapitalCommitmentRuleContextProvider) so it's admin-configurable and shares
        # its definition with the Approve-time check. Evaluated after save because the check
        # depends on the fund access rights that give_access_rights grants.
        warnings = ValidationRuleEvaluator.call(record: @capital_commitment, entity: current_user.entity).select(&:warning?)
        notice += " Warning: #{warnings.map(&:message).join(' ')}" if warnings.any?
        format.html { redirect_to capital_commitment_url(@capital_commitment), notice: notice }
        format.json { render :show, status: :created, location: @capital_commitment }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @capital_commitment.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /capital_commitments/1 or /capital_commitments/1.json
  def update
    @capital_commitment.assign_attributes(capital_commitment_params)
    setup_doc_user(@capital_commitment)

    respond_to do |format|
      if CapitalCommitmentUpdate.call(capital_commitment: @capital_commitment).success?
        format.html { redirect_to capital_commitment_url(@capital_commitment), notice: "Capital commitment was successfully updated." }
        format.json { render :show, status: :ok, location: @capital_commitment }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @capital_commitment.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /capital_commitments/1 or /capital_commitments/1.json
  def destroy
    respond_to do |format|
      if @capital_commitment.destroy
        format.html { redirect_to fund_path(@capital_commitment.fund), notice: "Capital commitment was successfully destroyed." }
        format.json { head :no_content }
      else
        format.html { redirect_to capital_commitment_url(@capital_commitment), alert: @capital_commitment.errors.full_messages.join(", ") }
        format.json { render json: @capital_commitment.errors, status: :unprocessable_entity }
      end
    end
  end

  private

  # The entity comes from the commitment, never from params
  def investor_statement_blockers
    statement_request = InvestorStatementRequest.new(entity_id: @capital_commitment.entity_id,
                                                     start_date: Date.local_parse(params[:start_date]),
                                                     end_date: Date.local_parse(params[:end_date]))
    ValidationRuleEvaluator.call(record: statement_request, entity: statement_request.entity).select(&:blocker?)
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_capital_commitment
    @capital_commitment = CapitalCommitment.find(params[:id])
    authorize @capital_commitment
    @bread_crumbs = { Funds: funds_path,
                      "#{@capital_commitment.fund.name}": fund_path(@capital_commitment.fund),
                      "#{@capital_commitment}": capital_commitment_path(@capital_commitment) }
  end

  # Only allow a list of trusted parameters through.
  def capital_commitment_params
    params.require(:capital_commitment).permit(:feeder_fund_id, :entity_id, :investor_id, :fund_id, :orig_folio_committed_amount, :notes, :folio_id, :investor_signatory_id, :investor_kyc_id, :onboarding_completed, :form_type_id, :unit_type, :fund_close, :virtual_bank_account, :folio_currency, :is_feeder_fund, :folio_committed_amount, :esign_emails, :commitment_date, documents_attributes: Document::NESTED_ATTRIBUTES, properties: {})
  end
end
