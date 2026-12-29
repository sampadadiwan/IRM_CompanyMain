# frozen_string_literal: true

# The one rule for turning a stored KPI value back into the unit its company reports it in.
#
# The database never holds the reported figure itself. The upload (KpiValueNormalizer) changes it first:
#   money       11.3 on a mapping set to millions  → stored 11,300,000 (multiplied by the denomination)
#   percentage  42%                                → stored 0.42       (divided by 100; the KPI screens show value * 100)
#   numeric     120                                → stored 120
#
# How each way of entering a KPI meets this (decided Dec 21, 2026):
#   workbook upload  KpiWorkbookReader multiplies by the mapping's denomination, as above
#   the KPI form     nothing is multiplied: users enter the ACTUAL value (11300000, not 11.3; 0.42, not 42)
#   ImportKpi        the row-by-row import is defunct; it does not multiply either
#
# The unit is not stored on the KPI, only on its mapping. Changing a mapping's denomination does not change the KPIs already stored, so
# figures uploaded before the denomination was set stay unmultiplied and will read far too small: upload the workbook again.
#
# So the stored value must never be written beside its denomination or a "%" sign as it is: 11,300,000 "millions" reads as 11 trillion.
# Anything that says a KPI with its unit (Jarvis, the MCP tools, the scoring prompt, report drafts) goes through here.
module KpiUnit
  # 1% is stored as 0.01. A decimal, not a float, so 0.07 / 0.01 is exactly 7
  PERCENT = BigDecimal("0.01")

  module_function

  # How much of the stored value makes one reported unit: 1,000,000 for millions, 0.01 for a percentage, 1 when there is nothing to undo
  def scale(mapping)
    return 1 if mapping.nil?
    return PERCENT if mapping.data_type == "percentage"

    # The same table the upload multiplied by, so the two can never drift apart
    KpiWorkbookReader::DENOMINATION_MULTIPLIERS.fetch(mapping.denomination.to_s, 1)
  end

  # 11,319,106 under millions → 11.319106; 0.42 on a percentage KPI → 42
  def reported(stored, mapping)
    factor = scale(mapping)
    stored.nil? || factor == 1 ? stored : stored.to_d / factor
  end

  # The word or sign that belongs beside a reported value: "millions", "%", or nil
  def label(mapping)
    return nil if mapping.nil?

    mapping.data_type == "percentage" ? "%" : mapping.denomination.presence
  end

  # The reported value as short text, "11.32": two decimals, or four below 1 so that a small figure does not read as zero
  def text(stored, mapping)
    value = reported(stored, mapping)&.to_d
    value&.round(value.abs < 1 ? 4 : 2)&.to_s("F")&.delete_suffix(".0")
  end
end
