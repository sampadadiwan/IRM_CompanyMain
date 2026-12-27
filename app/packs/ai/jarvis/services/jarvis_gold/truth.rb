# frozen_string_literal: true

module JarvisGold
  # Right answers worked out from the records on the day of the run, for figures that move with the date (evaluation framework § 4, `truth`).
  #
  # An item names the method and the fund, and the figure its facts hold today:
  #
  #   truth:
  #     calls.called Fund I: "172.83"
  #
  # The name is looked up in METHODS: a question file can never run code. Every method reads the tables itself and never Jarvis's own lookups, or a
  # mistake in a lookup would mark itself right. Nothing is written. Amounts come back in crore with two decimals, shares in percent with one, as
  # the items write them.
  class Truth
    class Unknown < StandardError; end

    CRORE = 1_000_000_000.to_d # cents in a crore
    # Approved calls only: a call nobody approved is not called (owner, December 27, 2026)
    METHODS = {
      "calls.called" => ->(t) { t.crore(t.called) },
      "calls.called_percent" => ->(t) { t.percent(t.called, t.committed) },
      "calls.to_call" => ->(t) { t.crore(t.committed - t.called) },
      "calls.not_approved" => ->(t) { t.crore(t.calls(approved: [false, nil])) },
      "calls.received" => ->(t) { t.crore(t.received) },
      "calls.committed" => ->(t) { t.crore(t.committed) },
      "distributions.paid" => ->(t) { t.crore(t.paid_out) },
      "distributions.waiting" => ->(t) { t.crore(t.paid_out(completed: [false, nil], capital_distributions: { approved: true })) },
      "performance.still_out" => ->(t) { t.crore(t.received - t.paid_out) },
      "holdings.invested" => ->(t) { t.crore(t.invested) },
      "holdings.invested_percent" => ->(t) { t.percent(t.invested, t.called) },
      "holdings.worth" => ->(t) { t.crore(t.worth) }
    }.freeze

    # @param key [String] "calls.called Fund I"
    # @param entity [Entity] a demo firm
    # @return [String] "172.83"
    # @raise [Unknown] no such method, or the firm has no such fund
    def self.call(key, entity:)
      name, fund = key.to_s.split(" ", 2)
      method = METHODS[name] or raise Unknown, "no method #{name} (known: #{METHODS.keys.join(', ')})"
      method.call(new(entity, fund))
    end

    def initialize(entity, fund)
      # Demo funds carry the firm's name before their own: "Demo Capital 1 Fund I". "Fund I" must not find "Fund II"
      @fund = Fund.where(entity_id: entity.id).order(:id).find { |row| row.name.match?(/(?:\A|\s)#{Regexp.escape(fund.to_s)}\z/i) }
      raise Unknown, "#{entity.name} has no fund #{fund}" if @fund.nil?
    end

    def crore(cents) = format("%.2f", cents.to_d / CRORE)
    def percent(part, whole) = whole.zero? ? "0.0" : format("%.1f", part.to_d * 100 / whole)

    def called = @called ||= calls(approved: true)
    def calls(where) = CapitalRemittance.where(fund_id: @fund.id).joins(:capital_call).where(capital_calls: where).sum(:call_amount_cents)
    def committed = @committed ||= CapitalCommitment.where(fund_id: @fund.id).sum(:committed_amount_cents)
    def received = CapitalRemittance.where(fund_id: @fund.id, verified: true).sum(:collected_amount_cents)
    def paid_out(where = { completed: true }) = CapitalDistributionPayment.where(fund_id: @fund.id).joins(:capital_distribution).where(where).sum(:gross_payable_cents)

    # A note that became shares was bought once: the shares it turned into are not money put in again
    def invested
      buys = PortfolioInvestment.where(fund_id: @fund.id).buys
      buys.sum(:amount_cents) - buys.where(id: StockConversion.where(fund_id: @fund.id).select(:to_portfolio_investment_id)).sum(:amount_cents)
    end

    def worth = AggregatePortfolioInvestment.where(fund_id: @fund.id).sum(:fmv_cents)
  end
end
