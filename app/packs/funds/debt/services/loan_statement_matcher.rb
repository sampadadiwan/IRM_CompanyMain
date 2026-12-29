# ⑨ Matches money on a bank statement to the payments borrowers owe: the borrower by the name in the bank's text, then the
# amount, by the rules a receipt itself is split with (LoanReceiptMatcher). Pure: takes values, returns values, saves
# nothing. When the text or the amount leaves a choice, a person makes it.
# Worked examples H-GA, E-GA, E-GB, E-GC, X-GE — openspec/changes/debt-fund-management/phase9-agents.md#7-worked-examples
class LoanStatementMatcher
  STATUSES = { "matched" => "Matched", "part" => "Part payment", "more" => "More than is due", "check" => "Check this", "none" => "Not a loan", "recorded" => "Already recorded" }.freeze
  # What a person may tick
  USABLE = %w[matched part more].freeze

  # A loan and what is unpaid on it. open: money was lent and it isn't closed
  LoanLine = Struct.new(:id, :borrower, :name, :currency, :open, :dues, keyword_init: true)
  # What LoanReceiptMatcher asks of a payment. left: { fee:, interest:, principal: } in cents
  Due = Struct.new(:id, :due_on, :state, :left, keyword_init: true) do
    def unpaid_cents = left.values.sum
    def left_by_part = left
  end
  # A receipt already on a loan of the fund
  Recorded = Struct.new(:loan_id, :reference, :on, :cents, keyword_init: true)
  Proposal = Struct.new(:row, :status, :loan, :pays, :left, :over, :names, :reason, :by_ai, keyword_init: true)

  # Words that are part of a company's form, not its name; banks drop them as they like
  FORM = %w[PVT PRIVATE LTD LIMITED LLP LLC INC CO COMPANY CORP CORPORATION PLC THE AND].freeze
  # A shorter reference inside a longer text could be anything
  MIN_REFERENCE = 6

  # The name as whole words: "Kaveri Logistics Pvt. Ltd." → ["KAVERI", "LOGISTICS"]
  def self.words(text)
    all = text.to_s.upcase.gsub(/[^\p{L}\p{N}]+/, " ").split
    (all - FORM).presence || all
  end

  def self.reference_key(text) = text.to_s.upcase.gsub(/[^A-Z0-9]/, "").presence

  # @param currency [String] the statement's, which is the fund's
  def initialize(loans:, recorded:, currency:)
    @loans = loans
    @currency = currency
    @recorded = recorded
    @names = loans.map(&:borrower).uniq.index_with { |name| self.class.words(name) }
    @money = {}
  end

  def borrowers = @names.keys

  # Rows whose text names no borrower and that aren't recorded: the only ones the AI is asked about
  def unnamed(rows)
    taken = already_recorded(rows)
    rows.reject { |row| taken[row.number] || named(row.narration).any? }
  end

  # @param picked [Hash{Integer => String, nil}] row number => the borrower the AI chose, nil for none of them. A row the AI
  #   wasn't asked about, or didn't answer, is left out (X-GE)
  # @return [Array<Proposal>] in the statement's order
  def call(rows, picked: {})
    taken = already_recorded(rows)
    first_with = {}
    # Oldest money first, so two receipts of one borrower pay two payments
    done = rows.sort_by { |row| [row.on, row.number] }.to_h do |row|
      [row.number, taken[row.number] ? recorded(row, taken[row.number]) : (repeated(row, first_with) || match(row, picked))]
    end
    rows.map { |row| done.fetch(row.number) }
  end

  private

  def match(row, picked)
    names = named(row.narration)
    # E-GC: the choice is a person's
    return check(row, "#{names.to_sentence} are both in the text", names:) if names.many?
    return for_borrower(row, names.first) if names.one?
    return check(row, "No borrower's name is in the text") unless picked.key?(row.number)

    name = picked[row.number]
    return Proposal.new(row:, status: "none", pays: [], reason: "No borrower fits the text", by_ai: true) if name.nil?

    # The same day, amount and borrower, now that the borrower is known
    receipt = @recorded.find { |r| r.on == row.on && r.cents == row.cents && borrower_of(r) == name && !(row.reference && r.reference) }
    (receipt ? recorded(row, receipt) : for_borrower(row, name)).tap { |proposal| proposal.by_ai = true }
  end

  # Borrowers whose whole name is in the text. "Kaveri Logistics" hides "Kaveri", which is only part of it
  def named(narration)
    text = self.class.words(narration)
    found = @names.select { |_, words| inside?(words, text) }
    found.reject { |name, words| found.any? { |other, longer| other != name && longer.size > words.size && inside?(words, longer) } }.keys
  end

  def inside?(words, text) = words.join.length >= 3 && text.each_cons(words.size).any?(words)

  def for_borrower(row, name)
    loans = @loans.select { |loan| loan.borrower == name && loan.open }
    return check(row, "#{name} has no loan open now", names: [name]) if loans.empty?

    same = loans.select { |loan| loan.currency == @currency }
    return check(row, "#{name}'s loan is in #{loans.first.currency}, and this statement is in #{@currency}", names: [name]) if same.empty?
    return settle(row, same.first) if same.one? && loans.one?

    # Several loans: only an amount that is exactly what one of them owes decides
    exact = same.select { |loan| plan(row, loan).then { |p| p.excess.zero? && whole?(p) } }
    return settle(row, exact.first) if exact.one?

    check(row, "#{name} has #{loans.size} loans. Record it on the right one", names: [name])
  end

  def plan(row, loan) = LoanReceiptMatcher.call(LoanReceiptMatcher.payable(loan.dues, on: row.on), row.cents)

  # Every payment it touches is paid in full
  def whole?(plan) = plan.matches.any? && plan.matches.all? { |m| m.total == m.due.unpaid_cents }

  def settle(row, loan)
    found = plan(row, loan)
    status = if found.excess.positive? then "more"
             else whole?(found) ? "matched" : "part"
             end
    pays = found.matches.map { |m| { due_on: m.due.due_on, cents: m.total, left: m.due.unpaid_cents - m.total } }
    # E-GA: what stays unpaid of the payments it touches
    left = pays.sum { |p| p[:left] }
    # The next row of this borrower starts from what this one leaves
    found.matches.each { |m| m.due.left = { fee: m.due.left[:fee] - m.fee, interest: m.due.left[:interest] - m.interest, principal: m.due.left[:principal] - m.principal } }
    Proposal.new(row:, status:, loan:, pays:, left:, over: found.excess, reason: ("Nothing is due by this date" if found.matches.empty?))
  end

  def check(row, reason, names: []) = Proposal.new(row:, status: "check", pays: [], reason:, names:)

  # E-GB
  def recorded(row, receipt) = Proposal.new(row:, status: "recorded", pays: [], loan: @loans.find { |loan| loan.id == receipt.loan_id }, reason: "On the loan already, from #{I18n.l(receipt.on)}")

  # The same reference twice in one file is one payment, or a mistake: a person looks
  def repeated(row, first_with)
    key = self.class.reference_key(row.reference) or return
    first = first_with[key] ||= row.number
    check(row, "It has the same bank reference as row #{first}") if first != row.number
  end

  # { row number => the receipt it is }: the same bank reference, or else the same day, amount and borrower
  def already_recorded(rows)
    (@already ||= {})[rows] ||= begin
      by_reference = @recorded.select { |r| self.class.reference_key(r.reference) }.group_by { |r| self.class.reference_key(r.reference) }
      left = @recorded.dup
      found = rows.each_with_object({}) do |row, taken|
        receipt = known(row, by_reference) or next
        taken[row.number] = receipt
        left.delete(receipt)
      end
      # One receipt answers for one row: a second payment of the same day and amount is new
      rows.reject { |row| found[row.number] }.each do |row|
        receipt = left.find { |r| same_payment?(row, r) } or next
        found[row.number] = left.delete(receipt)
      end
      found
    end
  end

  def known(row, by_reference)
    own = by_reference[self.class.reference_key(row.reference)]&.first
    return own if own

    # Some banks print the reference only inside the text
    row.narration.to_s.upcase.split(/[^A-Z0-9]+/).filter_map { |word| by_reference[word]&.first if word.length >= MIN_REFERENCE }.first
  end

  def same_payment?(row, receipt)
    return false unless receipt.on == row.on && receipt.cents == row.cents
    # Two references that differ are two payments
    return false if row.reference && self.class.reference_key(receipt.reference)

    named(row.narration).include?(borrower_of(receipt))
  end

  def borrower_of(receipt) = @loans.find { |loan| loan.id == receipt.loan_id }&.borrower
end
