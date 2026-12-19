# frozen_string_literal: true

# The Support Assistant window on every fund-side page (layouts/modernize): S, the breadcrumb "+" menu,
# or the dashboard's "Need help?" bubble open it, and it offers this page as a reference for the question.
#
# @see SupportAssistantPageRef
# @see openspec/changes/add-support-assistant/business-rules.md § 12
module SupportAssistantWindowHelper
  # The firm's Customer Support agent when this user may use the Support Assistant here, else nil.
  # Checked once per page. The firm's permission is read first (the entity is already loaded), so a firm
  # without the Support Assistant costs no query; the rest is the same gate as everywhere (card ②).
  #
  # @return [SupportAgent, nil]
  def support_assistant_window_agent
    return @support_assistant_window_agent if defined?(@support_assistant_window_agent)

    @support_assistant_window_agent = begin
      user = current_user
      # X1, X7 — no permission, or support using "Login as": nothing on the page, no query. X59 — a user acting as
      # an investor (investor persona) sees the LP side, where the Support Assistant is not offered
      if user && user.support_user_id.blank? && !user.curr_role_investor? && user.entity&.permissions&.enable_support_assistant?
        agent = SupportAgent.find_by(entity_id: user.entity_id, agent_type: "CustomerSupportAgent", enabled: true)
        agent if agent && policy(agent).support_assistant?
      end
    end
  end

  # add-jarvis-slow-brain D47, H320 — the firm's front door is Jarvis (and this user may use Jarvis): the assistant icon opens the Jarvis panel
  # in typed mode instead of the Support Assistant window. The window stays on the page (for "Earlier conversations" and its PDFs), but
  # its own launchers (S, the "+" menu entry, the bubble) are not offered. A user Jarvis refuses keeps the Support Assistant (never none).
  #
  # @return [Boolean]
  def jarvis_front_door?
    return @jarvis_front_door if defined?(@jarvis_front_door)

    @jarvis_front_door = current_user&.entity&.entity_setting&.jarvis_front_door == "jarvis" && policy(JarvisSession).new?
  end

  # H36 — this page for the window's chip: the record it is about (when the assistant can look that type
  # up) or the screen's name. The server checks it again when the window opens (SupportAssistantPageRef).
  #
  # @return [Hash] page_path, page_label and, on a record's page, page_type + page_id
  def support_assistant_page_params
    params_for_page = { page_path: request.path, page_label: support_assistant_page_label }
    type = (@owner_type.presence || controller_name.classify).to_s
    id = (@owner_id.presence || params[:id]).to_s
    # Only the types the assistant's lookups know (McpRecordLookup::TYPES); others are just a screen
    if id.match?(/\A\d+\z/) && McpRecordLookup::TYPES.key?(type)
      params_for_page[:page_type] = type
      params_for_page[:page_id] = id
    end
    params_for_page
  end

  # Whether the "Need help?" bubble shows: only on the fund manager's own dashboard, where it always was
  # (fm_dashboard2; not another dashboard picked with ?dashboard=). Other pages: S and the "+" menu.
  def support_assistant_bubble?
    controller_name == "entities" && action_name == "dashboard" && params[:dashboard].blank? && current_user.entity&.is_fund? && !jarvis_front_door?
  end

  private

  # The page's own title: its last breadcrumb, else the section name
  def support_assistant_page_label
    crumbs = @bread_crumbs.respond_to?(:keys) ? @bread_crumbs.keys : []
    label = crumbs.last.presence || (action_name == "dashboard" ? "Dashboard" : controller_name.humanize)
    # Tags stripped, then entities decoded (the sanitizer returns "&amp;"): ERB escapes it once when drawn
    CGI.unescapeHTML(ActionView::Base.full_sanitizer.sanitize(label.to_s)).squish.truncate(SupportAssistantPageRef::LABEL_MAX)
  end
end
