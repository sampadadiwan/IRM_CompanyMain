# frozen_string_literal: true

# Steps for features/security/shared_link_revocation.feature (SG1, SG3) and the SG2 scenarios in
# features/core/approval.feature.
# Design and worked examples: docs/security/privilege_login_as_signed_links_fixes.md
#
# Links are opened from the email the app actually sent (so the token is the one the app minted),
# or, for SG3-H1, minted here with the verifier the app used BEFORE the change, exactly as a link
# still sitting in someone's inbox was signed.

module SharedLinkRevocationHelpers
  # The path + query of the link whose text is link_text in the newest email sent to address.
  # Only the path is kept: mailers build absolute URLs on the firm's subdomain
  # (<sub_domain>.localhost:<port>), and the browser must stay on the Capybara server's host.
  def slr_emailed_link_path(address, link_text, href_includes: nil)
    href = nil
    eventually do
      # Newest email first, so a resent email wins over an older one
      href = emails_sent_to(address).reverse.filter_map do |mail|
        # mail.body is the email's HTML (capybara-email picks the html part of a multipart mail)
        anchor = Nokogiri::HTML(mail.body.to_s).css("a").find do |a|
          a.text.strip == link_text && (href_includes.nil? || a["href"].to_s.include?(href_includes))
        end
        anchor&.[]("href")
      end.first
      expect(href).to be_present, "no \"#{link_text}\" link in the #{emails_sent_to(address).size} email(s) sent to #{address}"
    end
    # Drop scheme and host, keep path and query string
    uri = URI.parse(href)
    [uri.path, uri.query].compact.join("?")
  end

  # The token a workflow "Review & Respond" path carries (/workflow_magic_links/:token)
  def slr_workflow_token_from(path)
    # The token is the last path segment, URL-escaped by the route helper. unescape_path, not
    # CGI.unescape: a "+" in the Base64 token is a literal plus in a path, never a space.
    Rack::Utils.unescape_path(URI.parse(path).path.split("/").last)
  end
end
World(SharedLinkRevocationHelpers)

# ── Access changes made by the fund ────────────────────────────────────────────

# The fund removes the contact's investor access (InvestorAccessesController#destroy calls destroy)
Given("the investor user's access to the investor is removed") do
  accesses = InvestorAccess.where(investor_id: @investor.id, user_id: @investor_user.id)
  # There must be something to remove, or the scenario proves nothing
  expect(accesses).to exist
  accesses.find_each(&:destroy!)
  # No approved access to this investor is left for the user
  expect(InvestorAccess.approved.where(investor_id: @investor.id, user_id: @investor_user.id)).not_to exist
end

# The fund removes the contact from the portfolio company (its InvestorAccess, as above)
Given("the portco user's access to the portfolio company is removed") do
  portco = @portfolio_company || Investor.find(@kpi_report.portfolio_company_id)
  accesses = InvestorAccess.where(investor_id: portco.id, user_id: @portco_user.id)
  # There must be something to remove, or the scenario proves nothing
  expect(accesses).to exist
  accesses.find_each(&:destroy!)
  # No approved access to the portfolio company is left for the user
  expect(InvestorAccess.approved.where(investor_id: portco.id, user_id: @portco_user.id)).not_to exist
end

# An admin deactivates the contact's account (a saved update, as the user page does, so the
# model's callbacks run)
Given("the investor user's account has been deactivated") do
  @investor_user.update!(active: false)
  # The account is now inactive
  expect(@investor_user.reload.active).to be(false)
end

# ── SG1 — links sent by the app ────────────────────────────────────────────────

# The report page's "Send upload request": SendPortcoNotificationJob for this exact report, which
# emails the portfolio company's approved contacts a "Fill KPI Report" link
Given("the fund sends the KPI report's upload request to the portfolio company") do
  SendPortcoNotificationJob.perform_now([@kpi_report.portfolio_company_id], user_id: @user.id, kpi_report_id: @kpi_report.id)
  # The report moved to link_sent, so the email really went out
  expect(@kpi_report.reload.status).to eq("link_sent")
end

# Opens the KYC email's link in a clean browser session (no cookies), as an investor who is not
# signed in would
When("the investor user opens the {string} link from their KYC email") do |link_text|
  # The link the app put in the email it sent this contact (InvestorKycMailer, 30-day token)
  path = slr_emailed_link_path(@investor_user.email, link_text, href_includes: "signed_id")
  # Fresh session; @kyc_magic_link's After hook switches back
  Capybara.session_name = :kyc_magic_link
  visit(path)
end

# Opens the KPI reminder email's link in a clean browser session, as a contact who is not signed in
When("the portco user opens the {string} link from their KPI reminder email") do |link_text|
  # The link the app put in the reminder it sent this contact (KpiReportsMailer#send_reminder)
  path = slr_emailed_link_path(@portco_user.email, link_text, href_includes: "signed_id")
  # Fresh session; @kpi_magic_link's After hook switches back
  Capybara.session_name = :magic_link
  visit(path)
end

# ── SG3 — links minted before the signing change ───────────────────────────────

# What ApplicationRecord.signed_id_for_user did before SG3: the raw secret_key_base, default digest,
# purpose :shared_access, 30 days as InvestorKycMailer asks
Given("the investor user has a KYC link minted before the signing change") do
  legacy = ActiveSupport::MessageVerifier.new(Rails.application.secret_key_base)
  @slr_kyc_signed_id = legacy.generate(
    { record_id: @investor_kyc.id, email: @investor_user.email, model: "InvestorKyc" },
    expires_in: 30.days, purpose: :shared_access
  )
  # The new derived-key verifier does not accept it on its own, so opening it exercises the fallback
  expect(Rails.application.message_verifier(:shared_access).verified(@slr_kyc_signed_id, purpose: :shared_access)).to be_nil
end

# Opens that link in a clean browser session, as the investor would from their inbox
When("the investor user opens that KYC link") do
  # Fresh session; @kyc_magic_link's After hook switches back
  Capybara.session_name = :kyc_magic_link
  visit(edit_investor_kyc_path(id: :shared, signed_id: @slr_kyc_signed_id))
end

# What DocShareTokenService did before SG3: credentials SECRET_KEY_BASE, SHA256, purpose
# 'doc_share_token', 30 days. Stored where the doc share view steps read the token from.
Given("the doc share has a token minted before the signing change") do
  legacy = ActiveSupport::MessageVerifier.new(Rails.application.credentials["SECRET_KEY_BASE"], digest: "SHA256")
  @doc_share_token_string = legacy.generate(@doc_share.id, purpose: "doc_share_token", expires_in: DocShareTokenService::DEFAULT_TTL)
  # The new derived-key verifier does not accept it on its own, so opening it exercises the fallback
  expect(Rails.application.message_verifier(DocShareTokenService::VERIFIER_NAME).verified(@doc_share_token_string, purpose: "doc_share_token")).to be_nil
end

# What WorkflowMagicLinkGenerate did before SG3: credentials SECRET_KEY_BASE, SHA256, purpose
# 'workflow_magic_link', no expiry — for the named actor on the instance's current step
Given("{string} has a workflow link for the current step minted before the signing change") do |email|
  actor = User.find_by!(email:, entity: @entity)
  legacy = ActiveSupport::MessageVerifier.new(Rails.application.credentials["SECRET_KEY_BASE"], digest: "SHA256")
  @slr_workflow_token = legacy.generate(
    { actor_id: actor.id, instance_id: @instance.id, step_position: @instance.current_step_position },
    purpose: WorkflowMagicLinkAction::PURPOSE
  )
  # The new derived-key verifier does not accept it on its own, so opening it exercises the fallback
  expect(Rails.application.message_verifier(WorkflowMagicLinkAction::VERIFIER_NAME).verified(@slr_workflow_token, purpose: WorkflowMagicLinkAction::PURPOSE)).to be_nil
end

# ── SG3 — workflow and doc share links in the browser ──────────────────────────

# Opens the "Review & Respond" link of the step-activation email sent to the actor at launch
When("{string} opens the {string} link from their workflow email") do |email, link_text|
  # The link the app put in the email (WorkflowMailer#step_activation)
  path = slr_emailed_link_path(email, link_text, href_includes: "workflow_magic_links")
  # Kept for the swapped-token steps below
  @slr_workflow_token = slr_workflow_token_from(path)
  visit(path)
end

# Opens the workflow link held in @slr_workflow_token (emailed or minted before the change)
When("I open the workflow link") do
  visit(workflow_magic_link_path(@slr_workflow_token))
end

# The doc share's token pasted into a workflow link
When("I open the workflow link with the doc share's token") do
  visit(workflow_magic_link_path(@doc_share_token_string))
end

# The workflow link's token pasted into a doc share view link
When("I open the doc share view link with the workflow link's token") do
  visit(view_doc_shares_path(token: @slr_workflow_token))
end

# WorkflowMagicLinkController#show: the step's response form, for the actor the link names
Then("the workflow link page shows the step {string}") do |step_name|
  expect(page).to have_content(step_name)
  expect(page).to have_content("Reviewing as")
  # Not the refused-link page
  expect(page).not_to have_content("This link has expired or is invalid")
end

# WorkflowMagicLinkController#render_invalid_link
Then("the workflow link page says the link is invalid") do
  expect(page).to have_content("This link has expired or is invalid")
  # And no response form
  expect(page).not_to have_content("Reviewing as")
end

# ── SG2 — the approval answer link ─────────────────────────────────────────────

# Opens the approval email's answer link for this status, then confirms on the card — the answer
# is saved only by the card's button (POST), never by opening the link (GET)
When("the investor user confirms {string} from the link in their approval email") do |status|
  # This contact's own email (not Investor#emails, which drops a contact whose access was removed —
  # the email is already in their inbox)
  path = slr_emailed_link_path(@investor_user.email, status, href_includes: "email_response")
  visit(path)
  # Opening the link only shows the confirm card
  expect(page).to have_content("Confirm your response: #{status}")
  click_on("Confirm #{status}")
end
