# fund-ledger-simplify — "How was this worked out?" (option B): the explanation panel of one ledger transaction
# (FundLedgerTransactionsController#explain, loaded lazily into the transaction's card on All transactions).
# H42 — openspec/changes/fund-ledger-derived/business-rules.md#9-simplified-screens--fund-ledger-simplify

# Opens the panel for the transaction with this label, as the card's lazy frame loads it (the panel's own address)
When('I open how the transaction {string} was worked out') do |label|
  txn = fl_ledger_transactions.find { |t| t.label == label }
  expect(txn).not_to be_nil, "no ledger transaction labelled #{label}"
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
