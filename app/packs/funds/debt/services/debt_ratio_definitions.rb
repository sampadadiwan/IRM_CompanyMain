# ⑤ The standard loan ratios, read from config/debt_ratios.yml: each is one named figure ÷ another, over the loans a
# filter counts. Figures and filters come from the lists below, so the file can't ask for one that doesn't exist.
# Also the one place that says which saved ratios are loan ratios, and leaves them out for investors (X37).
# Worked examples H58, E51–E54, X37 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module DebtRatioDefinitions
  class InvalidDefinition < StandardError; end

  Part = Data.define(:figure, :filter, :label)
  Definition = Struct.new(:key, :name, :version, :question, :top, :bottom, :as, :precision, :help, keyword_init: true)

  PATH = Rails.root.join("config/debt_ratios.yml")
  # Saved on every loan ratio. How the screens, the LP assistant and the documents tell it from the fund's other ratios
  LABEL = "Loan ratio".freeze

  # Worked out loan by loan => the column title in How it's worked out
  FIGURES = {
    "principal" => "Principal", "yearly_interest" => "Yearly interest", "fair_value" => "Fair value", "pik_interest" => "Added to the loan",
    "interest_income" => "Interest due", "dues_in_period" => "Due this quarter", "received_on_dues" => "Received",
    "written_off_net" => "Written off", "principal_lent" => "Lent", "recovered" => "Received since default",
    "principal_at_default" => "Principal at default", "principal_years" => "Principal x years", "largest_borrower" => "Principal",
    "principal_spread" => "Principal x spread"
  }.freeze
  # Worked out for the fund as a whole, so no filter applies
  FUND_FIGURES = %w[income_distributed average_paid_in].freeze
  FILTERS = %w[all accruing non_accrual overdue_30 overdue_90 floating settled_after_default].freeze
  DISPLAYS = %w[percent years].freeze

  # @return [Array<Definition>] in the file's order
  def self.all = @all ||= parse(YAML.safe_load_file(PATH))

  def self.find(key) = all.find { |definition| definition.key == key.to_s }

  # Anything wrong in the file stops here, not as an odd figure on a screen
  # @param raw [Hash] the file's content
  def self.parse(raw)
    list = raw.map do |key, row|
      display = row["display"].to_h
      Definition.new(key:, name: row["name"], version: row["version"], question: row["question"], help: row["help"],
                     top: part(key, row["top"]), bottom: part(key, row["bottom"]), as: display["as"], precision: display["precision"]).tap { |d| check(d) }
    end
    twice = list.map(&:name).tally.select { |_, count| count > 1 }.keys
    raise InvalidDefinition, "Used twice in #{PATH.basename}: #{twice.to_sentence}" if twice.any?

    list.freeze
  end

  def self.loan_ratio?(fund_ratio) = fund_ratio.label == LABEL

  # Most ratios have no label, and a plain <> would drop every one of them
  def self.without_loan_ratios(fund_ratios)
    fund_ratios.where("fund_ratios.label IS NULL OR fund_ratios.label <> ?", LABEL)
  end

  # What a document template may read (config/initializers/sablon_safe_lookup.rb): a list of ratios without the loan ones,
  # and nothing in place of a loan ratio reached on its own. Anything else comes back as it is, untouched
  def self.for_documents(value)
    case value
    when ActiveRecord::Relation then value.klass <= FundRatio ? without_loan_ratios(value) : value
    when FundRatio then loan_ratio?(value) ? nil : value
    else value
    end
  end

  class << self
    private

    def part(key, row)
      row = row.to_h
      figure, filter = row.values_at("figure", "filter")
      fail_with(key, "no figure is called #{figure.inspect}") unless FIGURES.key?(figure) || FUND_FIGURES.include?(figure)
      if FUND_FIGURES.include?(figure)
        fail_with(key, "#{figure} is about the whole fund and takes no filter") if filter
      elsif FILTERS.exclude?(filter)
        fail_with(key, "no filter is called #{filter.inspect}")
      end
      Part.new(figure:, filter:, label: row["label"])
    end

    def check(definition)
      blank = %i[name version question help].select { |field| definition[field].blank? }
      fail_with(definition.key, "#{blank.to_sentence} missing") if blank.any?
      fail_with(definition.key, "both parts need a label") if [definition.top, definition.bottom].any? { |part| part.label.blank? }
      fail_with(definition.key, "can't be shown as #{definition.as.inspect}") unless DISPLAYS.include?(definition.as) && definition.precision.is_a?(Integer)
      # fund_ratios.name is what the ratio is saved under
      fail_with(definition.key, "the name is too long") if definition.name.length > 100
    end

    def fail_with(key, message) = raise(InvalidDefinition, "#{key} in #{PATH.basename}: #{message}")
  end
end
