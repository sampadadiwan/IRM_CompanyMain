module SupportAgentsHelper
  # Normalizes an execution result_summary into { total:, processed:, failed: }.
  # Handles all three historical shapes:
  #   - canonical {total, processed, failed} (scheduled path, and manual since Aug 2026)
  #   - legacy manual-run {successes, errors}
  #   - legacy batch-delegation {batch: true, target_count:} — recorded before
  #     per-target counts existed; those runs completed, so target_count is
  #     shown as processed (matching the old optimistic behavior)
  def normalized_result_summary(summary)
    s = (summary || {}).transform_keys(&:to_s)
    legacy_batch = s["batch"] && s.key?("target_count") && !s.key?("processed")
    processed = legacy_batch ? s["target_count"].to_i : (s["processed"] || s["successes"]).to_i
    failed    = (s["failed"] || s["errors"]).to_i
    total     = s.key?("total") ? s["total"].to_i : processed + failed
    # Subsets of processed (absent from older logs, so 0): blocked findings and early stops
    { total: total, processed: processed, failed: failed,
      needs_attention: s["needs_attention"].to_i, skipped: s["skipped"].to_i }
  end

  # "12 processed (3 need attention, 1 skipped) · 2 failed" — the one-line run result used by the
  # execution history row and the scheduler emails. Plain text; callers style it.
  #
  # @param summary [Hash, nil] an AgentExecutionLog#result_summary
  # @return [String]
  def result_summary_sentence(summary)
    counts = normalized_result_summary(summary)
    # What happened inside "processed", only when something did
    details = []
    details << "#{counts[:needs_attention]} need#{'s' if counts[:needs_attention] == 1} attention" if counts[:needs_attention].positive?
    details << "#{counts[:skipped]} skipped" if counts[:skipped].positive?

    sentence = "#{counts[:processed]} processed"
    sentence += " (#{details.join(', ')})" if details.any?
    sentence += " · #{counts[:failed]} failed" if counts[:failed].positive?
    sentence
  end

  # Renders execution result_summary hash as stat pill cards (Total / Processed / Failed).
  # Links from an execution-history row back to the record(s) the run processed. Targets come
  # from result_summary["targets"] ({id, name, type} per target, written by SupportAgentJob);
  # for a row logged before targets were recorded, they are derived from the reports the agent
  # saved while that run was executing (owner = the record processed). Where the target page
  # has a tab holding the agent's output, the link opens that tab (the `tabs` Stimulus
  # controller reads ?tab=<pane id>). Unknown target types render as plain text rather than
  # guessing a route. Returns nil when nothing can be linked.
  def execution_target_links(support_agent, summary, log: nil)
    targets = Array((summary || {})["targets"] || (summary || {})[:targets])
    targets = execution_targets_from_reports(support_agent, log) if targets.empty? && log
    return nil if targets.empty?

    links = targets.map { |t| execution_target_link(support_agent, t) }
    safe_join(links, ", ")
  end

  # One processed record as a link to its page (plain text for a type with no known page).
  # Shared by the run line and the run's output in the Execution History.
  #
  # @param support_agent [SupportAgent] decides the tab a capital call opens on
  # @param target [Hash] :type, :id, :name
  # @return [ActiveSupport::SafeBuffer]
  def execution_target_link(support_agent, target)
    t = target.with_indifferent_access
    path =
      # STI subclasses (IndividualKyc) route as their base class
      case AgentExecutionLog.base_type(t[:type])
      when "CapitalCall"
        tab = support_agent.agent_type == "RemittanceReconciliationAgent" ? "reconciliation-tab" : nil
        capital_call_path(t[:id], tab: tab)
      when "Fund" then fund_path(t[:id])
      when "Investor" then investor_path(t[:id])
      when "CapitalDistribution" then capital_distribution_path(t[:id])
      when "InvestorKyc" then investor_kyc_path(t[:id])
      when "Deal" then deal_path(t[:id])
      end
    path ? link_to(t[:name], path, class: "exec-target-link") : content_tag(:span, t[:name])
  end

  # Fallback for logs with no recorded targets: the reports this agent wrote between the
  # run's start and completion (with a little slack either side) name the records it
  # processed. One small query per such row; the history tab is a short, paginated list.
  def execution_targets_from_reports(support_agent, log)
    # Same window the run's report lookup uses (AgentExecutionLog#report_window)
    window = log.report_window
    return [] unless window

    # Dedup in Ruby: MySQL refuses DISTINCT + ORDER BY on a column outside the SELECT list,
    # and a run's reports are a handful of rows at most.
    rows = SupportAgentReport.where(support_agent: support_agent, created_at: window)
                             .where.not(owner_type: "Entity")
                             .order(:created_at)
                             .pluck(:owner_type, :owner_id, :owner_name)
                             .uniq { |type, id, _| [type, id] }
    # Reports saved without owner_name used to show as "Fund #132": name them from the records
    # (one query per record type)
    names = rows.select { |_, _, name| name.blank? }.group_by(&:first).each_with_object({}) do |(type, list), acc|
      type.safe_constantize&.where(id: list.map(&:second))&.each { |rec| acc[[type, rec.id]] = rec.try(:name) || rec.try(:investor_name) || rec.to_s }
    end
    rows.map { |type, id, name| { type: type, id: id, name: name.presence || names[[type, id]] || "#{type.titleize} ##{id}" } }
  end

  # What each agent's run output shows, for the help box above it in the Execution History:
  # icon, what the run did (title), how to read the output (body), what to do next (todo).
  # Agents not listed get RUN_OUTPUT_GUIDE_DEFAULT (their step checklist).
  RUN_OUTPUT_GUIDES = {
    "RemittanceReconciliationAgent" => {
      icon: "ti-building-bank", title: "Bank deposits matched to this call's remittances",
      body: "Each deposit on the uploaded bank statement, matched to the investor who paid it. Matched deposits are certain " \
            "(the sender's account is the investor's KYC or virtual account). Likely match rests on the name only. " \
            "Needs review could be more than one investor. No match is not from any investor on this call. Internal is a transfer between your own accounts.",
      todo: "Confirm the Likely matches and pick the investor for each Needs review row in the Actions column. Only Matched deposits are ever recorded " \
            "as payments without you, and only when the agent is set to do so."
    },
    "KycOnboardingAgent" => {
      icon: "ti-id-badge-2", title: "KYC checks on each investor",
      body: "For each KYC: required fields filled in, required documents uploaded, each document read by AI to confirm it is the right, " \
            "valid document, document details agree with the KYC, and nothing has expired. When identity details changed, AML screening runs again. " \
            "Checks switched off in the agent's settings don't run and don't appear here.",
      todo: "Open a KYC from its name to fix what failed, or let the agent's reminder email ask the investor. Run the agent again to re-check."
    },
    "KycDocExtractorAgent" => {
      icon: "ti-file-text-ai", title: "Details read from KYC documents",
      body: "Each uploaded KYC document read by AI, and the fields it filled in on the KYC (name, PAN, address…). Each step below says what it found.",
      todo: "Open the KYC to check the filled-in values. Change the agent's overwrite setting if values you typed should not be replaced."
    },
    "PortfolioCompanyAgent" => {
      icon: "ti-building-skyscraper", title: "Compliance of each portfolio company",
      body: "For each company, for the most recently completed period: were its KPIs submitted, is there a valuation, and are the required documents uploaded. " \
            "A company with a blocking issue is Blocked. Open a row for each issue and what it is about.",
      todo: "Chase the missing KPIs or documents (the agent's reminder can do it), or record a new valuation, then run again."
    },
    "PortfolioScoringAgent" => {
      icon: "ti-chart-dots-3", title: "Scores for each portfolio company",
      body: "Each company scored on your scoring framework from its latest KPIs and documents: an overall score out of 100, a grade, and the score per area. " \
            "Failed means the company could not be scored, and the reason is shown.",
      todo: "Open a row for the score per area and the evidence behind it. Fix the reason a company failed, then run again."
    },
    "PresentationAnalystAgent" => {
      icon: "ti-presentation-analytics", title: "Investor presentations analysed",
      body: "Each company's latest decks read by AI: figures pulled out for each period, a score against the earlier periods, red flags, and questions to ask at the next meeting. " \
            "Blocked means no deck could be read, so there is nothing to score.",
      todo: "Open a row for the flags and questions. For a Blocked company, upload a readable deck (PDF or PPTX) in its documents and run again."
    },
    "DealsReportAgent" => {
      icon: "ti-report-money", title: "Fundraising report for each deal",
      body: "For each deal: amount committed against the target, investors by stage, and the top investors. The same report is saved to the deal's documents. " \
            "On Track is at least 60% of the target committed, Complete is 100%, and Needs Attention is under 60%.",
      todo: "Open a row for the full report. For Needs Attention deals, follow up the investors still in the early stages."
    },
    "DealManagementAgent" => {
      icon: "ti-briefcase", title: "Pipeline health of each deal",
      body: "For each deal: investors with no activity for too long, overdue activities, terms read from the deal's documents, and a score for each investor in the pipeline.",
      todo: "Open a row for the issues. Follow up the overdue activities, or move investors that are stuck to the right stage."
    },
    "NoteSummarizerAgent" => {
      icon: "ti-notes", title: "Notes summarised",
      body: "Each investor's notes from the chosen month or quarter, summarised by AI. Notes with no tag are tagged first, so the summary is grouped by topic.",
      todo: "Open a row to read the summary. The investor's name opens the notes themselves."
    },
    "KpiReportAnalystAgent" => {
      icon: "ti-file-search", title: "KPI report documents read for each portfolio company",
      body: "Each new or replaced document on the company's latest KPI reports read by AI, and the points an analyst should know saved as tagged notes on the company. " \
            "Every note carries its quote and page or cell. Blocked means at least one file could not be read, and the step lists it with the reason.",
      todo: "Open the company's notes to read them. For a file that could not be read, upload a readable copy and run again."
    },
    "CashFlowAssistantAgent" => {
      icon: "ti-cash", title: "Cash position of each fund",
      body: "For each fund: cash in the bank, less the investments and expenses due in the next 90 days and the cash buffer you keep. " \
            "SHORTFALL means that leaves less than nothing. Watch means the cash covers under 90 days of those payments. Surplus means it covers more. " \
            "Runway is the number of days the cash lasts at that rate.",
      todo: "Open a row for the cash, payments and buffer behind the figure. For a Shortfall, plan a capital call or move a payment."
    },
    "DataQualityAgent" => {
      icon: "ti-shield-check", title: "Data quality report for each fund",
      body: "The email sent to your team: the health score (share of checks passing), each check with how many records failed, and a fix-it list with a link to each record.",
      todo: "Work through the fix-it list. The score goes up on the next run once the records are corrected."
    },
    "SideLetterObligationAgent" => {
      icon: "ti-file-certificate", title: "Side letter obligations: extracted, or chased for due dates",
      body: "A run does one of two things. Run on commitments, it reads each side letter with AI and lists the obligations it finds, for counsel to review. " \
            "Run on its schedule, it scans every approved obligation's due date: Upcoming is due within its reminder days, Due is due today, Overdue is past due. " \
            "Alerted is how many were sent to their owners in one email each. No recipient is how many had no owner and no fallback to send to.",
      todo: "Review new obligations on the Obligations tab. For No recipient, set an owner on the obligation or the agent's notify tag."
    },
    "CpCsExtractionAgent" => {
      icon: "ti-file-check", title: "Conditions read from each investment's agreement",
      body: "For each portfolio investment: its agreement found and read by AI, and the conditions precedent and subsequent it lists, saved for counsel to review. " \
            "Each step says what it found. Notes below the steps list what still needs someone, e.g. obligations awaiting review.",
      todo: "Review the extracted conditions on the Obligations tab. Approve the right ones so their due dates are tracked."
    },
    "RtaReconciliationAgent" => {
      icon: "ti-scale", title: "RTA statement reconciled with CapHive",
      body: "The uploaded RTA unit statement compared with CapHive's own records, first for each unit class (ISIN), then folio by folio. " \
            "Health is the share of checks that agree. Folio breaks are folios where the units differ.",
      todo: "Open a row for the folios that differ and correct the units, or set up the ISIN for unit classes that could not be checked."
    }
  }.freeze

  # Help for agents without their own result view: they show the steps they ran
  RUN_OUTPUT_GUIDE_DEFAULT = {
    icon: "ti-list-check", title: "What the agent checked on each record",
    body: "Each record the run worked on, with the steps the agent ran on it. A green tick passed, a red cross found a problem, and a dash was not needed. " \
          "The notes under the steps say what each step found. Blocked means the record needs you before it can go further.",
    todo: "Fix what the red steps describe (each record's name opens it), then run the agent again."
  }.freeze

  # The help-box content for an agent's run output (see RUN_OUTPUT_GUIDES).
  #
  # @param agent_type [String]
  # @return [Hash] :icon, :title, :body, :todo
  def run_output_guide(agent_type)
    RUN_OUTPUT_GUIDES[agent_type] || RUN_OUTPUT_GUIDE_DEFAULT
  end

  # What each count in a run's Result Summary means (tooltips on the pills)
  RESULT_PILL_HELP = {
    "Total" => "Records the run was asked to check",
    "Processed" => "Records the agent finished checking — whatever it found",
    "Failed" => "Records the agent could not check because of an error (see the error below). Run again once it is fixed.",
    "Need attention" => "Checked records where the agent found something you need to act on",
    "Skipped" => "Checked records the agent stopped early on, e.g. nothing new since the last run"
  }.freeze

  def format_result_summary(summary)
    return "".html_safe if summary.blank?

    counts    = normalized_result_summary(summary)
    total     = counts[:total]
    processed = counts[:processed]
    failed    = counts[:failed]

    pills = [
      { label: "Total",     value: total,     css: "exec-stat-pill--neutral" },
      { label: "Processed", value: processed, css: processed.positive? ? "exec-stat-pill--success" : "exec-stat-pill--neutral" },
      { label: "Failed",    value: failed,    css: failed.positive?    ? "exec-stat-pill--danger"  : "exec-stat-pill--neutral" }
    ]
    # Of the processed: found something to fix, or stopped early — shown only when present
    pills << { label: "Need attention", value: counts[:needs_attention], css: "exec-stat-pill--warning" } if counts[:needs_attention].positive?
    pills << { label: "Skipped", value: counts[:skipped], css: "exec-stat-pill--neutral" } if counts[:skipped].positive?

    exec_stat_pills(pills.map { |p| p.merge(help: RESULT_PILL_HELP[p[:label]]) })
  end

  # A row of count pills (the Execution History's look), each explaining itself on hover.
  #
  # @param pills [Array<Hash>] :label, :value, :css (exec-stat-pill--success/--danger/--warning/--neutral), :help
  # @return [ActiveSupport::SafeBuffer]
  def exec_stat_pills(pills)
    content_tag(:div, class: "exec-stat-pills") do
      safe_join(pills.map do |p|
        content_tag(:div, class: "exec-stat-pill #{p[:css]}", title: p[:help], data: { bs_toggle: ("tooltip" if p[:help]) }) do
          content_tag(:div, p[:value], class: "exec-stat-pill__value") +
            content_tag(:div, p[:label], class: "exec-stat-pill__label")
        end
      end)
    end
  end

  # One-liner for the non-expanded table row — EsignMonitorAgent only.
  # Returns nil if the summary has no esign-specific keys (falls back to generic mini-stats).
  def esign_execution_oneliner(summary)
    return nil if summary.blank?

    s = summary.transform_keys(&:to_s)
    return nil unless s.key?("docs_checked")

    notified = s["notified"].to_i
    expired  = s["expired_flagged"].to_i
    checked  = s["docs_checked"].to_i

    parts = []
    parts << "#{notified} doc#{"s" if notified != 1} reported to team" if notified > 0
    parts << "#{expired} expired — action needed"                       if expired > 0
    parts << (checked > 0 ? "No action needed" : "All clear")          if parts.empty?
    parts.join(" · ")
  end

  # Descriptive narrative panel for EsignMonitorAgent expanded rows.
  # Replaces the generic stat pills with what the agent actually found and what
  # the user should do next.
  # Returns the findings list HTML for the "What the Agent Found" card.
  def esign_findings_html(summary)
    return nil if summary.blank?

    s = summary.transform_keys(&:to_s)
    return nil unless s.key?("docs_checked")

    checked  = s["docs_checked"].to_i
    notified = s["notified"].to_i
    expired  = s["expired_flagged"].to_i

    items = []

    if checked.zero? && expired.zero?
      items << "Pipeline is clean — no stuck or expired documents"
    else
      if checked > 0
        items << "Found #{checked} document#{"s" if checked != 1} stuck in 'requested' e-sign state"
        items << "Status report emailed to stakeholders listing #{notified} pending document#{"s" if notified != 1}"
      end

      if expired > 0
        items << "#{expired} document#{"s" if expired != 1} expired or voided — requires manual action"
      else
        items << "No expired or voided documents"
      end
    end

    content_tag(:ol, class: "mb-0 ps-3") do
      safe_join(items.map { |t| content_tag(:li, t) })
    end
  end

  # Returns the next-steps strings for the "Next Steps" card (nil if nothing to do).
  def esign_next_steps_items(summary)
    return nil if summary.blank?

    s = summary.transform_keys(&:to_s)
    return nil unless s.key?("docs_checked")

    expired = s["expired_flagged"].to_i

    steps = []
    steps << "Check your email — the agent has sent a full status report listing pending signatories for each stuck document. Contact the signatories directly to follow up." if s["notified"].to_i > 0
    steps << "Re-initiate e-signing manually for #{expired == 1 ? "the" : expired} expired or voided document#{"s" if expired != 1} — these cannot be automatically resent." if expired > 0
    steps.presence
  end

  # Renders the per-document esign issues as a styled table.
  # Filters out :info type entries — those are captured in the narrative summary cards.
  # For "notified" entries, renders pending_signers as individual pills.
  def format_esign_issues_table(issues)
    return "".html_safe if issues.blank?

    doc_issues = issues.reject { |i| (i["type"] || i[:type]).to_s == "info" }
    return "".html_safe if doc_issues.empty?

    thead = content_tag(:thead, class: "table-light") do
      content_tag(:tr) do
        content_tag(:th, "Document") +
          content_tag(:th, "Status", style: "width: 120px") +
          content_tag(:th, "Pending Signers / Notes")
      end
    end

    tbody = content_tag(:tbody) do
      safe_join(doc_issues.map do |issue|
        type    = (issue["type"] || issue[:type]).to_s
        sev     = (issue["severity"] || issue[:severity]).to_s
        name    = issue["name"] || issue[:name] || "—"
        msg     = issue["message"] || issue[:message]
        signers = issue["pending_signers"] || issue[:pending_signers] || []

        badge_html, _row_cls = esign_issue_badge(type, sev)

        # Build the signers/detail cell
        detail_html = if type == "notified" && signers.any?
                        safe_join(signers.map do |s|
                          s = s.is_a?(Hash) ? s.with_indifferent_access : {}
                          label = s[:label].presence || s[:email] || "—"
                          tip   = s[:email].present? && s[:label].present? ? s[:email] : nil
                          content_tag(:span, class: "esign-signer-pill", title: tip) do
                            content_tag(:i, "", class: "ti ti-user-circle me-1") + label
                          end
                        end)
                      else
                        content_tag(:span, msg, class: "small text-muted")
                      end

        content_tag(:tr) do
          content_tag(:td, class: "small fw-medium", style: "max-width: 220px") do
            content_tag(:i, "", class: "ti ti-file-text text-secondary me-1") + name
          end +
            content_tag(:td) { badge_html } +
            content_tag(:td) { detail_html }
        end
      end)
    end

    content_tag(:table, thead + tbody, class: "table table-sm table-bordered esign-doc-table mb-0")
  end

  # Converts a LONG_DESCRIPTION heredoc into a fully structured HTML panel.
  #
  # Parsing rules (applied to blank-line-separated blocks):
  #   • Blocks containing "• item" lines → pipeline-steps section
  #   • Blocks starting with "Config:" → config-badges section
  #   • All other blocks → intro paragraph
  #
  # Each bullet item may span multiple lines; continuation lines are joined
  # onto the preceding bullet automatically.
  def format_agent_description(text)
    return "".html_safe if text.blank?

    sections = parse_agent_description_sections(text)
    parts    = sections.filter_map { |s| render_agent_description_section(s) }
    safe_join(parts)
  end

  # Titles for agent run popups whose class name titleizes badly ("Cp Cs Extraction Agent")
  AGENT_RUN_TITLES = { "CpCsExtractionAgent" => "Run CP/CS Extraction Agent" }.freeze

  # The run popup's default title: a fixed one from AGENT_RUN_TITLES, else built from the class name
  def agent_run_modal_title(agent_type)
    AGENT_RUN_TITLES[agent_type] || "Run #{agent_type.underscore.humanize.titleize}"
  end

  # "Immediate Actions" cards for an agent's run popup (the KYC Request Updates pattern,
  # custom/action_summary_modal.scss): what clicking the run button will do. nil for an agent
  # without cards, so support_agents/_agent_run_modal falls back to its long description.
  def agent_run_action_summary(agent_type, submit_text)
    cards = case agent_type
            when "CpCsExtractionAgent" then cp_cs_run_cards
            when "KpiReportAnalystAgent" then kpi_report_analyst_run_cards
            end
    cards && action_summary(cards, action: submit_text)
  end

  # What KpiReportAnalystAgent does with one company
  def kpi_report_analyst_run_cards
    [
      ["blue", "ti-file-search", "Reads new KPI report documents",
       "PDF, Word, PowerPoint, Excel, images and scans on this company's latest KPI reports. Files it has already read are skipped."],
      ["green", "ti-notes", "Saves tagged notes on the company",
       "Each note has a quote with its page or cell, and the tag 'ai'. Everyone in your firm who can open this company sees them."],
      ["amber", "ti-alert-triangle", "Lists files it could not read",
       "For example a password-protected file, with the reason, so you can upload a readable copy."],
      ["grey", "ti-clock", "Runs in the background",
       "Progress shows as it runs. No email is sent, and nothing is shared with the company."]
    ]
  end

  # CP/CS run, as CpCsExtractionAgent / SideLetterObligationAgent behave: locate the tagged agreement,
  # keep only clause-cited items, save them pending review (re-runs never touch approved or rejected
  # items; a changed clause comes back as a new row), approved items become tasks with reminders, and a
  # finished run with results opens the investment's CP/CS Extraction tab
  def cp_cs_run_cards
    # The tag(s) the agent looks for, from its config ("SHA, SSA" → "SHA or SSA")
    agent = SupportAgent.find_by(entity_id: current_user.entity_id, agent_type: "CpCsExtractionAgent")
    tags = agent&.json_fields&.dig("investment_doc_tag").to_s.split(",").map(&:strip).compact_blank
    tag_text = tags.any? ? tags.to_sentence(two_words_connector: " or ", last_word_connector: " or ") : "the agent's agreement tag"
    [
      ["blue", "ti-file-search", "Reads this investment's agreement",
       "Documents tagged #{tag_text} are read, and each CP, CS and other obligation is pulled out with its source clause. Items with no clause are dropped."],
      ["amber", "ti-clipboard-check", "Saved as Pending review",
       "Nothing goes live yet: counsel approves, edits or rejects each one. A re-run never overwrites approved or rejected items; a changed clause comes back as a new row."],
      ["green", "ti-bell", "Approved items become tasks and alerts",
       "Each approved obligation gets a task (recurring where it repeats), and its owner is reminded before the due date."],
      ["grey", "ti-clock", "Runs in the background",
       "Progress shows as it runs. When obligations are found, the investment's CP/CS Extraction tab opens with them."]
    ]
  end

  private

  def esign_issue_badge(type, severity)
    case type
    when "notified"
      [content_tag(:span, class: "badge bg-primary") {
        content_tag(:i, "", class: "ti ti-mail me-1") + "Notified"
      }, nil]
    when "expired"
      [content_tag(:span, class: "badge bg-danger") {
        content_tag(:i, "", class: "ti ti-clock-x me-1") + "Expired / Voided"
      }, "table-danger"]
    else
      badge_css = severity == "success" ? "bg-success" : "bg-secondary"
      [content_tag(:span, type.humanize, class: "badge #{badge_css}"), nil]
    end
  end

  # Splits the text into typed sections.
  def parse_agent_description_sections(text)
    text.strip.split(/\n\n+/).map do |block|
      lines = block.strip.split("\n")
      if lines.any? { |l| l.strip.start_with?("•") }
        parse_bullets_block(lines)
      else
        joined = lines.map(&:strip).reject(&:empty?).join(" ")
        if joined.match?(/\AConfig:/i)
          { type: :config, text: joined.sub(/\AConfig:\s*/i, "") }
        else
          { type: :intro, text: joined }
        end
      end
    end
  end

  # Parses a block that contains "• bullet" lines, accumulating continuation lines.
  def parse_bullets_block(lines)
    header_lines = []
    items        = []
    current      = nil

    lines.each do |line|
      stripped = line.strip
      if stripped.start_with?("•")
        items << current if current
        current = stripped.sub(/\A•\s*/, "")
      elsif current.nil?
        header_lines << stripped unless stripped.empty?
      else
        current += " #{stripped}" unless stripped.empty?
      end
    end
    items << current if current

    { type: :steps, header: header_lines.join(" ").chomp(":"), items: items }
  end

  # Renders one parsed section into HTML.
  def render_agent_description_section(section)
    case section[:type]
    when :intro
      content_tag(:p, section[:text], class: "agent-about-intro")
    when :steps
      render_steps_section(section)
    when :config
      render_config_section(section)
    end
  end

  def render_steps_section(section)
    header_html = (content_tag(:div, section[:header], class: "agent-section-label") if section[:header].present?)

    step_tags = section[:items].each_with_index.map do |item, idx|
      if item.include?(" — ")
        title, body = item.split(" — ", 2)
      else
        title = item
        body  = nil
      end

      content_tag(:div, class: "agent-step") do
        badge = content_tag(:div, (idx + 1).to_s, class: "agent-step-num")
        inner = content_tag(:div, title, class: "agent-step-title")
        inner += content_tag(:div, body, class: "agent-step-body") if body.present?
        badge + content_tag(:div, inner)
      end
    end
    steps_html = safe_join(step_tags)

    content_tag(:div, class: "agent-steps-section") do
      safe_join([header_html, content_tag(:div, steps_html, class: "agent-steps")])
    end
  end

  def render_config_section(section)
    # Extract the first token of each comma-separated clause as the param name
    param_names = section[:text].split(/,\s*(?=[a-z_]+[\s(])/).filter_map do |clause|
      clause.strip.split(/[\s(]/)[0]
    end.reject(&:empty?).uniq

    badges = safe_join(param_names.map { |p| content_tag(:span, p, class: "agent-config-badge") }, " ")

    content_tag(:div, class: "agent-config-section") do
      content_tag(:span, "Config", class: "agent-section-label me-2") + badges
    end
  end
end
