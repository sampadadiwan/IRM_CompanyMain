class CapitalRemittancesController < ApplicationController
  before_action :set_capital_remittance, only: %i[show actions_menu documents_tab edit update destroy verify generate_docs allocate_units send_notification preview]

  # GET /capital_remittances or /capital_remittances.json
  def index
    fetch_rows
    # Totals for the stats cards above the list (nil where the list has none)
    @stats_scope, @stats_fund = stats_scope_and_fund(CapitalRemittance, @capital_remittances)
    # Newest first, id breaking ties, so no row moves between pages. After the user's own sort it only settles ties.
    # irm-rs sorts this list the same way.
    @capital_remittances = @capital_remittances.order(remittance_date: :desc, id: :desc)
    @pagy, @capital_remittances = pagy(@capital_remittances, limit: params[:per_page]) if params[:all].blank?

    respond_to do |format|
      format.html
      format.xlsx
      format.json
    end
  end

  def fetch_rows
    result = CapitalRemittanceList.call(current_user, params) { |relation| policy_scope(relation) }
    @q = result.q
    @capital_remittances = result.capital_remittances
    @capital_call = result.capital_call
    @capital_commitment = result.capital_commitment

    @capital_remittances
  end

  # Renders a fresh copy of the bulk-verify modal into the shared "remote_modal" turbo
  # frame, so reopening it after a previous verify always reflects the current
  # unverified/collected-amount state instead of whatever was baked into the page
  # at the last full load.
  def bulk_verify_modal
    @capital_call = CapitalCall.find(params[:capital_call_id])
    authorize @capital_call, :update?

    render layout: false
  end

  def allocate_units
    fund_unit, msg = DefaultUnitAllocationEngine.new.allocate_remittance(@capital_remittance, @capital_remittance.capital_call.name)
    if fund_unit&.persisted?
      redirect_to capital_remittance_path(@capital_remittance), notice: "Fund units successfully created for remittance."
    else
      redirect_to capital_remittance_path(@capital_remittance), alert: "Failed to create fund units for remittance. #{msg.join(', ')}"
    end
  end

  # GET /capital_remittances/1 or /capital_remittances/1.json
  def show; end

  # The show page's Actions menu items, fetched by a lazy frame only when the menu is opened, so the
  # page itself skips the checks behind them (why Send Call Notification is greyed out, the Verify message)
  def actions_menu
    render_lazy_frame_or_redirect
  end

  # The show page's Documents tab, fetched by a lazy frame only when the tab is opened (capital_remittances/_details)
  def documents_tab
    render_lazy_frame_or_redirect(tab: "docs-tab")
  end

  def generate_docs
    CapitalRemittanceDocJob.perform_later(@capital_remittance.capital_call_id, @capital_remittance.id, current_user.id)
    job_started_flash("Document generation")
    redirect_to capital_remittance_path(@capital_remittance)
  end

  def send_notification
    reasons = @capital_remittance.notification_blocked_reasons
    if reasons.any?
      redirect_to capital_remittance_path(@capital_remittance), alert: "Notification cannot be sent: #{reasons.join(', ')}."
    else
      reminder = @capital_remittance.notification_sent
      @capital_remittance.send_notification(reminder:)
      # Real-time journey progress (no-op without a journey). Worked examples J2.2 — openspec/changes/archive/2026-10-02-capital-call-journey/design.md#worked-examples
      @capital_remittance.capital_call.journey_progress!(actor: current_user)
      redirect_to capital_remittance_path(@capital_remittance), notice: "Sent notification."
    end
  end

  # GET /capital_remittances/new
  def new
    @capital_remittance = CapitalRemittance.new(capital_remittance_params)
    @capital_remittance.entity_id = @capital_remittance.capital_call.entity_id
    @capital_remittance.fund_id = @capital_remittance.capital_call.fund_id

    @capital_remittance.call_amount = @capital_remittance.due_amount
    @bread_crumbs = { Funds: funds_path,
                      "#{@capital_remittance.fund.name}": fund_path(@capital_remittance.fund),
                      "#{@capital_remittance.capital_call}": capital_call_path(@capital_remittance.capital_call),
                      New: nil }
    authorize @capital_remittance
    setup_custom_fields(@capital_remittance)
  end

  # GET /capital_remittances/1/edit
  def edit
    @bread_crumbs[:Edit] = nil
    @capital_remittance.status = params[:status] if params[:status]
    @capital_remittance.collected_amount_cents = @capital_remittance.call_amount_cents if @capital_remittance.status == "Paid" && @capital_remittance.collected_amount_cents.zero?

    setup_custom_fields(@capital_remittance)
  end

  # POST /capital_remittances or /capital_remittances.json
  def create
    @capital_remittance = CapitalRemittance.new(capital_remittance_params)
    authorize @capital_remittance
    respond_to do |format|
      if CapitalRemittanceCreate.call(capital_remittance: @capital_remittance).success?
        format.html { redirect_to capital_remittance_url(@capital_remittance), notice: "Capital remittance was successfully created." }
        format.json { render :show, status: :created, location: @capital_remittance }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @capital_remittance.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /capital_remittances/1 or /capital_remittances/1.json
  def update
    @capital_remittance.assign_attributes(capital_remittance_params)
    respond_to do |format|
      if CapitalRemittanceUpdate.call(capital_remittance: @capital_remittance).success?
        notice = "Capital remittance was successfully updated."
        # H22 (M13) — the change withdrew the call's approval (maker–checker on): say so
        notice += " #{MakerCheckerNotices.withdrawn_sentence}" if @capital_remittance.capital_call.approval_withdrawn?
        format.html { redirect_to capital_remittance_url(@capital_remittance), notice: }
        format.json { render :show, status: :ok, location: @capital_remittance }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @capital_remittance.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /capital_remittances/1 or /capital_remittances/1.json
  def destroy
    units_allocated_remittances_payments = []
    @capital_remittance.capital_remittance_payments.each do |payment|
      units_allocated_remittances_payments << payment if payment.units_already_allocated?
    end
    if units_allocated_remittances_payments.any?
      links_html = units_allocated_remittances_payments.map do |payment|
        ActionController::Base.helpers.link_to(payment.to_s, capital_remittance_payment_path(payment), class: 'mb-1 badge  bg-primary-subtle text-primary', target: '_blank', rel: 'noopener')
      end.join(", ")

      respond_to do |format|
        format.html { redirect_to capital_remittance_path(@capital_remittance), alert: "Cannot delete this remittance as units have already been allocated for payments #{links_html}.<br> Please adjust the units before deleting the remittance." }
        # X13: an API caller gets a 422 in the record-errors form, with plain payment names (no HTML links)
        format.json do
          names = units_allocated_remittances_payments.join(", ")
          render json: { base: ["Cannot delete this remittance as units have already been allocated for payments #{names}. Please adjust the units before deleting the remittance."] },
                 status: :unprocessable_entity
        end
      end
    else
      # BlocksDestroyWithFundUnits still refuses when units exist that the payment check above misses
      respond_to do |format|
        if @capital_remittance.destroy
          notice = "Capital remittance was successfully destroyed."
          # E48 (M13) — deleting it withdrew the call's approval (maker–checker on): say so
          notice += " #{MakerCheckerNotices.withdrawn_sentence}" if @capital_remittance.capital_call.approval_withdrawn?
          format.html { redirect_to capital_remittances_url, notice: }
          format.json { head :no_content }
        else
          format.html { redirect_to capital_remittance_url(@capital_remittance), alert: @capital_remittance.errors.full_messages.join(", ") }
          format.json { render json: @capital_remittance.errors, status: :unprocessable_entity }
        end
      end
    end
  end

  def verify
    result = CapitalRemittanceVerify.call(capital_remittance: @capital_remittance)
    default_columns_map = if current_user.curr_role == "investor"
                            CapitalRemittance::INVESTOR_STANDARD_COLUMNS
                          elsif params[:for_commitment].present?
                            CapitalRemittance::FOR_COMMITMENT_COLUMNS
                          else
                            CapitalRemittance::STANDARD_COLUMNS
                          end

    @capital_remittance = @capital_remittance.decorate
    @ransack_table_header = RansackTableHeader.new(CapitalRemittance, default_columns_map: default_columns_map, current_user: current_user, records: [@capital_remittance], q: nil, turbo_frame: nil)
    notice = result.success? ? "Successfully verified." : "Failed to verify. #{@capital_remittance.errors}"
    respond_to do |format|
      format.html { redirect_back_or_to capital_call_url(@capital_remittance.capital_call, tab: "remittances-tab"), notice: }
      format.json { render :show, status: :ok, location: @capital_remittance }
      format.turbo_stream { render :verify }
    end
  end

  private

  # The rows the stats cards above the list total, and the fund (for its currency) - or nil where the
  # list has no cards. `list` is the list's own filtered relation before pagination, so the cards cover
  # exactly the rows the grid shows across all its pages, and follow its search and filters.
  # Cards are shown on:
  #   - LP fund page: an investor-role user, fund_id of a fund their entity doesn't own
  #   - Commitment page / LP statement: capital_commitment_id (fund team or LP)
  # Both keep the rows to one LP or one folio, so totalling them stays small.
  # The cards total the columns this user's grid shows: the investor grid's verified-basis columns for
  # the investor role, the fund team's recorded-basis columns otherwise (see the _grid_stats partial).
  def stats_scope_and_fund(klass, list)
    fund = if params[:capital_commitment_id].present?
             CapitalCommitment.find_by(id: params[:capital_commitment_id])&.fund
           elsif current_user.curr_role == "investor" && params[:fund_id].present?
             Fund.find_by(id: params[:fund_id])&.then { |f| f if f.entity_id != current_user.entity_id }
           end
    return unless fund

    [deduped(klass, list), fund]
  end

  # The investor scope joins access rights, so a row can repeat - dedup by id before summing
  def deduped(klass, scope)
    klass.where(id: scope.select(:id))
  end

  # A lazy frame's request renders the frame. Anything else (a link opened in a new tab, a Download
  # whose back_to is this URL) goes to the remittance page itself, on the given tab
  def render_lazy_frame_or_redirect(tab: nil)
    turbo_frame_request? ? render : redirect_to(capital_remittance_path(@capital_remittance, tab:))
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_capital_remittance
    @capital_remittance = CapitalRemittance.find(params[:id])
    authorize @capital_remittance
    @bread_crumbs = { Funds: funds_path,
                      "#{@capital_remittance.fund.name}": fund_path(@capital_remittance.fund),
                      "#{@capital_remittance.capital_call}": capital_call_path(@capital_remittance.capital_call),
                      "#{@capital_remittance}": capital_remittance_path(@capital_remittance) }
  end

  # Only allow a list of trusted parameters through.
  def capital_remittance_params
    params.require(:capital_remittance).permit(:entity_id, :fund_id, :capital_call_id, :investor_id, :status, :call_amount, :notes, :remittance_date, :verified, :notification_sent, :form_type_id, documents_attributes: Document::NESTED_ATTRIBUTES, properties: {})
  end
end
