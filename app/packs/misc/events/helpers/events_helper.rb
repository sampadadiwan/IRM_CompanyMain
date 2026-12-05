module EventsHelper
  # Event chips are coloured by what they are attached to, so the entity-wide calendar reads at a
  # glance. Colours are the theme's semantic colours (.event-chip--primary uses --bs-primary, ...),
  # so they follow the active colour theme. Known types get a fixed colour; anything else gets a
  # stable one from the list. danger is kept for overdue deadlines.
  EVENT_COLORS = %w[primary success secondary warning info].freeze
  EVENT_OWNER_COLORS = {
    "Entity" => "dark", "Deal" => "primary", "Fund" => "success", "Investor" => "secondary",
    "InvestmentOpportunity" => "warning", "PortfolioCompany" => "info"
  }.freeze

  def event_color(event_or_type)
    type = event_or_type.is_a?(Event) ? event_or_type.owner_type : event_or_type.to_s
    EVENT_OWNER_COLORS[type] || EVENT_COLORS[Zlib.crc32(type) % EVENT_COLORS.size]
  end

  def event_owner_name(event)
    owner = event.owner
    return event.owner_type.titleize unless owner

    owner.respond_to?(:name) && owner.name.present? ? owner.name : owner.to_s
  end

  def event_owner_label(owner)
    name = owner.respond_to?(:name) && owner.name.present? ? owner.name : owner.to_s
    "#{t("events.owner_types.#{owner.class.name.underscore}", default: owner.class.name.titleize)}: #{name}"
  end

  # "10:00 – 11:30", "All day", or "Nov 19 10:00 – Nov 21 12:00" for multi-day
  def event_time_range(event)
    if event.all_day
      return t("events.all_day") unless event.multi_day?

      "#{l(event.start_time.to_date, format: :short)} – #{l(event.end_time.to_date, format: :short)} · #{t('events.all_day')}"
    elsif event.multi_day?
      "#{l(event.start_time, format: :abbr_date_time)} – #{l(event.end_time, format: :abbr_date_time)}"
    else
      "#{l(event.start_time, format: :time_only)} – #{l(event.end_time, format: :time_only)}"
    end
  end

  # Full "when" for the details popup / show page
  def event_when(event)
    if event.all_day || event.multi_day?
      start_label = l(event.start_time.to_date, format: :long)
      return "#{start_label} · #{t('events.all_day')}" if event.all_day && !event.multi_day?

      event.all_day ? "#{start_label} – #{l(event.end_time.to_date, format: :long)}" : event_time_range(event)
    else
      "#{l(event.start_time.to_date, format: :long)}, #{event_time_range(event)}"
    end
  end

  # Plain-text tooltip on a calendar chip (title attributes are escaped, so no HTML here)
  def event_tooltip(event)
    [event.title, event_time_range(event), event_owner_label(event.owner)].join(" · ")
  end

  def event_reminder_options
    Event::REMINDER_MINUTES.map { |m| [event_reminder_label(m), m] }
  end

  def event_reminder_label(minutes)
    return t("events.form.reminder_none") if minutes.nil?
    return t("events.form.reminder_at_start") if minutes.zero?
    return t("events.form.reminder_days", count: minutes / 1440) if (minutes % 1440).zero?
    return t("events.form.reminder_hours", count: minutes / 60) if (minutes % 60).zero?

    t("events.form.reminder_minutes", count: minutes)
  end

  def event_duration_label(minutes)
    return t("events.form.duration_minutes", count: minutes) if minutes < 60

    hours = (minutes % 60).zero? ? minutes / 60 : (minutes / 60.0).round(1)
    t("events.form.duration_hours", count: hours)
  end

  CALENDAR_STATE_KEYS = %i[view date owner_type owner_id mine search owner_type_filter deadlines embedded].freeze

  # The calendar a popup was opened from (?calendar[...]), carried through the popup's links and
  # forms so a save redraws that same period. Empty when the popup was opened elsewhere.
  def event_calendar_state
    state = params[:calendar]
    state.respond_to?(:permit) ? state.permit(*CALENDAR_STATE_KEYS).to_h.compact_blank : {}
  end

  def event_calendar_hidden_fields
    safe_join(event_calendar_state.map { |key, value| hidden_field_tag("calendar[#{key}]", value, id: nil) })
  end

  # A fund's next events and deadlines within `days` (soonest first) - the breadcrumb calendar
  # button's badge and menu on fund pages, for investors (fund-side users have Quick view). Two bounded queries through the user's own scopes.
  def fund_upcoming(fund, days: 30, limit: 5)
    horizon = Time.zone.today + days
    events = policy_scope(Event).where(owner: fund).upcoming_events
                                .where(start_time: ...(horizon + 1).in_time_zone)
                                .order(:start_time).limit(limit).to_a
    deadlines = FundDeadlines.new(current_user, fund_ids: [fund.id]).between(Time.zone.today, horizon).first(limit)
    (events.map { |e| [e.start_time, e] } + deadlines.map { |d| [d.date.in_time_zone, d] })
      .sort_by(&:first).first(limit).map(&:last)
  end

  # Users who can be invited: the entity's active employees
  def event_attendee_options(event)
    event.entity.employees.active.order(:first_name, :last_name).map { |u| [u.full_name, u.id] }
  end

  # One-click subscribe links for the calendar feed popup. Apple Calendar (and Outlook desktop)
  # take a webcal:// link directly; Google and Outlook on the web have "add by URL" pages that
  # accept the feed as a parameter. Google and Outlook fetch the feed from their own servers, so
  # these only work when the app is reachable from the internet (not from localhost).
  def calendar_feed_subscribe_links(feed_url, name)
    webcal = feed_url.sub(%r{\Ahttps?://}, "webcal://")
    {
      google: "https://calendar.google.com/calendar/r?cid=#{CGI.escape(webcal)}",
      outlook: "https://outlook.office.com/calendar/0/addfromweb?#{{ url: feed_url, name: }.to_query}",
      apple: webcal
    }
  end
end
