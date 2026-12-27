# frozen_string_literal: true

# The stored figures and lines of one statement set, for fund_ledger. A locked set is its frozen copy, as published. A draft is what its last
# generation wrote: those entries are found by the names the generation gives them, so no wide column is read.
class LedgerStatementSet
  Refused = FundMoneyReading::Refused
  RENAMED = "An account of this fund was renamed after these statements were generated, so the draft's figures cannot be read. Regenerate the draft first."
  NAMES = { "movement" => { "" => "period", "YTD " => "ytd", "Since Inception " => "balance" },
            "balance" => { "" => "balance", "Opening " => "opening", "YTD Opening " => "ytd_opening" } }.freeze

  # Draws a draft from its stored figures. The app's presenter works a missing comparison out anew, which values every holding: here a
  # comparison is another stored set, or it is said to be missing
  class Drawn < FinancialStatementPresenter
    def initialize(statement, figures)
      super(statement)
      @figures = figures
    end

    def column_sources
      @column_sources ||= { "balance" => "balance", "period" => "period", "ytd" => "ytd", "prior_year_end" => nil, "prior_ytd" => nil }
                          .transform_values { |key| { figures: key ? @figures : {}, key: key || "balance" } }
    end
  end

  attr_reader :record

  delegate :start_date, :end_date, :locked?, to: :record

  # @param record [FinancialStatement] with its frozen_data when it is locked
  # @param accounts [Hash{Integer => FinancialStatementAccount}] the fund's
  def initialize(record, accounts)
    @record = record
    @accounts = accounts
  end

  def ready? = %w[ready locked].include?(record.state)

  # account id => period, ytd, balance, opening, ytd_opening, in cents and the account's own sign
  def figures = @figures ||= locked? ? record.figures : drafted

  # The drawn statements, each with its rows
  def statements = @statements ||= locked? && record.frozen_data&.dig("statements") ? record.frozen_data["statements"] : Drawn.new(record, figures).statements

  def statement(kind_or_name) = statements.find { |drawn| [drawn["kind"], drawn["name"]].include?(kind_or_name) }

  # The value of a line of another set's statement: the same account, or for a total the same words the same number of times down the page
  def value(statement_name, key, column)
    lines = (@lines ||= {})[statement_name] ||= self.class.keyed(statement(statement_name)&.fetch("rows") || [])
    lines[key]&.dig("values", column)&.to_d
  end

  # key => row. An account is one line; a total is known by its words and how often they came before
  def self.keyed(rows)
    seen = Hash.new(0)
    rows.index_by { |row| row["account_id"] || [row["row_type"], row["label"], seen[[row["row_type"], row["label"]]] += 1] }
  end

  # ---- Totals by kind of account ---------------------------------------------------------------------------------------------------------

  def type(account_type, point) = @accounts.sum(0.to_d) { |id, account| account.account_type == account_type ? figure(id, point) : 0.to_d }
  def figure(account_id, point) = figures.dig(account_id, point).to_d
  # Income less costs, with gains and losses
  def result(point) = type("income", point) - type("expense", point) + type("gain_loss", point)
  # What is left for the investors
  def capital(point) = type("capital", point) + result(point)

  private

  # The lines the set's last generation wrote: one fund, one run, one day, two narrow columns
  def drafted
    raise Refused, "These statements have no figures yet: #{record.state == 'failed' ? 'their last generation failed' : 'they are still being generated'}." unless ready?

    places = @accounts.values.flat_map { |account| NAMES.fetch(account.behaviour).map { |prefix, key| ["#{FinancialStatementCalculator::FS_NAME_PREFIX}#{prefix}#{account.name}", [account.id, key]] } }.to_h
    found = Hash.new { |all, id| all[id] = {} }
    stored.each do |name, cents|
      id, key = places[name] || raise(Refused, RENAMED)
      found[id][key] = cents.to_d
    end
    found.each { |id, figures| FinancialStatement.complete_figures!(figures, @accounts[id].behaviour) }.to_h
  end

  def stored
    AccountEntry.where(fund_id: record.fund_id, allocation_run_id: record.statements_allocation_run_id, reporting_date: record.end_date, capital_commitment_id: nil,
                       entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE).unscope(:order).pluck(:name, :amount_cents)
  end
end
