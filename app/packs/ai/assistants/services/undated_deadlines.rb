# frozen_string_literal: true

# A fund's deadlines when no date is asked for (list_fund_deadlines): everything still overdue, however old, and the usual window around today.
# "How many deadlines have we missed" was answered two of five, as only the last 30 days were read (Dec 27, 2026).
#
# A promise that repeats is given once while it is overdue, on the first date it was missed, with how many of its dates have passed: a monthly
# report missed since January is one thing to put right, not twelve.
class UndatedDeadlines
  # Where the search for what is overdue begins
  OLDEST = Date.new(2000, 1, 1)
  # A past call or distribution is never "overdue" here, and there can be years of them
  CAN_BE_LATE = %w[side_letters compliance].freeze

  # @param fund_ids [Array<Integer>, nil]
  # @param sources [Array<String>] of FundDeadlines::SOURCES
  def initialize(user, fund_ids:, sources:)
    @user = user
    @fund_ids = fund_ids
    @sources = sources
  end

  # @return [Array<FundDeadlines::Deadline>] the soonest first, each overdue promise once
  def between(from, to)
    all = long_overdue(from - 1) + FundDeadlines.new(@user, fund_ids: @fund_ids, sources: @sources).between(from, to)
    @full = self.class.full_kinds(all)
    late, others = all.partition { |deadline| deadline.overdue? && deadline.kind == :obligation }
    promises = late.group_by { |deadline| deadline.record.id }.values
    @missed = promises.to_h { |dates| [dates.first.key, dates.size] }
    (promises.map(&:first) + others).sort_by { |deadline| [deadline.date, deadline.title] }
  end

  # @return [Integer, nil] how many dates of an overdue promise have passed
  def missed(deadline) = @missed[deadline.key]

  # @return [Array<Symbol>] the kinds of which FundDeadlines may hold more than it read
  attr_reader :full

  # FundDeadlines reads at most LIMIT records of each kind, the earliest first
  def self.full_kinds(deadlines)
    deadlines.group_by(&:kind).select { |_kind, rows| rows.map { |row| row.record.id }.uniq.size >= FundDeadlines::LIMIT }.keys
  end

  private

  def long_overdue(to)
    late = @sources & CAN_BE_LATE
    late.empty? ? [] : FundDeadlines.new(@user, fund_ids: @fund_ids, sources: late).between(OLDEST, to).select(&:overdue?)
  end
end
