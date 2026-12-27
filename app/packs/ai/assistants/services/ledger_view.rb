# frozen_string_literal: true

# What every view of fund_ledger reads the same way: the fund, whether its ledger and its statements are open to the user, the stored statement
# sets, and how a state and an amount are said.
class LedgerView
  include FundMoneyReading

  Refused = FundMoneyReading::Refused
  MAX_LINES = 50
  BY_THE_BOOKS = "By the books, not the bank's own figure"
  NOT_AUDITED = "Locked means that the firm closed the period. It does not mean audited"
  STATES = { "ready" => "draft", "generating" => "being generated", "failed" => "draft, and its last generation failed", "locked" => "locked" }.freeze
  # Everything a list of sets needs; the locked figures (frozen_data) are read only for the sets whose figures are asked for
  LIST_COLUMNS = -> { ::FinancialStatement.column_names - %w[frozen_data] }

  # Words for a short list that leaves some out; nothing when it has them all
  def self.cut(shown, total, which = "the first") = ("#{shown} of #{total} are listed, #{which}" if total > shown)

  def initialize(user:, fund_id: nil, **asked)
    @user = user
    @fund_id = fund_id
    @asked = asked
  end

  private

  attr_reader :asked

  # ---- The fund, and what is open --------------------------------------------------------------------------------------------------------

  # The fund asked about, when its ledger is open to the user
  def fund
    @fund ||= begin
      check_funds
      found = visible(::Fund).includes(:entity).find(funds.keys.first)
      raise Refused, "That fund's ledger is not open to you." unless ledger_open?(found)

      found
    end
  end

  # The ledger's own policy (FundLedgerJournalPolicy#show?): same firm, the Fund ledger switch, and read access to the fund
  def ledger_open?(record) = Pundit.policy(@user, ::FundLedgerJournal.new(fund: record, entity_id: record.entity_id)).show?

  def setting
    return @setting if defined?(@setting)

    @setting = ::FundLedgerSetting.find_by(fund_id: fund.id)
  end

  # The ledger's configuration, for reading transactions. Refused in words when the fund keeps none
  def context
    raise Refused, "#{fund.name} keeps no ledger in CapHive." unless setting&.active?

    @context ||= FundLedgerContext.new(fund, setting)
  end

  # Financial statements are an area of their own, with their own policy scope
  def statements_open? = McpAreas.open?(@user, "statements")

  def sets(columns: LIST_COLUMNS.call)
    raise Refused, "Financial statements are not open to you." unless statements_open?

    visible(::FinancialStatement).where(fund_id: fund.id).select(*columns).reorder(end_date: :desc, id: :desc)
  end

  # The sets of the fund with the runs that say whether each is ready
  def all_sets = @all_sets ||= sets.includes(:statements_allocation_run, :locked_by).to_a

  # The set asked for: "latest", "latest_locked" or its last day. One that does not exist is answered with those that do
  def chosen_set
    raise Refused, "#{fund.name} has no financial statements." if all_sets.empty?

    pick(all_sets) || raise(Refused, "#{fund.name} has no #{'locked ' if wanted == 'latest_locked'}statements#{" to #{date(wanted)}" if wanted.exclude?('latest')}. It has them to: #{all_sets.map { |set| "#{date(set.end_date)} (#{state(set)})" }.join(', ')}.")
  end

  # Of a fund's sets, newest first, the one asked for
  def pick(own)
    case wanted
    when "latest" then own.first
    when "latest_locked" then own.find(&:locked?)
    else (day = Date.iso8601(wanted)) && own.find { |set| set.end_date == day }
    end
  end

  def wanted = asked[:period_end].to_s.presence || "latest"

  # ---- How it is said --------------------------------------------------------------------------------------------------------------------

  def state(set) = STATES.fetch(set.state)

  # The same first lines for every answer about a set, so a draft is never read as final
  def about(set)
    { fund: fund.name, period_from: set.start_date, period_to: set.end_date, state: state(set), locked_by: set.locked_by&.full_name, locked_on: set.locked_at&.to_date,
      changed_since_locked: (changes(set) if set.locked?), note: set.locked? ? NOT_AUDITED : "A draft: say so with every figure. It can still change" }.compact
  end

  # Whether a draft can be locked, and what stops it; nothing for a locked set
  def lock(set)
    return {} if set.nil? || set.locked?

    can, why_not = set.lockable_with_reason
    { can_be_locked: can ? "yes, by a person" : "no", what_stops_the_lock: why_not }
  end

  # What the last comparison with today's records found
  def changes(set)
    return "not compared since it was locked" if set.drift_checked_at.nil?

    found = set.drift.map { |line| "#{line['account']}: locked #{amount(line['locked'], fund.id)}, now #{amount(line['current'], fund.id)}" }
    on = "compared on #{date(set.drift_checked_at)}#{', when it was locked' if set.locked_at && (set.drift_checked_at - set.locked_at).abs < 1.minute}"
    found.empty? ? "no change found, #{on}" : "#{found.first(5).join('; ')}#{" and #{found.size - 5} more" if found.size > 5}, #{on}"
  end

  # The minus after the sign, "₹-40,000.00", as Money writes it: Jarvis reads an amount and says it in words only in that form
  def sum(cents) = Money.new(cents.to_d.round, fund.currency).format
  def day(value) = value.present? ? Date.iso8601(value.to_s) : nil

  # The newest or most important lines, and that there are more. `total` is how many match when only some of them were read
  def limited(rows, total = rows.size) = { rows: rows.first(MAX_LINES), limited: total > MAX_LINES }.merge(total > MAX_LINES ? { matching: total } : {})
end
