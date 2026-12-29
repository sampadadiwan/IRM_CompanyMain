# frozen_string_literal: true

# CFO review B2 (amounts always carry words) and B3 (a name that matches exactly is that record). Gemini is never called.

Given("the KPI tool will answer {int} rows of {string} each") do |count, amount|
  rows = Array.new(count) { |i| { investor: "Holding #{format('%03d', i)}", fmv: amount } }
  allow_any_instance_of(PortfolioAssistantDataManager).to receive(:list_portfolio_kpis).and_return(rows)
end

Given("the KPI tool will answer the rows:") do |json|
  allow_any_instance_of(PortfolioAssistantDataManager).to receive(:list_portfolio_kpis).and_return(JSON.parse(json).map(&:symbolize_keys))
end

Then("the row of {string} has no {string}") do |investor, field|
  row = jarvis_for_model["data"].detect { |r| r["investor"] == investor }
  expect(row).not_to have_key(field)
end

Then("the answer for the model has no raw money in its rows") do
  expect(jarvis_for_model["data"].flat_map(&:values).grep(/\A₹/)).to be_empty
end

Then("the summary says {string}") do |text|
  expect(jarvis_for_model.dig("summary", "note").to_s).to include(text)
end

Given("Demo Capital has the funds {string}, {string} and {string}") do |*names|
  names.each { |name| jarvis_fund(name) }
end

Given("Demo Capital has the investors {string}, {string} and {string}") do |*names|
  names.each { |name| jarvis_named_investor(name) }
end

When("Meera is on the page of fund {string} and asks {string} for the name {string} as {string}") do |fund_name, tool, name, call_ref|
  jarvis_page_scope_start(fund_name)
  step %(Meera asks "#{tool}" for the name "#{name}" as "#{call_ref}")
end
