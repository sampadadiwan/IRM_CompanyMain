# Revalue: change a holding's FMV by a percentage, or set it from a price per share.
class FundScenarioRevalueLever < FundScenarioLever
  MODES = %w[percent price_per_share].freeze

  def mode
    assumption.param(:mode).presence || "percent"
  end

  def apply(state)
    hs = holdings(state)
    deltas = hs.map do |h|
      if mode == "price_per_share"
        (h.quantity * dec(:price_per_share).to_f * 100) - h.fmv_cents
      else
        h.fmv_cents * dec(:percent).to_f / 100
      end
    end
    shift_fmv(state, hs, deltas)
  end

  def summary
    mode == "price_per_share" ? "Value at #{money(dec(:price_per_share, 0))} per share" : "FMV #{pct_text(dec(:percent, 0))}"
  end

  def validate
    errors.add(:base, "Choose how to revalue") unless MODES.include?(mode)
    if mode == "price_per_share"
      errors.add(:base, "Enter a price per share above zero") unless dec(:price_per_share).to_f.positive?
    else
      pct = dec(:percent)
      errors.add(:base, "Enter a percentage change") if pct.nil?
      errors.add(:base, "A revaluation can't go below −100%; use Write-off instead") if pct && pct < -100
    end
  end
end
