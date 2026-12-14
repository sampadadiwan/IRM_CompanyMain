# Steps for: features/kyc/kyc_new_kyc_form_type.feature
#
# A new KYC must be saved on the form it was started on, whichever route creates it. The form types and their
# keys ("individual", "non individual", "GIFT", "SEBI", "shared") come from kyc_type_switch_custom_fields_steps.rb.

# The firm's setup that decides which screen "New KYC" opens:
#  - "the full form"            : nothing on - the KYC wizard itself (investor_kycs/_form)
#  - "the KRA lookup" / "the CKYC lookup" / "the CKYC and KRA lookup": the registry lookup form first
#    (investor_kycs/_initial_form, posts to compare_kyc_datas) - the route that lost the chosen form
#  - "the doc-first wizard"     : the document upload form first (investor_kycs/_doc_first_upload)
Given("new KYCs go through {string}") do |route|
  case route
  when "the full form"
    nil
  when "the KRA lookup"
    step "only KRA is enabled for the entity"
  when "the CKYC lookup"
    step "CKYC is enabled for the entity with a valid FI code"
  when "the CKYC and KRA lookup"
    step "CKYC and KRA are enabled for the entity with a valid FI code"
  when "the doc-first wizard"
    step "the entity has kyc_doc_first_wizard enabled"
    step "there is a KycDocExtractorAgent with PAN and address extraction rules for the entity"
    # The upload runs extraction (inline job): answer it without a real LLM call
    step 'the LLM will read the PAN "ABCDE1234F" and the address "12 MG Road" from the documents'
  else
    raise ArgumentError, "Unknown new KYC route: #{route}"
  end
end

# A firm with only the older generic form type: removes the Background's per-type Default form types
Given("the entity has no Individual or Non Individual KYC form type") do
  FormType.where(entity_id: @entity.id, name: %w[IndividualKyc NonIndividualKyc]).destroy_all
end

# The stakeholder page's KYC tab "New KYC" dropdown (investor_kycs/_index.html.erb): one link per form type -
# "Individual (GIFT)" - when a KYC type has several, a plain "Individual" when it has one. exact: "Individual
# (Default)" is also part of "Non Individual (Default)"
When("I start a new KYC from the {string} New KYC link") do |label|
  @kyc_ids_before = InvestorKyc.where(investor_id: @investor.id).pluck(:id)
  visit(investor_path(@investor))
  click_tab("KYC")
  click_on("New KYC")
  click_link(label, exact: true)
end

# Creates the KYC on whichever screen the route opened, and waits for the page the save lands on
When("I finish the new KYC through {string}") do |route|
  case route
  when "the full form"
    # The wizard's Save (kyc_data.rb pages through it), then the show page's flash
    step "I save the KYC form"
    expect(page).to have_content("Investor kyc was successfully saved")
  when "the KRA lookup", "the CKYC lookup", "the CKYC and KRA lookup"
    # Matched on the name's end: the param key is the KYC's class (individual_kyc / non_individual_kyc)
    find("[name$='[PAN]']").fill_in(with: "ABCDE1234F")
    # Skip the registry call: the KYC is created by the same save (compare_kyc_datas) either way. The button's
    # value is the same whatever its label says ("Continue without KRA" when CKYC is off)
    click_button("Continue without CKYC/KRA")
    expect(page).to have_content("CKYC/KRA skipped")
    expect(page).to have_current_path(%r{/investor_kycs/\d+/edit})
  when "the doc-first wizard"
    step 'I upload "pan_card.pdf" for the Tax ID document field'
    click_on("Continue to Fill Form →")
    # Extraction runs inline, then the processing page sends us to the KYC's edit page
    expect(page).to have_current_path(%r{/investor_kycs/\d+/edit}, wait: 20)
  else
    raise ArgumentError, "Unknown new KYC route: #{route}"
  end
end

# The one KYC this scenario created, read fresh from the DB: its STI type and the form type it was saved on
Then("the new KYC is saved as {string} on the {string} form type") do |kyc_type_label, key|
  created = InvestorKyc.where(investor_id: @investor.id).where.not(id: @kyc_ids_before || []).to_a
  expect(created.size).to eq(1), "Expected one new KYC for the investor, found #{created.size}"

  kyc = created.first
  expect(kyc.type).to eq("#{kyc_type_label.delete(' ')}Kyc")
  expected = kyc_switch_form(key)[:form_type]
  expect(kyc.form_type_id).to eq(expected.id),
                              "Saved on form type #{kyc.form_type_id} (#{kyc.form_type&.name} #{kyc.form_type&.tag}), " \
                              "expected #{expected.id} (#{expected.name} #{expected.tag})"
end

# "Send KYC to Stakeholder" (investor_kycs#create_and_send_kyc_to_investor): the form picked in its popup
When("I send a new KYC to the stakeholder on the {string} form") do |form_label|
  @kyc_ids_before = InvestorKyc.where(investor_id: @investor.id).pluck(:id)
  step %(I send a KYC request to the investor on the "#{form_label}" form)
end
