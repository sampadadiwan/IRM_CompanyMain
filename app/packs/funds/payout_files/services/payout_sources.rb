# frozen_string_literal: true

# ⑤ What can fill a bank template column (D2): an allowlisted catalogue of CapHive values, a fixed value, or blank.
# Each source is a lambda over a prepared ReadyRow — never `send`, never a path typed by a user (Security items 4, 13).
# openspec/changes/distribution-payout-files/design.md (D2, card ⑤ "BankTemplateWriter")
# Worked examples H6, H15, E55–E59, E61, X14, X15 — openspec/changes/distribution-payout-files/business-rules.md
module PayoutSources
  FIXED_MAX = 100

  # Output formats offered for the sources that have several (the first is the default)
  ACCOUNT_TYPE_FORMATS = { "kyc" => "As on the KYC", "cs" => "C / S", "22_32" => "22 / 32", "checking_savings" => "Checking / Savings" }.freeze
  DATE_FORMATS = { "%m/%d/%Y" => "MM/DD/YYYY", "%d/%m/%Y" => "DD/MM/YYYY", "%Y%m%d" => "YYYYMMDD", "%Y-%m-%d" => "YYYY-MM-DD",
                   "%d-%m-%Y" => "DD-MM-YYYY" }.freeze

  # key → label on the page, and the formats it offers. "routing" takes its format from the routing field list.
  CATALOGUE = {
    "investor_name" => { label: "Investor name" },
    "investing_entity" => { label: "Investing entity (KYC full name)" },
    "account_number" => { label: "Account number" },
    "routing" => { label: "Bank code" },
    "account_type" => { label: "Account type", formats: ACCOUNT_TYPE_FORMATS },
    "bank_name" => { label: "Bank name" },
    "net_payable" => { label: "Net payable" },
    "effective_date" => { label: "Effective date", formats: DATE_FORMATS },
    "folio_id" => { label: "Folio number" },
    "distribution_title" => { label: "Distribution title" },
    "fund_name" => { label: "Fund name" },
    "fixed" => { label: "Fixed value" },
    "blank" => { label: "Leave blank" }
  }.freeze

  # E57 — what the KYC's account type becomes in each output format (savings when the wording says so, else checking)
  ACCOUNT_TYPE_OUTPUT = { "cs" => %w[S C], "22_32" => %w[32 22], "checking_savings" => %w[Savings Checking] }.freeze

  module_function

  # One cell's value for a mapping {"source", "value", "format"} and a ReadyRow; context: {effective_date:, distribution:}.
  # Amounts come back as BigDecimal (written as numbers, E59); everything else as a String or nil.
  def value(mapping, row, context)
    format = mapping["format"].presence
    case mapping["source"]
    when "investor_name" then row.investor_name
    when "investing_entity" then row.investing_entity
    when "account_number" then row.account
    when "routing" then row.routing_values.to_h[format || PayoutFileFormat::IFSC_SOURCE]
    when "account_type" then account_type(row.account_type_label, format)
    when "bank_name" then row.bank_name
    when "net_payable" then BigDecimal(row.amount_cents) / 100
    when "effective_date" then context[:effective_date]&.strftime(DATE_FORMATS.key?(format) ? format : DATE_FORMATS.keys.first)
    when "folio_id" then row.folio_id
    when "distribution_title" then context[:distribution]&.title
    when "fund_name" then context[:distribution]&.fund&.name
    when "fixed" then mapping["value"].to_s
    when "blank" then nil
    else raise KeyError, "unknown payout source" # impossible after the model's validation (X14)
    end
  end

  def account_type(label, format)
    output = ACCOUNT_TYPE_OUTPUT[format]
    return label if output.nil?

    savings, checking = output
    label.to_s.match?(/saving/i) ? savings : checking
  end

  # Security item 5 — a value a spreadsheet would run as a formula is written as text
  def escape_formula(value)
    return value unless value.is_a?(String) && value.start_with?("=", "+", "-", "@")

    "'#{value}"
  end

  # The "Fill with" choices for the page: every catalogue source, with "Bank code" split into each routing field
  # (the KYC's IFSC/SWIFT box and each bank-code payout field). Returns [[label, "source|format"], …].
  def options(routing_sources)
    CATALOGUE.flat_map do |key, spec|
      next routing_sources.map { |source, label| [label, "routing|#{source}"] } if key == "routing"

      [[spec[:label], key]]
    end
  end
end
