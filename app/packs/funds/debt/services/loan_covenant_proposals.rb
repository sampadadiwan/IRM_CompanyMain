# ⑨ Turns what the AI says it read into proposals a person can use. Pure: every row is checked against the document's own
# text, and only what the ordinary forms accept is offered. Nothing here says whether a covenant passes.
#   offer    — covenant or clause (opens Add covenant), result (opens Record result), part (only shown)
#   left_out — rows whose source wasn't in the document (X-GB)
# Worked examples H-GC, H-GD, E-GD, X-GA, X-GB — openspec/changes/debt-fund-management/phase9-agents.md#7-worked-examples
class LoanCovenantProposals
  MAX_ROWS = 50
  # A calendar month and a calendar quarter end on the same dates for everyone; a half or a year depends on the borrower
  PERIOD_END = { "monthly" => :end_of_month, "quarterly" => :end_of_quarter }.freeze

  Result = Struct.new(:rows, :left_out, :no_figure, keyword_init: true)

  # @param reply [Hash] LoanCovenantReader's
  # @param covenants [Array<LoanCovenant>] the ones asked about
  def self.call(reply, pages:, covenants: [], on: Time.zone.today) = new(pages, covenants, on).call(reply)

  def initialize(pages, covenants, on)
    @quotes = LoanDocumentQuotes.new(pages)
    @covenants = covenants.index_by(&:id)
    @on = on
    @left_out = 0
    @no_figure = 0
  end

  def call(reply)
    rows = %w[covenants clauses results parts].flat_map { |key| LoanAgentAi.rows(reply, key).first(MAX_ROWS).filter_map { |raw| check(key, raw) } }
    # The same sentence read twice is one proposal
    rows = rows.uniq { |row| row.except("quote", "page", "plain_words") }
    Result.new(rows: rows.each_with_index.map { |row, i| { "key" => i.to_s, **row } }, left_out: @left_out, no_figure: @no_figure)
  end

  private

  def check(key, raw)
    quote = LoanAgentAi.text(raw["quote"], 500)
    found, page = @quotes.find(quote)
    # X-GB
    unless found
      @left_out += 1
      return
    end

    row = send(key.singularize, raw, quote)
    row && { **row, "quote" => quote, "page" => page }.compact
  end

  # H-GC
  def covenant(raw, quote)
    limit = figure(raw["limit"], quote) or return
    # Only what the form offers; anything else is a person's to type
    return unless raw["compare"].in?(LoanCovenant::COMPARES) && raw["unit"].in?(LoanCovenant::UNITS) && raw["frequency"].in?(LoanCovenant::FREQUENCIES)

    named(raw)&.merge("offer" => "covenant", "kind" => "figure", "compare" => raw["compare"], "limit" => limit.to_s("F"), "unit" => raw["unit"], "frequency" => raw["frequency"], **first_test(raw))
  end

  # A promise without a figure
  def clause(raw, _quote)
    return unless raw["kind"].in?(%w[document confirmation])

    # A clause often says nothing about how often; the form asks
    named(raw)&.merge("offer" => "clause", "kind" => raw["kind"], "frequency" => raw["frequency"].presence_in(LoanCovenant::FREQUENCIES))&.compact
  end

  # H-GD
  def result(raw, quote)
    covenant = @covenants[raw["covenant_id"].to_i] or return
    value = figure(raw["value"], quote) or return
    { "offer" => "result", "covenant_id" => covenant.id, "name" => covenant.name, "value" => value.to_s("F"), **test_date(raw) }
  end

  # E-GD: what a person needs to work the figure out
  def part(raw, _quote)
    covenant = @covenants[raw["covenant_id"].to_i] or return
    label = LoanAgentAi.text(raw["label"], 100) or return
    { "offer" => "part", "covenant_id" => covenant.id, "name" => covenant.name, "label" => label, "text" => LoanAgentAi.text(raw["value"], 60) }.compact
  end

  # The figure, when it is a number the form can keep and is written in the quoted sentence itself
  def figure(text, quote)
    value = LoanTerms.number(text.to_s.strip.delete_suffix("%").delete_suffix("x").strip)
    return value if value && value == value.round(LoanCovenantLimit::DECIMALS) && LoanDocumentQuotes.holds?(quote, value)

    @no_figure += 1
    nil
  end

  def named(raw)
    name = LoanAgentAi.text(raw["name"], 100) or return
    { "name" => name, "plain_words" => LoanAgentAi.text(raw["plain_words"], 250) }.compact
  end

  # The date the document gives, if it is really there, or the end of the current month or quarter. Otherwise the form asks
  def first_test(raw)
    on = LoanTerms.date(raw["first_test_on"])
    return { "test_on" => on.iso8601 } if on && @quotes.date?(on)

    step = PERIOD_END[raw["frequency"]]
    step ? { "test_on" => @on.public_send(step).iso8601, "suggested_date" => true } : {}
  end

  def test_date(raw)
    on = LoanTerms.date(raw["test_on"])
    on && @quotes.date?(on) ? { "test_on" => on.iso8601 } : {}
  end
end
