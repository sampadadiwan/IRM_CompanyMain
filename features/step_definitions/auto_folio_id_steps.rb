# Auto-assigned folio IDs — features/fund/auto_folio_id.feature (FundFolioIds, CapitalCommitment#assign_folio_id)

Given('the fund auto-assigns folio IDs with prefix {string}') do |prefix|
  @fund.reload
  @fund.features.set(:auto_folio_id)
  @fund.folio_id_prefix = prefix
  @fund.save!
  expect(@fund.reload.auto_folio_id?).to eq(true)
end

Then("the fund's folio IDs should be {string}") do |ids|
  expect(@fund.capital_commitments.order(:id).pluck(:folio_id)).to eq(ids.split(","))
end

Then("the last capital commitment's folio ID should be {string}") do |folio_id|
  expect(@fund.capital_commitments.order(:id).last.folio_id).to eq(folio_id)
end

When('a capital commitment without a folio ID is created for the last investor') do
  @capital_commitment = FactoryBot.build(:capital_commitment, fund: @fund, investor: Investor.last, folio_id: nil, fund_close: "First Close")
  @result = CapitalCommitmentCreate.call(capital_commitment: @capital_commitment)
end

Then('the commitment is refused with {string}') do |message|
  expect(@result.success?).to eq(false)
  expect(@capital_commitment.errors.full_messages).to include(message)
end

def auto_folio_import_row(update_only)
  investor = Investor.last
  import_upload = ImportUpload.create!(entity: @fund.entity, owner: @fund, import_type: "CapitalCommitment", name: "Commitments import",
                                       user_id: @user.id, status: "Completed",
                                       import_file: File.open(File.absolute_path("./public/sample_uploads/capital_commitments.xlsx")))
  row = { "Stakeholder" => investor.investor_name, "Fund" => @fund.name, "Folio Currency" => @fund.currency,
          "Committed Amount (Folio Currency)" => "1000000", "Committed Amount (Fund Currency)" => "",
          "Fund Close" => "First Close", "Folio No" => "", "Unit Type" => @fund.unit_types.to_s.split(",").first,
          "Commitment Date" => Time.zone.today.to_s, "Onboarding Completed" => "No", "Update Only" => update_only }
  ImportCapitalCommitment.new.save_row(row, import_upload, [], {})
end

When('a commitment import row with a blank Folio No is saved for the last investor') do
  expect(auto_folio_import_row("No")).to eq(true)
end

When('a commitment import row with a blank Folio No and Update Only {string} is saved for the last investor') do |update_only|
  auto_folio_import_row(update_only)
rescue StandardError => e
  @import_error = e.message
end

Then('the folio import row is rejected with {string}') do |message|
  expect(@import_error).to eq(message)
end

Then('the fund form accepts the {string} switch') do |flag|
  result = FundFeatureGuard.call(@fund.reload, [flag])
  expect(result.refused).to eq([])
  expect(result.features).to include(flag.to_sym)
end
