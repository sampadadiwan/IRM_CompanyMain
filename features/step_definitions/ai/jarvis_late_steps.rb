# Anil: unverified and verified rows on two past-due calls. Bhavna: verified and Overdue. Chetan: owes on a call not yet
# due and on an unapproved one, so is not late.
Given("Demo Capital has late, not yet due and unapproved remittances in {string}") do |fund_name|
  @fund2 = jarvis_fund(fund_name)
  call = lambda do |name, due, approved|
    jarvis_call(@fund2, name).tap { |c| c.update_columns(due_date: due, approved:) }
  end
  first = call.call("Call 1", 60.days.ago.to_date, true)
  second = call.call("Call 2", Time.zone.yesterday, true)
  future = call.call("Call 3", 20.days.from_now.to_date, true)
  draft = call.call("Call 4", 10.days.ago.to_date, false)
  # One folio per investor, a remittance per call (the shared helper would make a second investor of the same name)
  again = lambda do |earlier, in_call, amount|
    row = FactoryBot.build(:capital_remittance, capital_call: in_call, fund: @fund2, entity: @fund2.entity, investor: earlier.investor,
                                                capital_commitment: earlier.capital_commitment, status: "Pending", folio_id: earlier.folio_id)
    row.save!(validate: false)
    row.update_columns(call_amount_cents: amount * 100, collected_amount_cents: 0)
  end
  anil = jarvis_remittance(@fund2, first, "Anil Kulkarni", 1_000_000, status: "Overdue")
  anil.update_columns(verified: true)
  again.call(anil, second, 500_000)
  jarvis_remittance(@fund2, second, "Bhavna Shah", 600_000, status: "Overdue").update_columns(verified: true)
  chetan = jarvis_remittance(@fund2, future, "Chetan Rao", 700_000)
  again.call(chetan, draft, 800_000)
end

Then("the late lookup names {string} and counts {int} investors on {int} rows") do |names, investors, rows|
  summary = jarvis_for_model["summary"]
  expect([summary["row_count"], summary["investors"]]).to eq([rows, investors])
  expect(jarvis_for_model["data"].pluck("investor").uniq.sort).to eq(names.split(", "))
end
