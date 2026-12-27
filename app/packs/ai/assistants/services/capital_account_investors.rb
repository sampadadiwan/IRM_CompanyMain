# frozen_string_literal: true

# The capital account of every investor in a fund for one quarter, those that fell first, with what each has still to be called (CapitalAccount,
# split_by investor). The last row is everybody together.
class CapitalAccountInvestors
  MAX_LISTED = 50
  OTHERS = PortfolioAttention::OTHERS
  MOVED = "A holding changed hands after that date and the calls moved with it, so the split between seller and buyer on that date is not kept"
  # money_in: called or received, whichever the fund's closing balance counts
  Row = Struct.new(:folio, :before, :closing, :called, :received, :money_in, :paid, :committed, :unfunded, :waiting) do
    def change = (closing - before if closing && before)
    # What is left of the change once the money that came in and went out is taken away
    def result = (change - money_in + paid if change)
  end

  # @param books [CapitalAccount::Books]
  def initialize(books)
    @books = books
  end

  def rows
    found = accounts
    raise CapitalAccount::Refused, "Nobody had a commitment in #{books.fund.name} by #{date(books.as_of)}." if found.empty?

    # Those that fell come first; without a balance, the most to call
    listed = found.sort_by { |row| [row.change || Float::INFINITY, -row.unfunded, row.folio.investor.to_s] }
    out = listed.first(MAX_LISTED).map { |row| investor_row(row) } << total_row(found)
    out.first[:note] = [out.first[:note], *books.notes].compact.join(". ").presence
    found.size > MAX_LISTED ? CutList.new(out, total_count: found.size) : out
  end

  private

  attr_reader :books

  delegate :money, :ledger, :data, :days, :as_of, to: :books

  def accounts
    wanted = books.folios&.to_set(&:id)
    # Whoever had a commitment by then, and whoever has a balance
    ids = money.committed.keys.to_set.merge(balances.filter_map { |(id, day), _| id if day == as_of })
    data.all_folios.values.select { |folio| ids.include?(folio.id) && (wanted.nil? || wanted.include?(folio.id)) }.map do |folio|
      Row.new(folio:, before: before(folio.id), closing: closing(folio.id), called: in_quarter(:called, folio.id), received: in_quarter(:collected, folio.id), money_in: in_quarter(counted, folio.id), paid: money.distributed[folio.id]&.quarter.to_d,
              committed: money.committed.fetch(folio.id, 0.to_d), unfunded: money.unfunded(folio.id), waiting: money.not_completed.fetch(folio.id, 0.to_d))
    end
  end

  def in_quarter(kind, id) = money.public_send(kind)[id]&.quarter.to_d

  # Whether more or less was called than received in the quarter, for anybody
  def differs?
    return @differs if defined?(@differs)

    @differs = (money.called.keys | money.collected.keys).any? { |id| in_quarter(:called, id).round != in_quarter(:collected, id).round }
  end

  # Which of the two the fund's closing balance counts. Asked only when it makes a difference: it takes the whole account to tell
  def follows = @follows ||= differs? && closing_name ? CapitalAccountLines.new(books.whole.call).follows : :same
  def counted = follows == :collected ? :collected : :called

  # The name with an entry on the day: the balance may have been renamed in between
  def closing_name(day = as_of) = ledger.balance_name(:closing, day)

  def balances
    @balances ||= [as_of, days[:quarter]].compact.uniq.group_by { |day| closing_name(day) }.reject { |name, _| name.nil? }.map { |name, on| ledger.by_folio(name, on) }.reduce({}, :merge)
  end

  # Nothing stored on a day on which others have a balance is a balance of zero, unless this folio had one before
  def closing(id) = balances[[id, as_of]] || (0.to_d if closing_name && before(id).to_d.zero?)

  # Nothing the quarter before is a start from zero, but only when the fund's balances are kept at all
  def before(id)
    return 0.to_d if days[:quarter].nil? && closing_name

    balances[[id, days[:quarter]]] || (0.to_d if balances.any? { |(_, day), _| day == days[:quarter] })
  end

  def investor_row(row)
    { investor: row.folio.investor, folio_id: row.folio.folio_id, **columns(row), note: note(row), row_type: nil, view_link: "/capital_commitments/#{row.folio.id}" }
  end

  def columns(row)
    { fund: books.fund.name, quarter_from: books.spans[:quarter].first, accounts_to: as_of, opening_balance: cents(row.before), capital_called: cents(row.called), capital_received: (cents(row.received) if differs?), distributions_paid: cents(row.paid), profit_or_loss: cents(row.result),
      closing_balance: cents(row.closing), balance_change: cents(row.change), committed: cents(row.committed), unfunded_commitment: cents(row.unfunded) }
  end

  def note(row)
    [("#{cents(row.waiting)} of distributions is not marked completed, so it is still in the balance" if row.waiting.positive?),
     (MOVED if money.moved_since.include?(row.folio.id)), ("No closing balance is stored for this folio on that date" if balances[[row.folio.id, as_of]].nil? && closing_name)].compact.join(". ").presence
  end

  def total_row(found)
    sum = ->(what) { found.filter_map(&what).then { |known| known.sum if known.any? } }
    whole = Row.new(before: sum[:before], closing: sum[:closing], called: sum[:called], received: sum[:received], money_in: sum[:money_in], paid: sum[:paid], committed: sum[:committed], unfunded: sum[:unfunded], waiting: 0.to_d)
    fell = found.count { |row| row.change&.round&.negative? }
    known = found.count(&:change)
    { investor: "All together: #{crowd(found)}", **columns(whole),
      note: [("#{fell} of #{known} folios fell in the quarter" if known.positive?), ("This fund stores no closing balance of capital" unless closing_name),
             "Profit or loss is the change that is not money #{follows == :collected ? 'received' : 'called'} or paid out. Unfunded is committed less called by that date",
             (CapitalAccountTieOut::FOLLOWS[:unknown] if follows == :unknown), (CapitalAccountMoney::UNMARKED if money.unmarked?)].compact.join(". "),
      row_type: OTHERS }
  end

  # An investor may have several folios
  def crowd(found)
    investors = found.map { |row| row.folio.investor }.uniq.size
    "#{investors} investor#{'s' if investors != 1}#{", #{found.size} folios" if investors != found.size}"
  end

  def cents(value) = value && books.amount(value)
  def date(day) = I18n.l(day)
end
