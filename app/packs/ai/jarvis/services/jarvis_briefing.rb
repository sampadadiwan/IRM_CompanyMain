# frozen_string_literal: true

# "What changed since I last looked?" (design D17): what is new in the user's firm since their previous Jarvis session, counted
# and named only through their own Pundit scopes. Seven kinds, each a count and the five newest names; a bounded number of
# queries however much changed.
#
# @see openspec/changes/add-jarvis-console/lld.md (Queries)
class JarvisBriefing
  MIN_WINDOW = 24.hours
  DEFAULT_MAX = 7.days
  EXPLICIT_MAX = 31.days
  NEWEST = 5
  UNREADABLE = "since must be a past date (YYYY-MM-DD)"

  # @param user [User]
  # @param since [String, nil] a day, YYYY-MM-DD
  # @param previous_session_at [Time, nil] when the user's previous Jarvis session started
  # @return [Hash] { since: Time, clamped: nil|"7 days"|"31 days"|"24 h", kinds: [{ kind:, count:, total:, names: }] }
  # @raise [ArgumentError] a future or unreadable date
  def self.call(user:, since: nil, previous_session_at: nil)
    new(user, since, previous_session_at).call
  end

  def initialize(user, since, previous_session_at)
    @user = user
    @now = Time.current
    @since, @clamped = window(since, previous_session_at)
  end

  def call
    { since: @since, clamped: @clamped, kinds: [capital_calls, payments, kycs, documents, investments, valuations, kpi_reports] }
  end

  private

  def window(since, previous)
    return explicit(since) if since.present?

    start = previous || (@now - MIN_WINDOW)
    return [@now - MIN_WINDOW, nil] if start > @now - MIN_WINDOW
    return [@now - DEFAULT_MAX, "7 days"] if start < @now - DEFAULT_MAX

    [start, nil]
  end

  def explicit(text)
    raise ArgumentError, UNREADABLE unless text.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)

    day = Date.iso8601(text.to_s)
    raise ArgumentError, UNREADABLE if day > Time.zone.today

    start = day.in_time_zone.beginning_of_day
    start < @now - EXPLICIT_MAX ? [@now - EXPLICIT_MAX, "31 days"] : [start, nil]
  rescue Date::Error
    raise ArgumentError, UNREADABLE
  end

  def capital_calls
    newest("new capital calls", Pundit.policy_scope!(@user, CapitalCall).where(created_at: @since..), :created_at, :name)
  end

  # The payment's own date, not when it was keyed in: a payment dated the day the window starts counts.
  # E182 — a payment is in its FUND's currency, so the total is one per currency (one grouped query), never a mixed sum in the firm's
  # currency. `amounts` carries each [major-unit amount, currency] so the lookup can say them aloud.
  def payments
    scope = Pundit.policy_scope!(@user, CapitalRemittancePayment).where(payment_date: @since.to_date..)
    groups = scope.joins(:fund).group("funds.currency").order("funds.currency")
                  .pluck(Arel.sql("funds.currency"), Arel.sql("COUNT(*)"), Arel.sql("SUM(capital_remittance_payments.amount_cents)"))
    totals = groups.map { |currency, _count, cents| [currency.presence || "INR", cents] }
    text = totals.map { |currency, cents| ApplicationController.helpers.money_to_currency(Money.new(cents, currency), {}) }.join(" and ").presence
    amounts = totals.map { |currency, cents| [BigDecimal(cents.to_s) / 100, currency] }
    { kind: "payments received", count: groups.sum { |_currency, count, _cents| count }, total: text, amounts:, names: [] }
  end

  def kycs
    newest("KYCs changed", Pundit.policy_scope!(@user, InvestorKyc).where(updated_at: @since..), :updated_at, :full_name)
  end

  def documents
    newest("documents added", Pundit.policy_scope!(@user, Document).where(created_at: @since..), :created_at, :name)
  end

  # Dec 21, 2026: "what changed in the portfolio this week" was answered with calls and KYCs only
  def investments
    newest("investments bought or sold", Pundit.policy_scope!(@user, PortfolioInvestment).where(created_at: @since..), :created_at, :portfolio_company_name)
  end

  # A purchase records its own price as a valuation (source cost): that is the investment above, not a new mark
  def valuations
    newest("valuations recorded", Pundit.policy_scope!(@user, Valuation).where(created_at: @since..).where.not(source: "cost"), :created_at, :name)
  end

  # What the companies sent in. Named by company: a report's own name is a date
  def kpi_reports
    scope = Pundit.policy_scope!(@user, KpiReport).actuals.where(submitted_at: @since..).joins(:portfolio_company)
    newest("KPI reports sent in by companies", scope, :submitted_at, "investors.investor_name")
  end

  def newest(kind, scope, order_column, name_column)
    names = scope.order(order_column => :desc).limit(NEWEST).pluck(name_column)
    { kind:, count: scope.count, total: nil, names: names.map(&:to_s) }
  end
end
