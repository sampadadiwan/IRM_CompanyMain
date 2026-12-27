# frozen_string_literal: true

# Each company at cost and at value, for the whole fund or for one investor's share of it (CapitalAccount, split_by company). Read from the entries
# kept for each company on one date; nothing is shared out here. The last row is all that are listed together.
#
# A company the user may not see is left out of the list, the total and the percentages alike: a total with it in would give its figures away.
class CapitalAccountCompanies
  OTHERS = PortfolioAttention::OTHERS
  MAX_LISTED = 100
  PARTIAL = "This is not the whole portfolio: some of it you can't see, and it is left out here and in the total. Say that the list is partial"

  # @param books [CapitalAccount::Books]
  def initialize(books)
    @books = books
  end

  def rows
    found = held
    raise CapitalAccount::Refused, "The companies in this account are not open to you." if found.empty? && @hidden
    raise CapitalAccount::Refused, "#{books.fund.name} keeps no cost and value of each company for #{books.whole? ? 'the whole fund' : books.who} on #{I18n.l(books.as_of)}. compare_portfolio_holdings has the fund's own." if found.empty?

    whole = found.values.sum(&:first)
    listed = found.sort_by { |company, (value, cost)| [-value, -cost, company] }
    out = listed.first(MAX_LISTED).map { |company, (value, cost)| row(company, value, cost, whole) } << total_row(found, whole)
    out.first[:note] = [out.first[:note], *books.notes].compact.join(". ").presence
    found.size > MAX_LISTED ? CutList.new(out, total_count: found.size) : out
  end

  private

  attr_reader :books

  def read = @read ||= books.ledger.companies([books.as_of])

  # company => [value, cost]. One that was sold keeps entries of zero: it is not held
  def held
    sums = Hash.new { |all, company| all[company] = [0.to_d, 0.to_d] }
    %i[value cost].each_with_index { |what, place| read[what].each { |(type, id, _), cents| (name = names[[type, id]]) ? sums[name][place] += cents : hide(cents) } }
    sums.reject { |_, amounts| amounts.all? { |cents| cents.round.zero? } }
  end

  def hide(cents) = (@hidden = true if cents.round.nonzero?)

  # [parent type, parent id] => the company's name, of the investments the user may see
  def names
    @names ||= (read[:value].keys + read[:cost].keys).map { |type, id, _| [type, id] }.uniq.group_by(&:first).each_with_object({}) do |(type, parents), found|
      column = type == "Investor" ? :investor_name : :portfolio_company_name
      books.data.visible(type.constantize).unscope(:order).where(id: parents.map(&:last)).pluck(:id, column).each { |id, name| found[[type, id]] = name }
    end
  end

  def row(company, value, cost, whole)
    { portfolio_company: company, **columns(value, cost), share_of_value_held_percent: (percent(value, whole) if whole.positive?), note: nil, row_type: nil }
  end

  def total_row(found, whole)
    { portfolio_company: "All together: #{found.size}", **columns(whole, found.values.sum(&:last)), share_of_value_held_percent: nil,
      note: "Read from #{read[:names].join(' and ')}. Companies sold in full are left out#{'. This is the investor\'s share, not the fund\'s holding' unless books.whole?}#{". #{PARTIAL}" if @hidden}", row_type: OTHERS }
  end

  def columns(value, cost)
    { fund: books.fund.name, account_of: books.who, accounts_to: books.as_of, held_at_cost: books.amount(cost), held_at_value: books.amount(value), value_less_cost: books.amount(value - cost),
      above_or_below_cost: { 1 => "above cost", 0 => "at cost", -1 => "below cost" }[(value - cost).round <=> 0] }
  end

  def percent(part, whole) = (part * 100 / whole).round(1).to_f
end
