# frozen_string_literal: true

# One fund formula as a check needs it: its settings, the entries it makes, and what its text reads (FormulaRuleText). Never evaluated.
class FormulaRule
  # What is read of a rule. Its AI description and form fields are wide and say nothing a check uses
  COLUMNS = %i[id name sequence rule_type entry_type enabled roll_up generate_ytd_qtly tag_list rule_for formula meta_data
               execution_time fund_id entity_id created_at updated_at].freeze
  STATEMENTS = "GenerateFinancialStatementLines"
  # These give an entry the name of the entry they share out, not their own
  SPLITS_BY_TYPE = /\AAllocate(?:MasterFund)?AccountEntry(?:Individual)?-EntryType\z/
  # Rules that share out what was typed for the fund: by the entry's name, or by its type
  SHARES_TYPED = /\AAllocateAccountEntry(?:Individual)?(?:-(?:Name|EntryType))?\z/
  # Running totals by design: they repeat another rule's name and are not doubles
  RUNNING = %w[CumulateAccountEntry GeneratePortfolioNumbersForFund].freeze
  # A value other rules use during the run; no entry is written
  VALUE_ONLY = "GenerateCustomField"
  NOT_CODE = [*RUNNING, STATEMENTS, "Percentage"].freeze
  # Entry types that are how something stands on a day. Adding one quarter end to the next means nothing
  BALANCE = /\bnav\b|net asset|capital account|\bbalance|cash in hand|\bfmv\b|fair value|unreali[sz]ed|net current/i

  delegate :id, :name, :sequence, :rule_type, :entry_type, :enabled, :roll_up, :rule_for, :generate_ytd_qtly, :formula, :execution_time, :created_at, :updated_at, to: :@record

  delegate :conditions, to: :text

  attr_reader :record

  def initialize(record)
    @record = record
  end

  def on? = enabled?
  def enabled? = enabled == true
  def check? = @record.run_check?
  def statements? = rule_type == STATEMENTS
  def running? = RUNNING.include?(rule_type)
  def value_only? = rule_type == VALUE_ONLY
  def shares_typed? = rule_type.to_s.match?(SHARES_TYPED)
  def shares_by_type? = shares_typed? && rule_type.end_with?("EntryType")
  def splits_by_type? = rule_type.to_s.match?(SPLITS_BY_TYPE)
  def in_ordinary_runs? = on? && !check? && !statements?
  def balance? = entry_type.to_s.match?(BALANCE)
  def tags = @tags ||= Array(@record.tag_list).map(&:to_s).compact_blank.sort

  # Rules whose text is not code have nothing to read
  def text = @text ||= FormulaRuleText.new(NOT_CODE.include?(rule_type) || check? ? "" : formula)
  def label = "#{name} (number #{sequence})"
  def link = "/fund_formulas/#{id}"

  # Does it run after another one? Two rules with one number have no certain order
  def after?(other) = sequence.to_i > other.sequence.to_i
  def beside?(other) = sequence.to_i == other.sequence.to_i

  # The names of the entries it makes, as its settings say. A rule that shares out by type takes them from what was typed
  def makes
    @makes ||= begin
      own = own_names
      generate_ytd_qtly ? own + own.flat_map { |made| AllocationReview::RunFacts::RUNNING_TOTALS.map { |prefix| "#{prefix} #{made}" } } : own
    end
  end

  # Two rules can only double each other when one run makes both (FormulaRuleBook#lanes), on the same footing: the same kind of rule, "for" and
  # settings. A condition in the text (a class, a period) may still keep them apart: see FormulaRuleText#conditions
  def footing = [rule_type, rule_for.to_s.downcase, *%w[where cumulative reporting_date name_prefix].map { |key| meta[key].to_s }]

  # Would a run with these limits pick it (AllocationFormulaScope)? A tag is looked for anywhere in the rule's tags, as the run does
  def picked_by?(run_for, run_tags)
    return false if run_for && !rule_for.to_s.casecmp?(run_for)

    run_tags.nil? || run_tags.split(",").any? { |tag| @record[:tag_list].to_s.downcase.include?(tag.downcase) }
  end

  # "Percentage" reads the figure it is named after
  def reads
    return [FormulaRuleText::Read.new(kind: :name, name: base_name, day: :now, helper: "percentage", stops: false, guarded: true)] if rule_type == "Percentage"

    text.reads
  end

  private

  def meta = @meta ||= @record.meta_data.present? ? @record.meta_data_hash.to_h : {}
  def base_name = name.to_s.gsub("Percentage", "").strip

  def own_names
    return [] if check? || statements? || splits_by_type?
    return ["#{base_name} Percentage"] if rule_type == "Percentage"
    return @record.multiple_entry_prefixed_names if rule_type == "GenerateAccountEntryMultiple"
    return AccountEntryAllocation::GeneratePortfolioNumbersForFund::DEFAULT_FEILDS.keys if rule_type == "GeneratePortfolioNumbersForFund"

    meta["account_entry_names"].to_s.split(",").map(&:strip).compact_blank.presence || [name.to_s]
  end
end
