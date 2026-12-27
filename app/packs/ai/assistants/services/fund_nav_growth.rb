# frozen_string_literal: true

# How much of an open-ended fund's growth is return and how much is new money (list_fund_navs).
#
# A class grows for two reasons: units were issued, or its price rose. Growth less money in, plus money out, is the return. Units dated up to
# a price's day are in that price's units (FundNavBuilder), so what counts is everything dated after the earlier price and up to the later.
# Units that only changed hands (a transfer) are neither. Two or three reads, whatever the number of prices.
class FundNavGrowth
  Price = Struct.new(:unit_type, :on, :nav, :per_unit)

  # @param navs [ActiveRecord::Relation<FundNav>] what the user may see of this fund
  def initialize(fund, navs, window)
    @fund = fund
    @navs = navs.approved.unscope(:order)
    @window = window
  end

  # Since the approved price before it. Empty for the first price of a class
  # @return [Hash] { units_issued:, units_redeemed:, growth:, growth_from_return:, since: }
  def since_last(nav)
    before = prices.fetch(nav.unit_type, []).rfind { |price| price.on < nav.nav_date }
    return {} unless before

    { since: before.on, **amounts([[before, Price.new(nav.unit_type, nav.nav_date, nav.nav_cents, nav.nav_per_unit_cents)]]) }
  end

  # The whole window: a row for each class, then all of them together
  # @return [Array<Hash>]
  def over_window(unit_type: nil)
    pairs = prices.slice(*(unit_type ? [unit_type] : prices.keys)).values.filter_map { |list| [list.first, list.last] if list.size > 1 }
    rows = pairs.sort_by { |first, _| first.unit_type }.map { |first, last| { unit_type: first.unit_type, **dates([[first, last]]), **amounts([[first, last]]), price_change_percent: change(first, last) } }
    rows.size > 1 ? [*rows, { unit_type: "all classes", **dates(pairs), **amounts(pairs) }] : rows
  end

  private

  # The prices in the window, and the last one before it for each class
  def prices
    @prices ||= begin
      earlier = @navs.where(nav_date: ..@window.first).group(:unit_type).maximum(:nav_date)
      from = [*earlier.values, @window.first].min
      list = @navs.where(nav_date: from..@window.last).order(:nav_date).pluck(:unit_type, :nav_date, :nav_cents, :nav_per_unit_cents).map { |values| Price.new(*values) }
      list.select { |price| price.on >= (earlier[price.unit_type] || @window.first) }.group_by(&:unit_type)
    end
  end

  # [class, day, cents] of the units issued (plus) and redeemed (minus)
  def units
    @units ||= FundUnit.where(fund_id: @fund.id, issue_date: prices.values.flatten.map(&:on).min..@window.last, transfer: [nil, ""]).unscope(:order)
                       .group(:unit_type, :issue_date, Arel.sql("quantity < 0")).sum(:amount_cents).map { |(type, on, _), cents| [type, on.to_date, cents.to_d] }
  end

  def amounts(pairs)
    moved = pairs.flat_map { |first, last| units.select { |type, on, _| type == first.unit_type && on > first.on && on <= last.on } }.map(&:last)
    issued = moved.select(&:positive?).sum
    redeemed = -moved.select(&:negative?).sum
    growth = pairs.sum { |first, last| last.nav.to_d - first.nav.to_d }
    { units_issued: money(issued), units_redeemed: money(redeemed), growth: money(growth), growth_from_return: money(growth - issued + redeemed) }
  end

  def dates(pairs)
    { from: pairs.map { |first, _| first.on }.min, to: pairs.map { |_, last| last.on }.max,
      nav_at_start: money(pairs.sum { |first, _| first.nav.to_d }), nav_at_end: money(pairs.sum { |_, last| last.nav.to_d }) }
  end

  def change(first, last)
    (((last.per_unit.to_d / first.per_unit) - 1) * 100).to_f.round(2) if first.per_unit.to_d.positive? && last.per_unit
  end

  def money(cents)
    formatted = Money.new(cents.to_d.round.abs, @fund.currency).format
    cents.to_d.round.negative? ? "-#{formatted}" : formatted
  end
end
