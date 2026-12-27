# frozen_string_literal: true

# Reads the documents on a portfolio company's latest KPI reports and saves what an analyst should know as tagged
# notes on the company. PortfolioCompanyAgent checks that a KPI report arrived; this agent reads what is in it.
#
# Each file is read once (KpiDocumentRead). A file that can't be read is named in the run with its reason and leaves
# the run Blocked, never "nothing found"; the next run tries it again.
#
# json_fields: reports_to_read, kpi_tag_list, max_notes_per_report, available_tags (SupportAgentsSetupService)
#
# @see KpiDocumentReader   what can be read, and how
# @see KpiDocumentFindings what is asked, and how quotes are checked
class KpiReportAnalystAgent < SupportAgentService
  DESCRIPTION = "Reads the documents on portfolio companies' KPI reports and saves the important points as tagged notes on each company."

  LONG_DESCRIPTION = <<~DESC
    Reads new documents on each portfolio company's latest KPI reports, and writes the points an analyst should
    know as tagged notes on the company.

    Steps:
    • Find Documents — looks at the latest KPI reports and picks the files not read before. A replaced file is read again.
    • Read Documents — reads PDF, Word, PowerPoint, Excel, images and scans, and picks out risks, customers, hiring,
      fundraising and other commentary. A point is kept only when its quote is really in the document.
    • Save Notes — saves the most important points as notes with their quote, page or cell, and tags.
    • Save Report — lists what was read, and any file that could not be read with the reason.

    Config: reports_to_read, kpi_tag_list (Actual/Budget/IC), max_notes_per_report, available_tags.
  DESC

  SINGLE_LONG_DESCRIPTION = LONG_DESCRIPTION

  STEP_LABELS = {
    initialize_agent: "Initialize",
    find_documents: "Find Documents",
    read_documents: "Read Documents",
    save_notes: "Save Notes",
    generate_progress_reports: "Save Report"
  }.freeze

  HAS_DOCUMENT = <<~SQL.squish.freeze
    EXISTS (SELECT 1 FROM documents WHERE documents.owner_type = 'KpiReport' AND documents.owner_id = kpi_reports.id
            AND documents.deleted_at IS NULL AND documents.name <> ?)
  SQL
  AGENT_TAG = "ai"
  DEFAULT_TAGS = %w[risk customers hiring fundraising financials product legal operations].freeze
  DEFAULT_REPORTS = 2
  DEFAULT_MAX_NOTES = 8
  # Documents sent to the AI for one company in one run; the rest wait for the next. A file that can't be opened costs
  # no AI call and doesn't count, so such files never keep the others waiting
  MAX_DOCUMENTS_PER_RUN = 20
  # The copy KpiReport#import_kpis makes of the workbook, again on every import
  WORKBOOK_COPY = "KPIs.csv"
  # How many earlier notes the AI is shown, so it does not repeat them
  KNOWN_NOTES = 40

  step :initialize_agent
  step :find_documents
  step :read_documents
  step :save_notes
  step :generate_progress_reports

  # The firm's portfolio companies that have a KPI report, or the one company a run names
  def targets(entity_id)
    return [entity_id] if entity_id.is_a?(ActiveRecord::Base)

    Investor.where(entity_id:, category: "Portfolio Company")
            .where(id: KpiReport.where(entity_id:).select(:portfolio_company_id))
  end

  # Whether the model takes this kind of input ("image", "pdf"). A model the registry knows nothing about counts as yes
  def self.model_accepts?(model, kind)
    inputs = Array(RubyLLM.models.find(model).modalities&.input).map(&:to_s)
    inputs.empty? || inputs.include?(kind)
  rescue RubyLLM::Error
    true
  end

  def self.config_issues(support_agent)
    model = support_agent.effective_model
    missing = { "image" => "images", "pdf" => "scanned pages" }.reject { |kind, _| model_accepts?(model, kind) }.values
    return [] if missing.empty?

    ["The AI model '#{model}' can't look at #{missing.to_sentence}, so those are reported as not read. Choose another AI Model on the agent edit page."]
  end

  private

  def initialize_agent(ctx, target: nil, **)
    super
    return refuse_run(ctx) unless @support_agent.enabled? && @support_agent.entity_flag_enabled?
    # Only a portfolio company has KPI reports
    return false unless target.is_a?(Investor) && target.category == "Portfolio Company"

    # A scheduled or all-companies run starts without a step report. It gets one too: that is where a person sees which
    # file could not be read, and starting it afresh clears an earlier run's cancellation
    report = ctx[:support_agent_report] ||= initialize_report_with_steps({}, model: target, support_agent: @support_agent, user_id: ctx[:user_id])
    mark_step_running(report, :initialize_agent)

    ctx[:investor] = target
    ctx[:issues] = { document_issues: [], note_issues: [] }
    # What each document gave: { document:, kpi_report:, file_key:, findings: }
    ctx[:read] = []

    mark_step_success(report, :initialize_agent, message: "Initialized for #{target}")
    true
  end

  # The agent is switched off, or the firm doesn't have it. A run someone is watching must say so, not stay "Running"
  def refuse_run(ctx)
    if (report = ctx[:support_agent_report])
      message = @support_agent.enabled? ? "This agent is not enabled for your firm. Contact support to enable it." : "This agent is switched off on its settings page."
      mark_step_failed(report, :initialize_agent, message:)
      finalize_report(report, status: "blocked", failed_step: "initialize_agent")
    end
    false
  end

  def find_documents(ctx, investor:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :find_documents)

    # The files on the latest KPI reports that were not read before
    documents = kpi_reports(investor).flat_map { |kpi_report| readable_documents(kpi_report) }
    ctx[:documents] = KpiDocumentRead.unread(documents)

    message = ctx[:documents].any? ? "#{ctx[:documents].size} new document(s) to read" : "No new documents since the last run"
    ctx[:issues][:document_issues] << { type: :info, message:, severity: :success }
    mark_step_success(report, :find_documents, message:, count: ctx[:documents].size)
    true
  end

  def read_documents(ctx, investor:, documents:, **)
    report = ctx[:support_agent_report]
    return skip_step(report, :read_documents, "No new documents") if documents.empty?

    mark_step_running(report, :read_documents)
    known = known_notes(investor)
    # Files not read, or read only in part, for the step's table
    problems = []
    sent_to_ai = 0

    documents.each do |document|
      # A cancelled run makes no more AI calls
      raise Cancelled, "Cancelled by user" if cancelled?(report)
      break if sent_to_ai >= MAX_DOCUMENTS_PER_RUN

      # One file's failure never stops the others
      sent_to_ai += 1
      result = read_document(document, investor, known)
      ctx[:read] << result.except(:skipped)
      known += result[:findings].map(&:title)
      problems << [document, "Read in part. Left out: #{result[:skipped].to_sentence}"] if result[:skipped].any?
    rescue Cancelled
      raise
    rescue KpiDocumentReader::Unreadable => e
      sent_to_ai -= 1
      ctx[:unreadable] = ctx[:unreadable].to_i + 1
      problems << [document, e.message]
      ctx[:issues][:document_issues] << { type: :error, message: "#{document.name} could not be read. #{e.message}", severity: :blocking }
    rescue StandardError => e
      # The AI service failing, or an answer that made no sense: the file stays unread, so the next run tries again
      Rails.logger.error { "[KpiReportAnalystAgent] document #{document.id}: #{e.class} #{e.message}" }
      problems << [document, "The AI could not finish reading it. The next run tries again."]
      ctx[:issues][:document_issues] << { type: :error, message: "#{document.name} could not be read this time. The next run tries again.", severity: :blocking }
    end

    finish_reading(ctx, report, problems, waiting: documents.size - sent_to_ai - ctx[:unreadable].to_i)
    true
  end

  # Saves each KPI report's most important findings, up to its limit
  def save_notes(ctx, investor:, read:, **)
    report = ctx[:support_agent_report]
    return skip_step(report, :save_notes, "Nothing was read") if read.empty?

    mark_step_running(report, :save_notes)
    saved = 0
    left_out = 0
    failed = []

    read.group_by { |entry| entry[:kpi_report] }.each_value do |entries|
      # The limit is for the whole KPI report, so one long document can't crowd out a serious point in another
      ranked = entries.flat_map { |entry| entry[:findings] }.sort_by { |finding| -finding.importance }
      keep = ranked.first(max_notes).to_set(&:object_id)
      left_out += ranked.size - keep.size
      entries.each do |entry|
        saved += save_document_notes(ctx, investor, entry, entry[:findings].select { |finding| keep.include?(finding.object_id) })
      rescue StandardError => e
        # For example a document deleted while the run was reading: the other documents' notes are still saved
        Rails.logger.error { "[KpiReportAnalystAgent] saving notes of document #{entry[:document].id}: #{e.class} #{e.message}" }
        failed << entry[:document].name
        ctx[:issues][:note_issues] << { type: :error, message: "The notes from #{entry[:document].name} could not be saved. The next run tries again.", severity: :blocking }
      end
    end

    ctx[:notes_count] = saved
    message = "#{saved} note(s) saved"
    message += ". #{left_out} less important point(s) left out" if left_out.positive?
    message += ". Could not save the notes from #{failed.to_sentence}" if failed.any?
    ctx[:issues][:note_issues] << { type: :info, message:, severity: :success }
    broadcast_step(report, :save_notes, status: failed.any? ? :failed : :success, message:, count: saved)
    true
  end

  def generate_progress_reports(ctx, investor:, support_agent:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :generate_progress_reports)
    # The base class saves the issues, and Blocked when one of them is blocking
    super(ctx, model: investor, support_agent:)

    report = ctx[:support_agent_report]
    status = report.final_status
    report.json_fields = report.json_fields.merge("notes_count" => ctx[:notes_count].to_i)
    report.json_fields_will_change!
    report.save!
    mark_step_success(report, :generate_progress_reports, message: "Report saved")
    finalize_report(report, status:)
    true
  end

  # ── Finding documents ──────────────────────────────────────────────────────

  # The latest KPI reports of the chosen tag that have a document. An import makes more reports for the same date (each
  # month, year to date) with no documents, and those must not use up the limit. One the company is still filling in is
  # left until it is submitted
  def kpi_reports(investor)
    count = setting("reports_to_read").to_i
    investor.portfolio_kpi_reports
            .where(entity_id: @support_agent.entity_id, tag_list: setting("kpi_tag_list").presence || "Actual")
            .where("kpi_reports.enable_portco_upload = ? OR kpi_reports.status IN (?)", false, %w[submitted reviewed])
            .where(HAS_DOCUMENT, WORKBOOK_COPY)
            .includes(documents: :folder).order(as_of: :desc, id: :desc).limit(count.positive? ? count : DEFAULT_REPORTS)
  end

  def readable_documents(kpi_report)
    kpi_report.documents.select do |document|
      # A private folder is closed to most of the team, and a note is not: its files are left alone
      document.file.present? && document.name != WORKBOOK_COPY && !document.template && document.from_template_id.nil? && !document.folder&.private
    end
  end

  # ── Reading ────────────────────────────────────────────────────────────────

  def read_document(document, investor, known)
    kpi_report = document.owner
    file_key = KpiDocumentRead.file_key_for(document)

    KpiDocumentReader.open(document) do |content|
      leave_out_unseen(content)
      # A new chat for each document: one that carried on would send every earlier document again
      chat = LlmService.ruby_llm_chat(entity: @support_agent.entity, model: @support_agent.effective_model, owner: investor)
      reader = KpiDocumentFindings.new(chat:, content:, company: investor.investor_name, period: kpi_report.label,
                                       document_name: document.name, tags: note_tags, known:)
      findings = reader.call
      Rails.logger.info { "[KpiReportAnalystAgent] document #{document.id}: #{findings.size} finding(s), #{reader.dropped} without a matching quote" }
      { document:, kpi_report:, file_key:, findings:, skipped: content.skipped }
    end
  end

  # Takes out the pages and pictures the firm's AI model can't look at, and says so
  def leave_out_unseen(content)
    model = @support_agent.effective_model
    unseen = content.visuals.reject { |visual| self.class.model_accepts?(model, File.extname(visual.path) == ".pdf" ? "pdf" : "image") }
    return if unseen.empty?

    message = "The AI model '#{model}' can't look at images or scans. Choose another AI Model for this agent."
    raise KpiDocumentReader::Unreadable, message if content.parts.empty?

    content.visuals -= unseen
    content.skipped << "#{unseen.flat_map(&:labels).to_sentence} (the AI model can't look at scans)"
  end

  # @param waiting [Integer] documents over the limit, left for the next run
  def finish_reading(ctx, report, problems, waiting:)
    message = "#{ctx[:read].size} of #{ctx[:documents].size} document(s) read"
    message += ". #{waiting} more will be read on the next run" if waiting.positive?
    ctx[:issues][:document_issues] << { type: :info, message:, severity: :success }

    failed = ctx[:read].size + waiting < ctx[:documents].size
    records = problems.map { |document, reason| { "name" => document.name, "link" => routes.document_path(document), "reason" => reason } }
    broadcast_step(report, :read_documents, status: failed ? :failed : :success, message:, failed_records: records.presence)
  end

  # What the agent already wrote on this company, newest first
  def known_notes(investor)
    Note.where(owner: investor, entity_id: @support_agent.entity_id).where("tags REGEXP ?", "(^|,)#{AGENT_TAG}(,|$)")
        .with_all_rich_text.order(on: :desc, id: :desc).limit(KNOWN_NOTES)
        .map { |note| note.details.to_plain_text.squish.truncate(200) }
  end

  # ── Saving ─────────────────────────────────────────────────────────────────

  # One document's notes and the mark that it was read, together or not at all. The lock keeps a scheduled run and a
  # manual one from both saving the same document's notes
  def save_document_notes(ctx, investor, entry, findings)
    document, file_key = entry.values_at(:document, :file_key)

    Chewy.strategy(:atomic) do
      document.with_lock do
        next 0 if KpiDocumentRead.exists?(document_id: document.id, file_key:)

        author = author_for(entry[:kpi_report], ctx[:user_id])
        findings.each do |finding|
          Note.create!(owner: investor, entity_id: @support_agent.entity_id, user: author, on: entry[:kpi_report].as_of,
                       tags: [AGENT_TAG, finding.tag].compact.join(","), details: note_html(finding, entry), written_by_agent: true)
        end
        KpiDocumentRead.record!(document, file_key:, notes_count: findings.size)
        findings.size
      end
    end
  end

  # A note needs an author from the firm: whoever ran the agent, else whoever made the KPI report, else an admin.
  # The note itself says the agent wrote it
  def author_for(kpi_report, user_id)
    team = User.where(entity_id: @support_agent.entity_id)
    team.find_by(id: user_id) || team.find_by(id: kpi_report.user_id) || team.company_admins.first || team.first
  end

  def note_html(finding, entry)
    document, kpi_report = entry.values_at(:document, :kpi_report)
    html = ApplicationController.helpers
    source = html.safe_join([
                              "Source: ", html.link_to(document.name, routes.document_path(document)), ", #{finding.where}, ",
                              html.link_to("KPI report #{kpi_report.label}", routes.kpi_report_path(kpi_report)), ". Written by #{@support_agent.name} (AI)."
                            ])
    # safe_join and tag escape the AI's words and the document's
    html.safe_join([
      html.tag.div(html.tag.strong(finding.title)),
      html.tag.div(finding.detail),
      html.tag.blockquote(finding.quote),
      (html.tag.div(html.tag.em("Read from an image or scan, please check it against the document.")) unless finding.checked),
      html.tag.div(source)
    ].compact)
  end

  # ── Settings ───────────────────────────────────────────────────────────────

  def setting(name) = (@support_agent.json_fields || {})[name].to_s.strip

  def max_notes
    count = setting("max_notes_per_report").to_i
    count.positive? ? count : DEFAULT_MAX_NOTES
  end

  # Tags longer than a note can hold (100 characters with "ai,") are left out
  def note_tags
    @note_tags ||= setting("available_tags").downcase.split(",").map(&:strip).compact_blank.select { |tag| tag.length <= 90 }.presence || DEFAULT_TAGS
  end

  def routes = Rails.application.routes.url_helpers

  def skip_step(report, step_id, message)
    mark_step_skipped(report, step_id, message:)
    true
  end
end
