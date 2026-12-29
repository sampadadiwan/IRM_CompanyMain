# frozen_string_literal: true

# Steps for features/ai/jarvis/jarvis_ops_lookups.feature. Records are saved without validations: only what the lookups read.
module JarvisOpsSteps
  OPS_SWITCHES = %i[enable_approvals enable_import_uploads].freeze

  def ops_approval(fund, title, approved:)
    Approval.new(entity: fund.entity, owner: fund, title:, approved:, due_date: Time.zone.today + 7).tap { |a| a.save!(validate: false) }
  end

  def ops_upload(fund, name, failed:)
    ImportUpload.new(entity: fund.entity, owner: fund, user: @user, name:, import_type: "InvestorKyc", status: "Completed",
                     total_rows_count: 3, processed_row_count: 3 - failed, failed_row_count: failed,
                     row_errors: failed.positive? ? ["Row 2: PAN is missing"] : [], import_file: File.open("public/sample_uploads/investor_kycs.xlsx"))
                .tap { |u| u.save!(validate: false) }
  end

  def ops_obligation(fund, title, due)
    investor = FactoryBot.create(:investor, entity: fund.entity, investor_name: "#{fund.name} LP",
                                            investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{fund.name} LP Family"))
    commitment = CapitalCommitment.new(entity: fund.entity, fund:, investor:, investor_name: investor.investor_name, folio_id: "F-#{fund.id}")
    commitment.save!(validate: false)
    folder = Folder.create!(entity: fund.entity, name: "#{fund.name} side letters", folder_type: :regular)
    document = Document.new(entity: fund.entity, name: "Side Letter", folder:, owner: commitment, user: @user)
    document.file = File.open("public/sample_uploads/GrantLetter.docx")
    document.save!
    letter = SideLetter.new(entity: fund.entity, capital_commitment: commitment, document:)
    letter.save!(validate: false)
    SideLetterObligation.new(entity: fund.entity, side_letter: letter, title:, obligation_type: "reporting", trigger_type: "one_time",
                             review_status: "approved", status: "active", next_due_date: due, owner_team: "ir")
                        .save!(validate: false)
  end

  def ops_rows = jarvis_for_model["data"]
end

World(JarvisOpsSteps)

Given("Demo Capital has Ops records on the funds {string} and {string}") do |first, second|
  firm = jarvis_firm("Demo Capital")
  [firm, @user].each do |holder|
    JarvisOpsSteps::OPS_SWITCHES.each { |flag| holder.permissions.set(flag) }
    holder.save!(validate: false)
  end
  firm.support_agents.set(:side_letter_obligation_agent)
  firm.save!(validate: false)

  @fund_one = jarvis_fund(first)
  @fund_other = jarvis_fund(second)
  [@fund_one, @fund_other].each do |fund|
    ops_approval(fund, "#{fund.name} open approval", approved: false)
    ops_upload(fund, "#{fund.name} bad sheet", failed: 1)
  end
  ops_approval(@fund_one, "Fund 1 done approval", approved: true)
  ops_upload(@fund_one, "Fund 1 good sheet", failed: 0)
  # Still running: no status yet and no rows counted off, which must not read as failed
  ops_upload(@fund_one, "Fund 1 running sheet", failed: 0).update_columns(status: nil, processed_row_count: 0)
  ops_obligation(@fund_one, "Fund 1 ESG report", Time.zone.today + 5)
  ops_obligation(@fund_other, "One ESG report", Time.zone.today + 5)
  EmailBounceEvent.create!(entity_id: firm.id, event_type: "bounce", bounce_type: "Permanent", recipient_email: "lp@example.com",
                           occurred_at: 2.days.ago)
end

Given("Meera holds the approver role") { @user.add_role(:approver) }

When("Meera's approvals, imports and side letter switches are off") do
  JarvisOpsSteps::OPS_SWITCHES.each { |flag| @user.permissions.unset(flag) }
  @user.save!(validate: false)
  firm = @user.entity
  firm.support_agents.unset(:side_letter_obligation_agent)
  firm.save!(validate: false)
end

When("Meera's session allows only {int} lookup") { |count| jarvis_session_of(@user).update!(lookup_limit: count) }

Then("the answer's titles are {string}") { |titles| expect(ops_rows.pluck("title")).to match_array(titles.split(", ")) }

Then("the answer's names are {string}") { |names| expect(ops_rows.pluck("name")).to match_array(names.split(", ")) }

def ops_link(text)
  Nokogiri::HTML5.fragment(@jarvis_json["screen_html"].to_s).css("tbody a").find { |a| a.text.strip == text }&.[]("href")
end

Then("the screen links {string} to its approval") do |title|
  expect(ops_link(title)).to eq("/approvals/#{Approval.find_by!(title:).id}")
end

Then("the screen links {string} to its obligation") do |title|
  expect(ops_link(title)).to eq("/side_letter_obligations/#{SideLetterObligation.find_by!(title:).id}")
end

def ops_how_to = JarvisHowTo.for(User.find(@user.id), reviews: false).flat_map { |section| section[:questions] }

Then("the How to use guide offers {string}") { |question| expect(ops_how_to).to include(question) }

Then("the How to use guide offers no {string}") { |question| expect(ops_how_to).not_to include(question) }
