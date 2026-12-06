# JPMorgan Chase narration formats — the "Description" column of a JPMC Access statement export.
# US rails differ from the Indian RTGS/NEFT shapes the other modules read:
#
#   Fedwire / CHIPS / book transfer credits carry the originator (Fedwire tag 5000) as
#   "ORG=/<account> <name>" — so the sender account IS exposed and an Exact match is possible:
#     FEDWIRE CREDIT VIA: WELLS FARGO BANK/121000248 B/O: ROHIT AGARWAL ORG=/1234567890 ROHIT AGARWAL
#       OBI=CAPITAL CALL 29 IMAD: 0615MMQFMP2L000123 TRN: 2600000123FF
#   A wire with no ORG= segment still names the sender after "B/O:" (by order of) — name only.
#
#   ACH credits name the originating company and never its account:
#     ACH CREDIT ORIG CO NAME:ROHIT AGARWAL ORIG ID:9000000123 DESC DATE:260615 CO ENTRY DESCR:CAP CALL
#       SEC:CCD TRACE#:021000020000123 EED:260615 IND ID: IND NAME:FUND I TRN: 1660000123TC
#
#   The fund's own money-market sweeps / time-deposit maturities coming back are internal, not
#   investor money: "DEPOSIT SWEEP RETURN …", "ZBA CREDIT …", "TIME DEPOSIT MATURITY …".
#
# Falls through to FallbackNarrationParser for anything else, as every bank module does.
# Flat top-level module, not BankDepositNarrationParser::Jpmc — see icici_narration_parser.rb for why.
module JpmcNarrationParser
  # Where a wire's free-text segments end: the next Fedwire field tag
  WIRE_TAGS = /(?=\s+(?:ORG=|OBI=|REF:|IMAD:|OMAD:|TRN:|BBI=|RFB=|SSN:|BNF=)|\z)/
  # The originator segment (Fedwire tag 5000): its account and the name the sending bank holds for it
  ORG_RE = %r{ORG=/(?<account>\d{4,20})\s+(?<name>.+?)#{WIRE_TAGS}}
  # "By order of": the sender's name when the wire carries no ORG= account
  BY_ORDER_OF_RE = %r{B/O:\s*(?<name>.+?)#{WIRE_TAGS}}
  INTERNAL_RE = /\A(?:DEPOSIT SWEEP|SWEEP (?:RETURN|CREDIT)|ZBA (?:CREDIT|TRANSFER)|MONEY MARKET (?:REDEMPTION|MATURITY)|TIME DEPOSIT MATURITY)\b/

  module_function

  def parse(text)
    internal(text) ||
      wire(text) ||
      ach(text) ||
      FallbackNarrationParser.parse(text)
  end

  # FEDWIRE CREDIT / CHIPS CREDIT / BOOK TRANSFER CREDIT … ORG=/<account> <name> …  (else B/O: <name>)
  def wire(text)
    kind = text[/\A(FEDWIRE CREDIT|CHIPS CREDIT|BOOK TRANSFER CREDIT)\b/, 1]
    return nil unless kind

    pattern = kind.tr(" ", "-")
    # The originator segment: account and the name the sending bank holds for it
    org = text.match(ORG_RE)
    if org
      return BankDepositNarrationParser::Result.new(raw: text, name: org[:name].strip, account_number: org[:account], pattern:,
                                                    confidence: :high, internal: false, notes: nil)
    end

    # No originator account: the "by order of" name only
    name = text.match(BY_ORDER_OF_RE)&.[](:name)&.strip
    return nil if name.blank?

    BankDepositNarrationParser::Result.new(raw: text, name:, account_number: nil, pattern:, confidence: :medium, internal: false,
                                           notes: "wire without an ORG= originator account; matched on the B/O name only")
  end

  # ACH CREDIT … ORIG CO NAME:<name> ORIG ID:…
  def ach(text)
    m = text.match(/ORIG CO NAME:\s*(?<name>.+?)\s+ORIG ID:/)
    return nil unless m

    BankDepositNarrationParser::Result.new(raw: text, name: m[:name].strip, account_number: nil, pattern: "ACH-credit",
                                           confidence: :medium, internal: false,
                                           notes: "ACH credits name the originating company, never its account")
  end

  # The fund's own sweep / time deposit coming back into the operating account
  def internal(text)
    return nil unless text.match?(INTERNAL_RE)

    BankDepositNarrationParser::Result.new(raw: text, name: nil, account_number: nil, pattern: "JPMC-internal",
                                           confidence: :high, internal: true,
                                           notes: "the fund's own sweep / time-deposit movement, not an external investor deposit")
  end
end
