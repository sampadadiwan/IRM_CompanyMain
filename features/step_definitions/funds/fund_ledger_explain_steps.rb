# fund-ledger-simplify — "How was this worked out?" (option B): the explanation panel of one ledger transaction
# (FundLedgerTransactionsController#explain, loaded lazily into the transaction's card on All transactions).
# H42 — openspec/changes/fund-ledger-derived/business-rules.md#9-simplified-screens--fund-ledger-simplify

# Opens the panel for the transaction with this label, as the card's lazy frame loads it (the panel's own address)
When('I open how the transaction {string} was worked out') do |label|
  txn = fl_ledger_transactions.find { |t| t.label == label }
  expect(txn).not_to be_nil, "no ledger transaction labelled #{label}"
  visit explain_fund_ledger_transactions_path(fund_id: @fund.id, txn: txn.key)
end

# E100: two transactions can share a label (the same upload on two dates): pick the one on this date
When('I open how the transaction {string} dated {string} was worked out') do |label, date|
  txn = fl_ledger_transactions.find { |t| t.label == label && t.date == Date.parse(date) }
  expect(txn).not_to be_nil, "no ledger transaction labelled #{label} on #{date}"
  visit explain_fund_ledger_transactions_path(fund_id: @fund.id, txn: txn.key)
end

# Step 1 — the record: an Other Fee by name, in rupees as the page prints them
Then('the explanation\'s record shows {string} of {string}') do |fee_name, lakh|
  # The record's figures list each fee by name (the per-investor table repeats it): the first row naming it
  within("#fl_explain_record") do
    row = all("tr", text: fee_name).first
    expect(row).not_to be_nil, "no record row names #{fee_name}"
    expect(row).to have_text(fl_rupees(lakh))
  end
end

# Step 5 — the adjustments that moved part of the transaction name the account they moved it to
Then('the explanation\'s adjustments name {string}') do |account|
  expect(page).to have_css("#fl_explain_adjustments", text: account)
end

# Layer 1 — the reason under one account's line of the transaction
Then('the line {string} of the explanation says {string}') do |account, words|
  row = find("#fl_explain_lines tbody tr", text: account)
  expect(row.find(".fl-line-reason")).to have_text(words)
end

# E99: real valuations instead of the Q1 fixture's stubbed holding values (per share in ₹ lakh, as the other amounts)
Given('the holdings are valued for real at:') do |table|
  allow_any_instance_of(FundLedgerLegDeriver).to receive(:unrealised_at).and_call_original
  # The fixture's trades are inserted raw: their cost in the instrument's currency is the amount (all in the fund's currency)
  PortfolioInvestment.where(fund_id: @fund.id).update_all("base_amount_cents = amount_cents")
  table.hashes.each do |row|
    portco, holding = fl_portco(row["company"])
    # Priced in the fund's currency, as a real instrument would be (fl_portco's has none, so no rate is needed)
    InvestmentInstrument.where(id: holding.investment_instrument_id).update_all(currency: @fund.currency)
    fl_insert(Valuation, entity_id: @fund.entity_id, owner_type: "Investor", owner_id: portco.id, investment_instrument_id: holding.investment_instrument_id,
                         valuation_date: Date.parse(row["date"]), per_share_value_cents: fl_cents(row["per share"]), source: "manual")
  end
end

When('I open how the valuation change was worked out') do
  # The valuation change is a Day book transaction (one per range, on its last date), not a FundLedgerLegs one
  book = FundLedgerDayBook.new(FundLedgerContext.new(@fund, fl_setting), from: Date.new(2026, 3, 31), to: Date.new(2026, 6, 30))
  txn = book.rows.map(&:txn).find { |t| t.kind == "valuation" }
  expect(txn).not_to be_nil, "no valuation change in Q1 FY27"
  visit explain_fund_ledger_transactions_path(fund_id: @fund.id, txn: txn.key)
end

# The holdings table of step 1: [holding, at opening, paper gain, at end, paper gain, change]; "not held" shows — as its gain
Then('the explanation lists {string} with a paper gain of {string} at the opening and {string} at the end') do |company, opening, closing|
  row = find("#fl_explain_record tbody tr", text: company)
  cells = row.all("td").map { |td| td.text.squish }
  [[1, 2, opening], [3, 4, closing]].each do |state, gain, lakh|
    if lakh == "not held"
      expect(cells[state]).to eq("not held")
      expect(cells[gain]).to eq("—")
    else
      expect(cells[gain]).to eq(fl_rupees(lakh))
    end
  end
end

Then('the explanation\'s holdings add up to {string} at the opening, {string} at the end and a change of {string}') do |opening, closing, change|
  cells = find("#fl_explain_record tbody tr", text: "Total = Fair value adjustment").all("td").map { |td| td.text.squish }
  expect(cells.values_at(2, 4, 5)).to eq([fl_rupees(opening), fl_rupees(closing), fl_rupees(change)])
  # The ledger's line agrees: no "they differ" note
  expect(page).to have_no_text("they differ")
end

# E100: more fund-level uploads for the Q1 fixture (₹ lakh); cumulative "yes"/"no", or blank to leave it unset (nil)
Given('the fund also has the account entries:') do |table|
  table.hashes.each do |row|
    # Blank cumulative stays nil — the ledger counts it like false, so the search must too
    cumulative = row["cumulative"].blank? ? nil : row["cumulative"] == "yes"
    fl_entry(row["type"], row["name"], row["date"], row["amount"], cumulative:)
  end
end

# E100: step 1's "View N entries" button (it names the count), read as the Account Entries list's own JSON feed (the rows
# the grid shows)
When('I follow the explanation\'s record link to the account entries') do
  link = find("#fl_explain_entries_link")
  expect(link).to have_text("View 2 entries")
  href = link[:href]
  uri = URI.parse(href)
  aeiq_load_feed("#{uri.path}.json?#{uri.query}")
end

# E100: the search lists exactly the entries the ledger line sums
Then('the account entries listed are {int} entries adding up to {string}, all dated {string}') do |count, lakh, date|
  expect(@aeiq_rows.size).to eq(count)
  expect(@aeiq_rows.pluck("reporting_date").uniq).to eq([date])
  expect(@aeiq_rows.sum { |row| row["amount"].to_d * 100 }.round(2)).to eq(fl_cents(lakh))
end

# E100: several entries — the entry's name opens the same search as the button
Then('the explanation\'s entry name opens the same search') do
  expect(find("#fl_explain_entry_link")[:href]).to eq(find("#fl_explain_entries_link")[:href])
end

# E101: one entry — the entry's name opens that entry's own page
Then('the explanation\'s entry name opens the {string} {string} entry dated {string}') do |entry_type, name, date|
  entry = AccountEntry.find_by!(fund_id: @fund.id, entry_type:, name:, reporting_date: Date.parse(date), capital_commitment_id: nil)
  expect(find("#fl_explain_entry_link")[:href]).to eq(account_entry_path(entry))
end

Then('the explanation\'s entries button says {string}') do |words|
  expect(find("#fl_explain_entries_link")).to have_text(words)
end

# E101: the Transactions page card's label — the same search as the explanation's button, in a new window
Then('the card {string} opens the account entries search for {string} {string} on {string}') do |label, entry_type, name, date|
  link = find("a", text: label, exact_text: true)
  expect(link[:target]).to eq("_blank")
  uri = URI.parse(link[:href])
  expect(uri.path).to eq(account_entries_path)
  params = Rack::Utils.parse_nested_query(uri.query)
  expect(params["fund_id"]).to eq(@fund.id.to_s)
  # Exactly the rows the ledger sums: this type, name and date, fund-level, cumulative false or blank
  expect(params["q"].slice("entry_type_eq", "name_eq", "reporting_date_eq", "capital_commitment_id_null"))
    .to eq("entry_type_eq" => entry_type, "name_eq" => name, "reporting_date_eq" => date, "capital_commitment_id_null" => "1")
  expect(params["q"]["g"]["0"]).to eq("m" => "or", "cumulative_false" => "1", "cumulative_null" => "1")
end
