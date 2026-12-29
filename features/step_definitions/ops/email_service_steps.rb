# frozen_string_literal: true

# Steps for features/ops/email_service.feature. "the settings of ..." is in document_store_steps.rb.
require "aws-sdk-sesv2"

Given("email in the recovery region is {string}") do |state|
  recovery = @store_entry["regions"].keys.without(@store_entry["home"]).sole
  @store_entry["regions"][recovery]["email"]["ready"] = state == "ready"
end

When("a server in {string} works out how to send email") do |region|
  @email_choice = EmailService.choose(site: @store_site.call(region))
  EmailService.apply!(@email_choice, env: @store_env)
end

Then("it sends by {string} through {string}") do |via, region|
  expect([@email_choice.via, @email_choice.region]).to eq([via, region])
end

Then("its bounce tracking is {string} and the email check is {string}") do |tracking, grade|
  expect(@store_env["SES_CONFIGURATION_SET"]).to eq(tracking)
  expect(EmailService.grade(@email_choice).status.to_s).to eq(grade)
end

When("an email to {string}, copied to {string} and hidden to {string}, is sent through the API") do |to, cc, bcc|
  mail = Mail.new(from: "CapHive <support@caphive.com>", to: to, cc: cc, bcc: bcc, subject: "Capital call", body: "Please pay")
  mail["X-SES-CONFIGURATION-SET"] = "tracking-set"
  # Amazon's own library, offline: it still rejects a request Amazon would find malformed
  @email_client = Aws::SESV2::Client.new(region: "ap-south-2", stub_responses: true)
  mail.delivery_method(SesApiDelivery, client: @email_client)
  mail.deliver!
end

Then("Amazon is asked to deliver it to all three") do
  @email_request = @email_client.api_requests.sole[:params]
  expect(@email_request[:destination][:to_addresses]).to contain_exactly("lp@example.com", "cc@example.com", "bcc@example.com")
  expect(@email_request[:from_email_address]).to eq("support@caphive.com")
end

Then("the message is complete, names its bounce tracking and does not reveal {string}") do |hidden|
  raw = @email_request[:content][:raw][:data]
  expect(raw).to include("Subject: Capital call", "Please pay", "CapHive <support@caphive.com>")
  expect(raw).not_to include(hidden)
  expect(@email_request[:configuration_set_name]).to eq("tracking-set")
end

Given("this server is a live {string} server") do |environment|
  config = YAML.safe_load_file(AppRegion::CONFIG)
  rails_env, site = environment.split(".")
  live = AppRegion.site(env: { "CURRENT_SITE" => site.upcase }, rails_env: rails_env, region: config[environment]["home"], config: config)
  allow(EmailService).to receive(:listed_site).and_return(live)
end

When("a bounce report arrives from the topic {string}") do |topic|
  message = build_ses_message("Bounce", tracking_id: SecureRandom.uuid, recipient_email: "lp@example.com", bounce_type: "Permanent")
  @email_webhook = post_ses_notification(message_hash: message, topic_arn: topic)
end

Then("it is answered with {int}") { |status| expect(@email_webhook.last_response.status).to eq(status) }

When("readiness compares live domains {string} with {string}, approval {string}, tracking {string}, switched {string}") do |live, recovery, approval, tracking, switched|
  @email_readiness = EmailService.grade_readiness(approved: approval == "yes", live: live.split(", "), recovery: recovery.split(", "),
                                                    tracking: tracking == "yes", ready: switched == "on")
end

Then("the email readiness is {string} mentioning {string}") do |status, text|
  expect([@email_readiness.status.to_s, @email_readiness.detail]).to match([status, a_string_including(text)])
end
