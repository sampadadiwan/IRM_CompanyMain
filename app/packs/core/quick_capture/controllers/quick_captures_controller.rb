# The Quick Capture popup and the Quick menu's counts
# (openspec/changes/quick-capture-notes-tasks-events/design.md, card ③ and ⑦).
#
# The popup loads into the shared "event_modal" turbo frame (layouts/modernize), like the "Add an
# event" popup it copies (design.md D3). It only builds blank records and renders forms: saving
# goes to the existing create actions with quick=1 (D2), whose policies are the authority.
class QuickCapturesController < ApplicationController
  # Popups and the lazy counts frame only need their frame, not the page chrome
  layout -> { turbo_frame_request? ? false : "modernize" }

  # GET /quick_capture/new?tab=task&owner_type=Fund&owner_id=383&trail[]=Investor:12
  def new
    # E13 / X7 — fund-side users only
    authorize :quick_capture, :new?

    # The tab the key / menu entry asked for (T → task, N → note, E → event, D → document)
    @tab = QuickCaptureHelper::QUICK_CAPTURE_TABS.include?(params[:tab]) ? params[:tab] : "task"
    # H4 — the page's record; X3 / E14 — anything not on the allow-list, out of scope or not
    # openable resolves to nil and the chip reads "Just for me"
    @owner = QuickCaptureOwner.resolve(current_user, params[:owner_type], params[:owner_id])
    # H5 — the other breadcrumb records the chip's "change" list offers
    @trail = QuickCaptureOwner.resolve_trail(current_user, params[:trail], except: @owner)
    # A document needs a record that holds documents: the tab is offered only if the page or its trail has
    # one, and D starts on it (on a valuation's page, the fund in its trail)
    offer_document_tab
    # H30, H31 — on a contact's page: the person a note or task is recorded with (LP CRM touch point),
    # so it lists on that contact's Notes / Tasks tabs; nil anywhere else
    @touch_point = QuickCaptureOwner.resolve_touch_point(@owner, params[:touch_point_id])

    # A blank task as TasksController#new would build it, minus the full form's due-date default:
    # a quick task has no due date until a chip is picked (proposal, Validation Rules)
    @task = Task.new(entity_id: current_user.entity_id, for_entity_id: current_user.entity_id,
                     user: current_user, assigned_to: current_user, owner: @owner, touch_point: @touch_point)
    # H2 — a blank note on the same record, dated today (when the conversation happened)
    @note = Note.new(entity_id: current_user.entity_id, user: current_user, owner: @owner, on: Time.zone.today,
                     touch_point: @touch_point)
    # H3 — a blank event as EventsController#new builds it: the next whole hour, one hour long;
    # with no record it goes on the firm-wide calendar (owner = the user's entity)
    start_time = Time.zone.now.beginning_of_hour + 1.hour
    @event = Event.new(entity_id: current_user.entity_id, user: current_user, owner: @owner || current_user.entity,
                       start_time:, end_time: start_time + 1.hour, source: "quick_capture")
    @document = Document.new(entity_id: current_user.entity_id, user: current_user, owner: @owner) if @document_tab
  end

  # GET /quick_capture/document_target?owner_type=Fund&owner_id=383 — the Document tab's part that depends
  # on the record: its folders, who will see the file, and suggested names. A lazy frame, so opening the
  # popup for a task or note doesn't pay for it; reloaded when the linked record is changed.
  def document_target
    authorize :quick_capture, :document_target?

    owner = QuickCaptureOwner.resolve(current_user, params[:owner_type], params[:owner_id])
    @target = QuickCaptureDocument.new(current_user, owner)
  end

  # Items each Quick view section lists
  QUICK_VIEW_LIMIT = 5
  # How far ahead a fund's deadlines are listed
  QUICK_VIEW_DEADLINE_DAYS = 30

  # GET /quick_capture/quick_view?owner_type=Fund&owner_id=383 — the Quick view sidebar: the record's
  # 5 open tasks due soonest, 5 latest notes, next 5 events and 5 latest documents, each with its total. Loaded only when
  # opened (into the layout's quick_view frame); part=body answers just the sidebar's body frame, for
  # the refresh after a Quick add save. Every list is read inside the user's own policy scope.
  def quick_view
    authorize :quick_capture, :quick_view?

    # X9 — another firm's record, or one the user can't open, resolves to nil: an empty "not found" panel
    @owner = QuickCaptureOwner.resolve(current_user, params[:owner_type], params[:owner_id])
    load_quick_view if @owner
    render partial: "quick_captures/quick_view_body" if params[:part] == "body"
  end

  private

  def offer_document_tab
    records = [@owner, *@trail].compact
    first = records.find { |record| QuickCaptureDocument.accepts?(record) }
    @document_tab = first.present? && current_user.enable_documents
    # D by its address on a page with nowhere to put a document: the Task tab
    return @tab = @tab == "document" ? "task" : @tab unless @document_tab
    return if @tab != "document" || QuickCaptureDocument.accepts?(@owner)

    @owner = first
    @trail = records - [first]
  end

  # H18, H19, H21 — a fixed number of queries whatever the data size (H15 budget): lists of at most 5, and
  # their counts
  def load_quick_view
    tasks = policy_scope(Task).where(owner: @owner).incomplete
    # Open tasks due soonest first; undated ones after the dated (CASE: same SQL on MySQL and SQLite)
    @tasks = tasks.reorder(Arel.sql("CASE WHEN tasks.due_date IS NULL THEN 1 ELSE 0 END"), :due_date, :id)
                  .with_rich_text_details.includes(:assigned_to).limit(QUICK_VIEW_LIMIT)
    @tasks_count = tasks.count

    notes = policy_scope(Note).where(owner: @owner)
    # Latest first by the note's own date, then by when it was added
    @notes = notes.reorder(on: :desc, id: :desc).with_rich_text_details.includes(:user).limit(QUICK_VIEW_LIMIT)
    @notes_count = notes.count

    # Still running or yet to start (Event.upcoming_events), soonest first
    events = policy_scope(Event).where(owner: @owner).upcoming_events
    @events = events.reorder(:start_time, :id).limit(QUICK_VIEW_LIMIT)
    @events_count = events.count

    load_quick_view_documents if current_user.enable_documents && QuickCaptureDocument.accepts?(@owner)

    # H22 — on a fund, its deadlines in the next 30 days (calls, distributions, obligations, compliance),
    # as the + menu's "Coming up" list used to show them (FundDeadlines, the calendar's own source)
    return unless @owner.is_a?(Fund)

    today = Time.zone.today
    @deadlines = FundDeadlines.new(current_user, fund_ids: [@owner.id])
                              .between(today, today + QUICK_VIEW_DEADLINE_DAYS).first(QUICK_VIEW_LIMIT)
  end

  # The record's documents, templates left out, that a click would open (DocumentPolicy#show?)
  def load_quick_view_documents
    documents = policy_scope(Document).where(owner: @owner).not_template
    # A company admin opens every document of the firm; for other staff, show? restated in SQL
    documents = DocumentPolicy.openable_by_firm_staff(current_user, documents) unless current_user.has_cached_role?(:company_admin)
    @documents = documents.reorder(id: :desc).includes(:user).limit(QUICK_VIEW_LIMIT)
    @documents_count = documents.count
  end
end
