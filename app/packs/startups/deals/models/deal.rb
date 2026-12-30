class Deal < ApplicationRecord
  include ForInvestor
  include AsksForKyc # ask_for_kyc, and the KYC form each KYC type must be on
  include Trackable.new
  include WithFolder
  include WithDataRoom
  include WithCustomField
  include InvestorsGrantedAccess
  include KanbanManager
  include WithFriendlyId
  include WithIncomingEmail
  include WithCustomNotifications

  monetize :amount_cents, with_model_currency: :currency

  # The Deals index grid view's columns (deals/index, view=grid). A firm changes them with the columns icon on
  # the table; these are what it shows until a firm saves its own.
  STANDARD_COLUMNS = {
    "Name; text-col" => "name; text-col",
    "Amount; num-col" => "amount; num-col",
    "Status; text-col" => "status; text-col",
    "Start Date; date-col" => "start_date; date-col",
    "End Date; date-col" => "end_date; date-col",
    "Tags; text-col" => "tags; text-col"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = {
    "Currency; text-col" => "currency; text-col",
    "Archived; text-col" => "archived; text-col"
  }.freeze
  # The grid itself links the name and badges the status (DealDecorator#name_link / #status_badge)
  LIST_COLUMNS = STANDARD_COLUMNS.merge("Name; text-col" => "name_link; text-col",
                                        "Status; text-col" => "status_badge; text-col").freeze
  # List-only cells the columns editor offers (never the report builder)
  GRID_COLUMNS = {
    "Name (link); text-col" => "name_link; text-col",
    "Status (with archived); text-col" => "status_badge; text-col"
  }.freeze

  # Make all models searchable
  update_index('deal') { self if index_record? }

  belongs_to :entity
  # L12 — the deal whose step templates a new deal copies (deals#create clone_from_id) must be one of
  # this deal's firm's deals. Tests L12-1, L12-H1 — features/security/security_review_2026_10_low.feature
  belongs_to :clone_from, class_name: "Deal", optional: true
  validate(if: :will_save_change_to_clone_from_id?) { validate_parent_in_own_firm(:clone_from) }

  counter_culture :entity
  delegate :name, to: :entity, prefix: :entity

  has_many :deal_investors, dependent: :destroy
  has_many :investors, through: :deal_investors

  has_many :deal_activities, dependent: :destroy
  has_many :access_rights, as: :owner, dependent: :destroy
  has_many :tasks, as: :owner, dependent: :destroy

  # @see WithDealIngestAddress — generates one ingest email address per deal on creation
  include WithDealIngestAddress

  # Audit log of every authenticated email processed by the Deal Update Agent.
  # @see AgentIngestedEmail
  has_many :agent_ingested_emails, dependent: :destroy

  # Emails the Deal Update Agent couldn't auto-file, awaiting manual review.
  # @see WarehouseItem
  has_many :warehouse_items, dependent: :destroy

  has_many :ci_track_records, as: :owner, dependent: :destroy
  has_many :ci_widgets, as: :owner, dependent: :destroy

  # added a new field for deal_investor_status to store allowed statuses for deal investors, defaulting to DealInvestor::STATUS if not set
  attribute :deal_investor_status, :json, default: []

  before_validation :set_default_deal_investor_status

  validates :name, :amount_cents, :status, :currency, :deal_investor_status, presence: true
  validates :status, length: { maximum: 20 }
  validates :tags, length: { maximum: 100 }
  validates :currency, length: { maximum: 10 }
  validates :units, length: { maximum: 15 }

  # Not persisted — set at creation time to skip seeding default step templates.
  attr_accessor :skip_templates

  STATUS = %w[Open Closed].freeze

  # Analytics stats options for the deal, used to configure which analytics cards are displayed on the list view dashboard.
  # Each selected stat stores both the field key and a custom label for the card subtitle.
  ANALYTICS_STAT_OPTIONS = {
    "total_target_amount" => "Total Target",
    "committed_amount" => "Committed (Active)",
    "conversion_rate" => "Conversion Rate",
    "stagnant_count" => "Stagnant Leads (>7d)",
    "total_deal_amount" => "Total of Deal Amount",
    "primary_amount" => "Primary Amount",
    "secondary_amount" => "Secondary Amount",
    "completed_percent" => "Completed %",
    "deal_investors_count" => "Number of Deal Investors"
  }.freeze
  DEFAULT_ANALYTICS_STATS = [
    { "field" => "total_target_amount", "label" => "Total Target" },
    { "field" => "committed_amount", "label" => "Committed (Active)" },
    { "field" => "conversion_rate", "label" => "Conversion Rate" },
    { "field" => "stagnant_count", "label" => "Stagnant Leads (>7d)" }
  ].freeze
  ACTIVITIES = Rack::Utils.parse_nested_query(ENV.fetch("DEAL_ACTIVITIES", "").tr(":", "=").tr(",", "&"))
  FUND_ACTIVITIES = Rack::Utils.parse_nested_query(ENV.fetch("FUND_DEAL_ACTIVITIES", "").tr(":", "=").tr(",", "&"))

  def create_activities
    deal_investors.each(&:create_activities)
  end

  def deal_documents_folder
    document_folder.children.where(name: "Deal Documents", folder_type: :regular, entity_id:, owner: self).first_or_create
  end

  def broadcast_message(message, level = "info")
    broadcast_replace_to [self, "deal_message"],
                         partial: '/deals/deal_message',
                         locals: { deal: self, message:, level: },
                         target: "deal_message"
  end

  def to_s
    name
  end

  def deal_investor_status
    current_value = self[:deal_investor_status]
    normalized = normalize_deal_investor_status(current_value)
    return normalized if normalized.present?

    normalize_deal_investor_status(json_fields&.[]("deal_investor_status"))
  end

  def deal_investor_status=(value)
    self[:deal_investor_status] = normalize_deal_investor_status(value)
  end

  # What an investor starts as: "Pending", or where the deal has its own list of statuses, the first that is not a decision
  def waiting_status
    statuses = Array(deal_investor_status)
    statuses.find { |name| name == "Pending" } || (statuses - ["Active", DealInvestor::DECLINED]).first || "Pending"
  end

  # Why investors decline this deal: its own list, else the standard one. Same shape as deal_investor_status
  def decline_reasons
    normalize_deal_investor_status(self[:decline_reasons]).presence || DealInvestor::DECLINE_REASONS
  end

  def decline_reasons=(value)
    self[:decline_reasons] = normalize_deal_investor_status(value).uniq
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[name status tags start_date end_date amount_cents currency archived created_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[deal_activities deal_investors investors]
  end

  def activity_names
    DealActivity.templates(self).collect(&:title)
  end

  # Stored inside json_fields rather than its own column so existing deals don't
  # need a migration/backfill; re-normalized on every read since older records
  # (or hand-edited json_fields) may hold entries for options that have since
  # been removed from ANALYTICS_STAT_OPTIONS.
  def analytics_stats
    normalized = normalize_analytics_stats(json_fields&.[]("analytics_stats"))
    return normalized if normalized.present?

    DEFAULT_ANALYTICS_STATS
  end

  # Falls back to DEFAULT_ANALYTICS_STATS instead of persisting an empty array so a
  # deal never ends up with zero analytics cards on its list view (e.g. if every
  # row were deleted in the form without picking new stats).
  def analytics_stats=(value)
    normalized = normalize_analytics_stats(value)
    normalized = DEFAULT_ANALYTICS_STATS if normalized.blank?

    self.json_fields ||= {}
    self.json_fields = json_fields.merge("analytics_stats" => normalized)
  end

  def data_room_name
    "Overview"
  end

  def folder_path
    "/Deals/#{name.delete('/')}"
  end

  def folder_type
    :regular
  end

  def history
    versions.map(&:reify)
  end

  # Accepts a JSON string from the hidden form field and parses it before assigning.
  def grid_columns=(val)
    parsed = if val.is_a?(String)
               begin
                 JSON.parse(val)
               rescue StandardError
                 val
               end
             else
               val
             end
    super(parsed)
  end

  # Returns [{field:, label:}] for the JS column filter; defaults to all standard columns when none configured.
  def grid_columns_for_js
    label_map = DealInvestor::STANDARD_COLUMNS.each_with_object({}) do |(k, v), h|
      h[v.split("; ").first] = k.split("; ").first
    end
    cols = grid_columns.presence
    return label_map.map { |field, label| { field: field, label: label } } if cols.blank?

    # Extend with custom field labels so they resolve without a manual override
    entity.form_types.find_by(name: 'DealInvestor')&.form_custom_fields&.visible&.each do |cf|
      label_map["properties.#{cf.name}"] = cf.label.presence || cf.name.humanize
    end

    cols.filter_map do |col|
      field = col["field"].presence
      next unless field

      label    = col["label"].presence || label_map[field] || field.to_s.humanize
      position = col["position"].presence || "end"
      { field: field, label: label, position: position }
    end
  end

  private

  def set_default_deal_investor_status
    self.deal_investor_status = DealInvestor::STATUS if self[:deal_investor_status].blank?
  end

  # Accepts whatever shape analytics_stats= is handed - the JSON string the
  # deal-analytics-stats Stimulus controller writes to its hidden field, a
  # plain array (e.g. from a fixture/test), or a bare comma-separated string -
  # and coerces it into a uniform [{"field" => ..., "label" => ...}] array.
  # Entries referencing a field no longer in ANALYTICS_STAT_OPTIONS are dropped
  # so stale/renamed stat keys can't produce a broken card on the list view.
  def normalize_analytics_stats(value)
    values = case value
             when String
               parsed_value = begin
                 JSON.parse(value)
               rescue StandardError
                 nil
               end
               parsed_value.is_a?(Array) ? parsed_value : value.split(',')
             when Array
               value
             else
               Array.wrap(value)
             end

    values.filter_map do |entry|
      case entry
      when Hash
        field = entry["field"].presence || entry[:field].presence
        next unless ANALYTICS_STAT_OPTIONS.key?(field)

        label = entry["label"].presence || entry[:label].presence || ANALYTICS_STAT_OPTIONS[field]
        { "field" => field, "label" => label }
      else
        # Plain field-key entries (e.g. from the comma-separated string branch above)
        # get the option's default label since no custom title was supplied.
        field = entry.to_s.strip
        next unless ANALYTICS_STAT_OPTIONS.key?(field)

        { "field" => field, "label" => ANALYTICS_STAT_OPTIONS[field] }
      end
    end.uniq { |item| item["field"] } # guards against picking the same stat twice via the form's Add Stat button
  end

  # Added a private method to normalize the deal_investor_status value to ensure it is always an array of strings, regardless of how it is provided (string, array, or JSON). This helps maintain consistency in how the status is stored and accessed throughout the application.
  def normalize_deal_investor_status(value)
    statuses = case value
               when String
                 parsed_value = begin
                   JSON.parse(value)
                 rescue StandardError
                   nil
                 end
                 parsed_value.is_a?(Array) ? parsed_value : value.split(',')
               when Array
                 value
               else
                 Array.wrap(value)
               end

    statuses.map { |status| status.to_s.strip }.compact_blank
  end
end
