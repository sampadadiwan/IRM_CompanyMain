# frozen_string_literal: true

# Finds the open-ended fund an evergreen lookup is about (add-support-assistant-coverage, card ④): the fund
# must be one the user may open (McpRecordLookup — another firm's reads as not found, X12), and open-ended.
module McpEvergreenFund
  # @param user [User]
  # @param fund_id [Integer, String]
  # @return [Array(Fund, nil), Array(nil, String)] the fund, or why it cannot be used
  def evergreen_fund(user, fund_id)
    fund, message = McpRecordLookup.find(user, "Fund", fund_id)
    return [nil, message] unless fund
    # E17 — a closed-ended fund has no dealing, NAVs or open-ended terms
    return [nil, "#{fund.name} is not an open-ended fund"] unless fund.evergreen?

    [fund, nil]
  end

  # Rounded, not cut: a unit price of 1,019.927 is 1,019.93 (Money.new drops the part of a paisa)
  # @return [String] cents in the fund's currency, formatted
  def fund_money(cents, fund)
    cents.nil? ? nil : Money.new(cents.to_d.round, fund.currency).format
  end
end
