# Expands [Array] to store a set of transactions which will be used to calculate the XIRR
# @note A Cashflow should consist of at least two transactions, one positive and one negative.
class XirrCashflow < Array
  PERIOD = 365.25
  FALLBACK = true

  attr_reader :raise_exception, :fallback, :iteration_limit, :options

  # @param args [Transaction]
  # @example Creating a Cashflow
  #   cf = Cashflow.new
  #   cf << Transaction.new( 1000, date: '2013-01-01'.to_date)
  #   cf << Transaction.new(-1234, date: '2013-03-31'.to_date)
  #   Or
  #   cf = Cashflow.new Transaction.new( 1000, date: '2013-01-01'.to_date), Transaction.new(-1234, date: '2013-03-31'.to_date)
  def initialize(flow: [], period: PERIOD, ** options)
    super() # Ensures the Array parent class initializes properly
    @period   = period
    @fallback = options[:fallback] || FALLBACK
    @options  = options
    self << flow
    flatten!
  end

  # FP-G10: the sum of every transaction's amount. This used to call itself (`sum(&:amount)`), so it overflowed the
  # stack; the unused `invalid?` / `valid?` / `invalid_message` called `inflow` / `outflows`, which nothing defines,
  # and are gone (no caller in app/ or lib/).
  # With a block it is Array#sum, as before. Review nit: the init value (`sum(0.0)`) is kept, as Array#sum takes it.
  # @return [Numeric]
  def sum(init = 0, &)
    return super if block_given?

    # FP-G10: add up the amounts, not the transactions themselves
    super(init, &:amount)
  end

  # Last investment date
  # @return [Time]
  def max_date
    @max_date ||= map(&:date).max
  end

  # First investment date
  # @return [Time]
  def min_date
    @min_date ||= map(&:date).min
  end

  def period
    @temporary_period || @period
  end

  # rubocop:disable-next Performance/CompareWithBlock
  def <<(arg)
    super
    sort! { |x, y| x.date <=> y.date }
    self
  end
end
