# Breadcrumb Quick menu and the URLs that open the Quick Capture popup
# (openspec/changes/quick-capture-notes-tasks-events/design.md, card ② Page-record finder).
#
# Works out, without touching the database, which record the page is about and which records
# its breadcrumb trail links to. Everything here is a *suggestion* for the popup: the popup
# re-resolves each value through QuickCaptureOwner, and the create actions' policies decide.
module QuickCaptureHelper
  # A breadcrumb link to a record's own page: /funds/383, /capital_calls/412
  CRUMB_RECORD_PATH = %r{\A/([a-z_]+)/(\d+)\z}

  # The tabs the popup offers, in order; each one's key is Alt + its first letter (Alt+T, N, E, D)
  QUICK_CAPTURE_TABS = %w[task note event document].freeze

  # Each type's Bootstrap theme colour, shared by the popup's key badges, the Quick menu's key
  # badges and the Quick view sidebar's section icons, so a type looks the same everywhere
  QUICK_CAPTURE_COLORS = { "task" => "primary", "note" => "warning", "event" => "success",
                           "document" => "info" }.freeze

  # "Alt+T" - the shortcut that opens the popup on `tab` (app_palette_controller.js QUICK_CAPTURE_KEYS)
  def quick_capture_key(tab)
    "Alt+#{tab.first.upcase}"
  end

  # The tab's key (Alt+T, N, E, D) as a subtle pill in its type's colour; `extra` adds spacing classes.
  # Decorative only (aria-hidden) - the link/tab carries aria-keyshortcuts.
  def quick_capture_key_badge(tab, extra: "ms-1")
    # The type's colour, as a tinted pill with a matching border (like the sidebar's count pills)
    color = QUICK_CAPTURE_COLORS.fetch(tab)
    tag.span(quick_capture_key(tab), aria: { hidden: true },
                                     class: "badge rounded-pill bg-#{color}-subtle text-#{color} border border-#{color}-subtle " \
                                            "fw-normal py-0 px-2 #{extra}")
  end

  # E13 — fund-side users get the Quick menu and the Alt+T key; investors keep the plain events menu
  def quick_capture_available?
    current_user.present? && !current_user.curr_role_investor?
  end

  # { owner: { type:, id: } or nil, trail: [{ type:, id: }, ...] } for this page
  def quick_capture_targets
    @quick_capture_targets ||= begin
      owner = quick_capture_page_owner
      # The page's own record is the chip's default; the trail lists the *other* records
      trail = quick_capture_trail.reject { |target| target == owner }
      { owner:, trail: }
    end
  end

  # GET /quick_capture/new for this page, opening on `tab`
  def quick_capture_url(tab)
    targets = quick_capture_targets
    query = { tab: }
    if targets[:owner]
      query[:owner_type] = targets[:owner][:type]
      query[:owner_id] = targets[:owner][:id]
    end
    query[:trail] = targets[:trail].map { |target| "#{target[:type]}:#{target[:id]}" } if targets[:trail].any?
    # H30, H31 — on a contact's page, the person the note / task is with (its touch point)
    query[:touch_point_id] = quick_capture_contact.id if quick_capture_contact
    new_quick_capture_path(query)
  end

  # The popup on its Document tab, or nil where a document has no record to go on: neither the page's
  # record nor a breadcrumb one holds documents, or the user has no access to documents
  def quick_capture_document_url
    return unless current_user&.enable_documents

    targets = quick_capture_targets
    types = [targets[:owner], *targets[:trail]].compact.pluck(:type)
    quick_capture_url("document") if types.intersect?(QuickCaptureDocument::OWNER_TYPES)
  end

  # Where Quick view's "See all" goes for documents: the record page's Documents tab
  def quick_capture_documents_path(owner)
    # Compliance duties have no page of their own
    return documents_path(owner_type: "ComplianceDuty", owner_id: owner.id) if owner.is_a?(ComplianceDuty)

    # The open-ended fund page names its panes differently (evergreen/funds/_fund_details)
    evergreen = owner.is_a?(Fund) && owner.evergreen?
    polymorphic_path(owner, tab: evergreen ? "evergreen-docs-tab" : "docs-tab")
  end

  # [[label, id, { data: }]] for the Document tab's folder picker, subfolders indented under the main folder
  def quick_capture_folder_options(target)
    top = target.folders.first.level
    target.folders.map do |folder|
      indent = "\u00A0\u00A0\u00A0" * (folder.level - top)
      ["#{indent}#{folder.name}", folder.id, { data: { shared: target.shared_folder_ids.include?(folder.id) } }]
    end
  end

  # GET /quick_capture/quick_view for the page's record (the Quick menu's "Quick view" sidebar), or nil
  # on a page with no record Quick add can attach to
  def quick_capture_quick_view_url
    owner = quick_capture_targets[:owner]
    owner ? quick_view_quick_capture_path(owner_type: owner[:type], owner_id: owner[:id]) : nil
  end

  # A record with its type: "Fund · Alpha AIF I", "Capital call · Q3 2026 Drawdown" - the full note
  # form's read-only "Linked to" (D11), where there is room and no other context.
  # Plain text - the views and the Stimulus controller escape it / set it with textContent (E9).
  def quick_capture_record_label(record)
    "#{quick_capture_record_type(record)} · #{quick_capture_record_name(record)}"
  end

  # Just the name, for the popup's "Linked to" button: "Alpha AIF I" (the page already says it's a fund)
  def quick_capture_record_name(record)
    record.respond_to?(:name) && record.name.present? ? record.name.to_s : record.to_s
  end

  # "Fund", "Capital call" - shown quietly beside each name in the Change menu
  def quick_capture_record_type(record)
    t("events.owner_types.#{record.class.name.underscore}", default: record.class.model_name.human)
  end

  # Tags offered by the Note tab's Tags dropdown: the most used across the 300 latest notes the user
  # can see (NotePolicy scope: the company's for an admin, their own otherwise), most used first.
  # Notes keep tags as one comma-separated string, so the split and count happen here; the 300-row
  # cap keeps it a small, bounded read (notes is a small table, CLAUDE.md large-table rules N/A).
  NOTE_TAG_SOURCE_ROWS = 300
  NOTE_TAG_SUGGESTIONS = 15

  def quick_capture_note_tags
    @quick_capture_note_tags ||= begin
      rows = policy_scope(Note).where.not(tags: [nil, ""]).reorder(id: :desc).limit(NOTE_TAG_SOURCE_ROWS).pluck(:tags)
      counts = rows.flat_map { |list| list.split(",").map(&:strip) }.compact_blank
                   .group_by(&:downcase).transform_values { |same| [same.first, same.size] }
      counts.values.sort_by { |tag, uses| [-uses, tag.downcase] }.first(NOTE_TAG_SUGGESTIONS).map(&:first)
    end
  end

  private

  # H4, E8 — the same rule the breadcrumb bar's events button has always used:
  # @owner_type || controller_name.classify, and @owner_id || params[:id].
  # E6 (no id: list page, dashboard) and E7 (a type not on the allow-list) give nil → "Just for me".
  def quick_capture_page_owner
    # H30, H31 — a contact (InvestorAccess) is not a record of its own: its notes and tasks are the
    # LP's, with the contact as their touch point (WithTouchPoint), so the LP is the page's record
    contact = quick_capture_contact
    return { type: "Investor", id: contact.investor_id } if contact

    type = (@owner_type.presence || controller_name.classify).to_s
    id = (@owner_id.presence || params[:id]).to_s
    return nil unless id.match?(/\A\d+\z/) && QuickCaptureOwner::ATTACHABLE_TYPES.include?(type)

    { type:, id: id.to_i }
  end

  # The LP CRM contact page (investor_accesses#show) - whose Notes and Tasks tabs list only the items
  # recorded with this person (touch_point_id) - or nil on any other page
  def quick_capture_contact
    return nil unless controller_name == "investor_accesses" && action_name == "show"

    @investor_access if @investor_access&.persisted? && @investor_access.investor_id.present?
  end

  # E7, H5 — breadcrumb links that point at an attachable record's page, in trail order
  def quick_capture_trail
    return [] unless @bread_crumbs.respond_to?(:each_value)

    @bread_crumbs.each_value.filter_map do |link|
      # A crumb may carry a query string (?tab=...); only its path names the record
      path = begin
        URI.parse(link.to_s).path
      rescue URI::InvalidURIError
        nil
      end
      match = CRUMB_RECORD_PATH.match(path.to_s)
      next unless match

      type = match[1].classify
      { type:, id: match[2].to_i } if QuickCaptureOwner::ATTACHABLE_TYPES.include?(type)
    end.uniq.first(QuickCaptureOwner::TRAIL_MAX)
  end
end
