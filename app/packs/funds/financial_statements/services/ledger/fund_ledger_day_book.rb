# ⑨ Transactions page (day book): every transaction a ledger fund's statements count between two dates, each with all
# its lines as debits and credits (mocks/day_book.html B and C). The transactions are FundLedgerLegs' — the very ones
# the drill-down popup and the Excel Ledger sheet read, so the three can never disagree — plus the holdings' valuation
# change as one transaction on the last date (the ledger works it out as one change, not per valuation: D13).
# Read only: one grouped query per source for the whole range (as the Excel sheet) and the cached holding values.
#
#   book = FundLedgerDayBook.new(context, from: 31 Mar 2026, to: 12 Nov 2026)
#   book.filter(source: "distribution", account_id: nil, search: nil, key: nil) → [Row]
#   Row: txn (FundLedgerLegs::Txn), lines [Entry] (debits first), debit_cents, credit_cents
# Worked examples H23, H24, E60–E66 — openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5
class FundLedgerDayBook
  PER_PAGE = 50
  # Source filter: transaction kind → label
  SOURCES = { "capital_call" => "Capital calls", "collection" => "Collections", "distribution" => "Distributions", "trade" => "Trades",
              "valuation" => "Valuations", "entries" => "Uploaded entries", "journal" => "Manual journals" }.freeze

  # A source's name for the Source filter and the Excel; Manual journals in the market's word (Journal vouchers / entries)
  def self.source_label(key)
    key == "journal" ? FundLedgerTerms.t(:journals) : SOURCES.fetch(key, key.to_s.humanize)
  end

  # [[label, key]] for the Source filter
  def self.source_options = SOURCES.keys.map { |key| [source_label(key), key] }
  # "From CapHive records": everything CapHive works out itself (not uploaded, not typed in)
  RECORD_KINDS = %w[capital_call collection distribution trade valuation].freeze

  # One line as the page shows it: the account, debit or credit, the amount (positive), the part ("paid (net)"), and
  # the amount in the account's natural sign (for an account's running balance)
  Entry = Struct.new(:account, :debit, :amount_cents, :natural_cents, :note, keyword_init: true)
  # One transaction as the page shows it
  Row = Struct.new(:txn, :lines, :debit_cents, :credit_cents, keyword_init: true) do
    # E63: debits = credits (under one cent); a lone uploaded entry with no settles-against account has one side only
    def balanced? = (debit_cents - credit_cents).abs < 1

    # C: this account's lines in the transaction, netted (natural sign)
    def natural_for(account_id) = lines.select { |e| e.account.id == account_id }.sum(&:natural_cents)

    # C / H25: the accounts on the other side from this one
    def other_side(account_id)
      mine = lines.select { |e| e.account.id == account_id }
      return [] if mine.empty?

      debit = mine.first.debit
      lines.reject { |e| e.account.id == account_id || e.debit == debit }.map { |e| e.account.name }.uniq
    end
  end

  attr_reader :from, :to

  def self.kinds_for(source)
    source == "records" ? RECORD_KINDS : [source]
  end

  # The stats cards' counts (= the grid's rows for every source: all, CapHive records, uploaded entries, journals)
  def self.counts(rows)
    { "all" => rows.size, "records" => rows.count { |r| RECORD_KINDS.include?(r.txn.kind) },
      "entries" => rows.count { |r| r.txn.kind == "entries" }, "journal" => rows.count { |r| r.txn.kind == "journal" } }
  end

  # The kind of transaction a key names ("entry:Fees:…" → "entries"), so one transaction's page builds only its kind
  KEY_KINDS = { "entry" => "entries", "capital_call" => "capital_call", "collection" => "collection", "distribution" => "distribution",
                "trade" => "trade", "journal" => "journal", "valuation" => "valuation" }.freeze

  def self.kind_for_key(key) = KEY_KINDS[key.to_s.split(":").first]

  # only: transaction kinds to build (nil: every kind). The valuation — the costly part, a value per holding — is
  # worked out only when "valuation" is asked for
  def initialize(context, from:, to:, only: nil)
    @context = context
    @from = from
    @to = to
    @only = only
    # account: nil — every account, every source, unfiltered
    @legs = FundLedgerLegs.new(context, account: nil, from:, to:, only:)
  end

  # The fund's accounts by id
  delegate :accounts, to: :@legs

  # Every transaction in date order (then label), as rows
  def rows
    @rows ||= (@legs.transactions + [(valuation if @only.nil? || @only.include?("valuation"))].compact).sort_by { |txn| [txn.date, txn.label, txn.key] }.map { |txn| row(txn) }
  end

  # H23 / E61 / E64: rows matching every filter given (nil = no filter)
  #   source: a kind ("distribution") or "records"; account_id: rows with a line on it; search: in the label; key: one
  def filter(source: nil, account_id: nil, search: nil, key: nil)
    kinds = source && self.class.kinds_for(source)
    term = search.to_s.strip.downcase
    rows.select do |r|
      (kinds.nil? || kinds.include?(r.txn.kind)) &&
        (account_id.nil? || r.lines.any? { |e| e.account.id == account_id }) &&
        (term.empty? || r.txn.label.downcase.include?(term)) &&
        (key.nil? || r.txn.key == key)
    end
  end

  # An account's movement over this book's dates, in its natural sign (C: the balance before the From date)
  def balance(account_id)
    rows.sum { |r| r.natural_for(account_id) }
  end

  private

  # A transaction's lines as debits (first) and credits; lines on an account the fund doesn't have (a system account
  # that isn't set) or of zero are left out
  def row(txn)
    lines = txn.lines.filter_map do |line|
      account = accounts[line.account_id]
      next if account.nil? || line.amount_cents.zero?

      Entry.new(account:, debit: FundLedgerLegs.debit?(account.account_type, line.amount_cents), amount_cents: line.amount_cents.abs,
                natural_cents: line.amount_cents, note: line.note)
    end
    lines = lines.partition(&:debit).flatten
    Row.new(txn:, lines:, debit_cents: lines.select(&:debit).sum(&:amount_cents), credit_cents: lines.reject(&:debit).sum(&:amount_cents))
  end

  # E65: the holdings' fair value minus cost, now against the day before From (never before the go-live eve, where the
  # opening balance holds it) — one transaction on the last date: Fair value adjustment ↔ Change in unrealised gain
  def valuation
    fv = @context.system_account_id("fv_adjustment")
    return nil if fv.nil?

    since = [@from - 1, @context.base_date].max
    return nil if @to <= since

    change = FundLedgerLegDeriver.unrealised_change(@context, from: since, to: @to)
    return nil if change.abs < 1

    lines = [FundLedgerLegs::Line.new(account_id: fv, amount_cents: change),
             FundLedgerLegs::Line.new(account_id: @context.system_account_id("unrealised_gain"), amount_cents: change)]
    FundLedgerLegs::Txn.new(key: "valuation:#{since.iso8601}:#{@to.iso8601}", date: @to, label: "Valuation change since #{I18n.l(since)}",
                            source: nil, kind: "valuation", lines:)
  end
end
