# Steps for features/documents/doc_gen_document_date_locale.feature

# I18n.default_locale is process-wide: put it back so later scenarios in this worker are unaffected
Before("@site_locale") { @site_locale_was = I18n.default_locale }
After("@site_locale") { I18n.default_locale = @site_locale_was }

Given("the site's default locale is {string}") do |locale|
  I18n.default_locale = locale.to_sym
end

Given("the fund has a {string} template {string} showing the fields {string}") do |owner_tag, name, fields|
  path = date_fields_template(fields.split(",").map(&:strip))
  Document.create!(name:, owner_tag:, template: true, owner: @fund, entity_id: @fund.entity_id, user: @user,
                   folder: @fund.document_folder, file: File.open(path, "rb"))
end

When("I generate the statement {string} for {word} to {word} from {string}'s commitment page") do |template_name, start_date, end_date, investor|
  visit(capital_commitment_path(tkv_commitment(investor)))
  find("#commitment_actions", wait: 15).click
  click_on("Generate Investor Statement")
  expect(page).to have_content("Generate Investor Statement For", wait: 15)
  select(template_name, from: "capital_commitment_template_name")
  fill_in("capital_commitment_start_date", with: Date.iso8601(start_date))
  fill_in("capital_commitment_end_date", with: Date.iso8601(end_date))
  click_on("Generate Investor Statement")
  # Jobs run inline in Cucumber: the redirect lands once generation is done
  expect(page).to have_content(/generation/i, wait: 45)
end

# Sets @generated_date_doc for "the generated document shows {string}" (doc_gen_date_fields_steps.rb)
Then("{string}'s generated document is dated today as {string}") do |investor, format|
  eventually(timeout: 30) do
    @generated_date_doc = Document.not_templates.where(owner: tkv_commitment(investor), owner_tag: "Generated").order(:id).last
    expect(@generated_date_doc).to be_present, "no document was generated for #{investor}"
  end
  expect(generated_date_lines(@generated_date_doc)).to include("date: #{Time.zone.today.strftime(format)}")
end
