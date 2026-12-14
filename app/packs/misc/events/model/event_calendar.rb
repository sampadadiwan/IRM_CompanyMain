# View model for the events calendar (month / week / day). Built by EventsController#build_calendar
# both for the index page and for the turbo_stream that redraws the grid after a create, update,
# delete or drag-to-reschedule, so the user stays on the period they were looking at.
#
# Only the events overlapping the visible range are loaded (bounded: at most ~6 weeks).
class EventCalendar
  VIEWS = %w[month week day].freeze
  HOURS = (0..23).to_a.freeze
  # Shortest block drawn in the week/day grid, so a 5-minute event is still clickable
  MIN_BLOCK_MINUTES = 30

  # Shown inside a fund page's Manage → Calendar pane: no heading, URL left alone
  attr_reader :embedded
  attr_reader :view, :date, :owner, :mine, :search, :owner_type_filter

  def initialize(scope:, view:, date:, owner:, user:, mine: false, search: nil, owner_type_filter: nil,
                 deadline_sources: nil, embedded: false)
    @view = VIEWS.include?(view) ? view : "month"
    @date = date || Time.zone.today
    @owner = owner
    @user = user
    @mine = mine
    @search = search.presence
    @owner_type_filter = owner_type_filter.presence
    # nil = every source the user can see; [] = none
    @deadline_sources = deadline_sources
    @embedded = embedded
    @scope = scope
  end

  # Fund deadlines (capital calls, distributions, side letter obligations, compliance duties and
  # register items - FundDeadlines) only belong on a fund's calendar or the entity-wide one, not on
  # a deal's or an investor's
  def deadlines_available?
    owner.is_a?(Fund) || (entity_wide? && [nil, "Fund"].include?(@owner_type_filter))
  end

  # Sources this user can switch on here (side letters / compliance only when they use them)
  def available_deadline_sources
    return [] unless deadlines_available? && @user

    @available_deadline_sources ||= FundDeadlines.available_sources(@user)
  end

  def selected_deadline_sources
    @deadline_sources.nil? ? available_deadline_sources : (Array(@deadline_sources) & available_deadline_sources)
  end

  # Deadlines are left out while searching titles (they have no title to match);
  # "Only mine" keeps the ones assigned to the user
  def show_deadlines?
    selected_deadline_sources.any? && search.nil?
  end

  def deadlines
    return [] unless show_deadlines?

    @deadlines ||= FundDeadlines.new(@user, fund_ids: (owner.is_a?(Fund) ? [owner.id] : nil),
                                            sources: selected_deadline_sources, mine:)
                                .between(range_start, range_end)
  end

  def deadlines_on(day)
    deadlines.select { |d| d.date == day }
  end

  # The entity's own calendar shows every event of the entity, whatever it is attached to
  def entity_wide?
    owner.is_a?(Entity)
  end

  def week_start
    I18n.t("events.calendar.week_start", default: "sunday").to_sym
  end

  def range_start
    case view
    when "month" then date.beginning_of_month.beginning_of_week(week_start)
    when "week" then date.beginning_of_week(week_start)
    else date
    end
  end

  # Inclusive
  def range_end
    case view
    when "month" then date.end_of_month.end_of_week(week_start)
    when "week" then date.end_of_week(week_start)
    else date
    end
  end

  def days
    (range_start..range_end).to_a
  end

  def weeks
    days.each_slice(7).to_a
  end

  def events
    @events ||= begin
      scope = @scope.overlapping(range_start.in_time_zone.beginning_of_day, (range_end + 1).in_time_zone.beginning_of_day)
      scope = entity_wide? ? scope.where(entity_id: owner.id) : scope.where(owner:)
      scope = scope.where(owner_type: @owner_type_filter) if entity_wide? && @owner_type_filter
      scope = scope.where("events.title LIKE ?", "%#{Event.sanitize_sql_like(search)}%") if search
      scope = scope.involving(@user) if mine && @user
      scope.includes(:owner).order(:start_time).to_a
    end
  end

  delegate :empty?, to: :events

  def nothing_to_show?
    events.empty? && deadlines.empty?
  end

  # Open follow-up tasks per event id, in one query (drives the checklist badge on chips)
  def open_task_counts
    @open_task_counts ||= Task.where(owner_type: "Event", owner_id: events.map(&:id), completed: false)
                              .group(:owner_id).count
  end

  def events_on(day)
    events.select { |e| e.occurs_on?(day) }
  end

  # Week/day views: all-day and multi-day events go in the strip above the hour grid
  def banner_events_on(day)
    events_on(day).select { |e| e.all_day || e.multi_day? }
  end

  # Week/day views: timed single-day events, placed side by side when they overlap. Returns
  # [{event:, start_min:, length_min:, lane:, lanes:}] - the partial turns these into CSS vars.
  def timed_layout(day)
    timed = events_on(day).reject { |e| e.all_day || e.multi_day? }.sort_by(&:start_time)
    lane_ends = []
    placed = timed.map do |e|
      shown_end = [e.end_time, e.start_time + MIN_BLOCK_MINUTES.minutes].max
      lane = lane_ends.index { |t| t <= e.start_time } || lane_ends.size
      lane_ends[lane] = shown_end
      { event: e, lane:,
        start_min: (e.start_time.hour * 60) + e.start_time.min,
        length_min: [e.duration_minutes, MIN_BLOCK_MINUTES].max }
    end
    lanes = [lane_ends.size, 1].max
    placed.each { |p| p[:lanes] = lanes }
  end

  def prev_date
    case view
    when "month" then date.prev_month.beginning_of_month
    when "week" then date - 7
    else date - 1
    end
  end

  def next_date
    case view
    when "month" then date.next_month.beginning_of_month
    when "week" then date + 7
    else date + 1
    end
  end

  def title
    case view
    when "month" then I18n.l(date, format: :month_year_full)
    when "week" then "#{I18n.l(range_start, format: :short)} – #{I18n.l(range_end, format: :long)}"
    else "#{I18n.t('date.day_names')[date.wday]}, #{I18n.l(date, format: :long)}"
    end
  end

  # Weekday headers starting at week_start
  def day_names
    # abbr_day_names starts on Sunday, as does Date::DAYS_INTO_WEEK (sunday: 0 .. saturday: 6)
    I18n.t("date.abbr_day_names").rotate(Date::DAYS_INTO_WEEK.fetch(week_start, 0))
  end

  def hour_label(hour)
    I18n.l(Time.zone.now.change(hour:, min: 0), format: :time_only)
  end

  def today?(day)
    day == Time.zone.today
  end

  def outside_month?(day)
    view == "month" && day.month != date.month
  end

  def includes_today?
    (range_start..range_end).cover?(Time.zone.today)
  end

  # Query params that reproduce this exact calendar - navigation links, the form's hidden
  # "calendar" fields (so a save redraws this period) and the drag-and-drop controller.
  def params(overrides = {})
    {
      view:, date: date.iso8601,
      owner_type: owner.class.name, owner_id: owner.id,
      mine: (mine ? "1" : nil), search:, owner_type_filter: @owner_type_filter,
      deadlines: deadline_sources_param, embedded: (@embedded ? "1" : nil)
    }.merge(overrides).compact
  end

  # nil when every source is on (the default, kept out of URLs); "none" when all are off
  def deadline_sources_param
    return nil if @deadline_sources.nil?
    return "none" if Array(@deadline_sources).empty?

    Array(@deadline_sources).join(",")
  end

  # Owner types that actually have events in this entity - the entity-wide filter's options
  def owner_type_options
    return [] unless entity_wide?

    @scope.where(entity_id: owner.id).distinct.pluck(:owner_type).sort
  end
end
