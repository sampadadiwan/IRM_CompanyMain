# Fills redemption requests up to the gate. Pure function: everything it needs comes in as inputs.
# Works in value (paise) so a request made as an amount is filled to the exact rupee:
#   investor cap — each investor's fill is first capped at their remaining % of holding for the period
#   pool         — gate value still available this period, per gate level (fund, or each class);
#                  nil means no gate
#   FIFO         — fill in queue order until the pool is used up
#   pro-rata     — fill every request by the same fraction: min(1, pool ÷ requested value)
# Units: a request made in units is filled in units truncated to 4 decimals; one made as an amount
# gets amount ÷ NAV per unit to 8 decimals (fund_units precision), so A ₹3 Cr + B ₹2.11 Cr at
# ₹10,220 cancel exactly 5,000 units between them.
# Worked examples H19, H20, E27, E28, E29, E30 — openspec/changes/open-ended-funds/design.md#worked-examples
class GateAllocator
  # amount_cents is set only for requests made as an amount
  Request = Data.define(:order_id, :investor_id, :unit_type, :units, :nav_per_unit_cents, :amount_cents) do
    def requested_value
      amount_cents&.to_d || (units.to_d * nav_per_unit_cents.to_d).round(2)
    end
  end
  Fill = Data.define(:order_id, :filled_units, :carried_units, :value_cents)

  # requests: [Request] in queue order
  # pools: { pool_key => BigDecimal cents or nil }; pool_key is "fund" or the unit type (class level)
  # level: "fund" | "class"; method: "fifo" | "pro_rata"
  # investor_caps: { [investor_id, unit_type] => units still allowed this period } (absent = uncapped)
  # trace: EV-G1 — optional Hash the allocator fills with one entry per order id (queue rank, pool, cap,
  #        pool-before / ratio, filled value, what limited it). The return value is unchanged, so
  #        Fill and EvergreenGateForecast are untouched; DealingPricer stores the trace at Confirm.
  def self.allocate(requests:, pools:, level:, method:, investor_caps: {}, trace: nil)
    capped = apply_investor_caps(requests, investor_caps, trace:)
    capped.group_by { |r, _| level == "class" ? r.unit_type : "fund" }.flat_map do |key, group|
      allocate_pool(group, pools[key], method, trace:, pool_key: key)
    end
  end

  # Trim each request's value to what its investor may still redeem this period, in queue order
  def self.apply_investor_caps(requests, caps, trace: nil)
    remaining = caps.transform_values(&:to_d)
    requests.map do |r|
      cap_key = [r.investor_id, r.unit_type]
      value = r.requested_value
      cap = nil
      if remaining.key?(cap_key)
        # EV-G1 (B3 review HIGH): clamp with a BigDecimal — an Integer 0 made `.to_s("F")` raise TypeError below
        allowed_units = [remaining[cap_key], 0.to_d].max
        allowed_value = (allowed_units * r.nav_per_unit_cents.to_d).round(2)
        value = [value, allowed_value].min
        remaining[cap_key] = allowed_units - (value / r.nav_per_unit_cents.to_d)
        # EV-G1: what the investor's cap allowed this order, and what was left after it
        cap = { allowed_units: allowed_units.to_s("F"), allowed_value_cents: allowed_value.to_s("F"), value_after_cap_cents: value.to_s("F") }
      end
      trace[r.order_id] = { requested_value_cents: r.requested_value.to_s("F"), cap: } if trace
      [r, value]
    end
  end

  def self.allocate_pool(group, pool_cents, method, trace: nil, pool_key: nil)
    # No gate: everything the investor cap allows is filled
    if pool_cents.nil?
      return group.each_with_index.map do |(r, value), i|
        note_trace(trace, r, value, value, rank: i + 1, size: group.size, pool_key:, method:)
        fill(r, value)
      end
    end

    pool = [pool_cents.to_d, 0.to_d].max # BigDecimal clamp: a negative pool is shown as 0, never negative
    if method == "pro_rata"
      requested = group.sum { |_, value| value }
      ratio = requested.zero? ? 0.to_d : [pool / requested, 1.to_d].min
      group.each_with_index.map do |(r, value), i|
        filled = (value * ratio).round(2)
        note_trace(trace, r, value, filled, rank: i + 1, size: group.size, pool_key:, method:, pool:, ratio:, group_requested: requested)
        fill(r, filled)
      end
    else
      group.each_with_index.map do |(r, value), i|
        pool_before = pool
        filled = [pool, value].min
        pool -= filled
        note_trace(trace, r, value, filled, rank: i + 1, size: group.size, pool_key:, method:, pool:, pool_before:)
        fill(r, filled)
      end
    end
  end

  # EV-G1: record one order's gate working. value = after the investor cap; filled = what the pool let out
  # (before the unit rounding in .fill). limited_by names the rule that cut the request last.
  def self.note_trace(trace, request, value, filled, rank:, size:, pool_key:, method:, pool: nil, pool_before: nil, ratio: nil, group_requested: nil)
    return unless trace

    entry = trace[request.order_id] ||= {}
    capped_cut = value < request.requested_value
    pool_cut = filled < value
    entry.merge!(queue_rank: rank, queue_size: size, pool_key:, method:, gated: !pool.nil?,
                 pool_cents: pool&.to_d&.to_s("F"), pool_before_cents: pool_before&.to_s("F"),
                 ratio: ratio&.to_d&.to_s("F"), group_requested_cents: group_requested&.to_s("F"),
                 # B3 review: both the investor cap and the gate cut it -> "investor_cap_then_pool"
                 limited_by: if pool_cut
                               capped_cut ? "investor_cap_then_pool" : "pool"
                             else
                               (capped_cut ? "investor_cap" : "none")
                             end)
  end

  def self.fill(request, filled_value)
    nav = request.nav_per_unit_cents.to_d
    total_units = request.amount_cents ? (request.amount_cents.to_d / nav).round(8) : request.units.to_d
    if filled_value >= request.requested_value
      units = total_units
      value = request.requested_value
    elsif request.amount_cents
      units = (filled_value / nav).round(8)
      value = filled_value
    else
      units = (filled_value / nav).floor(4)
      value = (units * nav).round(2)
    end
    Fill.new(order_id: request.order_id, filled_units: units, carried_units: total_units - units, value_cents: value)
  end
end
