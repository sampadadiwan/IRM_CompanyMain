# frozen_string_literal: true

# One record at a glance (about_record): the notes, tasks, meetings, dates, promises and documents on it and on everything under it (RecordFamily).
# "Brief me before I ring Malhotra" took four lookups, and the task about them was missed because it is filed on the fund (Dec 27, 2026).
#
# Each part is read through its own policy scope, and only when its area is open to the user; a part that is closed is named, not skipped in
# silence. A part with nothing says "none". Money is not here: it has its own lookups.
#
# About fifteen queries, however much there is on the record.
class AboutRecord
  include McpFixedListSupport

  # part => the CapHive area that must be open to read it (mcp_areas.yml)
  SECTIONS = { "notes" => "notes", "tasks" => "none", "meetings" => "none", "deadlines" => "funds", "promises" => "side_letters", "documents" => "documents" }.freeze
  # Dates a fund must meet are kept by fund; promises are made to an investor, in a fund's side letters or a company's agreement
  ONLY_FOR = { "deadlines" => %w[Fund], "promises" => %w[Investor Fund CapitalCommitment] }.freeze
  # Shown inside other screens: there is no page of its own to link to
  NO_PAGE = %w[DealingOrder DealingDate].freeze
  ROWS = 10
  TEXT = 300
  NONE = "none recorded"

  # @param record [ApplicationRecord] found through McpRecordLookup
  # @param from, to [String, nil] ISO days: a note's date, a task's or promise's due date, a meeting's day, the day a document was filed
  def initialize(user:, record:, from: nil, to: nil, sections: nil)
    @user = user
    @family = RecordFamily.new(user, record)
    @record = record
    @given = [from, to]
    @asked = Array(sections).compact_blank
  end

  # @return [Hash] the parts by name, or { error: }
  def call
    unknown = @asked - SECTIONS.keys
    return { error: "`#{unknown.join(', ')}` is not one of: #{SECTIONS.keys.join(', ')}." } if unknown.any?

    @from, @to = @given.map { |day| Date.iso8601(day) if day.present? }
    open, closed = applicable.partition { |name| McpAreas.open?(@user, SECTIONS[name]) }
    { record: @family.name, record_type: @record.class.polymorphic_name, looked_on: @family.looked_on, **open.to_h { |name| [name.to_sym, send(name)] },
      not_open_to_this_user: closed.presence, not_kept_for_this_record: (@asked - applicable).presence, only_part_was_read: (true if @family.part?), view_link: page }.compact
  rescue Date::Error
    { error: "from and to must be dates as YYYY-MM-DD." }
  end

  private

  def applicable
    names = @asked.presence || SECTIONS.keys
    names.select { |name| ONLY_FOR.fetch(name, [own_type]).include?(own_type) }
  end

  def page = ("/#{@record.class.base_class.model_name.route_key}/#{@record.id}" unless NO_PAGE.include?(own_type))

  def own_type = @record.class.polymorphic_name

  # from..to, open at either end; nil when no day was given
  def days = (@from..@to if @from || @to)

  def times = ((@from&.beginning_of_day)..(@to&.end_of_day) if days)

  def notes
    found = @family.filed(Pundit.policy_scope(@user, Note).unscope(:order))
    found = found.where(on: days) if days
    rows = found.includes(:user, :rich_text_details).order(on: :desc, id: :desc).limit(ROWS).to_a
    names = RecordNames.new(rows, known: @record)
    part(found, rows.map { |note| { on: note.on, author: note.user&.full_name, about: names.for(note)[:about], deal: names.for(note)[:deal], text: cut_text(plain(note), TEXT), view_link: "/notes/#{note.id}" }.compact },
         limited_to: InvestorsWithoutNote.limited_to(@user))
  end

  def plain(note) = note.details.to_plain_text.presence || note[:details].to_s

  # What is still open comes first. The done ones are only counted
  def tasks
    visible = Pundit.policy_scope(@user, Task).unscope(:order)
    visible = visible.where(due_date: days) if days
    filed = @family.filed(visible)
    totals = Task.stat_counts(filed)
    { open: totals[:incomplete], overdue: totals[:delayed], done: totals[:completed], rows: task_rows(filed.incomplete).presence || NONE,
      filed_elsewhere_but_name_it: filed_elsewhere(visible.incomplete, filed), limited_to: TaskFacts.limited_to(@user) }.compact
  end

  def task_rows(tasks)
    rows = tasks.includes(:rich_text_details).order(Arel.sql("tasks.due_date IS NULL"), :due_date, :id).limit(ROWS).to_a
    facts = TaskFacts.new(rows, @user)
    rows.map do |task|
      { details: cut_text(task.display_details, TEXT), due_date: task.due_date, overdue: task.delayed?, assigned_to: facts.person(task.assigned_to_id), created_by: facts.created_by(task),
        about: facts.names.for(task)[:about], view_link: "/tasks/#{task.id}" }
    end
  end

  # A task about an investor is often filed on the fund: "Chase Malhotra Holdings for Calls 4 and 5". The first two words of the name find it
  # ("Malhotra Holdings", without "Pvt Ltd"); one word alone would find other people's
  def filed_elsewhere(open_tasks, filed)
    words = @record.investor_name.split(/[\s,]+/).first(2).join(" ") if own_type == "Investor"
    return if words.to_s.length < 5

    search = RichTextWords.new(open_tasks.where.not(id: filed.select(:id)), [words])
    return "too many open tasks to search for the name" if search.problem

    task_rows(Pundit.policy_scope(@user, Task).unscope(:order).where(id: search.ids)).presence if search.ids.any?
  end

  # The next ones, and the last few that were held
  def meetings
    found = @family.filed(Pundit.policy_scope(@user, Event).unscope(:order))
    found = found.where(start_time: times) if days
    coming = found.where(start_time: Time.current..).order(:start_time).limit(ROWS)
    held = found.where(start_time: ...Time.current).order(start_time: :desc).limit(ROWS / 2)
    { coming: meeting_rows(coming).presence || NONE, held: meeting_rows(held).presence || NONE }
  end

  def meeting_rows(events) = events.includes(:user).map { |event| { title: event.title, start_time: event.start_time, organiser: event.user&.full_name, view_link: "/events/#{event.id}" } }

  # What list_fund_deadlines answers, with a share for each: many old overdue rows would leave no room for what is coming
  def deadlines
    query = { "date_gteq" => @from&.iso8601, "date_lteq" => @to&.iso8601 }.compact
    found = FundAssistantDataManager.new(user: @user).list_fund_deadlines(fund_ids: [@record.id], query:)
    return found[:error] if found.is_a?(Hash)

    late, others = found.partition { |row| row[:state] == "overdue" }
    coming, passed = others.partition { |row| row[:date] >= Time.zone.today }
    first = found.first.to_h
    { overdue_total: first[:overdue_in_all] || late.size, overdue: deadline_rows(late), coming_total: first[:coming_in_all] || coming.size, coming: deadline_rows(coming),
      # A call or distribution whose date has passed is not called overdue: whether it was paid is in its own lookup
      calls_and_distributions_passed: (deadline_rows(passed.last(ROWS / 2)) if passed.any?), limited_to: first[:note] }.compact
  end

  def deadline_rows(rows) = rows.first(ROWS / 2).map { |row| row.slice(:title, :date, :investor, :owner, :missed_occurrences, :view_link).compact }.presence || NONE

  # Agreed and still in force, with or without a date. What is waiting for review is counted only: nobody has said yet that it is owed
  def promises
    ids = @family.owners["SideLetterObligation"].to_a
    all = Pundit.policy_scope(@user, SideLetterObligation).unscope(:order).where(id: ids)
    found = all.approved.active
    found = found.where(next_due_date: days) if days
    rows = found.order(Arel.sql("side_letter_obligations.next_due_date IS NULL"), :next_due_date, :id).limit(ROWS).map { |promise| promise_row(promise) }
    part(found, rows, waiting_for_review: (all.pending_review.count.nonzero? unless days))
  end

  def promise_row(promise)
    due = promise.next_due_date
    { promise: promise.title, next_due_date: due || "no date", overdue: due.present? && due < Time.zone.today, view_link: "/side_letter_obligations/#{promise.id}" }
  end

  def documents
    finder = DocumentFinder.new(user: @user, family: @family, filed_from: @from&.iso8601, filed_to: @to&.iso8601)
    rows = finder.list(limit: ROWS).map { |row| row.slice(:document, :about, :deal, :filed_on, :filed_by, :signing, :template, :view_link).compact }
    { total: finder.total, rows: rows.presence || NONE, limited_to: finder.limited_to }.compact
  end

  def part(found, rows, **more) = { total: found.count, rows: rows.presence || NONE, **more }.compact
end
