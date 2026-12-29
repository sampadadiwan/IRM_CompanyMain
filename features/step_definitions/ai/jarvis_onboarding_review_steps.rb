# frozen_string_literal: true

# Steps for the investor onboarding review (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.7, rules ONB-*). The writer is the review steps'
# fake chat; these steps only build a fund's commitments and the KYCs behind them the way the onboarding wizard would have left them.
module JarvisOnboardingReviewSteps
  # "link_sent 20" -> ["link_sent", 20]; "none" -> nil
  def onb_kyc_state(text)
    return nil if text.to_s.strip == "none"

    word, days = text.to_s.split
    [word, days&.to_i]
  end

  def onb_kyc(investor, firm_entity, row)
    word, days = onb_kyc_state(row["kyc"])
    kyc = FactoryBot.build(:investor_kyc, investor: investor, entity: firm_entity, full_name: row["investor"])
    kyc.save!(validate: false)
    sent = days&.days&.ago
    expiry = row["expiry in days"].presence && (Time.zone.today + row["expiry in days"].to_i)
    kyc.update_columns(verified: word == "verified", submission_status: word, link_sent_at: sent, submitted_at: (%w[completed verified].include?(word) ? sent : nil),
                       aml_status: row["aml"].presence, docs_completed: row["docs"] != "no", reminder_sent: row["reminded"] == "yes", expiry_date: expiry)
    kyc
  end

  # The e-sign state lives on Documents: "required" = a request out (sent), "signed" = completed, blank = no document at all
  def onb_document(commitment, esign, days_ago, status: nil, name: "Commitment agreement")
    status ||= { "required" => "sent", "signed" => "completed" }[esign]
    return if status.nil?

    document = Document.new(name: name, entity: commitment.entity, owner: commitment, user: User.first, folder: Folder.first || FactoryBot.create(:folder, entity: commitment.entity))
    document.save!(validate: false)
    document.update_columns(sent_for_esign: true, esign_status: status, sent_for_esign_date: days_ago.days.ago)
  end

  def onb_commitment(fund, row)
    firm = fund.entity
    investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{row['investor']} Family")
    investor = FactoryBot.create(:investor, entity: firm, investor_entity: investor_entity, investor_name: row["investor"])
    commitment = FactoryBot.create(:capital_commitment, fund: fund, entity: firm, investor: investor, folio_id: "ONB-#{row['investor'].parameterize}")
    kyc = onb_kyc(investor, firm, row) if onb_kyc_state(row["kyc"])
    commitment.update_columns(committed_amount_cents: row["committed"].to_i * 100, commitment_date: row["recorded days ago"].to_i.days.ago.to_date,
                              onboarding_completed: row["onboarded"] == "yes", investor_kyc_id: kyc&.id)
    onb_document(commitment, row["esign"], row["recorded days ago"].to_i)
    commitment
  end
end

World(JarvisOnboardingReviewSteps)

Given("{string} has the fund {string} with these commitments:") do |firm, fund_name, table|
  fund = jarvis_fund(fund_name, firm)
  @onb_fund = fund
  @onb_commitments = table.hashes.to_h { |row| [row["investor"], onb_commitment(fund, row)] }
  @jr_firm = firm
end

Given("{string}'s commitment in {string} has a document whose e-signature request {string}") do |investor, _fund, status|
  onb_document(@onb_commitments.fetch(investor), nil, 30, status: status)
end

Given("{string}'s commitment in {string} has been called {int} on an approved call and paid {int}") do |investor, _fund, called, paid|
  commitment = @onb_commitments.fetch(investor)
  call = FactoryBot.create(:capital_call, fund: commitment.fund, entity: commitment.entity, call_basis: "Upload")
  call.update_columns(approved: true)
  remittance = FactoryBot.build(:capital_remittance, capital_call: call, fund: commitment.fund, entity: commitment.entity, investor: commitment.investor, capital_commitment: commitment)
  remittance.save!(validate: false)
  remittance.update_columns(call_amount_cents: called * 100, collected_amount_cents: paid * 100)
end

Given("the KYC of {string} belongs to another firm") do |investor|
  other = Entity.where.not(id: @onb_fund.entity_id).first || FactoryBot.create(:entity, entity_type: "Investment Fund")
  commitment = @onb_commitments.fetch(investor)
  old = InvestorKyc.find(commitment.investor_kyc_id)
  # entity_id is readonly on a saved KYC, so build a copy under the other firm and re-point the commitment at it
  hidden = InvestorKyc.new(old.attributes.except("id", "slug", "entity_id", "created_at", "updated_at").merge("entity_id" => other.id))
  hidden.save!(validate: false)
  commitment.update_columns(investor_kyc_id: hidden.id)
  old.delete
end

When("Meera asks Jarvis to review the onboarding of {string}") do |fund_name|
  jv_tool("start_review", { kind: "fund_onboarding", id: Fund.find_by!(name: fund_name).id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the onboarding of {string} of another firm") do |fund_name|
  jv_tool("start_review", { kind: "fund_onboarding", id: Fund.find_by!(name: fund_name).id })
  @jr_told = @jarvis_json["for_model"]
end

# The limit is the firm's names_per_line setting now (review templates, Dec 19, 2026), not a constant
Given("the onboarding review names at most {int} investors per flag") do |count|
  allow_any_instance_of(JarvisReviewPack::FundOnboarding).to receive(:named_limit).and_return(count)
end

Then("the onboarding review has no {string} flag") do |severity|
  expect(jr_review["flags"].select { |f| f["severity"] == severity }.pluck("text")).to be_empty
end
