# Distribute: pay a share of the proceeds from exits listed ABOVE this assumption out to LPs,
# each payment `lag_days` after its exit (and not before this assumption's date). Moves DPI.
class FundScenarioDistributeLever < FundScenarioLever
  def pct
    dec(:pct_of_proceeds, 100).to_f
  end

  def lag
    (assumption.param(:lag_days) || 0).to_i
  end

  def pay_date(exit_date)
    [exit_date + lag, date].max
  end

  def horizon_dates(exit_dates)
    exit_dates.map { |d| pay_date(d) }.presence || [date]
  end

  def apply(state)
    open = state.proceeds.select { |p| p.remaining.positive? }
    if open.empty?
      state.warnings << "Distribute: no exit proceeds above it to pay out"
      return
    end

    open.each do |p|
      amount = [p.cents * pct / 100, p.remaining].min
      p.remaining -= amount
      state.cash_delta -= amount
      state.dist_delta += amount
      state.lp_flows << FundScenarioFlow.new(date: pay_date(p.date), amount:, label: "Distribution of exit proceeds", source: :scenario)
    end
  end

  def summary
    when_text = lag.positive? ? "#{lag} days after each exit" : "on each exit date"
    "Pay out #{plain_pct(dec(:pct_of_proceeds, 100))} of exit proceeds, #{when_text}"
  end

  def validate
    p = dec(:pct_of_proceeds, 100)
    errors.add(:base, "Share of proceeds must be above 0% and at most 100%") unless p.positive? && p <= 100
    errors.add(:base, "Days after exit can't be negative") if lag.negative?
  end
end
