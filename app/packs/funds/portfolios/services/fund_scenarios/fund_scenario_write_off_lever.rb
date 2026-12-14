# Write-off: take a holding's FMV to zero.
class FundScenarioWriteOffLever < FundScenarioLever
  def apply(state)
    hs = holdings(state)
    shift_fmv(state, hs, hs.map { |h| -h.fmv_cents })
  end

  def summary
    "Holding to zero"
  end
end
