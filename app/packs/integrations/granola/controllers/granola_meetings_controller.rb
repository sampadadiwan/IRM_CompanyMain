# Granola Meetings (granola-notes-sync, card ⑥): meetings read from Granola by status, and what a person does with the
# ones CapHive was unsure about. The same list is the Meetings tab of a connection in Settings › Integrations (E21):
# connection_id then limits it to that connection. The rules are GranolaMeetingReview's.
# Worked examples H4, H5, E8–E10, E19, E21, X6, X7, X11.
class GranolaMeetingsController < ApplicationController
  include IntegrationStreamAlerts

  PAGE = 25

  after_action :verify_authorized
  before_action :set_connection
  before_action :set_meeting, only: %i[file_form file discard rematch]

  # GET /integrations/granola/meetings?status=&q=&connection_id=
  def index
    authorize IntegrationReviewItem, policy_class: GranolaMeetingPolicy
    load_list
    return render partial: "granola_meetings/panel", locals: panel_locals if turbo_frame_request?

    @bread_crumbs = { Stakeholders: investors_path, 'Granola Meetings': nil }
  end

  # GET …/:id/file_form — the popup to choose other investors
  def file_form
    load_choices
  end

  # POST …/:id/file (investor_ids[])
  def file
    result = GranolaMeetingReview.new(@meeting, current_user).file(params[:investor_ids])
    respond(result)
  end

  def discard
    respond(GranolaMeetingReview.new(@meeting, current_user).discard)
  end

  def rematch
    respond(GranolaMeetingReview.new(@meeting, current_user).rematch)
  end

  # POST …/rematch_all — every ignored meeting of these connections, in the background
  def rematch_all
    authorize IntegrationReviewItem, :index?, policy_class: GranolaMeetingPolicy
    live = connections.select { |c| c.deliverable? && c.provider_enabled? }
    return redirect_to(list_path, alert: GranolaMeetingReview::RECONNECT) if live.empty? # X7

    GranolaRematchJob.perform_later(live.map(&:id), current_user.id)
    redirect_to list_path, notice: "Matching the ignored meetings again. Reload this page in a minute to see the result."
  end

  private

  # Another firm's connection, or one this person may not see, is not found
  def set_connection
    @connection = GranolaMeetingPolicy.connections(current_user).find(params[:connection_id]) if params[:connection_id].present?
  end

  def connections = @connection ? [@connection] : GranolaMeetingPolicy.connections(current_user).to_a

  def meetings
    scope = policy_scope(IntegrationReviewItem, policy_scope_class: GranolaMeetingPolicy::Scope)
    @connection ? scope.where(integration_connection_id: @connection.id) : scope
  end

  # X6 — another firm's meeting is not found
  def set_meeting
    @meeting = meetings.find(params[:id])
    @was = @meeting.status
    authorize @meeting, policy_class: GranolaMeetingPolicy
  end

  def load_list
    @status = params[:status].presence_in(GranolaMeetingsHelper::GRANOLA_STATUSES.keys) || "pending"
    @counts = meetings.group(:status).count
    list = meetings.with_status(@status).newest_first
    if params[:q].present?
      # The title is inside a JSON column; LOWER makes both databases ignore case
      list = list.where("LOWER(JSON_EXTRACT(integration_review_items.fields, '$.title')) LIKE ?",
                        "%#{IntegrationReviewItem.sanitize_sql_like(params[:q].to_s.downcase.first(100))}%")
    end
    @pagy, @meetings = pagy(list.includes(:reviewed_by, :integration_connection), limit: PAGE)
  end

  def panel_locals = { connection: @connection, status: @status, counts: @counts, meetings: @meetings, pagy: @pagy }

  # Investors this person can open, their own suggestions chosen
  def load_choices
    @investor_options = policy_scope(Investor).where(entity_id: current_user.entity_id).order(:investor_name).pluck(:investor_name, :id)
    @chosen = Array(params[:investor_ids]).map(&:to_i).presence || Array(@meeting.fields["investor_ids"])
  end

  def list_path
    @connection ? integration_connection_path(@connection, tab: "meetings") : granola_meetings_path(status: "ignored")
  end

  # Done: the row leaves the list and the counts change in place. Refused: the row stays and the message says why
  def respond(result)
    level = result.ok ? :notice : :alert
    respond_to do |format|
      format.turbo_stream do
        render_streams(result.ok ? done_streams : [], result.message, level, status: result.ok ? :ok : :unprocessable_content)
      end
      format.html { redirect_to list_path, level => result.message }
    end
  end

  def done_streams
    status = @was
    counts = meetings.group(:status).count
    # A meeting still in this list (matched again, still nobody known) keeps its row
    left = meetings.with_status(status).exists?(id: @meeting.id) ? [] : [turbo_stream.remove(helpers.dom_id(@meeting))]
    left << turbo_stream.update("granola_meetings_list", partial: "granola_meetings/empty", locals: { status: }) if counts.fetch(status, 0).zero?
    left + [turbo_stream.replace("granola_meetings_stats", partial: "granola_meetings/stats", locals: { counts: }),
            turbo_stream.replace("granola_meetings_pills", partial: "granola_meetings/pills", locals: { connection: @connection, status:, counts: }),
            turbo_stream.replace("granola_file", helpers.turbo_frame_tag("granola_file"))]
  end
end
