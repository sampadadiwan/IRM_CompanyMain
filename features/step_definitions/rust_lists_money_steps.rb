# Steps of the money lists in features/rust_lists: commitments, calls, remittances, distributions, account entries, units, ratios, exchange rates.
# Reuses the steps of rust_list_steps.rb and grid_columns_inline_settings_steps.rb (open a page, sort, filter, page, columns, rows).

# The records behind each list, for every fund and folio of the scenario's table. Amounts are pinned with update_columns: the lists only read
# them, and the app's own saves work them out from other records.
module RustListsMoneySteps
  # What each fund or folio gets; the fund's first word or the folio is added to the name
  CALLS = ["First Call", "Second Call"].freeze
  DISTRIBUTIONS = [["March Payout", 3], ["June Payout", 6]].freeze # the month
  ENTRIES = [["Management Fee", "Expense", 1000], ["Interest Earned", "Income", 7000]].freeze # type, rupees
  FORMULAS = [["Management Fee", "Expense", true], ["Carry", "Allocation", false]].freeze # entry type, enabled
  REPORTS = ["Annual Report", "Quarterly Report"].freeze

  # A record's place in its table, from 1: makes its amounts and dates differ from its neighbours'
  def rlm_funds = @rlm_funds.each.with_index(1)
  def rlm_folios = @rlm_folios.each.with_index(1)

  # "Growth Fund" => "Growth": the start of the names of that fund's records
  def rlm_short(fund) = fund.name.split.first

  # "a crore = 10_000_000" is written in rupees here, and stored in paise
  def rlm_paise(rupees) = rupees * 100

  def rlm_new_folio(fund, folio_id, stakeholder, rupees)
    investor = FactoryBot.create(:investor, entity: fund.entity, investor_name: stakeholder,
                                            investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{stakeholder} Entity"))
    folio = FactoryBot.create(:capital_commitment, fund:, entity: fund.entity, investor:, folio_id:, unit_type: "#{rlm_short(fund)} A",
                                                   folio_currency: "INR", commitment_date: Date.new(2025, 4, 1),
                                                   orig_folio_committed_amount_cents: rlm_paise(rupees), folio_committed_amount_cents: rlm_paise(rupees))
    folio.update_columns(committed_amount_cents: rlm_paise(rupees), call_amount_cents: rlm_paise(rupees / 2), percentage: 25,
                         collected_amount_cents: rlm_paise(rupees / 4), distribution_amount_cents: rlm_paise(rupees / 10))
    folio
  end

  # One call per fund and suffix: "Growth First Call"
  def rlm_make_capital_calls
    rlm_funds.each do |fund, n|
      CALLS.each.with_index do |suffix, i|
        call = FactoryBot.create(:capital_call, fund:, entity: fund.entity, name: "#{rlm_short(fund)} #{suffix}", call_basis: "Upload",
                                                call_date: Date.new(2026, 1, 5), due_date: Date.new(2026, 2 + i, 10 + n))
        # The first call of each fund is approved
        call.update_columns(call_amount_cents: rlm_paise((100_000 * n) + (50_000 * i)), collected_amount_cents: rlm_paise(20_000 * n), approved: i.zero?)
      end
    end
  end

  # One remittance per folio, of its fund's own call (not approved, so nobody would be emailed)
  def rlm_make_remittances
    calls = @rlm_funds.to_h do |fund|
      [fund.id, FactoryBot.create(:capital_call, fund:, entity: fund.entity, name: "#{rlm_short(fund)} Call", call_basis: "Upload",
                                                 call_date: Date.new(2026, 1, 5), due_date: Date.new(2026, 2, 10))]
    end
    @rlm_remittances = rlm_folios.map do |folio, n|
      remittance = FactoryBot.create(:capital_remittance, capital_call: calls[folio.fund_id], fund: folio.fund, entity: folio.entity,
                                                          investor: folio.investor, capital_commitment: folio, folio_id: folio.folio_id,
                                                          folio_committed_amount_cents: folio.committed_amount_cents,
                                                          committed_amount_cents: folio.committed_amount_cents)
      # The first folio has paid, the others have not
      paid = n == 1
      remittance.update_columns(call_amount_cents: rlm_paise(100_000 * n), collected_amount_cents: paid ? rlm_paise(100_000) : 0,
                                capital_fee_cents: 0, other_fee_cents: 0, arrear_amount_cents: 0, status: paid ? "Paid" : "Pending", verified: paid,
                                payment_date: paid ? Date.new(2026, 2, 3) : nil)
      remittance
    end
  end

  # One payment per remittance: reference "UTR-GR1"
  def rlm_make_remittance_payments
    rlm_make_remittances.each.with_index(1) do |remittance, n|
      payment = FactoryBot.create(:capital_remittance_payment, fund: remittance.fund, entity: remittance.entity, capital_remittance: remittance,
                                                               folio_amount_cents: rlm_paise(10_000 * n), payment_date: Date.new(2026, 2, 10 + n),
                                                               reference_no: "UTR-#{remittance.folio_id}")
      payment.update_columns(amount_cents: rlm_paise(10_000 * n))
    end
  end

  # Two distributions per fund: "Growth March Payout", "Growth June Payout"
  def rlm_make_distributions
    rlm_funds.each do |fund, n|
      DISTRIBUTIONS.each do |suffix, month|
        distribution = FactoryBot.create(:capital_distribution, fund:, entity: fund.entity, title: "#{rlm_short(fund)} #{suffix}",
                                                                generate_payments: false, distribution_date: Date.new(2026, month, 10 + n))
        distribution.update_columns(gross_amount_cents: rlm_paise(100_000 * month * n), distribution_amount_cents: rlm_paise(90_000 * month * n),
                                    completed_distribution_amount_cents: 0)
      end
    end
  end

  # One payment per folio, of its fund's own distribution
  def rlm_make_distribution_payments
    distributions = @rlm_funds.to_h do |fund|
      [fund.id, FactoryBot.create(:capital_distribution, fund:, entity: fund.entity, title: "#{rlm_short(fund)} Payout", generate_payments: false,
                                                         distribution_date: Date.new(2026, 3, 10))]
    end
    rlm_folios.each do |folio, n|
      payment = FactoryBot.create(:capital_distribution_payment, fund: folio.fund, entity: folio.entity, investor: folio.investor,
                                                                 investor_name: folio.investor_name, capital_commitment: folio,
                                                                 capital_distribution: distributions[folio.fund_id], folio_id: folio.folio_id,
                                                                 payment_date: Date.new(2026, 3, 10 + n))
      payment.update_columns(gross_payable_cents: rlm_paise(50_000 * n), net_payable_cents: rlm_paise(40_000 * n), completed: n == 1)
    end
  end

  # Two entries per folio ("Management Fee GR1"), dated this year: the list opens on the current year
  def rlm_make_account_entries
    rlm_folios.each do |folio, n|
      ENTRIES.each do |name, entry_type, rupees|
        FactoryBot.create(:account_entry, fund: folio.fund, entity: folio.entity, investor: folio.investor, capital_commitment: folio,
                                          folio_id: folio.folio_id, name: "#{name} #{folio.folio_id}", entry_type:, amount_cents: rlm_paise(rupees * n),
                                          reporting_date: Date.new(Date.current.year, 3, 10 + n))
      end
    end
  end

  # One top up per folio: "Top up of GR1"
  def rlm_make_adjustments
    rlm_folios.each do |folio, n|
      adjustment = FactoryBot.create(:commitment_adjustment, fund: folio.fund, entity: folio.entity, capital_commitment: folio, adjustment_type: "Top Up",
                                                             folio_amount_cents: rlm_paise(10_000 * n), as_of: Date.new(2026, 1, 10 + n),
                                                             reason: "Top up of #{folio.folio_id}")
      adjustment.update_columns(pre_adjustment_cents: rlm_paise(1_000_000), amount_cents: rlm_paise(10_000 * n),
                                post_adjustment_cents: rlm_paise(1_000_000 + (10_000 * n)))
    end
  end

  def rlm_make_fund_units
    rlm_folios.each do |folio, n|
      FactoryBot.create(:fund_unit, fund: folio.fund, entity: folio.entity, investor: folio.investor, capital_commitment: folio,
                                    unit_type: folio.unit_type, quantity: 1000 * n, price_cents: rlm_paise(100), premium_cents: rlm_paise(5),
                                    issue_date: Date.new(2026, 1, 10 + n), reason: "Allotment to #{folio.folio_id}")
    end
  end

  # One per unit type of the fund: "Growth A", "Growth B"
  def rlm_make_unit_settings
    rlm_funds.each do |fund, n|
      fund.unit_types_list.each.with_index do |name, i|
        FactoryBot.create(:fund_unit_setting, fund:, entity: fund.entity, name:, management_fee: n + i, setup_fee: 0.5, carry: 20 - n - i, isin: "INE00#{n}#{i}")
      end
    end
  end

  def rlm_make_formulas
    @rlm_funds.each do |fund|
      FORMULAS.each.with_index(1) do |(suffix, entry_type, enabled), sequence|
        FactoryBot.create(:fund_formula, fund:, entity: fund.entity, name: "#{rlm_short(fund)} #{suffix}", entry_type:, enabled:, sequence:, formula: "0")
      end
    end
  end

  # Two ratios per fund, named after it so that the rows can be told apart
  def rlm_make_ratios
    rlm_funds.each do |fund, n|
      [["Yield", 4 * n], ["Cover", 9 * n]].each do |suffix, value|
        FactoryBot.create(:fund_ratio, fund:, entity: fund.entity, owner: fund, name: "#{rlm_short(fund)} #{suffix}", value:, display_value: "#{value}.0 x",
                                       end_date: Date.new(2026, 3, 10 + n), scenario: "Default", latest: true)
      end
    end
  end

  def rlm_make_reports
    rlm_funds.each do |fund, n|
      REPORTS.each.with_index do |suffix, i|
        FundReport.create!(fund:, entity: fund.entity, name: "#{rlm_short(fund)} #{suffix}", name_of_scheme: "Scheme #{n}#{i}",
                           start_date: Date.new(2025, 4, 1), end_date: Date.new(2026, 3 + i, 10 + n))
      end
    end
  end

  # The visible cells of the one row that holds the text
  def rlm_cells(table_id, name)
    find("table##{table_id} tbody tr", text: name, match: :first, wait: 20).all("td").map { |cell| cell.text.squish }
  end
end
World(RustListsMoneySteps)

# | firm | fund | folio | stakeholder | committed |: "my firm" or the name of another one. A fund's unit types are "<first word> A" and "<first word> B"
Given("these funds and folios for the money lists:") do |table|
  @rlm_folios = table.hashes.map do |row|
    entity = row["firm"] == "my firm" ? @entity : (Entity.find_by(name: row["firm"]) || FactoryBot.create(:entity, entity_type: "Investment Fund", name: row["firm"]))
    first_word = row["fund"].split.first
    fund = Fund.find_by(entity:, name: row["fund"]) ||
           FactoryBot.create(:fund, entity:, name: row["fund"], currency: "INR", unit_types: "#{first_word} A, #{first_word} B")
    rlm_new_folio(fund, row["folio"], row["stakeholder"], row["committed"].to_i)
  end
  @rlm_funds = @rlm_folios.map(&:fund).uniq
  # "{fund}" in an address is the first fund of the table
  @gcs_fund = @rlm_funds.first
end

# "remittances" => rlm_make_remittances, above
Given("the money lists' funds and folios have their {string}") do |records|
  send("rlm_make_#{records.tr(' ', '_')}")
end

Given("these exchange rates for the money lists:") do |table|
  # A new firm starts with rates of its own: only the table's are wanted
  ExchangeRate.where(entity: @entity).delete_all
  table.hashes.each do |row|
    entity = row["firm"] == "my firm" ? @entity : (Entity.find_by(name: row["firm"]) || FactoryBot.create(:entity, entity_type: "Investment Fund", name: row["firm"]))
    ExchangeRate.create!(entity:, from: row["from"], to: row["to"], rate: row["rate"], as_of: Date.parse(row["as of"]), source: row["source"])
  end
end

# The suite does not fill the search server as it saves, so the search box finds nothing until this. The index is this worker's own (test<n>_...).
# The Rust app searches the same index.
Given("the search server knows the {string} records") do |model_name|
  index = "#{model_name}Index".constantize
  index.import!
  Chewy.client.indices.refresh(index: index.index_name)
end

When("I set the list to {int} rows a page") do |count|
  find("#per_page_input").fill_in(with: count)
  find("#per_page_input").send_keys(:enter)
end

# A list that does not count its rows has only a previous and a next link
When("I open the next page of the money list") do
  find(".pagination .next a").click
end

# As "I filter the list where", for a panel that also has a fixed "Fund Name" row, whose own choices are disabled
When("I filter the money list where {string} {string} {string}") do |attribute, predicate, value|
  within(".show_filter", match: :first) do
    find("select.attribute-select").find("option[value='#{attribute}']").select_option
    find("select.predicate-select:not([disabled])").find("option[value='#{predicate}']").select_option
    find(".value-field-text input").fill_in(with: value)
    find(".search-button").click
  end
end

# The filter panel's own "Fund Name" row
When("I filter the list to the fund {string}") do |name|
  within(".show_filter", match: :first) do
    find("select[name='fund_id']").find("option", text: name).select_option
    find(".search-button").click
  end
end

When("I press {string} above the money list") do |label|
  click_link(label, exact: true)
end

# "a | b": each value is the whole text of one cell of the row ({year}: this year). Amounts hold commas, hence the bars
Then("the row {string} of the {string} list should have the cells {string}") do |name, table_id, values|
  expected = values.gsub("{year}", Date.current.year.to_s).split("|").map(&:strip)
  gcs_eventually { (expected - rlm_cells(table_id, name)).empty? }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "cells were #{rlm_cells(table_id, name).inspect}, expected #{expected.inspect}"
end

Then("the money list should say it is showing the fund {string}") do |name|
  expect(page).to have_css(".alert", text: "Showing account entries of fund #{name}", wait: 20)
end

# A row's dropdown: opened, read and closed again
Then("the actions menu of the row {string} of the {string} list should offer {string}") do |name, table_id, labels|
  row = find("table##{table_id} tbody tr", text: name, match: :first, wait: 20)
  row.find("button.dropdown-toggle").click
  # Bootstrap may show the menu outside the row, so it is found by its open state
  menu = find(".dropdown-menu.show", wait: 10)
  expect(menu.all(".dropdown-item").map { |item| item.text.squish }).to eq(rl_list(labels))
  page.send_keys(:escape)
end
