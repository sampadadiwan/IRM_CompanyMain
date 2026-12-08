# The result of checking one Word template (SablonTemplateCheck): a status, the problems, and counts.
# Stored as TemplateCheck#result (problems capped at MAX_STORED_PROBLEMS). Design: card ③, lld Method
# Contracts.
class TemplateCheckResult
  # More rows than this are counted but not stored (a broken template could list thousands)
  MAX_STORED_PROBLEMS = 500

  # One rule broken by one field (or one line). `locator` holds the reader's objects for the fixer and
  # is never stored.
  Problem = Struct.new(:rule, :field, :where, :fix, :stops_generation, :auto_fixable, :locator, keyword_init: true) do
    def stops_generation?
      stops_generation
    end

    def auto_fixable?
      auto_fixable
    end

    # The rule's short title (SablonTemplateCheck::RULES)
    def title
      SablonTemplateCheck::RULES.dig(rule, :title)
    end

    def as_json(*)
      { "rule" => rule, "title" => title, "field" => field, "where" => where, "fix" => fix,
        "stops_generation" => stops_generation, "auto_fixable" => auto_fixable }
    end
  end

  attr_reader :problems, :summary, :error

  # `summary` = { "values" => n, "conditions" => n, "loops" => n }; `error` = why the file could not be
  # read (status "unreadable")
  def initialize(problems: [], summary: {}, error: nil)
    @problems = problems
    @summary = summary
    @error = error
  end

  # An unreadable file (X1, X3, E7) has one problem that stops generation
  def self.unreadable(message)
    new(problems: [Problem.new(rule: 0, field: "", where: "", fix: message, stops_generation: true,
                               auto_fixable: false)], error: message)
  end

  def status
    return "unreadable" if error
    return "clean" if problems.empty?

    "problems"
  end

  def clean?
    status == "clean"
  end

  def problem_count
    problems.size
  end

  def stop_count
    problems.count(&:stops_generation?)
  end

  def auto_fixable_count
    problems.count(&:auto_fixable?)
  end

  # What TemplateCheck#result stores
  def as_json(*)
    { "status" => status, "error" => error, "summary" => summary,
      "problem_count" => problem_count,
      "problems" => problems.first(MAX_STORED_PROBLEMS).map(&:as_json) }
  end
end
