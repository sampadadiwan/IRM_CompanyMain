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

  def onb_commitment(fund, row)
    firm = fund.entity
    investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{row['investor']} Family")
    investor = FactoryBot.create(:investor, entity: firm, investor_entity: investor_entity, investor_name: row["investor"])
    commitment = FactoryBot.create(:capital_commitment, fund: fund, entity: firm, investor: investor, folio_id: "ONB-#{row['investor'].parameterize}")
    kyc = onb_kyc(investor, firm, row) if onb_kyc_state(row["kyc"])
    commitment.update_columns(committed_amount_cents: row["committed"].to_i * 100, commitment_date: row["recorded days ago"].to_i.days.ago.to_date,
                              onboarding_completed: row["onboarded"] == "yes", esign_required: row["esign"].present?, esign_completed: row["esign"] == "signed",
                              investor_kyc_id: kyc&.id)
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
  commitment = @onb_commitments.fetch(investor)
  document = Document.new(name: "Commitment agreement", entity: commitment.entity, owner: commitment, user: User.first, folder: Folder.first || FactoryBot.create(:folder, entity: commitment.entity))
  document.save!(validate: false)
  document.update_columns(sent_for_esign: true, esign_status: status)
end

When("Meera asks Jarvis to review the onboarding of {string}") do |fund_name|
  jv_tool("start_review", { kind: "fund_onboarding", id: Fund.find_by!(name: fund_name).id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the onboarding of {string} of another firm") do |fund_name|
  jv_tool("start_review", { kind: "fund_onboarding", id: Fund.find_by!(name: fund_name).id })
  @jr_told = @jarvis_json["for_model"]
end

Given("the onboarding review reads at most {int} commitments") { |count| stub_const("JarvisReviewPack::FundOnboarding::LIST_LIMIT", count) }
