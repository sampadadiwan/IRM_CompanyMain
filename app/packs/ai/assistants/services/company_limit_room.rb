# frozen_string_literal: true

# How much more can a fund put into each company before a one-company limit, and what would a purchase of a given size do? (check_company_room)
#
# The nightly result keeps only the five largest companies. Here every company is worked out now, with the run's own measures (ComplianceMeasureQuery), so
# the figure is the one the next run will test. Nothing is stored.
#
# What the limit counts is not always the money still in a company, and both are given (Demo Capital 1, Fund I, December 2026):
#   CareFirst    counted 21.86 crore, still held 18.86: a 3.00 crore note and the shares it became are two purchases
#   SwiftRoute   counted 14.60 crore, still held nothing: a sale never takes a purchase off
class CompanyLimitRoom
  MAX_COMPANIES = 60

  # One limit on one company: its rule, how much of the fund it allows, and the cost each company counts for
  Limit = Struct.new(:pack, :check, :value, :base, :costs, :base_label, keyword_init: true) do
    def share_of(cost) = ComplianceFormat.pct_value(cost / base)
    def passes?(cost) = ComplianceCheckEvaluator.passes?(share_of(cost), value, ComplianceCheckEvaluator.compare_direction(check))
    def room(cost) = (value / 100 * base) - cost
    def text = "#{ComplianceFormat.limit(value, 'pct')}, #{ComplianceFunds.kind_of_rule(pack.compliance_pack)}"
  end

  # @param company [String, nil] part of a company's name; without it, every company the limit counts
  # @param extra_amount [Numeric, String, nil] a purchase to try, in the fund's currency
  def initialize(user:, fund_id:, company: nil, extra_amount: nil)
    @funds = ComplianceFunds.new(user, fund_id)
    @user = user
    @company = company.to_s.squish.presence
    @extra = extra_amount.presence&.to_d
  end

  def call
    return { error: @funds.error } if @funds.error
    return { error: "extra_amount must be more than 0, in the fund's own currency and in full: 10 crore is 100000000." } if @extra && !@extra.positive?

    @fund = @funds.list.first
    limits, missing = read_limits
    return { fund: @fund.name, message: @funds.packs.empty? ? "No rules are attached to this fund, so nothing is checked." : "No limit on one company could be worked out for this fund.", could_not_work_out: missing.presence }.compact if limits.empty?

    companies = chosen(limits)
    return companies if companies.is_a?(Hash)

    { fund: @fund.name, worked_out_on: Time.zone.today, last_run_on: ComplianceRun.last_success_for(@fund)&.run_date, limits: limits.map { |limit| limit_row(limit) }, could_not_work_out: missing.presence,
      companies: companies.first(MAX_COMPANIES).map { |id, name| company_row(id, name, limits) }, more_companies: (companies.size - MAX_COMPANIES if companies.size > MAX_COMPANIES),
      a_company_not_held_yet: (new_company(limits) unless @company),
      reminder: "Worked out now with the rule of the nightly run. It shows what the check would say, not whether a purchase may go ahead.", view_link: "/funds/#{@fund.id}" }.compact
  end

  private

  # Every check of the form: cost of each company ÷ something of the fund, at most a percentage
  def read_limits
    missing = []
    found = @funds.packs.flat_map do |pack|
      version = pack.compliance_pack_version
      next [] unless version

      context = ComplianceMeasureQuery.context(fund: @fund, as_of: Time.zone.today, setup: @funds.setup, version:)
      ComplianceFunds.applying(version.checks, pack.classification).select { |check| one_company?(version, check) && pack.disabled_check_keys.exclude?(check["key"]) }.filter_map do |check|
        read(pack, check, context, missing)
      end
    end
    [found.sort_by { |limit| limit.value * limit.base }, missing]
  end

  def one_company?(version, check)
    top, part, whole = check["figure"]
    return false unless check["kind"] == "limit" && check["figure"].is_a?(Array) && top == "/" && part.is_a?(String) && whole.present? && check.dig("limit", "value")

    measure = version.measures.detect { |row| row["key"] == part } || {}
    measure.values_at("source", "op", "group_by") == %w[portfolio_investments sum investee] && %w[lte lt].include?(ComplianceCheckEvaluator.compare_direction(check))
  end

  def read(pack, check, context, missing)
    query = ComplianceMeasureQuery.new(context)
    base = query.evaluate(check["figure"][2]).value
    return missing.push({ check: check["name"], missing: "a #{whole_name(context, check)} above zero" }) && nil unless base&.positive?

    Limit.new(pack:, check:, value: (pack.active_overrides[check["key"]]&.payload_hash&.dig("limit") || check.dig("limit", "value")).to_d, base:,
              costs: query.evaluate(check["figure"][1]).groups, base_label: whole_name(context, check))
  rescue ComplianceMeasureQuery::MissingInput => e
    missing << { check: check["name"], missing: "#{e.input_label}, which is entered in Compliance › Setup" }
    nil
  end

  def whole_name(context, check)
    key = check["figure"][2]
    (key.is_a?(String) && context.measure(key)&.dig("label")) || "total"
  end

  def limit_row(limit)
    { check: limit.check["name"], limit: limit.text, source: limit.check["citation"], measured_against: "#{limit.base_label}: #{money(limit.base)}" }.compact
  end

  # The companies asked about, the largest first
  def chosen(limits)
    names = Investor.where(id: limits.flat_map { |limit| limit.costs.keys }.uniq).pluck(:id, :investor_name).to_h
    cost = ->(id) { limits.map { |limit| limit.costs[id].to_d }.max }
    held = names.sort_by { |id, _name| -cost.call(id) }
    return held unless @company

    asked = held.select { |_id, name| name.downcase.include?(@company.downcase) }
    return asked if asked.any?

    # Not in this fund yet: a company the firm keeps, so there is a name to say
    others = Pundit.policy_scope(@user, Investor).where(category: "Portfolio Company").where("investor_name LIKE ?", "%#{Investor.sanitize_sql_like(@company)}%").unscope(:order).order(:investor_name).limit(6).pluck(:id, :investor_name)
    return others.to_h.to_a if others.any?

    { error: "No company with that name in this fund or on the firm's list. This fund's rules count: #{held.first(20).map(&:last).join(', ')}." }
  end

  def company_row(id, name, limits)
    counted = limits.first.costs[id].to_d
    held = still_held[id].to_d
    { company: name, counted_by_the_limit: money(counted), still_held_at_cost: (money(held) if held.round(2) != counted.round(2)), why_they_differ: (why(id) if held.round(2) != counted.round(2)),
      each_limit: limits.map { |limit| standing(limit, limit.costs[id].to_d, held) }, purchases: (purchases(id, limits.first) if @company) }.compact
  end

  def standing(limit, counted, held)
    row = { limit: limit.text, share: "#{limit.share_of(counted)}%", room: room_words(limit.room(counted)), inside: limit.passes?(counted) }
    return row unless @extra

    after = counted + @extra
    row[:after_the_purchase] = { share: "#{limit.share_of(after)}%", inside: limit.passes?(after), room: room_words(limit.room(after)) }
    # What the money still in the company would give: the difference is the rule's, not the fund's
    row[:after_the_purchase][:share_on_cost_still_held] = "#{limit.share_of(held + @extra)}%" if held.round(2) != counted.round(2)
    row
  end

  def new_company(limits)
    limits.map { |limit| { limit: limit.text, room: room_words(limit.room(0)), after_the_purchase: @extra && { share: "#{limit.share_of(@extra)}%", inside: limit.passes?(@extra) } }.compact }
  end

  # The cost of what the fund still holds, by company: what was sold, or turned into something else, is out
  def still_held
    @still_held ||= buys.unscope(:order).group(:portfolio_company_id).sum("net_amount_cents / 100.0")
  end

  def buys = PortfolioInvestment.where(entity_id: @fund.entity_id, fund_id: @fund.id).where("quantity > 0").where("investment_date IS NULL OR investment_date <= ?", Time.zone.today)

  def why(id)
    @sold ||= PortfolioInvestment.where(entity_id: @fund.entity_id, fund_id: @fund.id).where("quantity < 0").unscope(:order).distinct.pluck(:portfolio_company_id).to_set
    @converted ||= StockConversion.where(fund_id: @fund.id).joins(:from_portfolio_investment).unscope(:order).distinct.pluck("portfolio_investments.portfolio_company_id").to_set
    reasons = []
    reasons << "some or all of it was sold, and the limit does not take sales off" if @sold.include?(id)
    reasons << "a holding became shares, and the limit counts both the first purchase and the shares" if @converted.include?(id)
    reasons.join("; ").presence || "the limit counts every purchase ever made"
  end

  # Each purchase, with the share after it: "the second purchase took it from 11.43% to 14.54%". All against today's base
  def purchases(id, limit)
    total = 0.to_d
    rows = buys.where(portfolio_company_id: id).reorder(:investment_date, :id).pluck(:investment_date, :conversion_date, Arel.sql("amount_cents / 100.0")).map do |date, converted_on, amount|
      total += amount.to_d
      { date:, amount: money(amount), became_shares_on: converted_on, share_after_it: "#{limit.share_of(total)}%", inside: limit.passes?(total) }.compact
    end
    { limit: limit.text, measured_against: "today's #{limit.base_label.downcase}, not that of the day", rows: }
  end

  def money(value) = ComplianceFormat.amount_cr(value, @fund.currency.presence || "INR")
  def room_words(room) = room.negative? ? "#{money(-room)} over" : "#{money(room)} left"
end
