# fund-ledger-simplify K3 / K5 / K10 / D6 (openspec/changes/fund-ledger-derived/mocks/simplify/02_accounts.html, 04_events.html):
# the Accounts page and How CapHive records events.
#   - Sections: Tally's groups on the India site, Assets / Liabilities / Equity / Revenue / Expenses on the US site, worked out
#     from each account's type and the system job it does (D6: no new data to enter)
#   - "Filled by": the four places an account's figures come from, as icons with a tooltip saying exactly what
#   - Balances with Dr / Cr on the India site (Tally), plain with brackets on the US site
module FundLedgerAccountsHelper
  # The four sources, in the order they are shown: [icon, theme tint, plain label]. Adjustments are neutral (they move part
  # of a line, nothing is wrong), so they get the light chip rather than a theme colour
  FLA_SOURCES = {
    records: ["ti-building-bank", "info", "CapHive records"],
    uploads: %w[ti-upload secondary Uploads],
    journals: ["ti-notebook", "success", "Journal vouchers"],
    adjustments: %w[ti-arrows-split light Adjustments]
  }.freeze

  # Section order and labels by site. India: Tally's ledger groups; US: Xero / QuickBooks account classes
  FLA_GROUPS = {
    in: [["bank_accounts", "Bank Accounts"], ["current_assets", "Current Assets"], ["investments", "Investments"],
         ["current_liabilities", "Current Liabilities"], ["duties_taxes", "Duties & Taxes"], ["capital", "Capital Account"],
         ["incomes", "Indirect Incomes"], ["expenses", "Indirect Expenses"]],
    us: [["bank_accounts", "Cash and bank"], ["current_assets", "Current assets"], ["investments", "Investments"],
         ["current_liabilities", "Liabilities"], ["duties_taxes", "Taxes payable"], ["capital", "Equity"],
         ["incomes", "Revenue"], ["expenses", "Expenses"]]
  }.freeze

  # Events that aren't CapHive's own records (uploads and journals have their own pages)
  FLA_NOT_RECORDS = %w[entry journal].freeze

  # Balance Sheet groups (the rest are Profit & Loss)
  FLA_BALANCE_GROUPS = %w[bank_accounts current_assets investments current_liabilities duties_taxes capital].freeze

  # True on the India site: Tally's words and Dr / Cr balances (FundLedgerTerms follows the deployment, not the user)
  def fla_india? = FundLedgerTerms.locale == :en

  # [[group key, label]] for this site, in display order
  def fla_groups = FLA_GROUPS[fla_india? ? :in : :us]

  # The group an account sits in: its system job first (the Bank job is a bank account, TDS payable a tax), else its type
  def fla_group(account, kind)
    case account.account_type
    when "asset"
      return "bank_accounts" if kind == "bank"

      %w[investments_cost fv_adjustment].include?(kind) ? "investments" : "current_assets"
    when "liability" then kind == "tds_payable" ? "duties_taxes" : "current_liabilities"
    when "capital" then "capital"
    when "expense" then "expenses"
    else "incomes" # income and gain / loss
    end
  end

  # One source as a small square icon whose tooltip says exactly what feeds the account, e.g. "Mapping rule: Fees · Management Fee"
  def fla_source_icon(source, detail)
    icon, tint, label = FLA_SOURCES.fetch(source)
    classes = tint == "light" ? "bg-light text-body border" : "bg-#{tint}-subtle text-#{tint}"
    tag.span(tag.i(class: "ti #{icon}"), class: "d-inline-flex align-items-center justify-content-center rounded-2 me-1 #{classes}",
                                         style: "width: 1.5rem; height: 1.5rem;", data: { bs_toggle: "tooltip" }, title: "#{label}: #{detail}",
                                         aria: { label: "#{label}: #{detail}" })
  end

  # The legend shown once per table header: each source's icon and plain name
  def fla_sources_legend
    safe_join(FLA_SOURCES.map do |source, (_icon, _tint, label)|
      tag.span(safe_join([fla_source_icon(source, label.downcase), label.downcase]), class: "me-2 text-nowrap")
    end)
  end

  # A balance as the site shows it: India "₹2,30,71,000 Dr" (Dr for what the fund owns, Cr for what it owes and investors'
  # capital, flipped when negative); US the plain amount with brackets for a negative. Zero has no side
  def fla_balance(cents, account, fund)
    return "" if cents.nil?
    return fs_amount(cents, fund) unless fla_india?
    return fs_amount(0, fund) if cents.to_d.zero?

    debit_natural = %w[asset expense].include?(account.account_type)
    side = cents.to_d.positive? == debit_natural ? "Dr" : "Cr"
    "#{fs_amount(cents.to_d.abs, fund)} #{side}"
  end

  # The events of How CapHive records events that come from CapHive's own records (uploads and journals have their own pages)
  def fla_record_events = FundLedgerHelper::LEDGER_EVENTS.reject { |event| FLA_NOT_RECORDS.include?(event[:key]) }
end
