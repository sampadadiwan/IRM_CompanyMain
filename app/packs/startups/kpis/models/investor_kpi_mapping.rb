# frozen_string_literal: true

# Defines what KPIs to track per portfolio company, including name translation,
# parent-child hierarchy, data types, denominations, and FX conversion method.
# @see Kpi
# @see KpiReport
class InvestorKpiMapping < ApplicationRecord
  include WithCustomField

  has_ancestry

  HIGHLIGHT_KPI_CF = "highlight_kpi"

  # Reserved `rag_comparator_tag` value meaning "compare against this same KPI's own most recent
  # prior report" (same name, same tag_list, earlier as_of) rather than "compare against a
  # same-as_of sibling carrying this literal tag" (e.g. "Budget", "PriorYear"). It intentionally
  # collides with the free-text tag namespace (a fund could in principle tag a report literally
  # "PriorPeriod"), which is why the dropdown in the mapping form offers it as a distinct fixed
  # option rather than sourcing it from KpiReport.tag_list values like the real tags are. See
  # "Addendum: prior-period comparator" in docs/modules/portfolio/kpis/kpi_rag_rules_redesign.md.
  PRIOR_PERIOD_COMPARATOR = "PriorPeriod".freeze

  # Grid columns (openspec/changes/grid-columns-inline-settings — D21). STANDARD_COLUMNS: plain attributes, so the
  # report builder can query them. LIST_COLUMNS: what the Investor KPI Mappings list showed when it was a hand-built
  # table (rich cells are InvestorKpiMappingDecorator methods). GRID_COLUMNS: list-only cells for the columns editor.
  STANDARD_COLUMNS = {
    "Position" => "position",
    "Reported Kpi Name" => "reported_kpi_name",
    "Standard Kpi Name" => "standard_kpi_name",
    "Category" => "category",
    "Lower Threshhold" => "lower_threshold",
    "Upper Threshold" => "upper_threshold"
  }.freeze
  LIST_COLUMNS = {
    "Position" => "position",
    "Investor" => "investor.investor_name",
    "Reported Kpi Name" => "reported_kpi_name",
    "Standard Kpi Name" => "standard_kpi_name",
    "Category" => "category",
    "Auto Fill" => "autofill_label",
    "Common Size" => "common_size_badge",
    "Show In Report" => "show_in_report_badge",
    "Lower Threshhold" => "lower_threshold",
    "Upper Threshold" => "upper_threshold",
    "RAG Rule" => "rag_rule_summary"
  }.freeze
  GRID_COLUMNS = {
    "Investor" => "investor.investor_name",
    "Auto Fill" => "autofill_label",
    "Common Size" => "common_size_badge",
    "Show In Report" => "show_in_report_badge",
    "RAG Rule" => "rag_rule_summary"
  }.freeze

  belongs_to :entity
  belongs_to :investor
  acts_as_list scope: :investor, add_new_at: :bottom
  default_scope { order(:position) }

  has_one :investor_entity, class_name: "Entity", through: :investor
  has_many :kpis, through: :investor_entity
  CATEGORIES = ["Balance Sheet", "Income Statement", "Cashflow Statement", "Operational Metrics", "Other"].freeze
  validates :category, length: { maximum: 40 }, allow_blank: true

  scope :show_in_report, -> { where(show_in_report: true) }

  validates :reported_kpi_name, :standard_kpi_name, length: { maximum: 100 }

  enum :data_type, { money: 'money', numeric: 'numeric', percentage: 'percentage' }
  enum :denomination, { millions: 'millions', crores: 'crores', lakhs: 'lakhs', thousands: 'thousands' }
  enum :autofill, { cumulate: 'cumulate', forward_fill: 'forward_fill', compute: 'compute' }, prefix: true
  FX_CONVERSION_METHODS = %w[not_applicable report_date average_rate].freeze
  enum :fx_conversion_method, {
    not_applicable: 'not_applicable',
    report_date: 'report_date',
    average_rate: 'average_rate'
  }, default: :not_applicable, prefix: :fx
  enum :rag_direction, { higher_is_better: 'higher_is_better', lower_is_better: 'lower_is_better' }

  scope :cumulate, -> { where(autofill: 'cumulate') }
  scope :forward_fill, -> { where(autofill: 'forward_fill') }
  scope :compute, -> { where(autofill: 'compute') }
  scope :not_compute, -> { where(autofill: [nil, 'cumulate', 'forward_fill']) }

  validates :source_sheet, length: { maximum: 100 }

  # G27 (client onboarding): a mapping with a source sheet is read only from the sheet of that name
  # (case and spacing ignored); a blank source sheet reads every sheet, as before. Lets one label
  # mean different things in two statements, e.g. P&L "Rent" vs the cash-flow "Rent" row.
  def reads_sheet?(sheet_name)
    source_sheet.blank? || source_sheet.squish.casecmp?(sheet_name.to_s.squish)
  end

  before_create :setup_standard_kpi_name
  def setup_standard_kpi_name
    self.reported_kpi_name = reported_kpi_name.strip
    self.standard_kpi_name = reported_kpi_name if standard_kpi_name.blank?
    self.standard_kpi_name = standard_kpi_name.strip
  end

  # @return [void]
  before_validation :set_default_fx_conversion_method, on: :create

  # Sets IAS 21-aligned FX conversion default based on KPI category.
  # Percentage KPIs are always not_applicable (25% is 25% in any currency).
  # Skipped when import_upload_id is set — the import service assigns fx_conversion_method
  # explicitly, but changed? returns false when the assigned value equals the enum default
  # (not_applicable), so checking changed? alone is insufficient.
  # @return [void]
  def set_default_fx_conversion_method
    return if import_upload_id.present?
    return if fx_conversion_method_changed?
    return self.fx_conversion_method = 'not_applicable' if percentage?

    self.fx_conversion_method = case category
                                when 'Income Statement', 'Cashflow Statement'
                                  'average_rate'
                                when 'Balance Sheet'
                                  'report_date'
                                else
                                  'not_applicable'
                                end
  end

  validate :formula_kosher?
  def formula_kosher?
    return false if compute_formula.blank?

    errors.add(:compute_formula, "You cannot do CRUD operations in a formula") if compute_formula.downcase.match?(SAFE_EVAL_REGEX)
  end

  # @return [void]
  validate :fx_not_applicable_for_percentages

  # Ensures percentage KPIs are never currency-converted (25% is 25% in any currency).
  # @return [void]
  def fx_not_applicable_for_percentages
    return unless percentage? && !fx_not_applicable?

    errors.add(:fx_conversion_method, "must be 'Not Applicable' for percentage KPIs")
  end

  # RAG rules — see docs/modules/portfolio/kpis/kpi_rag_rules_redesign.md. rag_comparator_tag blank means
  # "judge the raw value directly" (e.g. a margin %); present means "compare as a ratio against
  # the same-named KPI in a report carrying that tag" (e.g. "Budget", "PriorYear").
  validate :rag_rules_kosher?
  def rag_rules_kosher?
    fields = [rag_direction, rag_red_threshold, rag_green_threshold]
    return if fields.all?(&:blank?)

    if fields.any?(&:blank?)
      errors.add(:base, "RAG direction, red threshold and green threshold must all be set together")
      return
    end

    if rag_red_threshold == rag_green_threshold
      errors.add(:rag_red_threshold, "must differ from the green threshold")
    elsif higher_is_better? && rag_red_threshold > rag_green_threshold
      errors.add(:rag_red_threshold, "must be below the green threshold when direction is 'higher is better'")
    elsif lower_is_better? && rag_red_threshold < rag_green_threshold
      errors.add(:rag_red_threshold, "must be above the green threshold when direction is 'lower is better'")
    end
  end

  # Whether any of the company's mappings has a complete RAG rule (see rag_configured?). Asked on every approved KPI
  # save, so memoized per request / job and forgotten whenever a mapping changes.
  # The fund's whole mapping set counts too, in case a KPI is linked to another company's mapping: skipping must
  # never lose a status, so any doubt means the cascade runs.
  def self.rag_rules_for?(investor_id, entity_id)
    UnitOfWorkCache.memo(:kpi_rag_rules, investor_id, entity_id) do
      unscoped.where(investor_id: investor_id).or(unscoped.where(entity_id: entity_id)).where.not(rag_direction: nil)
              .where.not(rag_red_threshold: nil).where.not(rag_green_threshold: nil).exists?
    end
  end

  after_save { UnitOfWorkCache.clear(:kpi_rag_rules) }
  after_destroy { UnitOfWorkCache.clear(:kpi_rag_rules) }
  after_rollback { UnitOfWorkCache.clear(:kpi_rag_rules) }

  def rag_configured?
    rag_direction.present? && rag_red_threshold.present? && rag_green_threshold.present?
  end

  # True when this mapping's comparator is "this KPI's own prior report", not a same-as_of
  # sibling tagged e.g. "Budget"/"PriorYear". See PRIOR_PERIOD_COMPARATOR above.
  def rag_comparator_prior_period?
    rag_comparator_tag == PRIOR_PERIOD_COMPARATOR
  end

  # Plain-language rendering of the configured rule, for show/index views and the edit form.
  def rag_rule_summary
    return "Not configured" unless rag_configured?

    comparator_phrase =
      if rag_comparator_prior_period?
        " of the prior period"
      elsif rag_comparator_tag.present?
        " of #{rag_comparator_tag}"
      else
        ""
      end
    if higher_is_better?
      "Red below #{rag_red_threshold}#{comparator_phrase} · Green at or above #{rag_green_threshold}#{comparator_phrase}"
    else
      "Red above #{rag_red_threshold}#{comparator_phrase} · Green at or below #{rag_green_threshold}#{comparator_phrase}"
    end
  end

  after_commit :update_parent_child_count
  def update_parent_child_count
    parent&.update(child_count: parent.children.count)
  end

  def self.ransackable_attributes(_auth_object = nil)
    # data_type and denomination: the unit a KPI is reported in (MCP list_portfolio_kpis filters on them)
    %w[reported_kpi_name standard_kpi_name category data_type denomination]
  end

  # No association is searchable; Ransack 6 asks for this list on any non-column condition and raises without it
  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def self.create_from(entity, kpi_report)
    investor = if kpi_report && kpi_report.portfolio_company_id.present?
                 kpi_report.portfolio_company
               else
                 entity.investors.where(investor_entity_id: kpi_report.entity_id).first
               end
    kpis = kpi_report.kpis.to_a
    # Names already mapped to themselves, in one query: re-running Generate, when every KPI is
    # mapped, then costs one query instead of one per KPI
    already_mapped = InvestorKpiMapping.where(entity:, investor:, reported_kpi_name: kpis.map(&:name))
                                       .where("investor_kpi_mappings.reported_kpi_name = investor_kpi_mappings.standard_kpi_name")
                                       .pluck(:reported_kpi_name).to_set

    kpis.each do |kpi|
      # Only an exact match is skipped; anything else takes the per-KPI lookup, which matches names
      # the way the database does (MySQL ignores case) exactly as before
      next if already_mapped.include?(kpi.name)

      ikm = InvestorKpiMapping.find_or_initialize_by(entity:, investor:, reported_kpi_name: kpi.name, standard_kpi_name: kpi.name)
      if ikm.new_record?
        ikm.show_in_report = true
        ikm.save
      end
    end
  end

  def to_s
    reported_kpi_name
  end
end
