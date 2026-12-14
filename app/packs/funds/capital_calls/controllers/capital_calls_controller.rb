class CapitalCallsController < ApplicationController
  include HasWorkflowable
  include WithJourneyPanel # show's journey evaluation and the journey action
  include ActionView::Helpers::TextHelper # pluralize, for the bulk-confirm flash

  before_action :set_capital_call, only: %i[show journey workflow_tab stats reconciliation allocation edit update destroy reminder approve unapprove request_approval notify generate_docs allocate_units recompute_fees generate_remittances
                                            confirm_reconciliation_deposit reassign_reconciliation_deposit undo_reconciliation_deposit
                                            confirm_all_exact_reconciliation_deposits bank_feed_deposit]
  before_action :set_workflowable, only: [:show] # runs after set_capital_call so @capital_call is available
  helper_method :reconciliation_agent_for # show.html.erb's Actions menu, run modal and Reconciliation tab

  # GET /capital_calls or /capital_calls.json
  def index
    # The list's rows — the same rows a bulk action on this list acts on (fetch_rows, P12)
    @capital_calls = fetch_rows.includes(:fund)
    @capital_calls = @capital_calls.order(:call_date) if params[:order].blank?
    @fund = Fund.find(params[:fund_id]) if params[:fund_id].present?
    # Stats cards on the fund's Calls tab: every row the grid covers, across its pages (before pagy).
    # Dedup by id - the policy scope can join access rights and repeat a row
    @stats_scope = CapitalCall.where(id: @capital_calls.select(:id)) if @fund && request.format.html?

    @pagy, @capital_calls = pagy(@capital_calls, limit: params[:per_page] || 10) if params[:all].blank?

    respond_to do |format|
      format.xlsx
      format.html { render :index }
      format.json
    end
  end

  def recompute_fees
    CapitalRemittancesRecomputeFeesJob.perform_later(@capital_call.id, current_user.id)
    redirect_to capital_call_path(@capital_call), notice: "Recompute Call job started."
  end

  # PATCH /capital_calls/1/generate_remittances — Actions › Generate Remittances (and journey step 1's
  # button): creates the remittances still missing on a generated call, in the background on the serial
  # queue. CapitalCallJob skips commitments that already have one, so a second click creates nothing (E17).
  # Authorised by generate_remittances? in set_capital_call (X7 upload call, X13 view-only, X15 other firm).
  # openspec/changes/capital-call-journey-fixes/business-rules.md
  def generate_remittances
    CapitalCallJob.perform_later(@capital_call.id, "Generate", current_user.id)
    redirect_to capital_call_path(@capital_call), notice: "Generating remittances. You'll be notified when it finishes."
  end

  # GET /capital_calls/1 or /capital_calls/1.json
  # Evaluates the call's journey on every view so the step bar is always current (WithJourneyPanel).
  # Worked examples H3, J2 — openspec/changes/archive/2026-10-02-capital-call-journey/design.md#worked-examples
  def show
    # Evergreen settlement records open on the evergreen settlement page (open-ended-funds B3)
    return redirect_to(evergreen_settlement_path(@capital_call.fund_id, @capital_call.id, kind: "subscription")) if request.format.html? && @capital_call.fund.evergreen? && DealingDate.exists?(subscription_call_id: @capital_call.id)

    @journey = evaluate_journey(@capital_call)
  end

  # GET /capital_calls/:id/journey — just the journey panel, for the frame a real-time update inserts
  # Worked examples J2.2 — openspec/changes/archive/2026-10-02-capital-call-journey/design.md#worked-examples
  def journey
    render_journey_panel(@capital_call)
  end

  # The Workflow tab's contents, fetched by the tab's lazy frame only when the tab is opened (capital_calls/_details)
  def workflow_tab; end

  # GET /capital_calls/:id/stats — just the stats cards frame, fetched by the reload_frame broadcast
  # CapitalRemittancesCountersJob sends once the call's totals are fixed (CapitalCall#broadcast_stats_change)
  def stats
    render partial: "capital_calls/stats_frame", locals: { capital_call: @capital_call }
  end

  # GET /capital_calls/:id/reconciliation — just the Reconciliation tab's results frame, fetched by the
  # reload_frame broadcast RemittanceReconciliationAgent sends when a run ends
  # (CapitalCall#broadcast_reconciliation_change), so the results appear without a manual refresh
  def reconciliation
    # The same agent lookup the show page uses for the tab itself
    agent = reconciliation_agent_for(@capital_call)
    # No usable agent (entity flag off, agent disabled): the tab is not on this viewer's page either
    return head(:not_found) unless agent

    render partial: "capital_calls/reconciliation_frame", locals: { capital_call: @capital_call, reconciliation_agent: agent }
  end

  # GET /capital_calls/:id/bank_feed_deposit?deposit_id= — plaid-bank-feed (E44, E45, S6): where a bank feed row came
  # from — the deposit as Plaid sent it — in the Reconciliation tab's popup. A feed row's "row" is the deposit's id.
  def bank_feed_deposit
    # 1. The same agent rule as the tab: no usable agent, no results to explain
    return head(:not_found) unless reconciliation_agent_for(@capital_call)

    # 2. S6 — only a deposit of this call's fund, however the id was got
    @deposit = BankFeedDeposit.find_by(id: params[:deposit_id], fund_id: @capital_call.fund_id)
    return head(:not_found) unless @deposit

    # 3. Its feed as the funds pack sees it (label; none once disconnected)
    @feed = BankFeedReconcile.feeds_for(@capital_call.fund).find { |feed| feed.connection_id == @deposit.integration_connection_id }
  end

  # GET /capital_calls/allocation_preview?fund_id=… — the live allocation on the new-call form (step 3).
  # Read-only: builds an unsaved call from the step's fields and renders the plan in its frame.
  # openspec/changes/capital-call-excluded-investors design ① (D12). Worked examples H10, X5; refused X6, X7
  def allocation_preview
    fund = policy_scope(Fund).find(params[:fund_id])
    # The fund first: amount_to_be_called is monetized in the fund's currency
    @capital_call = CapitalCall.new(fund:, entity_id: fund.entity_id)
    @capital_call.assign_attributes(allocation_preview_params)
    authorize @capital_call
    @capital_call.valid?
    # Only the exclusion rules belong in the preview; the rest of the form has its own messages on save
    errors = @capital_call.errors.select { |e| e.attribute == :excluded_investors || e.type == :no_participants }.map(&:full_message)
    plan = nil
    begin
      plan = CapitalCallAllocation.call(@capital_call) if errors.empty? && @capital_call.call_basis != "Upload"
    rescue FxRateResolver::MissingRate => e
      errors = [e.message]
    end
    render partial: "capital_calls/allocation_preview", locals: { capital_call: @capital_call, plan:, errors: }
  end

  # GET /capital_calls/:id/allocation — the Allocation tab: the stored breakdown for every investor.
  # All rows in one pluck (seven narrow columns), so the table's DataTables search, sort and paging
  # cover the whole call, excluded investors included. design ⑦. Worked examples H11, E21; refused X8
  def allocation
    rows = @capital_call.capital_remittances.order(computed_amount_cents: :desc, id: :asc)
                        .pluck(:investor_name, :folio_id, :folio_committed_amount_cents, :computed_amount_cents,
                               :percentage, :allocation_breakdown, :id)
    render partial: "capital_calls/allocation_tab", locals: { capital_call: @capital_call, rows: }
  end

  def generate_docs
    # custom field value can be kyc or folio
    CapitalRemittanceDocJob.perform_later(@capital_call.id, nil, current_user.id)
    job_started_flash("Document generation", detail: "Each remittance will have its customised document attached.")
    redirect_to capital_call_path(@capital_call)
  end

  def allocate_units
    FundUnitsJob.perform_later(@capital_call.id, "CapitalCall", @capital_call.name, current_user.id)
    # G18: a bearer-token caller gets 202 JSON (read units_job_finished_at to see it finish); the website keeps its redirect
    return render(json: { id: @capital_call.id, status: "queued" }, status: :accepted) if api_request?

    job_started_flash("Allocation")
    redirect_to capital_call_path(@capital_call)
  end

  # GET /capital_calls/new
  def new
    @capital_call = CapitalCall.new(capital_call_params)
    @capital_call.entity_id = @capital_call.fund.entity_id
    @capital_call.due_date = Time.zone.today + 2.weeks
    @capital_call.call_date = Time.zone.today
    @bread_crumbs = { Funds: funds_path, "#{@capital_call.fund.name}": fund_path(@capital_call.fund), New: nil }
    authorize @capital_call
    setup_custom_fields(@capital_call)
  end

  # GET /capital_calls/1/edit
  def edit
    @bread_crumbs[:Edit] = nil
    setup_custom_fields(@capital_call)
  end

  # POST /capital_calls or /capital_calls.json
  def create
    @capital_call = CapitalCall.new(capital_call_params)
    authorize @capital_call

    respond_to do |format|
      if CapitalCallCreate.call(capital_call: @capital_call).success?
        format.html { redirect_to capital_call_url(@capital_call), notice: "Capital call was successfully created." }
        format.json { render :show, status: :created, location: @capital_call }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @capital_call.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /capital_calls/1 or /capital_calls/1.json
  def update
    # E18 — exclusions and the shortfall switch are fixed when the call is created (also attr_readonly)
    permitted = capital_call_params
    # EV1 — only CapHive support may change the notes of, or delete, a stored formula fee (CapitalCallPolicy). Asked
    # before assigning, so a refused request changes nothing and fails with the reason instead of being dropped.
    formula_fees_ok = policy(@capital_call).change_formula_fees?(permitted[:call_fees_attributes] || [])
    @capital_call.assign_attributes(permitted.except(:excluded_commitment_ids, :cover_shortfall))
    @capital_call.errors.add(:base, CapitalCallPolicy::FORMULA_FEE_REFUSED) unless formula_fees_ok
    respond_to do |format|
      if formula_fees_ok && CapitalCallUpdate.call(capital_call: @capital_call, current_user:).success?
        notice = "Capital call was successfully updated."
        # H21 (M13) — the change withdrew the call's approval (maker–checker on): say so, and what happens next
        notice += " #{MakerCheckerNotices.withdrawn_sentence}" if @capital_call.approval_withdrawn?
        format.html { redirect_to capital_call_url(@capital_call), notice: }
        format.json { render :show, status: :ok, location: @capital_call }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @capital_call.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /capital_calls/1 or /capital_calls/1.json
  def destroy
    respond_to do |format|
      if @capital_call.destroy
        format.html { redirect_to fund_url(id: @capital_call.fund_id, tab: "capital-calls-tab"), notice: "Capital call was successfully destroyed." }
        format.json { head :no_content }
      else
        format.html { redirect_to capital_call_url(@capital_call), alert: @capital_call.errors.full_messages.join(", ") }
        format.json { render json: @capital_call.errors, status: :unprocessable_entity }
      end
    end
  end

  # Rule messages can name many investors (and entity-defined rules can say anything), but the flash
  # lives in the 4KB cookie session. Past the limit the redirect raises CookieOverflow — a 500 on a
  # call that was already approved. The user saw the full messages in the review modal before confirming.
  # H1 short messages pass unchanged; H2/X1 long warnings, X2 entity wording, X3 escalated blocker are cut.
  APPROVE_FLASH_LIMIT = 500

  def approve
    # Rules, then CapitalCallApprove — the same service the bulk approve uses (P12). Blockers prevent
    # approval entirely; warnings are surfaced in the success notice.
    result = CapitalCallApproval.call(capital_call: @capital_call, user: current_user)
    if result.blocked?
      # X3 — an entity-escalated blocker can name every investor
      redirect_to capital_call_url(@capital_call), alert: result.errors.to_s.truncate(APPROVE_FLASH_LIMIT)
      return
    end

    warnings = result.warnings
    respond_to do |format|
      if result.success?
        notice = "Capital call was successfully approved."
        notice += " Warning: #{warnings.map(&:message).join(' ')}" if warnings.any?
        format.html { redirect_to capital_call_url(@capital_call), notice: notice.truncate(APPROVE_FLASH_LIMIT) }
        format.json { render :show, status: :created, location: @capital_call }
      else
        format.html { redirect_to capital_call_url(@capital_call), alert: "Call not approved: #{result[:errors]}".truncate(APPROVE_FLASH_LIMIT) }
        format.json { render json: @capital_call.errors, status: :unprocessable_entity }
      end
    end
  end

  # POST /capital_calls/:id/request_approval — M13 (OWASP 2026-11) design card ⑥ / ⑦. Authorized by
  # set_capital_call (request_approval?: maker–checker on, unapproved, the user can edit it but can't approve it).
  # Emails + bell-alerts every checker, at most once an hour; the flash says who was asked, or why nobody was.
  # Worked examples H18, E34, E35 — openspec/changes/archive/2026-11-10-capital-call-distribution-maker-checker/business-rules.md
  def request_approval
    # The real person behind the request (CapHive support when acting as a user, D9)
    result = MakerCheckerNotices.request(@capital_call, Current.user || current_user)
    kind, message = MakerCheckerNotices.request_flash(result, @capital_call)
    respond_to do |format|
      format.html { redirect_to capital_call_url(@capital_call), kind => message }
      format.json do
        if result.sent?
          render json: { status: "sent", recipients: result.recipients.map(&:id) }
        else
          render json: { error: message }, status: :unprocessable_entity
        end
      end
    end
  end

  def unapprove
    result = CapitalCallUnapprove.call(capital_call: @capital_call)
    respond_to do |format|
      if result.success?
        format.html { redirect_to capital_call_url(@capital_call), notice: "Capital call was reverted to unapproved." }
        format.json { render :show, status: :ok, location: @capital_call }
      else
        format.html { redirect_to capital_call_url(@capital_call), alert: "Call not unapproved: #{result[:errors]}" }
        format.json { render json: @capital_call.errors, status: :unprocessable_entity }
      end
    end
  end

  def reminder
    # reminder_capital_call runs in this request, so a size-blocked run is known before the
    # redirect. Reporting "Reminder sent" and leaving the operator to discover otherwise by
    # email is the failure this replaces.
    blocked = @capital_call.reminder_capital_call(current_user.id)
    # headline, not the full message: this goes into a cookie-backed flash.
    return redirect_to capital_call_url(@capital_call), alert: blocked.headline if blocked.present?

    redirect_to capital_call_url(@capital_call), notice: "Reminder sent for capital call."
  end

  def notify
    # current_user so a send stopped by the attachment size preflight raises an in-app alert for
    # whoever pressed this, not only an email. The work itself is queued, so the verdict arrives
    # as a UserAlert broadcast rather than a flash.
    @capital_call.send_notification(current_user.id)
    job_started_flash("Sending notifications")
    redirect_to capital_call_url(@capital_call)
  end

  # Manually confirms a Probable/Needs review deposit from a RemittanceReconciliationAgent
  # report against the identity it already matched — creates the payment via the same
  # RemittanceDepositPaymentApplier the agent's own auto-apply step uses.
  def confirm_reconciliation_deposit
    report, deposit, idx = find_reconciliation_deposit
    return unless deposit

    remittance = @capital_call.capital_remittances.find_by(id: deposit["matched_remittance_id"])
    return redirect_to_reconciliation(alert: "No matched remittance to confirm — use Reassign instead") unless remittance

    outcome = RemittanceDepositPaymentApplier.call(deposit: deposit, capital_remittance: remittance, fund: @capital_call.fund)
    save_reconciliation_outcome(report, idx, outcome)
    redirect_to_reconciliation(notice: reconciliation_outcome_message(outcome))
  end

  # Manually assigns a No-match (or misidentified) deposit to a CapitalRemittance by Folio No
  # or Virtual Bank Account, the same two lookup fields ImportCapitalRemittancePayment accepts,
  # then applies it the same way confirm_reconciliation_deposit does.
  def reassign_reconciliation_deposit
    report, deposit, idx = find_reconciliation_deposit
    return unless deposit

    fund = @capital_call.fund
    # The panel sends one `lookup` value (a Folio No or a Virtual Bank Account); the explicit
    # folio_id / virtual_bank_account params are still accepted for API-style callers.
    lookup = params[:lookup].to_s.strip.presence
    folio_id = params[:folio_id].presence || lookup
    virtual_bank_account = params[:virtual_bank_account].presence || lookup
    return redirect_to_reconciliation(alert: "Enter a Folio No or Virtual Bank Account to reassign") if folio_id.blank? && virtual_bank_account.blank?

    commitment = fund.capital_commitments.where(folio_id: folio_id).first if folio_id
    commitment ||= fund.capital_commitments.where(virtual_bank_account: virtual_bank_account).first if virtual_bank_account
    return redirect_to_reconciliation(alert: "No commitment found for Folio No / Virtual Bank Account \"#{lookup || folio_id || virtual_bank_account}\"") unless commitment

    remittance = @capital_call.capital_remittances.find_by(capital_commitment: commitment)
    return redirect_to_reconciliation(alert: "No remittance for folio #{commitment.folio_id} under this call — generate remittances first") unless remittance

    outcome = RemittanceDepositPaymentApplier.call(deposit: deposit, capital_remittance: remittance, fund: fund)
    # Only record the new match when a payment actually exists for it (created just now, or
    # already existed) — on :error (e.g. "deposit has no amount"), leave matched_remittance_id
    # etc. untouched rather than recording a match that has no payment behind it.
    unless outcome[:status] == :error
      deposit["matched_remittance_id"] = remittance.id
      deposit["matched_commitment_id"] = remittance.capital_commitment_id
      deposit["matched_investor_name"] = remittance.investor_name
      deposit["identity_via"] = "manual_reassign"
    end
    save_reconciliation_outcome(report, idx, outcome)
    redirect_to_reconciliation(notice: reconciliation_outcome_message(outcome))
  end

  # Records a payment for every Exact-tier deposit on the report that has no payment outcome
  # yet — the bulk form of confirm_reconciliation_deposit, through the same applier, one
  # report save at the end. Rows in any other tier, and Exact rows already recorded (here or
  # on another call), are left exactly as they are.
  def confirm_all_exact_reconciliation_deposits
    report = SupportAgentReport.find_by(id: params[:report_id], owner: @capital_call)
    return redirect_to_reconciliation(alert: "Reconciliation report not found") unless report

    deposits = report.json_fields["deposits"] || []
    counts = Hash.new(0)
    errors = []
    # Only Exact deposits with a match and no payment yet are applied here
    pending = deposits.select { |d| d["tier"] == "exact" && d["payment_status"].blank? && d["matched_remittance_id"].present? }
    # Load every matched remittance in one query instead of one find_by per deposit
    remittances = RemittanceDepositPaymentApplier.remittances_by_id(@capital_call, pending)
    pending.each do |deposit|
      remittance = remittances[deposit["matched_remittance_id"].to_s]
      outcome = if remittance
                  RemittanceDepositPaymentApplier.call(deposit: deposit, capital_remittance: remittance, fund: @capital_call.fund)
                else
                  { status: :error, error: "matched remittance no longer exists" }
                end
      apply_outcome_to_deposit(deposit, outcome)
      counts[outcome[:status]] += 1
      errors << "#{deposit['matched_investor_name']}: #{outcome[:error]}" if outcome[:status] == :error
    end

    report.json_fields = report.json_fields.merge("deposits" => deposits)
    report.json_fields_will_change! # MySQL doesn't auto-detect JSON field changes
    report.save!

    summary = ["#{pluralize(counts[:created], 'payment')} recorded."]
    summary << "#{counts[:already_recorded]} already recorded." if counts[:already_recorded].positive?
    summary << "#{counts[:recorded_elsewhere]} skipped (recorded on another call)." if counts[:recorded_elsewhere].positive?
    if counts[:error].positive?
      redirect_to_reconciliation(alert: "#{summary.join(' ')} #{counts[:error]} failed: #{errors.join('; ')}")
    else
      redirect_to_reconciliation(notice: summary.join(" "))
    end
  end

  # Reverses a payment recorded from a reconciliation deposit (auto-applied Exact, or a manual
  # Confirm/Reassign) and clears the deposit's payment fields on the report so the row returns
  # to its review section instead of lingering under "Payments recorded" with a dead link.
  # Scoped so only a payment on one of THIS call's remittances can be undone here, and goes
  # through CapitalRemittancePaymentDestroy so check_units_before_deletion still applies —
  # a payment with units already allocated against it is refused with the model's own message.
  def undo_reconciliation_deposit
    report, deposit, idx = find_reconciliation_deposit
    return unless deposit

    payment = CapitalRemittancePayment.joins(:capital_remittance)
                                      .where(capital_remittances: { capital_call_id: @capital_call.id })
                                      .find_by(id: deposit["payment_id"])
    unless payment
      # Already gone (deleted from the remittance page, say) — just clear the stale pointer.
      save_reconciliation_undo(report, idx)
      return redirect_to_reconciliation(notice: "That payment no longer exists — the deposit is back in its review section.")
    end

    result = CapitalRemittancePaymentDestroy.wtf?(capital_remittance_payment: payment)
    if result.success?
      save_reconciliation_undo(report, idx)
      redirect_to_reconciliation(notice: "Payment removed. The deposit is back in its review section.")
    else
      redirect_to_reconciliation(alert: "Could not undo: #{payment.errors.full_messages.join(', ')}")
    end
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_capital_call
    @capital_call = CapitalCall.find(params[:id])
    authorize @capital_call
    @bread_crumbs = { Funds: funds_path, "#{@capital_call.fund.name}": fund_path(@capital_call.fund),
                      "#{@capital_call}": capital_call_path(@capital_call) }
  end

  # Looks up the report + deposit a confirm/reassign request refers to, scoped to
  # @capital_call so a report_id/deposit_index for a different call can never be used here.
  # Returns [report, deposit, index] — deposit is nil (with the redirect already issued) if
  # anything doesn't resolve, so callers can just `return unless deposit`.
  def find_reconciliation_deposit
    report = SupportAgentReport.find_by(id: params[:report_id], owner: @capital_call)
    unless report
      redirect_to_reconciliation(alert: "Reconciliation report not found")
      return [nil, nil, nil]
    end

    unless params[:deposit_index].present? && params[:deposit_index].match?(/\A\d+\z/)
      redirect_to_reconciliation(alert: "Deposit not found in this report")
      return [nil, nil, nil]
    end

    idx = params[:deposit_index].to_i
    deposit = (report.json_fields["deposits"] || [])[idx]
    redirect_to_reconciliation(alert: "Deposit not found in this report") unless deposit

    [report, deposit, idx]
  end

  # Writes one applier outcome onto a deposit entry (in memory). payment_id only for a payment
  # under THIS call — a :recorded_elsewhere payment belongs to another call's remittance, and
  # a present payment_id is what makes the panel offer Undo.
  def apply_outcome_to_deposit(deposit, outcome)
    deposit["payment_id"] = outcome[:payment_id] if outcome[:payment_id] && outcome[:status] != :recorded_elsewhere
    deposit["reference_no"] = outcome[:reference_no] if outcome[:reference_no]
    deposit["payment_status"] = outcome[:status].to_s
    deposit["payment_error"] = outcome[:error] if outcome[:error]
  end

  # Persists the outcome of applying one deposit back onto the report's json_fields, in place.
  def save_reconciliation_outcome(report, idx, outcome)
    deposits = report.json_fields["deposits"]
    apply_outcome_to_deposit(deposits[idx], outcome)
    report.json_fields = report.json_fields.merge("deposits" => deposits)
    report.json_fields_will_change! # MySQL doesn't auto-detect JSON field changes
    report.save!
  end

  # Drops every payment-related key from one deposit entry after an Undo, so the panel's
  # "payment_id present" test puts the row back under Ready to confirm / Needs review / No match.
  def save_reconciliation_undo(report, idx)
    deposits = report.json_fields["deposits"]
    deposits[idx] = deposits[idx].except("payment_id", "reference_no", "payment_status", "payment_error")
    report.json_fields = report.json_fields.merge("deposits" => deposits)
    report.json_fields_will_change! # MySQL doesn't auto-detect JSON field changes
    report.save!
  end

  def reconciliation_outcome_message(outcome)
    case outcome[:status]
    when :created then "Payment recorded."
    when :already_recorded then "This deposit was already recorded as a payment."
    when :recorded_elsewhere then "Not recorded: this deposit was #{outcome[:error]}. Undo it there first if it belongs to this call."
    else "Could not record payment: #{outcome[:error]}"
    end
  end

  # The reconciliation agent counts as usable only when the entity flag is set, the viewer may run
  # agents on the call, AND the SupportAgent record exists and is enabled. One definition for the
  # show page (Actions menu item, run modal, Reconciliation tab) and the tab's reload frame.
  def reconciliation_agent_for(capital_call)
    # Entity flag and run permission first: both are cheap and rule out the lookup
    return unless capital_call.entity.support_agents.set?(:capital_remittance_reconciliation_agent) && policy(capital_call).run_agent?

    SupportAgent.find_by(agent_type: "RemittanceReconciliationAgent", entity_id: current_user.entity_id, enabled: true)
  end

  # Every reconciliation action (confirm / confirm all / reassign / undo) lands back on the
  # call with the Reconciliation tab already open — the `tabs` Stimulus controller reads
  # ?tab=<pane id> — so the reviewer never has to re-open it after each row.
  def redirect_to_reconciliation(notice: nil, alert: nil)
    redirect_to capital_call_url(@capital_call, tab: "reconciliation-tab"), notice: notice, alert: alert
  end

  # Only allow a list of trusted parameters through.
  def capital_call_params
    # X8: with no "capital_call" object, fall through to require below (→ 400) rather than NoMethodError
    params["capital_call"]["fund_closes"] = params["capital_call"]["close_percentages"].select { |_, percentage| percentage.to_d.positive? }.keys if params["capital_call"].present? && params["capital_call"]["close_percentages"].present? && params["capital_call"]["fund_closes"].blank?
    if current_user.support?
      params.require(:capital_call).permit(:entity_id, :fund_id, :form_type_id, :name, :percentage_called, :add_fees, :generate_remittances, :due_date, :call_date, :notes, :call_basis, :amount_to_be_called, :send_call_notice_flag, :send_payment_notification_flag, :cover_shortfall, fund_closes: [], unit_prices: {}, properties: {}, close_percentages: {}, call_fees_attributes: CallFee::NESTED_ATTRIBUTES_WITH_FORMULA, documents_attributes: Document::NESTED_ATTRIBUTES, fee_formula_ids: [], excluded_commitment_ids: [])
    else
      params.require(:capital_call).permit(:entity_id, :fund_id, :form_type_id, :name, :percentage_called, :add_fees, :generate_remittances, :due_date, :call_date, :notes, :call_basis, :amount_to_be_called, :send_call_notice_flag, :send_payment_notification_flag, :cover_shortfall, fund_closes: [], unit_prices: {}, properties: {}, close_percentages: {}, call_fees_attributes: CallFee::NESTED_ATTRIBUTES, documents_attributes: Document::NESTED_ATTRIBUTES, fee_formula_ids: [], excluded_commitment_ids: [])
    end
  end

  # The step-3 fields the allocation preview reads. Never cap_at_undrawn or allocation_summary (X9).
  def allocation_preview_params
    return {} if params[:capital_call].blank?

    permitted = params.require(:capital_call).permit(:call_basis, :amount_to_be_called, :call_date, :due_date, :cover_shortfall,
                                                     fund_closes: [], close_percentages: {}, excluded_commitment_ids: [])
    # Same rule as capital_call_params: with no closes picked, the closes with a positive percentage apply
    permitted[:fund_closes] = permitted[:close_percentages].to_h.select { |_, pct| pct.to_d.positive? }.keys if permitted[:fund_closes].blank? && permitted[:close_percentages].present?
    permitted
  end

  # The calls the list (and its bulk actions, WithBulkActions — P12) cover: policy scope, ransack, search,
  # fund / import filters
  def fetch_rows
    @q = CapitalCall.ransack(params[:q])
    rows = policy_scope(@q.result)
    rows = CapitalCallSearch.perform(rows, current_user, params)
    filter_params(rows, :fund_id, :import_upload_id)
  end
end
