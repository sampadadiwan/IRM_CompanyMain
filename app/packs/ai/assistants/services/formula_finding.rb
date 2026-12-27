# frozen_string_literal: true

# One thing found in a fund's rules, and the base of the checks that find them.
class FormulaFinding
  # problem: figures would be wrong or a run would stop. check: a person should look. note: good to know
  SEVERITIES = %w[problem check note].freeze
  MAX_NAMED = 6

  attr_reader :check, :severity, :rules

  # @param rules [Array<FormulaRule>] the rules it is about, none for the fund as a whole
  # @param sure [Symbol] :certain, read from stored records; :likely, read from a rule's text
  def initialize(check, severity, what, rules: [], affects: nil, sure: :certain, todo: nil, amount: nil, names: [])
    @check = check
    @severity = severity.to_s
    @what = what
    @rules = rules.uniq
    @affects = affects
    @sure = sure
    @todo = todo
    @amount = amount
    @names = names
  end

  def rank = SEVERITIES.index(@severity)

  # Is it about one of these names, small letters?
  def about?(names) = (rules.map(&:name) + @names).any? { |name| names.include?(name.to_s.downcase) }

  # Every row has the same columns
  def row
    { severity:, check:, rule: self.class.listed(rules.map(&:label)), what: @what, affects: @affects, amount: @amount, sure: @sure.to_s, what_to_do: @todo,
      rules_count: rules.size, view_link: (rules.first.link if rules.one?) }
  end

  # "A, B, C and 4 more"
  def self.listed(names, max = MAX_NAMED)
    names = names.uniq
    return if names.empty?

    names.size > max ? "#{names.first(max).join(', ')} and #{names.size - max} more" : names.to_sentence
  end

  # A group of checks. findings: what was found; clean: a sentence for each check that found nothing
  class Check
    MAX_NAMED = FormulaFinding::MAX_NAMED

    def initialize(data)
      @data = data
      @clean = []
      @unsure = []
    end

    # The findings first: a check says it is clean while it looks
    def findings = @findings ||= find.flatten.compact
    def clean = findings && @clean
    # What the check could not decide, so nobody takes silence for an answer
    def unsure = findings && @unsure

    private

    attr_reader :data

    delegate :book, to: :data

    def finding(...) = FormulaFinding.new(...)
    def listed(names, max = MAX_NAMED) = FormulaFinding.listed(names, max)
    def count(number, word) = "#{number} #{word.pluralize(number)}"

    def unsure!(words)
      @unsure << words
      []
    end

    # @return [Array] nothing, so a check can end with it
    def clean!(words)
      @clean << words
      []
    end
  end
end
