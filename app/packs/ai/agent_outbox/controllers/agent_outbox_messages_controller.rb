# frozen_string_literal: true

# The Outbox: the investor messages AI agents drafted, waiting for a person (add-jarvis-outbox, design card ④). Looks, edits the
# note, holds, releases and discards - never sends. Approving is AgentOutboxApprovalsController (a passkey or code).
#
# Every draft is loaded through policy_scope (a draft is visible when its record is), and every action is checked against the
# kind's send permission on the record as the signed-in user; support signed in as a client may look and nothing more.
#
# @see openspec/changes/add-jarvis-outbox/design.md (card ④), lld.md (Controllers, Params and Responses), business-rules.md H207-H211, E223-E236, X208-X214
class AgentOutboxMessagesController < ApplicationController
  MISSING_FILE = "Unable to preview this email: a document it attaches is missing from storage, so it could not be sent either. " \
                 "Check the call notice or KYC document, then preview again."
  # A note that no email would show must not be accepted: the person would think it had been sent
  NO_NOTE = "This reminder has no place for a note."
  include WithEmailPreview

  ROWS_PER_PAGE = 25
  MAX_BULK = 50
  TABS = %w[pending held sent other].freeze
  FILTERS = %i[fund_id_eq kind_eq batch_ref_eq requested_by_id_eq investor_name_cont].freeze

  # An unknown id - another firm's, a record the user can't see, or none - is simply not found
  rescue_from ActiveRecord::RecordNotFound do
    render plain: "Not found", status: :not_found
  end

  before_action :set_message, only: %i[show edit update hold release discard preview]

  # GET /agent_outbox_messages — H207, E228, E229, E231, E232, E234, E235, X208, X211
  def index
    authorize AgentOutboxMessage
    @bread_crumbs = { Outbox: nil }
    @tab = TABS.include?(params[:tab]) ? params[:tab] : "pending"
    scope = policy_scope(AgentOutboxMessage)
    @filters = filter_params
    # E229 — a lazy tab pane asks for itself only
    if turbo_frame_request? && params[:tab].present?
      load_pane(filtered(scope), @tab)
      return render(:pane, layout: false) if request.headers["Turbo-Frame"].to_s.start_with?("outbox_pane_")
    end

    @cards = card_counts(scope)
    load_pane(filtered(scope), @tab)
    @fund_options = Fund.where(id: scope.where.not(fund_id: nil).distinct.select(:fund_id)).order(:name).pluck(:name, :id)
    @requester_options = User.where(id: scope.distinct.select(:requested_by_id)).order(:first_name).map { |u| [u.full_name, u.id] }
  end

  # GET /agent_outbox_messages/:id — H217, E233, E236
  def show
    authorize @message, :show?
    @bread_crumbs = { Outbox: agent_outbox_messages_path, "#{@message.investor.investor_name} · #{@message.kind_definition.label}": nil }
    @can_act = policy(@message).refusal.nil?
    @refusal = policy(@message).refusal
    @audits = @message.audits.includes(:user).reorder(created_at: :desc, id: :desc).limit(50).to_a
    @recipients = User.where(id: @message.recipient_user_ids.to_a).order(:first_name).to_a
    @changed = @message.open? && AgentOutboxFingerprint.for(@message) != @message.content_hash
  end

  # GET /agent_outbox_messages/:id/preview — H208, E230. The real email, rendered by the real mailer, never sent.
  def preview
    authorize @message, :preview?
    params[:agent_outbox_message_id] = @message.id
    super
  end

  # The preview is shown in a sandboxed frame (no scripts, E230). WithEmailPreview's error branches render inside the app layout,
  # whose loading cover is only lifted by script, so in the frame an error showed as an endless loader (owner, 2026-12-18: on dev a
  # call reminder whose call-notice PDF is not in storage). Here the preview never uses the app layout, and a missing file says so.
  def render(*args, **options, &)
    if action_name == "preview" && options.key?(:layout)
      options[:layout] = false
      @error_message = MISSING_FILE if @exception_message.to_s.include?("not found on storage")
    end
    super
  end

  # GET /agent_outbox_messages/:id/edit
  def edit
    # show? first so a read-only user gets the sentence ("You can't send reminders ..."), not the generic denial (X210)
    authorize @message, :show?
    return refuse(policy(@message).refusal) if policy(@message).refusal
    return refuse(NO_NOTE) unless @message.kind_definition.takes_note?

    @bread_crumbs = { Outbox: agent_outbox_messages_path, "#{@message.investor.investor_name}": agent_outbox_message_path(@message), 'Edit note': nil }
  end

  # PATCH /agent_outbox_messages/:id — H209, E227, X212, X214. Only the note changes; the fingerprint is made again.
  def update
    authorize @message, :update?
    refusal = policy(@message).refusal || (@message.open? ? nil : "This draft is closed.") || (@message.kind_definition.takes_note? ? nil : NO_NOTE)
    return refuse(refusal) if refusal

    note = params.require(:agent_outbox_message).permit(:note, :lock_version)
    @message.lock_version = note[:lock_version] if note[:lock_version].present?
    @message.note = note[:note].to_s.strip.presence
    @message.note_author = @message.note ? "user" : nil
    @message.content_hash = AgentOutboxFingerprint.digest(@message, fingerprint_inputs_for(@message))
    if @message.save
      redirect_to agent_outbox_message_path(@message), notice: "Note saved."
    else
      @bread_crumbs = { Outbox: agent_outbox_messages_path, 'Edit note': nil }
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::StaleObjectError
    @message.reload
    @message.errors.add(:base, "This draft was changed by someone else. Reload and try again.")
    render :edit, status: :conflict
  end

  # PATCH /agent_outbox_messages/:id/hold — H210
  def hold
    change(@message) { |m| m.transition!("held", by: current_user) }
    respond_changed("Held #{@message.investor.investor_name}.")
  end

  # PATCH /agent_outbox_messages/:id/release — H210
  def release
    change(@message) { |m| m.transition!("pending", by: current_user) }
    respond_changed("Released #{@message.investor.investor_name}.")
  end

  # PATCH /agent_outbox_messages/:id/discard — H211, E226
  def discard
    change(@message) { |m| m.transition!("discarded", by: current_user, reason: "discarded", detail: "Discarded by #{current_user.full_name}") }
    respond_changed("Discarded #{@message.investor.investor_name}.")
  end

  # PATCH|POST /agent_outbox_messages/bulk — E223, E224, E225
  def bulk
    authorize AgentOutboxMessage, :index?
    ids = Array(params[:ids]).map(&:to_i).uniq
    op = params[:op].to_s
    return respond_failed("Select at least one draft.") if ids.empty?
    return respond_failed("Select #{MAX_BULK} or fewer.") if ids.size > MAX_BULK
    return respond_failed("That action is not available.") unless %w[hold discard].include?(op)

    messages = policy_scope(AgentOutboxMessage).where(id: ids).includes(:investor, :record).order(:id).to_a
    permitter = AgentOutboxMessagePolicy::Permitter.new(current_user)
    done = []
    refused = nil
    messages.each do |message|
      reason = AgentOutboxMessagePolicy.new(current_user, message).refusal(permitter)
      refused ||= reason
      next if reason

      begin
        apply_bulk(message, op)
        done << message
      rescue AgentOutboxMessage::BadTransition
        refused ||= "This draft is closed."
      end
    end
    @changed_messages = done
    notice = "#{op == 'hold' ? 'Held' : 'Discarded'} #{done.size}."
    flash[:alert] = refused if refused
    flash[:notice] = notice if done.any?
    respond_to do |format|
      format.turbo_stream { prepare_streams(done, flash_now: true) }
      format.html { redirect_to agent_outbox_messages_path(tab: params[:tab]) }
    end
  end

  private

  # X211 — a firm without the outbox is told so, in words, not "Access Denied"
  def deny_access(exception = nil)
    return super if current_user.entity&.permissions&.enable_agent_outbox?

    redirect_to root_path, alert: AgentOutboxMessagePolicy::NOT_AVAILABLE
  end

  # WithEmailPreview builds the real mail for the draft's own record (the remittance or the KYC), with the draft's id so the
  # mailer shows its note; nothing is delivered
  def fetch_and_validate_resource
    record = @message.record || raise("outbox record is gone")
    # The preview finds the contact through #investor, which a KPI report calls portfolio_company
    record.define_singleton_method(:investor) { portfolio_company } if record.is_a?(KpiReport)
    record
  end

  def setup_mailer_and_method(resource)
    [resolve_mailer_class(resource), @message.kind_definition.email_method.to_s, nil]
  end

  def set_message
    @message = policy_scope(AgentOutboxMessage).includes(:investor, :fund, :requested_by).find(params[:id])
    @agent_outbox_message = @message
  end

  # A refusal says why in one sentence, and leaves the draft as it was
  def refuse(message)
    respond_to do |format|
      format.turbo_stream do
        # Drawn by the stream itself: a Turbo stream does not re-render the page's flash
        render turbo_stream: turbo_stream.update("user_alert", partial: "layouts/alerts", locals: { alert: message }), status: :forbidden
      end
      format.html { redirect_to(@message ? agent_outbox_message_path(@message) : agent_outbox_messages_path, alert: message, status: :see_other) }
      format.any { render plain: message, status: :forbidden }
    end
  end

  # Checks, locks the row and runs the change; a refusal or a closed draft is answered in words
  def change(message)
    authorize message, :show?
    reason = policy(message).refusal
    return refuse(reason) if reason

    message.with_lock do
      raise AgentOutboxMessage::BadTransition, "This draft has expired." if message.expired?

      yield message
    end
    @changed_ok = true
  rescue AgentOutboxMessage::BadTransition => e
    refuse(e.message.presence || "This draft is closed.")
  end

  def respond_changed(notice)
    return unless @changed_ok

    flash[:notice] = notice
    respond_to do |format|
      format.turbo_stream { prepare_streams([@message], flash_now: true) }
      format.html { redirect_to agent_outbox_message_path(@message), status: :see_other }
    end
  end

  def respond_failed(message)
    flash[:alert] = message
    respond_to do |format|
      format.turbo_stream { prepare_streams([], flash_now: true) }
      format.html { redirect_to agent_outbox_messages_path, status: :see_other }
    end
  end

  def apply_bulk(message, op)
    message.with_lock do
      raise AgentOutboxMessage::BadTransition, "This draft has expired." if message.expired?

      if op == "hold"
        message.transition!("held", by: current_user)
      else
        message.transition!("discarded", by: current_user, reason: "discarded", detail: "Discarded by #{current_user.full_name}")
      end
    end
  end

  # H210 — the changed rows leave the tab they were in and the cards are recounted, without a reload
  def prepare_streams(messages, flash_now: false)
    @cards = card_counts(policy_scope(AgentOutboxMessage))
    streams = messages.map { |m| turbo_stream.remove(helpers.dom_id(m, :row)) }
    streams << turbo_stream.replace("outbox_cards", partial: "agent_outbox_messages/cards", locals: { cards: @cards })
    notice = flash_now ? flash[:notice] : nil
    alert = flash_now ? flash[:alert] : nil
    flash.discard
    streams << turbo_stream.update("user_alert", partial: "layouts/alerts", locals: { notice:, alert: }) if notice || alert
    render turbo_stream: streams
  end

  def filter_params
    params.fetch(:q, {}).permit(*FILTERS).to_h.compact_blank
  end

  def filtered(scope)
    f = @filters
    scope = scope.where(fund_id: f["fund_id_eq"]) if f["fund_id_eq"]
    scope = scope.where(kind: f["kind_eq"]) if f["kind_eq"]
    scope = scope.where(batch_ref: f["batch_ref_eq"]) if f["batch_ref_eq"]
    scope = scope.where(requested_by_id: f["requested_by_id_eq"]) if f["requested_by_id_eq"]
    scope = scope.where(investor_id: Investor.where("investors.investor_name LIKE ?", "%#{Investor.sanitize_sql_like(f['investor_name_cont'])}%").select(:id)) if f["investor_name_cont"]
    scope
  end

  # The tab's rows (E228: an open draft past its expiry is Other, whatever the job has persisted)
  def tab_scope(scope, tab)
    now = Time.current
    case tab
    when "pending" then scope.where(status: "pending", expires_at: now..)
    when "held" then scope.where(status: "held", expires_at: now..)
    when "sent" then scope.where(status: %w[approved sending sent failed])
    else scope.where(status: %w[discarded withdrawn expired]).or(scope.where(status: AgentOutboxMessage::OPEN, expires_at: ...now))
    end
  end

  # The pane's page of rows with everything a row shows loaded at once: investors, funds, requesters, and each kind's records in one
  # query per kind - then the buttons the user may press, asked once per fund
  def load_pane(scope, tab)
    rows = tab_scope(scope, tab).order(created_at: :desc, id: :desc)
    @pagy, page_rows = pagy(rows.includes(:investor, :fund, :requested_by), limit: ROWS_PER_PAGE)
    @messages = page_rows.to_a
    load_records(@messages)
    @actionable_ids = AgentOutboxMessagePolicy.actionable_ids(current_user, @messages)
    @tab = tab
  end

  # One query per kind for the records the page's rows are about; assigned to each row's association so nothing reloads them
  def load_records(messages)
    messages.group_by(&:kind).each do |kind_key, group|
      kind = AgentOutboxKinds.fetch(kind_key)
      records = kind.record_class.where(id: group.map(&:record_id)).to_a
      kind.preload(records)
      by_id = records.index_by(&:id)
      group.each { |m| m.association(:record).target = by_id[m.record_id] }
    end
  end

  # H207 — Pending / Held / Sent today / Failed; the cards equal the grids (a grouped count, one query)
  def card_counts(scope)
    now = Time.current
    live = scope.where(status: AgentOutboxMessage::OPEN, expires_at: now..).group(:status).count
    {
      pending: live["pending"].to_i,
      held: live["held"].to_i,
      sent_today: scope.where(status: "sent", sent_at: AgentOutboxLimits.day_start..).count,
      failed: scope.where(status: "failed").count
    }
  end

  def fingerprint_inputs_for(message)
    kind = message.kind_definition
    record = kind.record_class.find(message.record_id)
    kind.preload([record])
    kind.fingerprint_inputs([record]).fetch(record.id)
  end
end
