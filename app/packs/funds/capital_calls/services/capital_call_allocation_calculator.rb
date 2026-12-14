# Spread, cap and round — pure arithmetic over CapitalCallAllocationInputs rows, no queries.
#
# design.md card ④ (D5, D8, D11, D13). Worked examples H1–H8, E1–E4, E8–E10 — business-rules.md §1–2.
#
#   1. target = every base share in the call, excluded investors included (D8)
#   2. excluded shares: spread over participants pro rata to base (cover on), else shortfall (H1, H2)
#   3. passes: cut anyone above their room; spread the cuts over those still with room (cover on),
#      else shortfall (H5–H8); a capped row never receives again, so passes ≤ rows
#   4. round adjusted rows to whole cents; with cover on, the residual goes to the participant with the
#      largest base that still has room (E2)
class CapitalCallAllocationCalculator
  ZERO = BigDecimal(0)

  def self.call(rows, cover:, cap:)
    new(rows, cover:, cap:).call
  end

  def initialize(rows, cover:, cap:)
    @rows = rows
    @cover = cover
    @cap = cap
    @shortfall = { excluded: ZERO, capped: ZERO, no_room: ZERO }
    @capped_names_by_pass = []
  end

  def call
    @rows.each do |r|
      r.final_cents = r.excluded? ? ZERO : r.base_cents
      r.excluded_share_cents = ZERO
      r.cap_cut_cents = ZERO
      r.capped_share_cents = []
      r.rounding_cents = ZERO
      r.capped = false
    end
    target = @rows.sum(ZERO, &:base_cents)

    spread_excluded
    passes = @cap ? cap_and_spread : 0
    @rows.each { |r| r.capped_share_cents.fill(ZERO, r.capped_share_cents.size...@capped_names_by_pass.size) }
    round_adjusted(target)

    CapitalCallAllocationPlan.new(rows: @rows, passes:, target_cents: target, shortfall: @shortfall,
                                  capped_names_by_pass: @capped_names_by_pass)
  end

  private

  def participants = @rows.reject(&:excluded?)

  # Rows that may receive a spread: in the call, not capped, with a base share (E14: no base, no spread)
  def eligible = participants.select { |r| !r.capped? && r.base_cents.positive? }

  def spread_excluded
    amount = @rows.select(&:excluded?).sum(ZERO, &:base_cents)
    return unless amount.positive?

    # H1, H4 — cover off: the excluded share is simply not called
    return @shortfall[:excluded] += amount unless @cover

    # H2, H3, E1, E6 — one factor across the whole call, so ratios between closes are kept
    targets = eligible
    return @shortfall[:no_room] += amount if targets.empty?

    spread(amount, targets) do |r, share|
      r.excluded_share_cents += share
      r.final_cents += share
    end
  end

  def cap_and_spread
    passes = 0
    loop do
      # E8 — exactly at room is not over
      over = participants.select { |r| r.final_cents > r.room_cents }
      break if over.empty? || passes > @rows.size

      passes += 1
      cut = ZERO
      over.each do |r|
        # Cut to whole cents of room, so the breakdown's lines add up exactly to what is called
        limit = r.room_cents.floor.to_d
        r.cap_cut_cents += r.final_cents - limit
        cut += r.final_cents - limit
        r.final_cents = limit
        r.capped = true
      end

      # H6, H8 — cover off: the cut is reported, nothing moves, so no further pass can be needed
      unless @cover
        @shortfall[:capped] += cut
        break
      end

      # E10 — nobody has room left
      targets = eligible
      if targets.empty?
        @shortfall[:no_room] += cut
        break
      end

      # H5, H7, E9 — spread the cuts; one pass index per spread
      @capped_names_by_pass << over.map(&:investor_name)
      index = @capped_names_by_pass.size - 1
      spread(cut, targets) do |r, share|
        r.capped_share_cents[index] = (r.capped_share_cents[index] || ZERO) + share
        r.final_cents += share
      end
    end
    passes
  end

  # Pro rata to base share
  def spread(amount, targets)
    total = targets.sum(ZERO, &:base_cents)
    targets.each { |r| yield r, amount * r.base_cents / total }
  end

  # D13 — adjusted rows to whole cents (capped rows down, so never above room); unadjusted rows keep
  # today's exact figure. Folio amounts follow: a capped row's is its folio room exactly.
  def round_adjusted(target)
    @rows.each do |r|
      next r.final_folio_cents = (r.excluded? ? ZERO : r.base_folio_cents) unless r.adjusted?

      r.final_cents = (r.capped? ? r.final_cents.floor : r.final_cents.round(0, :half_up)).to_d
    end

    distribute_residual(target) if @cover

    @rows.each do |r|
      next unless r.adjusted?

      r.final_folio_cents = if r.capped? && r.final_cents == r.room_cents.floor
                              r.room_folio_cents.floor.to_d
                            else
                              (r.final_cents / r.to_fund_rate).round(0, :half_up).to_d
                            end
    end
  end

  # E2 — the total equals the target exactly: the paise left over go to the largest base with room
  def distribute_residual(target)
    return unless @rows.any?(&:adjusted?)

    residual = target - @shortfall.values.sum(ZERO) - participants.sum(ZERO, &:final_cents)
    return if residual.zero?

    taker = eligible.select { |r| r.final_cents + residual <= r.room_cents }
                    .min_by { |r| [-r.base_cents, r.commitment_id] }
    if taker
      taker.rounding_cents += residual
      taker.final_cents += residual
    else
      @shortfall[:no_room] += residual
    end
  end
end
