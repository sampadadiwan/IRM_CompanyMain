# Calendar of events for one record (owner_type/owner_id) or, with no owner, the whole entity.
#
# Add / edit / view / delete all happen in a popup: links target the "event_modal" turbo frame,
# and mutations answer with a turbo_stream that redraws the calendar for the period the user was
# looking at (sent back as the form's `calendar[...]` fields), shows the flash and closes the popup
# (event-modal Stimulus controller). Without a turbo frame (a direct URL, a link from an email) the
# same actions render full pages and redirect as before.
class EventsController < ApplicationController
  # Saves from the Quick Capture popup (quick=1) answer as a turbo stream; see the create action
  include QuickCaptureResponder

  # Popups and calendar redraws only need their turbo-frame, not the whole page chrome
  layout -> { turbo_frame_request? ? false : "modernize" }

  before_action :set_owner, only: %i[index new create]
  before_action :set_event, only: %i[show edit update destroy move]

  def index
    @calendar = build_calendar(params, @owner)

    respond_to do |format|
      format.html
      # The visible period as an .ics file, to import into Outlook / Google / Apple calendars
      format.ics do
        send_data EventIcs.new(@calendar.events, deadlines: @calendar.deadlines).to_s, type: "text/calendar",
                                                                                       filename: "events-#{@calendar.range_start.iso8601}.ics"
      end
    end
  end

  def new
    start_time = default_start_time
    @event = Event.new(entity_id: current_user.entity_id, owner: @owner, user: current_user,
                       start_time:, end_time: start_time + 1.hour, all_day: params[:all_day] == "1")
    # One-click links (e.g. "remind me" next to a capital call's due date) pre-fill the popup
    @event.title = params[:title].to_s.truncate(100) if params[:title].present?
    @event.reminder_minutes = params[:reminder_minutes].to_i if Event::REMINDER_MINUTES.include?(params[:reminder_minutes].to_i) && params[:reminder_minutes].present?
    @event.source = params[:source] if Event::SOURCES.include?(params[:source])
    authorize @event
  end

  def create
    @event = Event.new(event_params)
    @event.owner = @owner
    @event.user = current_user
    @event.entity_id = current_user.entity_id
    @event.attendee_ids = allowed_attendee_ids
    @event.source = params.dig(:event, :source) if Event::SOURCES.include?(params.dig(:event, :source))
    authorize @event

    # Quick Capture popup (quick=1): same save, popup-style answer - an alert with a View button,
    # or the fields again with their errors (H3, X8; openspec/changes/quick-capture-notes-tasks-events D2)
    if quick_capture_request?
      return @event.save ? respond_quick_saved(@event, :event) : respond_quick_invalid(@event, :event)
    end

    if @event.save
      respond_saved(t("events.flash.created"))
    else
      respond_invalid(:new)
    end
  end

  def show
    respond_to do |format|
      format.html
      format.ics do
        send_data EventIcs.new([@event]).to_s, type: "text/calendar",
                                               filename: "#{@event.title.parameterize.presence || 'event'}.ics"
      end
    end
  end

  def edit; end

  def update
    saved = false
    # attendee_ids= writes straight to the DB on a persisted record; roll it back (and the
    # invitation emails, which are after_commit) if the event itself does not validate
    Event.transaction do
      @event.assign_attributes(event_params)
      @event.attendee_ids = allowed_attendee_ids if params.dig(:event, :attendee_ids)
      saved = @event.save
      raise ActiveRecord::Rollback unless saved
    end

    if saved
      respond_saved(t("events.flash.updated"))
    else
      respond_invalid(:edit)
    end
  end

  def destroy
    @event.destroy!
    message = t("events.flash.deleted", title: @event.title)

    if modal_request? && request.format.turbo_stream?
      @calendar = calendar_from_params
      @message = message
      render :destroyed, formats: [:turbo_stream]
    else
      redirect_to events_path(owner_type: @event.owner_type, owner_id: @event.owner_id), notice: message, status: :see_other
    end
  end

  # Drag and drop on the calendar: PATCH date (+ hour on the week/day grid), duration is kept
  def move
    date = parse_date(params[:date])
    hour = params[:hour].presence&.to_i
    hour = nil unless hour&.between?(0, 23)
    @calendar = calendar_from_params

    if date && @event.move_to(date, hour:)
      @message = t("events.flash.moved", title: @event.title, when: helpers.event_when(@event))
      render :saved, formats: [:turbo_stream]
    else
      @alert = @event.errors.full_messages.to_sentence.presence || t("events.flash.move_failed")
      render :saved, formats: [:turbo_stream], status: :unprocessable_content
    end
  end

  private

  # A form or button inside the popup sends modal=1; anything else gets the full-page flow
  def modal_request?
    params[:modal] == "1"
  end

  def respond_saved(message)
    if modal_request? && request.format.turbo_stream?
      @calendar = calendar_from_params
      @message = message
      render :saved, formats: [:turbo_stream]
    else
      redirect_to @event, notice: message
    end
  end

  def respond_invalid(template)
    if modal_request? && request.format.turbo_stream?
      render turbo_stream: turbo_stream.replace("event_form_fields", partial: "events/form_fields",
                                                                     locals: { event: @event }),
             status: :unprocessable_content
    else
      render template, status: :unprocessable_content
    end
  end

  def build_calendar(source, owner)
    EventCalendar.new(
      scope: policy_scope(Event), owner:, user: current_user,
      view: source[:view], date: calendar_date(source),
      mine: source[:mine] == "1", search: source[:search], owner_type_filter: source[:owner_type_filter],
      deadline_sources: deadline_sources_from(source), embedded: source[:embedded] == "1"
    )
  end

  # The filter form posts deadline_sources[] (a "" marker makes an empty selection mean "none");
  # links and the popup's calendar[...] fields carry the compact `deadlines` string instead.
  # nil = default (every source the user can see).
  def deadline_sources_from(source)
    if source[:deadline_sources].is_a?(Array)
      source[:deadline_sources].compact_blank & FundDeadlines::SOURCES
    elsif source[:deadlines].present?
      %w[none 0].include?(source[:deadlines]) ? [] : source[:deadlines].to_s.split(",") & FundDeadlines::SOURCES
    end
  end

  # The calendar the popup was opened from, to redraw after a save; nil when it was opened elsewhere
  def calendar_from_params
    source = params[:calendar]
    return nil if source.blank?

    owner = find_owner(source[:owner_type], source[:owner_id])
    build_calendar(source, owner)
  rescue ActiveRecord::RecordNotFound, Pundit::NotAuthorizedError
    nil
  end

  # ?date=YYYY-MM-DD; the old ?month=YYYY-MM / ?week= / ?day= links still work
  def calendar_date(source)
    parse_date(source[:date]) ||
      (source[:month].present? && parse_date("#{source[:month]}-01")) ||
      parse_date(source[:week]) || parse_date(source[:day]) ||
      Time.zone.today
  end

  def parse_date(value)
    Date.iso8601(value.to_s) if value.present?
  rescue Date::Error
    nil
  end

  # Clicked hour slot → that hour; clicked month day → 09:00; nothing → the next full hour
  def default_start_time
    date = parse_date(params[:date])
    hour = params[:time_slot].presence&.to_i
    return date.in_time_zone.change(hour: hour.between?(0, 23) ? hour : 9) if date && hour
    return date.in_time_zone.change(hour: 9) if date

    Time.zone.now.beginning_of_hour + 1.hour
  end

  def set_owner
    @owner = find_owner(params.dig(:event, :owner_type) || params[:owner_type],
                        params.dig(:event, :owner_id) || params[:owner_id])
  end

  # Any model of the app (the breadcrumb's "Add an event" button is on every show page) - never
  # an arbitrary constant; a non-model name is a 404 (L14-8). The user must be able to see the
  # owner. No owner, or the user's own entity, means the entity-wide calendar.
  def find_owner(owner_type, owner_id)
    owner_type = owner_type.to_s.singularize.camelize
    if owner_type.blank? || (owner_type == "Entity" && (owner_id.blank? || owner_id.to_s == current_user.entity_id.to_s))
      skip_authorization
      return current_user.entity
    end

    owner_class = ApplicationRecord.model_class_from_param(owner_type)
    raise ActiveRecord::RecordNotFound, "Unknown owner type" unless owner_class

    owner = owner_class.find(owner_id)
    authorize owner, :show?
    owner
  end

  def set_event
    @event = Event.find(params[:id])
    authorize @event
    @owner = @event.owner
    @bread_crumbs = {
      t("events.calendar.title") => events_path(owner_type: @event.owner_type, owner_id: @event.owner_id),
      @event.title => event_path(@event)
    }
  end

  def event_params
    params.require(:event).permit(:title, :description, :all_day, :reminder_minutes, :create_follow_up_task,
                                  :start_date, :start_clock, :end_date, :end_clock, :start_time, :end_time)
  end

  # Only the entity's own active users can be invited
  def allowed_attendee_ids
    ids = Array(params.dig(:event, :attendee_ids)).compact_blank.map(&:to_i)
    return [] if ids.empty?

    current_user.entity.employees.active.where(id: ids).ids
  end
end
