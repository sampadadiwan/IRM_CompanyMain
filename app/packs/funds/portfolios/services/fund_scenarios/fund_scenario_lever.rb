# Base class for scenario levers. Amounts entered by users are MAJOR units of the fund currency;
# the ledger works in cents.
class FundScenarioLever
  attr_reader :assumption

  def initialize(assumption)
    @assumption = assumption
  end

  def apply(_state)
    raise NotImplementedError
  end

  def summary
    assumption.kind_label
  end

  def validate; end

  # The date the lever's effect lands; distribute overrides (per-exit pay dates)
  def horizon_dates(_exit_dates)
    [assumption.effective_date]
  end

  protected

  def date
    assumption.effective_date
  end

  def dec(key, default = nil)
    assumption.decimal_param(key) || default
  end

  def errors
    assumption.errors
  end

  def currency
    assumption.fund&.currency || "INR"
  end

  def money(major)
    Money.from_amount(major.to_d, currency).format(no_cents_if_whole: true)
  rescue StandardError
    "#{currency} #{major}"
  end

  def pct_text(value)
    v = value.to_d
    sign = if v.positive? then "+"
           elsif v.negative? then "−"
           else ""
           end
    "#{sign}#{v.abs.to_s('F').sub(/\.0+\z/, '')}%"
  end

  def plain_pct(value)
    "#{value.to_d.to_s('F').sub(/\.0+\z/, '')}%"
  end

  def company_id
    assumption.portfolio_company_id
  end

  def holdings(state)
    hs = state.holdings_for(company_id, assumption.investment_instrument_id)
    state.warnings << "#{assumption.kind_label} #{assumption.target_label}: the fund holds nothing to apply it to on #{I18n.l(state.baseline.as_of)}" if hs.empty?
    hs
  end

  # Change FMV of the given holdings by delta_per_holding (array, cents), tracking fund and company totals
  def shift_fmv(state, hs, deltas)
    total = 0.0
    hs.zip(deltas).each do |h, d|
      h.fmv_cents += d
      total += d
    end
    state.fmv_delta += total
    state.touch_company(company_id, date).fmv_delta += total
    total
  end
end
