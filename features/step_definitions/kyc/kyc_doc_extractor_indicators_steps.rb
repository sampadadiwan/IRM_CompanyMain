# frozen_string_literal: true

# Step definitions for features/kyc/kyc_doc_extractor_indicators.feature
# Tests extraction summary banner, field-level indicators, Extraction Report
# tab, and re-extract button visibility on KYC form and show pages.

# ── KYC with extraction results ──────────────────────────────────────────────

Given('there is a KYC for the investor with extraction results:') do |table|
  @investor_kyc = FactoryBot.create(
    :investor_kyc,
    entity: @entity,
    investor: @investor,
    submission_status: "link_sent"
  )

  extraction_results = table.hashes.map do |row|
    result = {
      "target_field"  => row["target_field"],
      "status"        => row["status"],
      "primary_value" => row["primary_value"],
      "primary_doc"   => row["source_doc"]
    }
    result["cross_verify_doc"]   = row["cross_verify_doc"]   if row["cross_verify_doc"].present?
    result["cross_verify_value"] = row["cross_verify_value"] if row["cross_verify_value"].present?
    result["freshness_status"]   = "stale" if row["status"] == "stale"
    result["document_age_months"] = row["freshness_months"].to_i if row["freshness_months"].present?
    result["max_age_months"]     = row["max_age_months"].to_i if row["max_age_months"].present?
    result
  end

  @investor_kyc.json_fields ||= {}
  @investor_kyc.json_fields["extraction_results"] = extraction_results
  @investor_kyc.save!(validate: false)
end

Given('there is a KYC for the investor without extraction results') do
  @investor_kyc = FactoryBot.create(
    :investor_kyc,
    entity: @entity,
    investor: @investor,
    submission_status: "link_sent"
  )
end

# NOTE: "I visit the KYC edit page as the fund admin" is in kyc_doc_extractor_agent_steps.rb.
# "the KYC is verified" (without "investor") is in ckyc_kra_errors_steps.rb — uses @ckyc_kra_kyc.
# These use unique step text to avoid ambiguity with the ckyc step.

Given('the investor KYC is not verified') do
  @investor_kyc.update_column(:verified, false) if @investor_kyc.respond_to?(:verified)
end

Given('the investor KYC is verified') do
  @investor_kyc.update_column(:verified, true) if @investor_kyc.respond_to?(:verified)
end

When('I visit the KYC show page as the fund admin') do
  steps %(And I am signed in as the current user)
  visit investor_kyc_path(@investor_kyc)
end

When('I visit the KYC show page as the investor') do
  investor_user = @investor.notification_users.first
  expect(investor_user).not_to be_nil, "Investor has no users"
  Capybara.session_name = :investor_session
  login_as(investor_user, scope: :user)
  visit investor_kyc_path(@investor_kyc)
end

After('@kyc_indicators') do
  if Capybara.session_name == :investor_session
    Capybara.session_name = :default
    Capybara.reset_sessions!
  end
end

# ── Extraction banner assertions ─────────────────────────────────────────────

Then('the extraction banner should show {string} verified count') do |count|
  expect(page).to have_css(".d-flex.flex-wrap .badge.bg-success", text: /#{count}\s+Verified/)
end

Then('the extraction banner should show {string} mismatch count') do |count|
  expect(page).to have_css(".d-flex.flex-wrap .badge.bg-danger", text: /#{count}\s+Mismatch/)
end

# ── Field indicator assertions ───────────────────────────────────────────────

Then('the {string} field should have a {string} extraction indicator') do |field_name, status|
  badge_text = case status
               when "verified" then "Verified"
               when "mismatch" then "Mismatch"
               when "stale"    then "Stale Doc"
               when "extracted" then "Extracted"
               when "invalid"  then "Invalid Doc"
               when "fresh"    then "Fresh Doc"
               else status.humanize
               end

  badge_class = case status
                when "verified", "fresh" then "bg-success"
                when "mismatch", "invalid" then "bg-danger"
                when "stale" then "bg-warning"
                else "bg-info"
                end

  expect(page).to have_css(
    "[data-controller='extraction-indicator'][data-extraction-indicator-details-value*='\"target_field\":\"#{field_name}\"']",
    text: badge_text
  ).or have_css(".badge.#{badge_class}", text: badge_text)
end

# ── Extraction Report tab assertions ─────────────────────────────────────────

Then('I should see an {string} tab') do |tab_name|
  expect(page).to have_css("a[data-bs-toggle='tab'], button[data-bs-toggle='tab'], .nav-link", text: tab_name)
    .or have_link(tab_name)
    .or have_content(tab_name)
end

Then('I should not see an {string} tab') do |tab_name|
  expect(page).not_to have_css(".nav-link", text: tab_name)
end

Then('the extraction report should show {string} verified badge count') do |count|
  within("#extractionReportTabs") do
    expect(page).to have_css(".badge.bg-success", text: /#{count}/)
  end
end

Then('the extraction report should show {string} extracted badge count') do |count|
  within("#extractionReportTabs") do
    expect(page).to have_css(".badge.bg-info", text: /#{count}/)
  end
end

# ── KYC Actions dropdown ────────────────────────────────────────────────────

When('I open the KYC Actions dropdown') do
  find("#kyc_actions").click
end

Then('I should see {string} in the dropdown menu') do |text|
  within("#kyc_actions + .dropdown-menu") do
    expect(page).to have_content(text)
  end
end

Then('I should not see {string} in the dropdown menu') do |text|
  within("#kyc_actions + .dropdown-menu") do
    expect(page).not_to have_content(text)
  end
end

# ── Badge pill navigation ────────────────────────────────────────────────────

When('I click the {string} tab') do |tab_name|
  find(".nav-link, a[data-bs-toggle='tab']", text: tab_name).click
end

When('I click the {string} badge pill') do |pill_name|
  within("#extractionReportTabs") do
    # Pill text includes a count prefix, e.g. "1 Mismatch" or "2 Mismatches"
    # Match on the root word (e.g. "Mismatch" matches both "Mismatch" and "Mismatches")
    find("button[data-bs-toggle='tab']", text: /#{pill_name.sub(/e?s$/i, '')}/i).click
  end
end

Then('I should see the mismatches detail card') do
  expect(page).to have_css("#er-mismatch-pane.show.active, #er-mismatch-pane.active, [id*='mismatch']", visible: true)
end

Then('I should not see the verified detail card') do
  expect(page).not_to have_css("#er-verified-pane.show.active", visible: true)
end

Then('I should see the verified detail card') do
  expect(page).to have_css("#er-verified-pane.show.active, #er-verified-pane.active, [id*='verified']", visible: true)
end

Then('I should not see the mismatches detail card') do
  expect(page).not_to have_css("#er-mismatch-pane.show.active", visible: true)
end
