# frozen_string_literal: true

# A covenant to test on a loan, as the Add covenant popup saves it (LoanCovenantEditor). Limits that step up, and KPI links, stay on its page
class JarvisAddLoanCovenant < JarvisLoanAction
  KEY = "add_loan_covenant"
  LABEL = "Add a covenant to a loan"
  ABOUT = "adds a promise of the borrower to test: a figure to stay within, a document to send, or something to confirm."
  KINDS = { "figure" => "figure", "document" => "document", "confirmation" => "confirmation" }.freeze
  COMPARES = { "at least" => "at_least", "at most" => "at_most" }.freeze
  FREQUENCIES = LoanCovenantEditor::FREQUENCIES.invert.transform_keys(&:downcase).freeze
  FIELDS = [
    LOAN,
    Field.new(name: "name", type: "line", label: "Covenant", about: "such as DSCR", required: true),
    Field.new(name: "covenant_kind", type: "list", label: "Kind", about: "what is tested", required: true, in: KINDS.keys),
    Field.new(name: "compare", type: "list", label: "Must be", about: "for a figure", in: COMPARES.keys),
    Field.new(name: "limit", type: "number", label: "Limit", about: "for a figure"),
    Field.new(name: "unit", type: "list", label: "Unit", about: "for a figure: x for a ratio such as 1.25x", in: LoanCovenant::UNITS),
    Field.new(name: "warning", type: "number", label: "Warning level", about: "for a figure, only if said"),
    Field.new(name: "frequency", type: "list", label: "How often", about: "how often it is tested", required: true, in: FREQUENCIES.keys),
    Field.new(name: "first_test_on", type: "date", label: "First test date", about: "YYYY-MM-DD", required: true),
    Field.new(name: "cure_days", type: "number", label: "Days to fix a breach", about: "only if said")
  ].freeze

  def problem
    return loan_problem if loan_problem
    return "#{loan.name} already has a covenant called #{inputs['name']}." if loan.loan_covenants.running.any? { |row| row.name.casecmp?(inputs["name"]) }

    missing = figure? ? %w[compare limit unit].reject { |name| inputs[name] }.map { |name| self.class.field(name).label.downcase } : []
    return "For a figure, also give: #{missing.to_sentence}." if missing.any?

    refused_by { LoanCovenantEditor.save(blank, sent, user:) }
  end

  def preview
    { "icon" => "shield", "tone" => "blue", "title" => "Add the covenant #{inputs['name']}", "desc" => loan.name,
      "notes" => [(limit_words if figure?), "Tested #{inputs['frequency']}, first on #{day(on('first_test_on'))}.", ("#{inputs['cure_days']} days to fix a breach." if inputs["cure_days"])].compact,
      "sources" => [loan_source, heard("Covenant and dates")] }
  end

  def apply
    result = LoanCovenantEditor.save(blank, sent, user:)
    done!(result)
    result.covenant
  end

  def subject = "LoanCovenant:#{inputs['loan_id']}:#{inputs['name'].to_s.downcase}"

  private

  # Covenants stand apart from each other and from the money, so several fit in one plan
  def one_at_a_time? = false

  def figure? = inputs["covenant_kind"] == "figure"

  def blank = LoanCovenant.new(loan: Loan.find(loan.id), entity_id: loan.entity_id)

  def sent
    values = { name: inputs["name"], kind: inputs["covenant_kind"], frequency: FREQUENCIES[inputs["frequency"]], next_test_on: inputs["first_test_on"], cure_days: inputs["cure_days"] }
    return values unless figure?

    values.merge(compare: COMPARES[inputs["compare"]], unit: inputs["unit"], limit_value: inputs["limit"], warning_value: inputs["warning"])
  end

  def limit_words
    figure = ->(value) { LoanCovenantLimit.text(value.to_d, inputs["unit"], loan.currency) }
    ["Must be #{inputs['compare']} #{figure.call(inputs['limit'])}", ("with a warning at #{figure.call(inputs['warning'])}" if inputs["warning"])].compact.join(", ").concat(".")
  end
end
