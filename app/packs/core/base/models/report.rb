# Ruby 4.0 removed CGI from the standard library; the interpreter's own cgi.rb stub
# (higher priority on $LOAD_PATH than any gem, even after `gem "cgi"` in the Gemfile)
# now only defines CGI.escape/unescape via cgi/escape, so a plain `require "cgi"` here
# still resolves to that stub and CGI.parse stays undefined. Rack/Rails already loads
# cgi/escape elsewhere (CGI.escape/unescape/escapeHTML work fine app-wide), so pulling
# in just cgi/core -- the piece nothing else loads -- from the "cgi" gem is what's needed.
require 'cgi/core'

class Report < ApplicationRecord
  include WithGridViewPreferences

  belongs_to :entity, optional: true
  belongs_to :user
  has_many :report_insights, dependent: :destroy
  # entity-level-favorites D2: a report favorite follows the report and goes with it (E6)
  has_many :favorites, dependent: :destroy
  has_one :report_schedule, dependent: :destroy

  attribute :template, :json

  after_save :add_report_id_to_url
  before_create :set_model

  include FileUploader::Attachment(:template_xls)

  validates :name, :curr_role, presence: true
  validates :category, length: { maximum: 30 }
  validate :validate_notification_recipients
  # H17 — the owner must be in the report's firm, checked only when the owner is set or changed, so
  # reports whose owner later left the firm (e.g. a support user who was switched in) stay editable.
  # H17-1, H17-X in features/security/report_owner_mass_assignment.feature
  validate { validate_parent_in_own_firm(:user) if entity_id.present? && will_save_change_to_user_id? }
  # M16 — a report-builder template's root_model must be on ReportBuilderModelDiscovery.roots. Checked
  # whenever the template is written (create, wizard_create, update_template), so a crafted
  # root_model=User is refused when it is saved, not only when it runs (M16-3)
  validate :validate_report_builder_root, if: -> { report_builder? && will_save_change_to_template? }

  # The report builder's root model, resolved from the template JSON.
  def root_class
    ReportBuilderConfig.new(template).root_class
  end

  # WithGridViewPreferences#model_columns_hash normally resolves columns via
  # `model.constantize` — for a report-builder report `model` is "ReportBuilder"
  # (derived from the url "/report_builder"), which isn't a real AR class, so
  # the default lookup always raises and GridViewPreference#custom_data_type
  # silently falls back to "String" for every column. That breaks anything
  # downstream that branches on data_type (XLSX date/boolean formatting,
  # numeric alignment). Override it here — for report-builder reports only —
  # to resolve columns from the configured root/joined models instead.
  def model_columns_hash
    return super unless report_builder?

    config = ReportBuilderConfig.new(template)
    return {} unless config.valid?

    # Start with the root model's own columns, keyed by bare column name
    # (e.g. "name" => column) exactly like the default columns_hash.
    hash = config.root_class.columns_hash.dup

    # Then add every joined model's columns under their dotted relation path
    # (e.g. "capital_commitments.amount" => column) so a GridViewPreference
    # key for a joined column resolves too.
    config.joins.each do |join_cfg| # rubocop:disable Rails/FindEach -- config.joins is a plain Array, not an AR::Relation
      relation_path = join_cfg[:relation].to_s
      klass = resolve_report_builder_join_class(config.root_class, relation_path)
      next unless klass

      klass.columns_hash.each do |col_name, column|
        hash["#{relation_path}.#{col_name}"] = column
      end
    end

    hash
  end

  # M16 — the stored root must be a discovery root (M16-3)
  def validate_report_builder_root
    # The same lookup the query engine uses to run the report
    config = ReportBuilderConfig.new(template)
    return if config.valid?
    # A "Describe it" draft has no table until the AI has answered; a blank root runs nothing
    # (report-builder-assistant H2, X3)
    return if template.to_h["draft"] && config.root_model.blank?

    errors.add(:template, "root model #{config.root_model.inspect} is not available for reports")
  end

  def validate_notification_recipients
    return if notification_recipients.blank?

    parts = notification_recipients.split(",").map(&:strip).compact_blank

    emails, tags = parts.partition { |p| p.include?("@") }

    if emails.any? && tags.any?
      errors.add(:notification_recipients, "Cannot mix email addresses and user tags.")
      return
    end

    if emails.any?
      invalid = emails.grep_v(URI::MailTo::EMAIL_REGEXP)
      errors.add(:notification_recipients, "Invalid email format: #{invalid.join(', ')}") if invalid.any?
    end
  end

  def self.reports_for
    { 'Account Entries': "/account_entries?filter=true",
      Commitments: "/capital_commitments?filter=true",
      Remittances: "/capital_remittances?filter=true",
      'Remittance Payments': "/capital_remittance_payments?filter=true",
      Kpis: "/kpis?filter=true",
      'Fund Units': "/fund_units?filter=true",
      KYCs: "/investor_kycs?filter=true",
      'Portfolio Investments': "/portfolio_investments?filter=true",
      'Aggregate Portfolio Investments': "/aggregate_portfolio_investments?filter=true",
      Distributions: "/capital_distributions?filter=true",
      'Distribution Payments': "/capital_distribution_payments?filter=true",
      Valuations: "/valuations?filter=true",
      Adjustments: "/commitment_adjustments?filter=true" }.sort.to_h
  end

  before_save :update_notify_next_run_at
  def update_notify_next_run_at
    unless send_notification?
      self.notify_next_run_at = nil
      return
    end

    repeat_interval = (notification_repeat_interval.presence || 1).to_i
    repeat_unit     = (notification_repeat_unit.presence || "days").to_s.downcase

    if notify_last_run_at.present?
      self.notify_next_run_at = calculate_next_run(from: notify_last_run_at, interval: repeat_interval, unit: repeat_unit)
      return
    end

    start_after_value = (notification_start_after.presence || 0).to_i
    start_after_unit  = (notification_start_unit.presence || "days").to_s.downcase

    offset =
      case start_after_unit
      when "weeks"  then start_after_value.weeks
      when "months" then start_after_value.months
      else               start_after_value.days
      end

    self.notify_next_run_at = Time.zone.now + offset
  end

  def calculate_next_run(from:, interval:, unit:)
    step =
      case unit
      when "weeks"  then interval.weeks
      when "months" then interval.months
      else               interval.days
      end

    from + step
  end

  def add_report_id_to_url
    uri = URI.parse(url)
    return if uri.query.nil?

    query_params = CGI.parse(uri.query)
    # return if query_params['report_id']&.first == id.to_s

    query_params['report_id'] = id.to_s
    query_params['custom_xls_report'] = 'true' if template_xls.present? && metadata.present? && template.present?
    uri.query = URI.encode_www_form(query_params)
    update_column(:url, uri.to_s)
  end
  # rubocop:enable Rails/SkipsModelValidations

  # Adds parameters to the existing URL
  # This method modifies the URL in place. Used in DashboardWidgetsHelper.
  def add_params_to_url(params)
    uri = URI.parse(url)
    query_params = CGI.parse(uri.query || '')
    params.each do |key, value|
      query_params[key] = value.to_s
    end
    uri.query = URI.encode_www_form(query_params)
    self.url = uri.to_s
  end

  def decode_url
    uri = URI.parse(url)
    decoded_url = uri.path if uri.path
    decoded_url += "?#{CGI.unescape(uri.query)}" if uri.query.present?
    self.url = decoded_url
  end

  def model
    @model ||= url.split('?').first.delete_prefix('/').singularize.camelize
    # Special handling for KYC
    if @model == "InvestorKyc"
      if category == "IndividualKyc"
        @model = "IndividualKyc"
      elsif category == "NonIndividualKyc"
        @model = "NonIndividualKyc"
      end
    end
    @model
  end

  def allow_custom_grid_columns?
    model.constantize.const_defined?(:STANDARD_COLUMNS)
  rescue NameError
    false
  end

  def set_model
    controller_name = url.split('?').first.delete_prefix('/')
    self.model = controller_name.singularize.camelize
  end

  def to_s
    name
  end

  # Params that don't change which rows a report shows: paging, page size, the report marker itself (D5)
  VIEW_IGNORED_PARAMS = %w[page items report_id custom_xls_report].freeze

  # Is this page the report as saved - same path and same filters? Page number, page size and sort order don't count,
  # anything else (an added condition) does. Decides whether a favorite follows the report
  # (entity-level-favorites H1, E4 changed filters, E5 page two).
  def same_view?(path)
    mine = URI.parse(url.to_s)
    theirs = URI.parse(path.to_s)
    mine.path == theirs.path && view_params(mine.query) == view_params(theirs.query)
  rescue URI::InvalidURIError
    false
  end

  def is_dynamic?
    uri = URI.parse(url)
    return false if uri.query.blank?

    decoded_url = "?#{CGI.unescape(uri.query)}"
    decoded_url.include?("{") && decoded_url.include?("}")
  end

  def url_from(params)
    uri = URI.parse(url)

    updated_path = uri.path
    query = CGI.unescape(uri.query || "")

    extra_params = {}

    params.each do |key, value|
      key_s = key.to_s
      if query.include?("{#{key_s}}")
        # Substitute placeholder in query string
        query = query.sub("{#{key_s}}", value.to_s)
      else
        # No placeholder found — collect as an extra param to append
        extra_params[key_s] = value.to_s
      end
    end

    # Merge extra params into existing query params
    if extra_params.any?
      existing = CGI.parse(query)
      extra_params.each { |k, v| existing[k] = v }
      query = URI.encode_www_form(existing)
    end

    final_url = query.present? ? "#{updated_path}?#{query}" : updated_path

    Rails.logger.debug { "Original URL: #{url}" }
    Rails.logger.debug { "Params: #{params}" }
    Rails.logger.debug { "Final URL: #{final_url}" }

    final_url
  end

  before_save :update_xls, if: :template_xls_changed?
  def update_xls
    if template_xls.present?
      template_xls.download do |tmp_file|
        json_data = XlsxToTemplate.convert(tmp_file.path)
        self.template = json_data.to_json
      end
    end
  end

  def template_xls_name
    template_xls.metadata["filename"] if template_xls.present?
  end

  def template_xls_mime_type
    template_xls.metadata["mime_type"] if template_xls.present?
  end

  def generate_xls(records)
    if template_xls.present? && template.present? && metadata.present?
      XlsxFromTemplate.generate_and_save(template, records, metadata, file_path: Rails.root.join('tmp', "export_#{id}_#{Time.now.to_i}.xlsx"))
    else
      raise "Template XLS or template or metadata is not set for this report."
    end
  end

  def stream_xls(records, filename: "report_#{id}_#{Time.now.to_i}.xlsx")
    if template_xls.present? && template.present? && metadata.present?
      XlsxFromTemplate.stream(template, records, metadata, filename: filename)
    else
      raise "Template XLS or template or metadata is not set for this report."
    end
  end

  def fetch_recipient_emails
    return "" if notification_recipients.blank?

    parts = notification_recipients.split(",").map(&:strip).compact_blank

    emails, tags = parts.partition { |p| p.include?("@") }

    raise "Cannot mix email addresses and user tags in notification recipients." if emails.any? && tags.any?

    if emails.any?
      invalid = emails.grep_v(URI::MailTo::EMAIL_REGEXP)
      if invalid.any?
        invalid.each { |e| Rails.logger.warn { "Invalid email format: #{e}" } }
        raise "Invalid email format: #{invalid.join(', ')}"
      end

      return emails.uniq.join(",")
    end

    tags_string = tags.join(",")

    entity.employees
          .with_any_tags(tags_string)
          .pluck(:email)
          .uniq
          .join(",")
  end

  private

  # A query string as a nested hash, without the params that don't change the rows, and without the ransack sort
  def view_params(query)
    params = Rack::Utils.parse_nested_query(query.to_s).except(*VIEW_IGNORED_PARAMS)
    params["q"] = params["q"].except("s") if params["q"].is_a?(Hash)
    params.delete("q") if params["q"].is_a?(Hash) && params["q"].empty?
    params
  end

  # Walks real AR reflections from root_class along a dotted relation path
  # (e.g. "fund.fund_manager") — mirrors ReportBuilderController#resolve_join_klass —
  # so model_columns_hash above only ever touches actually-joined models.
  def resolve_report_builder_join_class(root_class, relation_path)
    klass = root_class
    relation_path.to_s.split(".").each do |part|
      reflection = klass.reflect_on_association(part.to_sym)
      return nil unless reflection

      klass = reflection.klass
    end
    klass
  rescue StandardError
    nil
  end
end
