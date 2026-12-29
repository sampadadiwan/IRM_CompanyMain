# ① The terms a description may fill, one by one: "interest.rate_pct", "moratorium.until" and so on. The one place that
# knows each term's name on screen, what a value must look like, and how it is read and written in LoanTerms' blocks.
# Anything not listed here is refused, whoever sends it: the AI, a form or a direct request (X28, X29).
# Worked examples H41–H45, X29 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
module LoanTermPaths
  CHARGED_ON = { "outstanding" => "What is still owed", "face" => "The full loan amount" }.freeze
  TREATMENTS = { "waived" => "Waived", "added" => "Added to the loan" }.freeze
  WEEKENDS = { "keep" => "Stays on that date", "next_working_day" => "Moves to the next working day" }.freeze

  # path => [name on screen, kind, choices]. Every path is one of LoanTerms::PERMITTED, in the order the page lists them
  FIELDS = {
    "principal.face_value" => ["Loan amount", :amount],
    "principal.issue_price_pct" => ["Issue price", :pct],
    "issue_on" => ["First lent on", :date],
    "maturity_on" => ["Matures on", :date],
    "interest.type" => ["Rate type", :choice, LoanTerms::RATE_TYPES],
    "interest.rate_pct" => ["Rate a year", :pct],
    "interest.benchmark" => ["Benchmark", :choice, BenchmarkRate::BENCHMARKS.index_by(&:itself)],
    "interest.spread_pct" => ["Added to the benchmark", :pct],
    "interest.floor_pct" => ["Floor", :pct],
    "interest.cap_pct" => ["Cap", :pct],
    "interest.steps" => ["Rate changes", :rows, { "from" => :date, "rate_pct" => :pct, "pik_rate_pct" => :pct }],
    "interest.pik_rate_pct" => ["Interest added to the loan (PIK)", :pct],
    "interest.frequency" => ["Interest is paid", :choice, LoanTerms::FREQUENCY_LABELS],
    "interest.method" => ["Interest method", :choice, LoanTerms::METHODS],
    "interest.charged_on" => ["Interest is charged on", :choice, CHARGED_ON],
    "moratorium.until" => ["No payments until", :date],
    "moratorium.treatment" => ["Interest during the pause", :choice, TREATMENTS],
    "repayment.type" => ["Principal is repaid", :choice, LoanTerms::REPAYMENTS],
    "repayment.dates" => ["Repayments", :rows, { "on" => :date, "amount" => :amount }],
    "fees.upfront" => ["Upfront fee", :amount],
    "fees.exit" => ["Exit fee", :amount],
    "redemption_premium.type" => ["Premium at the end", :choice, LoanTerms::PREMIUM_TYPES],
    "redemption_premium.value" => ["Premium: amount or %", :number],
    "penal_rate_pct" => ["Penal rate on late payments", :pct],
    "grace_days" => ["Days of grace", :days],
    "weekend_rule" => ["A payment date on a weekend", :choice, WEEKENDS],
    "recorded_only" => ["Also agreed, not calculated", :keys, LoanTerms::RECORDED_ONLY]
  }.freeze
  # Longest list accepted: a repayment every month for 50 years
  MAX_ROWS = 600

  module_function

  def known?(path) = FIELDS.key?(path)
  def label(path) = FIELDS.fetch(path).first
  def kind(path) = FIELDS.fetch(path)[1]
  def choices(path) = (FIELDS.fetch(path)[2] if kind(path) == :choice)
  # A list can't be typed in one box: it is changed in words, or on the form
  def scalar?(path) = %i[rows keys].exclude?(kind(path))

  def get(terms, path) = terms.to_h.dig(*path.split("."))

  # A copy of the terms with one value changed; nil takes the term away
  def set(terms, path, value)
    copy = terms.to_h.deep_dup
    *parents, last = path.split(".")
    block = parents.reduce(copy) { |hash, key| hash[key] ||= {} }
    value.nil? ? block.delete(last) : block[last] = value
    # Empty blocks are dropped, as LoanTerms.normalize does for the form
    LoanTerms.normalize(copy)
  end

  # What was sent → the value to keep, or nil when it isn't one this term can have
  def clean(path, value, rows = nil)
    _, kind, spec = FIELDS.fetch(path)
    case kind
    when :rows then clean_rows(rows.presence || value, spec)
    when :keys then (value.is_a?(Array) ? value : value.to_s.split(",")).map { |k| k.to_s.strip }.uniq & spec.keys
    when :choice then value.to_s.strip.presence_in(spec.keys)
    else clean_value(kind, value)
    end.presence
  end

  def clean_value(kind, value)
    return LoanTerms.date(value.to_s.strip)&.iso8601 if kind == :date

    # "12%" and "10,00,00,000" are read as numbers
    number = LoanTerms.number(value.to_s.delete("%").strip)
    return if number.nil? || number.negative? || (kind == :pct && number > 200) || (kind == :days && number.frac.nonzero?)

    plain(number)
  end

  # A row with a part that can't be read spoils the whole list: half a schedule would be worse than none
  def clean_rows(rows, spec)
    return unless rows.is_a?(Array) && rows.size.between?(1, MAX_ROWS)

    cleaned = rows.map do |row|
      row = row.to_h.stringify_keys.slice(*spec.keys).compact_blank
      values = row.to_h { |key, value| [key, clean_value(spec[key], value)] }
      return nil if values.value?(nil) || values.size < 2

      values
    end
    cleaned.sort_by { |row| row[spec.keys.first].to_s }
  end

  # "13", "13.5": no trailing zeros, so the same value always compares equal
  def plain(number) = number.frac.zero? ? number.to_i.to_s : number.to_s("F")
end
