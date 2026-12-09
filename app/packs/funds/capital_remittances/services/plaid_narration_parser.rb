# Reads a bank feed deposit's description the way an uploaded statement's narration is read (openspec/changes/plaid-bank-feed,
# design ⑥, D7): Plaid passes on the bank's own wording (original_description), so the bank's statement parser applies —
# JPMorgan Chase's for a Chase login (Fedwire "B/O:" / "ORG=/<account>", ACH, sweeps), the generic one otherwise.
# - H8 an "ORG=/<account>" wire → name + account, high confidence (an Exact match is possible)
# - E33 a description with no name in it → Plaid's counterparty name, medium confidence, with a note (never Exact)
# - E34 the fund's own sweep → internal, whatever the counterparty says
module PlaidNarrationParser
  # Institutions whose descriptions follow JPMorgan Chase's wire layout
  JPMC_NAMES = /\b(?:chase|jpmorgan|j\.\s?p\.\s?morgan)\b/i
  COUNTERPARTY_NOTE = "name from Plaid's counterparty, not the bank's description".freeze

  module_function

  def parser_for(institution_name)
    institution_name.to_s.match?(JPMC_NAMES) ? JpmcNarrationParser : FallbackNarrationParser
  end

  # @param deposit [BankFeedDeposit] (description, counterparty_name)
  # @return [BankDepositNarrationParser::Result]
  def parse(deposit, institution_name)
    text = deposit.description.to_s.strip
    result = parser_for(institution_name).parse(text)
    counterparty = deposit.counterparty_name.to_s.squish.presence
    # E33 — the description named nobody: fall back to Plaid's counterparty (never with an account, so never Exact)
    return result if result.internal || result.name.present? || counterparty.nil?

    BankDepositNarrationParser::Result.new(raw: text, name: counterparty, account_number: nil, pattern: "PLAID-counterparty",
                                           confidence: :medium, internal: false, notes: COUNTERPARTY_NOTE)
  end
end
