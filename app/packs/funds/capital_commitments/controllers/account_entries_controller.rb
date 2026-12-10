class AccountEntriesController < ApplicationController
  helper AccountEntryExplanationHelper
  include FundsHelper
  include WithCustomFieldFilter

  # H7 — delete_all is not exempt: it authorizes AccountEntry :delete_all? before queuing the job
  after_action :verify_authorized, except: %i[index]
  before_action :set_account_entry, only: %i[show edit update destroy explain explanation_node]
  # The list carries a MAX_EXECUTION_TIME hint (AccountEntryList → AccountEntryReport::STATEMENT_TIMEOUT_MS);
  # turn a query MySQL stopped into a message instead of a 500. Anything else is re-raised.
  rescue_from ActiveRecord::StatementInvalid, with: :handle_list_timeout
  # around_action :log_memory_delta if Rails.env.development?

  def paginate
    folio_filter = @q.conditions.any? do |cond|
      cond.attributes.any? { |attr| attr.name == 'folio_id' }
    end

    capital_commitment_filter = @q.conditions.any? do |cond|
      cond.attributes.any? { |attr| attr.name == 'capital_commitment_id' }
    end

    per_page = params[:per_page] || 10
    per_page = 10_000 if per_page.to_i > 10_000
    # if no ordering (in  sql query) or by ransack then we order by reporting_date asc by default
    @account_entries = @account_entries.order(reporting_date: :asc, created_at: :asc) if @account_entries.arel.orders.blank? && !ransack_has_attr?(params[:q], 's')
    if capital_commitment_filter || folio_filter
      # The count is worked out by AccountEntrySearch.count: same number as pagy's own
      # collection.count, without the SELECT DISTINCT subquery that the time limit cannot stop
      @pagy, @account_entries = pagy(@account_entries, limit: per_page, count: AccountEntrySearch.count(@account_entries)) if params[:all].blank?
    elsif params[:all].blank?
      @pagy, @account_entries = pagy_countless(@account_entries, limit: per_page)
    end
    # AEF-T1 — run the page query here, while a statement timeout can still become a redirect.
    # Left lazy, the pagy and all=true branches load it inside the view, where rescue_from can
    # only produce a DoubleRenderError. Same rows, loaded earlier — no extra rows are read.
    @account_entries = @account_entries.load if @account_entries.is_a?(ActiveRecord::Relation)
  end

  # GET /account_entries or /account_entries.json
  def index
    authorize AccountEntry

    if request.format.xlsx?
      trigger_model_download
      return # Ensure we don't continue with the rest of the action after triggering the download
    end

    result = AccountEntryList.call(current_user, params, request.referer) { |relation| policy_scope(relation) }

    if result.error
      # AEF-X1..X4 — a refused request (blank fund) returns before any account_entries query, so
      # policy_scope never ran; say so to verify_policy_scoped rather than 500. Nothing is read.
      skip_policy_scope
      respond_to do |format|
        # AEF-X1 — back to the user's filters (for a blank fund: without fund_id, so the first fund opens)
        format.html { redirect_to result.redirect_url, alert: result.error }
        # AEF-X4 — the ag grid / JSON feed must not follow a redirect into an HTML page
        format.json { render json: { error: result.error }, status: :unprocessable_entity }
      end
      return
    end

    @q = result.q
    @fund = result.fund
    @fund_defaulted = result.fund_defaulted
    @account_entries = result.account_entries
    @data_frame = result.data_frame
    @adhoc_json = result.adhoc_json
    @template = result.template
    @time_series = result.time_series
    @pivot = result.pivot

    paginate if @template == "index" && params[:group_fields].blank? && params[:time_series].blank? && params[:pivot] != "true"

    # Set the breadcrumbs
    fund_bread_crumbs("Account Entries")

    respond_to do |format|
      format.html do
        render @template
      end
      format.json
    end
  end

  # GET /account_entries/1 or /account_entries/1.json
  def show; end

  # GET /account_entries/new
  def new
    @account_entry = AccountEntry.new(account_entry_params)
    @account_entry.entity_id = current_user.entity_id
    authorize @account_entry
    @account_entry.investor_id = @account_entry.capital_commitment&.investor_id
    @account_entry.folio_id = @account_entry.capital_commitment&.folio_id
    @account_entry.reporting_date = Time.zone.today
    setup_custom_fields(@account_entry)
  end

  # GET /account_entries/1/edit
  def edit
    setup_custom_fields(@account_entry)
  end

  # POST /account_entries or /account_entries.json
  def create
    @account_entry = AccountEntry.new(account_entry_params)
    authorize @account_entry
    # A hand-made entry: the only kind of AccountEntry change that is audited
    @account_entry.manual_change = true

    respond_to do |format|
      if @account_entry.save
        format.html { redirect_to account_entry_url(@account_entry), notice: "Account entry was successfully created." }
        format.json { render :show, status: :created, location: @account_entry }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @account_entry.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /account_entries/1 or /account_entries/1.json
  def update
    # A hand edit: the only kind of AccountEntry change that is audited
    @account_entry.manual_change = true
    respond_to do |format|
      if @account_entry.update(account_entry_params)
        format.html { redirect_to account_entry_url(@account_entry), notice: "Account entry was successfully updated." }
        format.json { render :show, status: :ok, location: @account_entry }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @account_entry.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /account_entries/1 or /account_entries/1.json
  def destroy
    # A hand delete: the only kind of AccountEntry change that is audited
    @account_entry.manual_change = true
    @account_entry.destroy

    respond_to do |format|
      # Back to the list of the fund the entry was in, not to whichever fund is the default.
      format.html { redirect_to account_entries_url(fund_id: @account_entry.fund_id), notice: "Account entry was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  # GET /account_entries/:id/explanation_node
  # One opened line of the entry page's "How this was worked out" card, fetched into its Turbo
  # Frame: another entry's own breakdown, or — kind=aggregate — the entries this entry's rule
  # totalled. Lazy on purpose, so the entry page builds only its own level.
  def explanation_node
    # Authorized by set_account_entry, as explanation_node? — see AccountEntryPolicy.
    @explanation = AccountEntryExplanation.new(@account_entry)
    @path = Array(params[:path]).map(&:to_i)
    @depth = params[:depth].to_i
    if params[:kind] == "aggregate"
      @nodes, @more = @explanation.window_nodes(helper: params[:helper], name: params[:name].presence,
                                                entry_type: params[:entry_type].presence)
    else
      @nodes = @explanation.root.children
      @formula = @explanation.formula
    end
    render layout: false
  end

  # POST /account_entries/:id/explain
  # Enqueues a background job that calls the LLM and stores the result in json_fields.
  def explain
    # Mark as pending immediately so the button reflects in-progress state
    @account_entry.update_columns(
      json_fields: @account_entry.json_fields.merge("ai_explanation_status" => "pending")
    )
    AccountEntryExplainJob.perform_later(@account_entry.id, current_user.id, @account_entry.reporting_date.to_s)
    redirect_to account_entry_path(@account_entry, reporting_date: @account_entry.reporting_date),
                notice: "AI explanation is being generated. You'll receive a notification when it's ready."
  end

  def delete_all
    # H7 — staff only (an LP gets 403); the job then deletes only from funds the user may delete in
    # Tests H7-1, H7-H — features/security/account_entries_delete_all.feature
    authorize AccountEntry, :delete_all?

    AccountEntryDeleteJob.perform_later(params.to_unsafe_h, current_user.id)
    redirect_to account_entries_path(params: params.to_unsafe_h), notice: "Account entries deletion in progress."
  end

  private

  def trigger_model_download
    # For XLSX format, skip expensive queries and process in background job
    if request.format.xlsx?
      skip_policy_scope # Policy scope will be applied in the background job

      # AEF-D1/D2 — refuse an "All Funds" export (list or pivot) here, where the user still gets the
      # message at once; queue nothing. Runs no query. (ModelDownload re-checks for stale jobs.)
      # Note: AccountEntryList.new parses a JSON params[:q] into a hash in place — harmless, the
      # job below is handed params.to_unsafe_h either way.
      if (error = AccountEntryList.new(current_user, params, nil).fund_required_error)
        UserAlert.new(message: error, user_id: current_user.id, level: "warning").broadcast
        head :no_content
        return
      end

      url = begin
        URI(request.referer).request_uri
      rescue URI::InvalidURIError, ArgumentError
        nil
      end

      if params[:pivot] == "true"
        # Pivot export: override page to 0 so the job fetches ALL rows (no pagination)
        export_params = params.to_unsafe_h.merge("page" => "0")
        ModelDownloadJob.set(wait: 2.seconds).perform_later(
          model_class: 'AccountEntry',
          params: export_params,
          user_id: current_user.id,
          template: "account_entries/pivot",
          filename: "account_entries_pivot.xlsx",
          url: url
        )
      else
        ModelDownloadJob.set(wait: 2.seconds).perform_later(
          model_class: 'AccountEntry',
          params: params.to_unsafe_h,
          user_id: current_user.id,
          template: "account_entries/index",
          filename: "account_entries.xlsx",
          url: url
        )
      end
      UserAlert.new(message: "Your download is being prepared. You will receive a notification with a download link and an email when it's ready.", user_id: current_user.id, level: :info).broadcast
      head :no_content
      nil
    end
  end

  # AEF-T1/T2 — MySQL stopped a list query at the statement ceiling. Send the user somewhere cheap
  # with a message. Re-raise anything that is not that timeout so real bugs still surface, and
  # re-raise once rendering has started: a redirect is impossible then (paginate loads the page
  # early so this stays reachable). Same shape as AccountEntryReportsController#handle_report_timeout.
  def handle_list_timeout(exception)
    raise exception unless AccountEntryReport.statement_timeout_error?(exception)
    raise exception if response_body.present?

    Rails.logger.warn("[AccountEntriesController] statement timeout for #{request.fullpath}: #{exception.message}")
    message = "That list was too large and the query was stopped. Please narrow the dates, or filter to specific folios or entry names, and try again."
    respond_to do |format|
      # Not back to account_entries_path: a timeout on the defaulted fund would loop
      format.html { redirect_to(@fund ? fund_path(@fund) : funds_path, alert: message) }
      format.json { render json: { error: message }, status: :service_unavailable }
      # The xlsx export is queued, never run here; anything else gets the status alone
      format.any { head :service_unavailable }
    end
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_account_entry
    # Find the account entry by ID, but the table is partitioned by reporting_date, so if we have that use it to reduce partition queries
    @account_entry = if params[:reporting_date].present?
                       AccountEntry.find_by(id: params[:id], reporting_date: params[:reporting_date])
                     else
                       AccountEntry.find(params[:id])
                     end

    # find_by returns nil where find would have raised, and `authorize nil` then fails with
    # "unable to find policy NilClassPolicy for nil" — a 500 that says nothing about the real
    # problem, which is simply that no entry has this id on this date. Raise the same thing the
    # no-date branch above already raises, so a wrong id is a 404 either way.
    raise ActiveRecord::RecordNotFound, "No AccountEntry #{params[:id]} on #{params[:reporting_date]}" if @account_entry.nil?

    authorize @account_entry
    @bread_crumbs = { Funds: funds_path,
                      "#{@account_entry.fund.name}": fund_path(@account_entry.fund) }
    @bread_crumbs[@account_entry.capital_commitment.to_s] = capital_commitment_path(@account_entry.capital_commitment, tab: "account-entries-tab") if @account_entry.capital_commitment

    @bread_crumbs[@account_entry.to_s] = nil
  end

  # Only allow a list of trusted parameters through.
  def account_entry_params
    params.require(:account_entry).permit(:capital_commitment_id, :entity_id, :fund_id, :investor_id, :folio_id, :reporting_date, :entry_type, :name, :amount, :notes, :period, :form_type_id, :parent_type, :parent_id, properties: {})
  end
end
