Given('the KYC addresses are {string} and {string}') do |address, corr_address|
  InvestorKyc.update_all(address:, corr_address:) # rubocop:disable Rails/SkipsModelValidations
end

Given('the KYC has no correspondence address') do
  InvestorKyc.update_all(corr_address: nil) # rubocop:disable Rails/SkipsModelValidations
end

Then('the KYC addresses are still {string} and {string}') do |address, corr_address|
  kyc = InvestorKyc.last
  expect([kyc.address, kyc.corr_address]).to eq([address, corr_address])
end
