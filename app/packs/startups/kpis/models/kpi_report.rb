class KpiReport < ApplicationRecord
  include WithCustomField
  include ForInvestor
  include WithFolder
  include Workflowable

  # The KPI report journey: a step bar on requested reports (kpi_reports/_journey), live updates.
  # Worked examples H3 — openspec/changes/kpi-report-journey/design.md#worked-examples
  has_journey

  attr_accessor :delete_kpis, :upload_new_kpis, :update_existing_kpis

  PERIODS = ["Month", "Quarter", "Half Year", "Year", "YTD"].freeze

  # File types the KPI workbook upload accepts (Uppy restriction; the server re-checks via Roo).
  WORKBOOK_FILE_TYPES = %w[.xlsx .xls .csv].freeze

  # Maximum number of KPI workbook files per report (multi-file upload).
  # @see openspec/changes/kpi-multi-file-upload/lld.md#schema-detail
  MAX_KPI_FILES = 10

  # Outcome of the import that follows a portco submission (import_status column):
  #   pending  → submitted, ImportKpiWorkbookJob not finished yet
  #   imported → data staged (unapproved); the fund has been notified
  #   failed   → the import hit blocking errors; the report was reopened (draft_saved) for the portco
  IMPORT_STATUSES = %w[pending imported failed].freeze

  # Lifecycle of a portco self-reporting request.
  # shell_created → link_sent → draft_saved → submitted → reviewed
  enum :status, {
    shell_created: 'shell_created',
    link_sent: 'link_sent',
    draft_saved: 'draft_saved',
    submitted: 'submitted',
    reviewed: 'reviewed'
  }, prefix: :status

  STANDARD_COLUMNS = {
    "As Of; date-col" => "as_of; date-col",
    "Period; text-col" => "period; text-col",
    "Notes; text-col" => "notes; text-col",
    "User; text-col" => "user_name; text-col",
    "For; text-col" => "entity_name; text-col"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = {
    "Status; text-col" => "status; text-col",
    "Tags; text-col" => "tag_list; text-col"
  }.freeze

  TAG_LIST = {
    "Actual" => "Actual",
    "Budget" => "Budget",
    "IC" => "IC"
  }.freeze

  belongs_to :entity
  # This is in case the fund is uploading the kpis
  belongs_to :portfolio_company, class_name: "Investor", optional: true
  attr_readonly :portfolio_company_id # never moves to another portfolio company (funds_api_security_policy_plan.md, B)
  belongs_to :owner, class_name: "Entity", optional: true
  belongs_to :user
  has_many :kpis, dependent: :destroy
  has_many :access_rights, as: :owner, dependent: :destroy
  has_many :import_uploads, as: :owner, dependent: :destroy

  validates :period, length: { maximum: 12 }
  validates :as_of, presence: true
  # validates unique kpi report for the entity, period and portfolio_company combination
  validates_uniqueness_of :as_of, scope: %i[entity_id portfolio_company_id period tag_list as_of], message: "A KPI Report for this period already exists for this entity", if: -> { entity_id.present? && period.present? }

  accepts_nested_attributes_for :kpis, reject_if: :all_blank, allow_destroy: true

  scope :for_user, ->(user) { where(entity_id: user.entity_id) }
  scope :for_both, ->(user) { KpiReport.from("(#{for_investor(user).to_sql} UNION #{for_user(user).to_sql}) as kpi_reports") }
  scope :actuals, -> { where(tag_list: "Actual") }
  scope :budgets, -> { where(tag_list: "Budget") }
  scope :ics, -> { where(tag_list: "IC") }
  # Reports that portcos have not yet submitted — used to filter bulk reminders.
  scope :not_submitted, -> { where.not(status: %w[submitted reviewed]) }
  # The company was asked and its figures are not in. Figures our own team entered on an open request are in, and saving them makes the report a
  # draft: approved figures tell that draft from one the company has started and not submitted. A report sent back to the company still holds the
  # figures it was sent back for: only what was written after that counts as an answer
  scope :owed, lambda {
    figures = "SELECT 1 FROM kpis WHERE kpis.kpi_report_id = kpi_reports.id AND (kpi_reports.reopened_at IS NULL OR kpis.updated_at > kpi_reports.reopened_at)"
    where(enable_portco_upload: true)
      .where("(kpi_reports.status = 'draft_saved' AND NOT EXISTS (#{figures} AND kpis.status = 'approved')) OR (kpi_reports.status = 'link_sent' AND NOT EXISTS (#{figures}))")
  }
  scope :late, -> { owed.where(due_on: ...Time.zone.today) }
  scope :portco_pending, -> { where(enable_portco_upload: true).not_submitted }

  # @!method kpi_files
  #   @return [ActiveRecord::Relation<Document>] KPI workbook documents attached to this report,
  #     ordered by position for multi-file upload. Single-file legacy reports return one document.
  #   @see openspec/changes/kpi-multi-file-upload/lld.md#method-contracts
  delegate :kpi_files, to: :documents

  def self.custom_fields
    JSON.parse(ENV.fetch("KPIS", nil)).keys.map(&:titleize).sort
  end

  # Fixed when the report is asked for: a later change of the setting does not rewrite what was already asked. Reports asked for before due
  # dates existed keep none, and are never called late
  before_save :set_due_on
  def set_due_on
    return unless enable_portco_upload? && tag_list == "Actual" && as_of.present? && portfolio_company.present?

    # Made, first asked for (an empty report may be made long before), or moved to another period
    asked_now = new_record? || will_save_change_to_enable_portco_upload? || (will_save_change_to_link_sent_at? && link_sent_at_in_database.nil?)
    return unless asked_now || (due_on.present? && will_save_change_to_as_of?)

    days = days_to_report
    self.due_on = fair_due_date(as_of + days.days) if days
  end

  # Days a company is given when the ordinary date has passed or is close: a December report first asked for in June was late the day it was
  # asked for, and so was one reopened after its date
  DAYS_TO_ANSWER = 7
  def fair_due_date(date) = date && [date, Time.zone.today + DAYS_TO_ANSWER.days].max

  # The company's own number, a custom field as kpi_currency is, comes before the firm's. "60 days" is 60; nought is no number
  # @return [Integer, nil]
  def days_to_report
    own = portfolio_company.json_fields&.dig("kpi_days_to_report").to_s[/\A\s*(\d{1,3})(?:\.0+)?\s*(?:days?)?\s*\z/i, 1].to_i
    own.between?(1, 365) ? own : entity.entity_setting&.kpi_days_to_report
  end

  # @return [Boolean] the instance form of the scope `late`
  def late? = due_on.present? && due_on.past? && self.class.owed.exists?(id:)

  after_commit :import_kpis
  def import_kpis
    if %w[1 true].include?(delete_kpis)
      self.delete_kpis = false
      # Delete all existing kpis for this report
      kpis.delete_all
      Rails.logger.info "Deleted existing KPIs for KpiReport #{id}"
    end

    self.update_existing_kpis = true if %w[1 true].include?(update_existing_kpis)

    if %w[1 true].include?(upload_new_kpis)
      self.upload_new_kpis = false
      # Changed: use kpi_files scope (multi-file upload) instead of single-file .first lookup
      ImportKpiWorkbookJob.perform_later(id, user_id, update_existing_kpis: update_existing_kpis) if kpi_files.any?

      # Delete any prev csv files
      documents.where(name: "KPIs.csv").delete_all
      # Convert the kpis to csv
      convert_kpis_to_csv
    else
      # If no new kpis are uploaded, we will not import any kpis
      Rails.logger.info "skipping ImportKpiWorkbookJob for KpiReport #{id}"
    end
  end

  # Tells the fund a portco submission has been staged. Called by ImportKpiWorkbookJob after a clean
  # import (never from the request that flipped the status — see kpi_reports_controller#update), so
  # "submitted" in the fund's inbox always means "and the data is there".
  # Changed: respect portfolio_company.managed_by before falling back to Kpi-tagged / all employees,
  # matching the cascade WorkflowAutoReminderJob.owners_for already uses via workflow_override_owners.
  # Idempotent via fund_notified_at.
  def notify_fund_of_submission!
    return if fund_notified_at.present?

    recipients = fund_kpi_recipients
    recipients.each do |employee|
      KpiReportSubmittedNotifier.with(record: self, entity_id: entity_id).deliver_later(employee)
    end
    update_columns(fund_notified_at: Time.current)
  end

  # Tells the fund a portco submission could not be imported (post-gate failure — rare) and reopens the
  # report so the portco can fix and resubmit; reminders resume because the status leaves `submitted`.
  # Changed: respect portfolio_company.managed_by before falling back to Kpi-tagged / all employees.
  def reopen_after_failed_import!
    # An undo for the KPI report journey: back to "Submit KPIs" (X4)
    journey_undo(note: "Import failed — reopened for the portco") do
      # Sent on time and turned back by us: not late from the old date
      update_columns(status: 'draft_saved', import_status: 'failed', submitted_at: nil, due_on: fair_due_date(due_on))
    end
    recipients = fund_kpi_recipients
    recipients.each do |employee|
      KpiReportImportFailedNotifier.with(record: self, entity_id: entity_id).deliver_later(employee)
    end
  end

  # Fund-side "reopen and ask for re-upload": reset to link_sent, clear submission markers, re-send
  # the magic link. Sets link_sent (not draft_saved) because SendPortcoNotification immediately
  # re-sends the portco notification — the report is waiting on the portco, not in a draft state.
  #
  # @param entity_id_for_notification [Integer] the fund entity id for notification routing
  # @param actor [User, nil] the user performing the reopen (for journey audit)
  # @return [void]
  def reopen_for_portco!(entity_id_for_notification, actor: nil)
    # An undo for the KPI report journey: back to "Submit KPIs", later sign-offs reset, and the
    # completion email can be sent again (E12)
    journey_undo(note: "Reopened for the portco to upload again", actor:) do
      update_columns(status: 'link_sent', reopened_at: Time.current, submitted_at: nil, import_status: nil, fund_notified_at: nil, due_on: fair_due_date(due_on))
    end
    SendPortcoNotification.call(model: self, entity_id: entity_id_for_notification)
  end

  # Stores a workbook verdict (validation_result) for display. A check never replaces the import's verdict
  # for the same document, nor for a file that was never saved (no document_id: picked in the uploader,
  # checked, then abandoned): the import is what actually happened to the attached workbook, and a check
  # cannot see failures that only happen while saving (it never looks up period reports). The stored
  # verdict is read under a row lock, so a check and the import finishing together cannot both win.
  # openspec/changes/fix-kpi-import-wide-row-sort/report.md (Fix B1)
  # Changed: multi-file verdicts have no top-level 'document_id' — they store per-file
  # results under 'files'. The guard must also protect multi-file import verdicts from
  # being overwritten by a re-check (source: 'document').
  def store_verdict!(verdict)
    self.class.transaction do
      stored = self.class.lock.where(id:).pick(:validation_result) || {}
      has_import = stored["source"] == "import"
      # Multi-file imports have 'files' hash; single-file imports have 'document_id'.
      # Either shape means the import covered the attached workbook(s).
      stored_multi = stored["files"].is_a?(Hash)
      has_doc_ref = stored["document_id"].present? || stored_multi
      # When stored is a multi-file import verdict, block re-checks for files the import
      # already covered (listed in the 'files' hash). A check of a NEW workbook (different
      # document_id not in 'files') should replace the old import — the user swapped the file.
      same_or_subset = if stored_multi
                         verdict["document_id"].blank? || stored["files"].key?(verdict["document_id"].to_s)
                       else
                         verdict["document_id"].blank? ||
                           stored["document_id"].to_s == verdict["document_id"].to_s
                       end
      next if has_import && verdict["source"] != "import" && has_doc_ref && same_or_subset

      update_columns(validation_result: verdict, validated_at: Time.current)
    end
  end

  # Portco has no non-computed KPI mappings — nothing can be imported from any workbook (§2.7).
  # SG1 — whether the recipient of a "Fill KPI Report" link (ApplicationRecord.find_by_signed_id_for_user)
  # may still use it. Every sender (SendPortcoNotification, KpiReportCreateShell,
  # GeneratePeriodicKpiReportsJob) mails the portfolio company's approved contacts
  # (Investor#notification_users), so the link works only while the recipient still is one: once
  # the fund removes their access to the portfolio company, the link stops (SG1-X2).
  # Worked example SG1 — docs/security/privilege_login_as_signed_links_fixes.md
  #
  # @param user [User] the link's recipient (already known to be active)
  # @return [Boolean]
  def shared_link_allowed_for?(user)
    # A report with no portfolio company was never sent a link
    return false if portfolio_company_id.blank?

    # SG1-H1 — still an approved contact of the portfolio company
    InvestorAccess.approved.exists?(investor_id: portfolio_company_id, user_id: user.id)
  end

  def no_kpi_mappings?
    portfolio_company.present? && portfolio_company.investor_kpi_mappings.not_compute.none?
  end

  # Changed: loop over all KPI files for multi-file CSV conversion (was single-file .first)
  def convert_kpis_to_csv
    if kpi_files.any?
      kpi_files.each do |kpi_file|
        ConvertKpiToCsvJob.perform_later(id, user_id, kpi_file.id)
      end
    else
      Rails.logger.warn "No KPIs document found for KpiReport #{id}"
    end
  end

  # ── Journey ────────────────────────────────────────────────────────────────
  # Design: openspec/changes/kpi-report-journey/design.md (card ① Request, card ⑥ Who is told)

  # KPI reports never pick up a journey from a save: an import creates one report per period (and
  # roll-up) it finds, through the same model, and only the caller knows whether a report is a request.
  # So the Workflowable callbacks do nothing here, and the request entry points call start_journey!
  # (design Decision 1). Worked examples H3, E2 — openspec/changes/kpi-report-journey/design.md#worked-examples
  def apply_workflow_auto_assignment; end

  def apply_workflow_auto_assignment_on_update; end

  # Starts this report's journey — runs the entity's KPI report auto-assignment rules, which launch the
  # template (first evaluation, no email). Called by the request entry points only: the New KPI Report
  # screen, KpiReportCreateShell, SendPortcoNotification, and ImportKpiWorkbookJob for the report the
  # workbook was uploaded on (never the reports that import creates for other periods).
  # A no-op for a report without a portfolio company, a portfolio company that isn't one, or a report
  # that already has a journey. Never raises: a request must not fail because of its journey.
  # Worked examples H3, E3, E18 — openspec/changes/kpi-report-journey/design.md#worked-examples
  def start_journey!(actor = nil)
    return if portfolio_company.blank? || portfolio_company.category != "Portfolio Company"
    return if workflow_assignment.present?

    WorkflowAutoAssignmentService.call(workflowable: self, launched_by: actor)
  rescue StandardError => e
    Rails.logger.warn("[KpiReport#start_journey!] KpiReport##{id}: #{e.class}: #{e.message}")
    nil
  end

  # The portfolio company's manager beats the step's owner and actors for this report's journey (H7)
  def workflow_override_owners
    [portfolio_company&.managed_by].compact
  end

  # KPI reports have no audit trail and user_id is overwritten by portco saves, so "the creator" isn't
  # knowable: with no manager and no step owner, every employee tagged Kpi is reminded (E8)
  def workflow_default_owners
    @workflow_default_owners ||= entity.employees.with_tag("Kpi").where(active: true).to_a
  end

  # @return [Array<User>] fund-side recipients for KPI notifications (submission, import failure).
  # Changed: same cascade as WorkflowAutoReminderJob.owners_for — managed_by first, then Kpi-tagged,
  # then all employees. This ensures the "Managed by" dropdown on the portfolio company form is
  # respected for all fund-side KPI emails, not just journey reminders and completion emails.
  def fund_kpi_recipients
    manager = portfolio_company&.managed_by
    return [manager] if manager&.active?

    tagged = entity.employees.with_tag('Kpi').to_a
    return tagged if tagged.any?

    entity.employees.to_a
  end

  # Every undo also clears the completion email record, so it can be sent again once the report is
  # complete again (E12). journey_undo ends here too, so this covers every undoing action.
  def journey_undo_evaluate(note:, started_at:, actor: nil)
    update_columns(completion_notified_at: nil) if completion_notified_at.present?
    super
  end

  # The portfolio company's reports that have a journey, for portco-wide changes (approvals, mapping
  # changes): Workflowable.journey_progress_for already skips reports without one in SQL.
  # Worked examples H10 — openspec/changes/kpi-report-journey/design.md#worked-examples
  def self.journey_progress_for_portco(entity_id, portfolio_company_id, actor: nil)
    return if portfolio_company_id.blank?

    journey_progress_for(where(entity_id:, portfolio_company_id:).select(:id), actor:)
  rescue StandardError => e
    Rails.logger.warn("[KpiReport.journey_progress_for_portco] pc #{portfolio_company_id}: #{e.class}: #{e.message}")
  end

  # The undo version, for portco-wide undoing actions (unapprove a KPI, delete a mapping): every report
  # of the portfolio company with a live journey moves back as needed and has its completion email
  # record cleared. started_at must be taken before the action changed anything.
  # Worked examples E13, E16 — openspec/changes/kpi-report-journey/design.md#worked-examples
  def self.journey_undo_for_portco(entity_id, portfolio_company_id, note:, started_at:, actor: nil)
    return if portfolio_company_id.blank?

    with_journey = WorkflowInstance.evaluated.where(workflowable_type: name).where.not(status: :archived)
    where(entity_id:, portfolio_company_id:).where(id: with_journey.select(:workflowable_id)).find_each do |report|
      report.journey_undo_evaluate(note:, started_at:, actor:)
    end
  end

  def custom_kpis
    if form_type
      my_kpis = kpis.to_a
      form_type.form_custom_fields.each do |custom_field|
        kpis << Kpi.new(name: custom_field.name, entity_id:) unless custom_field.field_type == "File" || my_kpis.any? { |kpi| kpi.custom_form_field.id == custom_field.id }
      end
    end
    kpis
  end

  def name
    if portfolio_company_id.present?
      "#{portfolio_company.investor_name} - #{as_of}"
    else
      "#{entity.name} - #{as_of}"
    end
  end

  def for_name
    if portfolio_company_id.present?
      portfolio_company.investor_name
    else
      entity.name
    end
  end

  def to_s
    name
  end

  def document_list
    entity.entity_setting.kpi_doc_list
  end

  def folder_path
    if portfolio_company.present?
      "#{portfolio_company.folder_path}/KPIs/#{name.delete('/')}"
    else
      "/KPIs/#{name.delete('/')}"
    end
  end

  def access_rights_changed(access_right)
    # For the specific case of KpiReport, we need to ensure that when the startup give access right to the report, then the startup is registered as a portfolio_company in the fund investor
    if access_right.deleted_at.blank?
      access_right.investors.each do |investor|
        # Setup the portfolio company in the investor if required
        portfolio_company = investor.investor_entity.investors.find_or_initialize_by(investor_entity_id: entity_id, category: "Portfolio Company", primary_email: entity.primary_email)
        portfolio_company.save if portfolio_company.new_record?
        # Update the investor kpi mappings for the portfolio_company
        InvestorKpiMapping.create_from(portfolio_company.entity, self)
      end
    end
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[as_of period tag_list owner_id portfolio_company_id status]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[kpis entity portfolio_company]
  end

  def self.grid(kpi_reports)
    Kpi.where(kpi_report_id: kpi_reports.unscope(:order).pluck(:id)).group_by(&:name)
  end

  def investor_for(for_entity_id)
    if portfolio_company_id.present?
      portfolio_company
    else
      Investor.find_by(entity_id: for_entity_id, investor_entity_id: entity_id)
    end
  end

  # Used by the KpiExtractorService to create a new KpiReport

  QUARTER_TO_MONTH = {
    "Q1" => 1,   # January
    "Q2" => 4,   # April
    "Q3" => 7,   # July
    "Q4" => 10   # October
  }.freeze

  DATES_MAP = [
    { input: "Q1 2024", output: "01-01-2024" },
    { input: "Q3 2024", output: "01-07-2024" },
    { input: "Jan 24", output: "01-01-2024" },
    { input: "January 24", output: "01-01-2024" },
    { input: "May 22", output: "01-05-2022" },
    { input: "CY-2024", output: "01-01-2024" },
    { input: "CY-2025", output: "01-01-2025" }
  ].freeze

  def label
    if tag_list.present?
      "#{period}-#{as_of.strftime('%m-%y')}-#{tag_list}"
    else
      "#{period}-#{as_of.strftime('%m-%y')}"
    end
  end

  # @return [Boolean] true when the report has zero KPIs remaining (approved or staged)
  #   and is not a portco-flow report waiting for re-upload (link_sent status means
  #   the portco has been asked to upload — deleting it would break their magic link).
  def empty_after_reject?
    return false if enable_portco_upload && status_link_sent?

    kpis.reload.none?
  end

  # The approved KPIs a portfolio report shows, keyed by lower-cased name; the first one wins. An unapproved KPI is
  # treated as missing (E29). Reads the loaded kpis and their mappings, so a caller that preloads them
  # (includes(kpis: :investor_kpi_mapping)) runs no query per report.
  def report_kpis_by_name
    kpis.each_with_object({}) do |kpi, index|
      next unless kpi.approved? && kpi.investor_kpi_mapping&.show_in_report

      index[kpi.name.downcase] ||= kpi
    end
  end

  # after_commit :compute_common_size_kpi, on: %i[create update]

  def compute_common_size_kpi
    # This method computes the common size KPI for the report
    ikm = portfolio_company&.investor_kpi_mappings&.where(base_for_common_size: true)&.last
    common_size_kpi = kpis.where(investor_kpi_mapping_id: ikm&.id).first

    if common_size_kpi&.value.blank?
      Rails.logger.warn "No common size KPI found or its value is missing for KpiReport #{id} with base_for_common_size set to true"
      return
    end

    kpis.update_all("common_size_value = value / #{common_size_kpi.value.abs} * 100")
  end
  # rubocop:enable Rails/SkipsModelValidations
end
