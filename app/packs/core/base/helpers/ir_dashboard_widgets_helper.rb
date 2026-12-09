# IR Dashboard widgets (Sidebar → Stakeholders → IR Dashboard; stored dashboard name "Ops Dashboard"), reworked
# 2026-12-09: Relationship Overview, Who to Contact Next, Coming Up, My LP Follow-ups, Recent Interactions,
# LP Approvals Awaiting Reply and Email Bounces.
#
# Every widget follows the insight-widget rules: one count query plus one small rows query, through the same policy
# scope (and the same filters) as the list its card or "View all" button opens, so the number on the dashboard is
# always the number of rows on that list.
module IrDashboardWidgetsHelper
  # Categories never offered as people to contact: portfolio companies are stakeholders, not investors
  IR_EXCLUDED_CATEGORIES = ["Portfolio Company"].freeze

  # One Relationship Overview card (same shape as a Needs Attention card, so the same partial markup draws it)
  IrCard = Struct.new(:key, :subtitle, :total, :path, :color, :icon, :help, keyword_init: true)

  # The line under every IR list: the button to the full list, and "Showing n of m" when the list holds more
  def ir_list_footer(label, path, shown, total, **link_data)
    tag.div(class: "d-flex justify-content-between align-items-center mt-2") do
      # The button opens the full page (target _top: widgets sit in turbo frames)
      button = link_to(label, path, class: "btn btn-sm btn-outline-primary", data: { turbo_frame: "_top", **link_data })
      # The count only when some rows are not shown
      count = total > shown ? tag.span("Showing #{shown} of #{total}", class: "text-muted small", data: { ir_total: total }) : "".html_safe
      safe_join([button, count])
    end
  end

  # ── Relationship Overview ───────────────────────────────────────────────────────────────────

  # The four cards. A card is left out when the viewer may not open its list (the list's own index check).
  def ir_overview_cards(days, widget)
    cards = []
    cards << ir_not_contacted_card(days) if policy(Investor).index?
    cards << ir_pending_access_card if policy(InvestorAccess).index?
    cards << ir_approvals_card(widget) if policy(Approval).index?
    cards << ir_bounces_card(days) if policy(EmailBounceEvent).index?
    cards
  end

  # Whether the layout `widget` sits in also shows `widget_name`. A default (unsaved) layout shows the whole
  # catalogue; a saved one only its enabled rows — one EXISTS query.
  def ir_layout_shows?(widget, widget_name)
    return true unless widget.persisted?

    DashboardWidget.enabled.exists?(entity_id: widget.entity_id, dashboard_name: widget.dashboard_name,
                                    name: widget.name, widget_name:)
  end

  def ir_not_contacted_card(days)
    IrCard.new(key: :not_contacted, subtitle: "Not contacted in #{days}+ days", total: ir_not_contacted_scope(days, nil).count,
               color: "warning", icon: "ti ti-phone-off", path: ir_not_contacted_path(days, nil),
               help: "Investors with no note for more than #{days} days. Click to see them, then call or meet and log a note.")
  end

  # Portal logins waiting for approval — the sidebar's Stakeholders → Pending Access list
  def ir_pending_access_card
    count = policy_scope(InvestorAccess).where(approved: false).distinct.count(:id)
    IrCard.new(key: :pending_access, subtitle: "Pending portal access", total: count, color: "info", icon: "ti ti-user-check",
               path: investor_accesses_path(approved: false),
               help: "Investor portal logins requested and not yet approved. Click to approve or reject them.")
  end

  # Approvals have no filtered list, so the card opens the widget on this page that lists exactly these approvals —
  # or, when the layout does not show that widget, the approvals list (a card never links to nothing)
  def ir_approvals_card(widget)
    path = ir_layout_shows?(widget, "LP Approvals Awaiting Reply") ? "#lp-approvals-awaiting-reply" : approvals_path
    IrCard.new(key: :approvals, subtitle: "Approvals awaiting LPs", total: ir_approvals_scope.count, color: "primary",
               icon: "ti ti-checklist", path:,
               help: "Published approvals whose reply date has not passed and that at least one LP has not answered.")
  end

  def ir_bounces_card(days)
    IrCard.new(key: :bounces, subtitle: "Email bounces (#{days} days)", total: ir_bounces_scope(days).count, color: "danger",
               icon: "ti ti-mail-off", path: ir_bounces_path(days),
               help: "Emails that bounced or were marked as spam in the last #{days} days. Click to see them and fix the address.")
  end

  # ── Who to Contact Next ─────────────────────────────────────────────────────────────────────

  # Investors whose last note is older than `days`, through the stakeholder list's own scope and filters
  # (Investor.not_interacted, InvestorSearch's categories), longest silence first. Returns [rows, total].
  def ir_who_to_contact(days, categories, limit)
    scope = ir_not_contacted_scope(days, categories)
    # The rows with the relationship owner they display preloaded; ties by name so the order is stable
    rows = scope.includes(:managed_by).order(:last_interaction_date, :investor_name).limit(limit).to_a
    [rows, scope.count]
  end

  # The categories the widget lists: the setting's, or every category the firm uses except Portfolio Company
  def ir_contact_categories(categories)
    list = categories.to_s.split(",").map(&:strip).compact_blank
    list.presence || (Investor.INVESTOR_CATEGORIES(current_user.entity) - IR_EXCLUDED_CATEGORIES)
  end

  # The stakeholder list showing exactly these investors (same not_interacted + categories filters)
  def ir_not_contacted_path(days, categories)
    investors_path(not_interacted: days, categories: ir_contact_categories(categories).join(","))
  end

  # Never contacted: no date, or still the placeholder Investor#update_name stamps on a new investor
  # (creation day − 10 years), which no note has replaced. Such an investor still counts as not contacted.
  def ir_never_contacted?(investor)
    date = investor.last_interaction_date
    date.nil? || date <= investor.created_at.to_date - 10.years
  end

  # Whole days since the investor's last note (nil when never contacted)
  def ir_days_silent(investor)
    return if ir_never_contacted?(investor)

    (Time.zone.today - investor.last_interaction_date).to_i
  end

  # ── Coming Up ───────────────────────────────────────────────────────────────────────────────

  # One agenda line: a calendar event or a fund deadline (FundDeadlines::Deadline), with the moment it sorts by
  ComingUpItem = Struct.new(:at, :date, :record, keyword_init: true) do
    def event? = record.is_a?(Event)
  end

  # The firm's calendar for the next `days` days, as the calendar itself shows it: events the viewer can see that
  # have not ended, plus the read-only fund deadlines (calls due, distributions, side-letter and compliance dates)
  # through FundDeadlines' own policy scopes. Soonest first, at most `limit` lines.
  # Returns [items, total, meetings, deadlines] — the counts cover every line in the window, not only those shown.
  def ir_coming_up(days, limit, all_deadlines)
    today = Time.zone.today
    horizon = today + days.days
    # Events: the calendar's scope, starting before the end of the last day in the window
    events = policy_scope(Event).upcoming_events.where(start_time: ...(horizon + 1).in_time_zone)
    event_rows = events.includes(:owner).order(:start_time, :id).limit(limit).to_a
    # Deadlines: from today on (FundDeadlines.between is inclusive); overdue ones live on their own lists
    deadlines = all_deadlines.select { |d| d.date.between?(today, horizon) }
    # One timeline, soonest first; a deadline sorts at the start of its day, before that day's meetings. A meeting
    # that started earlier but has not ended (upcoming_events) is listed under today, never under a past day.
    items = event_rows.map { |e| ComingUpItem.new(at: e.start_time, date: [e.start_time.to_date, today].max, record: e) } +
            deadlines.first(limit).map { |d| ComingUpItem.new(at: d.date.in_time_zone, date: d.date, record: d) }
    meetings = events.count
    [items.sort_by(&:at).first(limit), meetings + deadlines.size, meetings, deadlines.size]
  end

  # The mini month calendar above the agenda: the weeks covering `month` (Monday first, Rails' beginning_of_week),
  # and which days hold a meeting or a fund deadline. Two light queries — event start times plucked, and the
  # deadlines of the grid's range — never whole rows. Returns [weeks (arrays of 7 Dates), { date => Set[:meeting,
  # :deadline] }].
  def ir_month_marks(month, all_deadlines)
    first = month.beginning_of_month.beginning_of_week
    last = month.end_of_month.end_of_week
    marks = Hash.new { |hash, date| hash[date] = Set.new }
    # Meetings: the day each one starts, through the calendar's own scope
    policy_scope(Event).where(start_time: first.beginning_of_day..last.end_of_day).pluck(:start_time)
                       .each { |start| marks[start.to_date] << :meeting }
    # Fund deadlines: the same read-only entries the calendar draws
    all_deadlines.each { |deadline| marks[deadline.date] << :deadline if deadline.date.between?(first, last) }
    [(first..last).each_slice(7).to_a, marks]
  end

  # The fund deadlines both parts of Coming Up need, loaded once: from the month grid's first day (or today) to the
  # later of the grid's last day and the agenda's horizon. FundDeadlines goes through the user's own Pundit scopes.
  def ir_calendar_deadlines(month, days)
    from = [month.beginning_of_month.beginning_of_week, Time.zone.today].min
    to = [month.end_of_month.end_of_week, Time.zone.today + days.days].max
    FundDeadlines.new(current_user).between(from, to)
  end

  # The second line of a meeting: its time, and what it is about (the firm itself is left out)
  def ir_coming_up_event_detail(event)
    about = event.owner.nil? || event.owner.is_a?(Entity) ? nil : (event.owner.try(:investor_name) || event.owner.to_s)
    [event_time_range(event), about].compact.join(" · ")
  end

  # ── My LP Follow-ups ────────────────────────────────────────────────────────────────────────

  # Open tasks, earliest due first (no due date last). Mine = assigned to the viewer; everyone = every open task
  # the viewer can see. Matches the tasks list, which shows open tasks by default. Returns [rows, total].
  def ir_follow_ups(everyone, limit)
    scope = policy_scope(Task).where(completed: false)
    scope = scope.where(assigned_to_id: current_user.id) unless everyone
    rows = scope.includes(:owner, :assigned_to, :rich_text_details)
                .order(Arel.sql("tasks.due_date IS NULL, tasks.due_date ASC, tasks.id ASC")).limit(limit).to_a
    [rows, scope.count]
  end

  # The tasks list holding the same rows
  def ir_follow_ups_path(everyone)
    everyone ? tasks_path : tasks_path(assigned_to_id: current_user.id)
  end

  # A task's first line, as plain text (details is rich text)
  def ir_task_label(task)
    # display_details falls back to the legacy details column that has_rich_text hides (older tasks keep text there)
    task.display_details.squish.truncate(80).presence || "Task ##{task.id}"
  end

  # What the task is for; blank when it is only for the firm itself (as the tasks list shows it)
  def ir_task_for(task)
    owner = task.owner
    return if owner.nil? || owner.is_a?(Entity)

    # An investor by its name alone (Investor#to_s appends the category: "Asha Family Office : LP")
    owner.try(:investor_name) || owner.to_s
  end

  # ── Recent Interactions ─────────────────────────────────────────────────────────────────────

  # The latest notes the viewer can see, newest first (the notes list's own default order). Returns [rows, total].
  def ir_recent_interactions(limit)
    scope = policy_scope(Note)
    rows = scope.includes(:owner, :user, :rich_text_details).order(on: :desc, id: :desc).limit(limit).to_a
    [rows, scope.count]
  end

  # Who or what a note is about: an investor by its name alone, anything else as it names itself
  def ir_note_about(note)
    note.owner.try(:investor_name) || note.owner.to_s
  end

  # A note's first line, as plain text
  def ir_note_label(note)
    note.details.to_plain_text.squish.truncate(90)
  end

  # ── LP Approvals Awaiting Reply ─────────────────────────────────────────────────────────────

  # Published approvals whose reply date has not passed and with at least one Pending reply — the same rule as the
  # Investor Dashboard's "Approvals awaiting reply" (E47), firm-wide
  def ir_approvals_scope
    # Only this firm's replies: approval_responses.status has no index, so an unscoped subquery read every firm's rows
    pending = ApprovalResponse.where(entity_id: current_user.entity_id, status: "Pending").select(:approval_id)
    policy_scope(Approval).where(approved: true, due_date: Time.zone.today..).where(id: pending)
  end

  # The rows, earliest reply date first, each with how many LPs were asked and how many replied.
  # Counts come from the responses themselves (two grouped queries for the shown rows), not the approval's counter
  # columns, which put any custom reply option into pending_count. Returns [rows, total].
  def ir_approvals_awaiting_reply(limit)
    scope = ir_approvals_scope
    approvals = scope.order(:due_date, :id).limit(limit).to_a
    ids = approvals.map(&:id)
    asked = ApprovalResponse.where(approval_id: ids).group(:approval_id).count
    waiting = ApprovalResponse.where(approval_id: ids, status: "Pending").group(:approval_id).count
    rows = approvals.map do |approval|
      total = asked.fetch(approval.id, 0)
      { approval:, asked: total, replied: total - waiting.fetch(approval.id, 0) }
    end
    [rows, scope.count]
  end

  # ── Email Bounces ───────────────────────────────────────────────────────────────────────────

  # Bounces and spam complaints of the viewer's own firm since `days` ago (support users see every firm on the
  # bounce list, so the firm is named in its link too)
  def ir_bounces_scope(days)
    policy_scope(EmailBounceEvent).where(entity_id: current_user.entity_id).where(occurred_at: (Time.zone.today - days.days)..)
  end

  # The bounce list holding the same rows: its "from" filter reads a date in the page's own format
  def ir_bounces_path(days)
    email_bounce_events_path(entity_id: current_user.entity_id, occurred_at_after: l(Time.zone.today - days.days))
  end

  # The rows, newest first, with the investor each address belongs to. raw_sns_message is a wide JSON column, so
  # only the shown columns are loaded. Returns [rows, total].
  def ir_email_bounces(days, limit)
    scope = ir_bounces_scope(days)
    events = scope.select(:id, :recipient_email, :event_type, :bounce_type, :occurred_at)
                  .order(occurred_at: :desc, id: :desc).limit(limit).to_a
    # Investor names for the shown addresses, in one query, only for investors the viewer may see (the bounce list
    # itself shows addresses only). An address shared by two investors shows the first by name, every time.
    names = InvestorAccess.where(entity_id: current_user.entity_id, email: events.map(&:recipient_email))
                          .where(investor_id: policy_scope(Investor).select(:id))
                          .joins(:investor).order("investors.investor_name")
                          .pluck(:email, "investors.investor_name")
                          .each_with_object({}) { |(email, name), by_email| by_email[email] ||= name }
    rows = events.map { |event| { event:, investor_name: names[event.recipient_email] } }
    [rows, scope.count]
  end

  # The badge for a bounce: a permanent bounce is the one that needs fixing
  def ir_bounce_badge(event)
    if event.complaint?
      tag.span("Spam complaint", class: "badge bg-warning-subtle text-warning")
    elsif event.bounce_type == "Permanent"
      tag.span("Permanent bounce", class: "badge bg-danger-subtle text-danger")
    else
      tag.span("Temporary bounce", class: "badge bg-secondary-subtle text-secondary")
    end
  end

  private

  # Shared by the card and the widget: the stakeholder list's base (policy scope) and its two filters
  def ir_not_contacted_scope(days, categories)
    policy_scope(Investor).not_interacted(days).where(category: ir_contact_categories(categories))
  end
end
