# Steps for features/funds/commitments/capital_commitment_concurrent_updates.feature
# (openspec/changes/remove-capital-commitment-optimistic-lock/design.md#worked-examples)
#
# "Changed by another process" = the commitment is touched through a separate CapitalCommitment object
# after the object under test was loaded. Deterministic: no threads, no sleeps.

def ccu_touch_elsewhere(commitment_id)
  CapitalCommitment.find(commitment_id).touch
end

# A doc-gen run that loaded its commitments earlier: CapitalCommitmentDocJob#models answers with the objects held
# here instead of loading fresh ones, as a run does that started before another process changed them
def ccu_run_loaded(template_name, commitment_id: nil)
  allow_any_instance_of(CapitalCommitmentDocJob).to receive(:models).and_return(@ccu_loaded)
  tkv_run(CapitalCommitmentDocJob, @fund.id, commitment_id, @user.id, template_id: tkv_document(template_name).id)
end

# A copy of the commitment of its own: tkv_commitment hands back one shared object, reloaded on every call
def ccu_load(name)
  CapitalCommitment.find(tkv_commitment(name).id)
end

Given("a generation run for {string}'s commitment has loaded it") do |name|
  @ccu_loaded = [ccu_load(name)]
end

Given("a fund-wide generation run has loaded the fund's commitments") do
  @ccu_loaded = CapitalCommitment.where(fund_id: @fund.id).order(:id).to_a
end

Given("{string}'s commitment is loaded") do |name|
  @ccu_held = ccu_load(name)
end

Given("{string}'s commitment is changed by another process") do |name|
  ccu_touch_elsewhere(tkv_commitment(name).id)
end

When("the loaded generation run for {string} finishes") do |template_name|
  ccu_run_loaded(template_name, commitment_id: @ccu_loaded.first.id)
end

When("the loaded fund-wide generation run for {string} finishes") do |template_name|
  ccu_run_loaded(template_name)
end

# The commitment's documents generated from the template that are not signed
Then("{string}'s commitment has exactly one unsigned document from {string}") do |name, template_name|
  generated = tkv_generated(tkv_commitment(name), template_name)
  expect(generated.where.not(owner_tag: %w[Signed signed]).count).to eq(1)
end

When("a document is saved against {string}'s commitment as it was first loaded") do |name|
  @ccu_updated_at = ccu_load(name).updated_at
  travel 1.second
  @ccu_document = Document.create!(entity: @ccu_held.entity, user: @user, owner: @ccu_held, name: "Side letter",
                                   folder: @ccu_held.document_folder,
                                   file: File.new("public/sample_uploads/rta_demo_fund_11_success.pdf", "r"))
end

Then("the document is saved and {string}'s last-updated time moved forward") do |name|
  expect(@ccu_document).to be_persisted
  expect(ccu_load(name).updated_at).to be > @ccu_updated_at
end

When("{string}'s commitment is saved twice from separately loaded copies") do |name|
  first = ccu_load(name)
  second = ccu_load(name)
  first.update!(virtual_bank_account: "VBA-1001")
  second.update!(esign_emails: "signer@example.com")
end

Then("{string}'s commitment keeps both saved values") do |name|
  commitment = ccu_load(name)
  expect([commitment.virtual_bank_account, commitment.esign_emails]).to eq(["VBA-1001", "signer@example.com"])
end

# FundRatiosJob touches the commitment it loaded at the start once the (long) calculation is done; the commitment
# is changed by another process during that calculation
When("fund ratios are calculated for {string}'s commitment while it is changed by another process") do |name|
  commitment = tkv_commitment(name)
  touched = false
  # The XIRR value is not under test; the xirr_py service it comes from is not part of this suite
  allow_any_instance_of(XirrApi).to receive(:xirr).and_return(0.0)
  allow_any_instance_of(FundRatiosJob).to receive(:calc_fund_ratios).and_wrap_original do |original, *args|
    result = original.call(*args)
    unless touched
      touched = true
      ccu_touch_elsewhere(commitment.id)
    end
    result
  end
  @ccu_notices = []
  allow_any_instance_of(FundRatiosJob).to receive(:notify) { |_job, message, *_rest, **opts| @ccu_notices << [message, opts[:level] || "success"] }
  @ccu_error = nil
  begin
    FundRatiosJob.perform_now(@fund.id, commitment.id, Time.zone.today, @user.id, false)
  rescue StandardError => e
    @ccu_error = e
  end
  expect(touched).to be(true), "the ratio calculation never ran: #{@ccu_error&.class}: #{@ccu_error&.message}"
end

Then("the ratio calculation completed without an error") do
  expect(@ccu_error).to be_nil
  expect(@ccu_notices.map(&:last)).not_to include("danger")
  expect(@ccu_notices.map(&:first).join).to include("ratio calculations are now complete")
end

# E6 — the statement CapitalCommitmentsController#generate_soa starts for "Investing Entity": KycDocGenJob for the
# commitment's KYC, saved to the commitment. The commitment is changed by another process just before the
# statement is saved to it (DocumentGeneratorBase#upload asks the template for its e-signatures between its
# reload of the commitment and the save).
When("the Investing Entity statement {string} is generated from {string}'s commitment while it is changed by another process") do |template_name, name|
  commitment = tkv_commitment(name)
  touched = false
  allow_any_instance_of(Document).to receive(:e_signatures_for).and_wrap_original do |original, model|
    result = original.call(model)
    if !touched && model.is_a?(CapitalCommitment)
      touched = true
      ccu_touch_elsewhere(model.id)
    end
    result
  end
  tkv_run(KycDocGenJob, commitment.investor_kyc_id, [tkv_document(template_name).id], "2020-01-01", "2021-01-01", @user.id,
          entity_id: commitment.entity_id, options: { fund_id: commitment.fund_id, capital_commitment_id: commitment.id })
  expect(touched).to be(true)
end

Then("{string}'s commitment's Investor Statements folder has the {string} statement") do |name, template_name|
  commitment = tkv_commitment(name)
  statements = tkv_generated(commitment, template_name)
  expect(statements.count).to eq(1)
  expect(statements.first.folder.name).to eq("Investor Statements")
end
