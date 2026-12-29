# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += %i[
  passw email secret token _key crypt salt certificate otp ssn cvv cvc
  signed_id
]
# LP mobile app sign-in: the one-time code and the signed 2FA challenge (token / *_token are
# already covered by "token" above). Exact match for "code" — a partial match would also hide
# call_code, country codes and every other *_code param in the logs.
Rails.application.config.filter_parameters += [/\Acode\z/, :challenge]
# E8: the Zoho Self Client grant code redeemed on the company's Zoho eSign panel (client_secret is
# already covered by "secret" above).
Rails.application.config.filter_parameters += [:grant_code]
# Integration connections (openspec/changes/integration-connections, Security item 21): the encrypted
# grant (tokens, Slack webhook URLs) never appears in logs, exception mail or #inspect. The OAuth
# callback's code is covered by \Acode\z above.
Rails.application.config.filter_parameters += %i[credentials webhook_url]
# L8-H / L8-1 (docs/security/security_review_2026_10.md, L8): KYC and bank PII, shown as [FILTERED]
# in request logs, exception mail and ActiveRecord #inspect (Rails copies this list into
# ActiveRecord::Base.filter_attributes). Symbols match as substrings, so the short keys are anchored
# regexps: a bare :pan would also hide company_name, company_id and every other *pan* key, and a
# bare :ifsc / :birth_date would not stay confined to the fields that hold the value.
#   \Apan\z        — the PAN column on investors / entities, not company_*
#   \Aifsc         — ifsc_code (and ifsc), not unrelated keys that merely contain the letters
#   \Abirth_date\z — the date of birth, not e.g. birth_date_verified flags
# The remaining keys are distinctive enough to match as substrings (aadhaar_number, passport_no, ...).
# M1 (OWASP 2026-11): case-insensitive. The column is "PAN" on investor_kycs, offers, interests, kyc_data and
# aml_reports, and "IFSC_code" too; a Regexp filter matches case-sensitively, so the L8 filters left both in
# every KYC submit's log line and in exception emails.
Rails.application.config.filter_parameters += [
  /\Apan\z/i, /\Aifsc/i, /\Abirth_date\z/,
  :bank_account_number, :aadhaar, :pan_card_data, :address_proof_data, :bank_routing_info,
  :virtual_bank_account, :passport,
  # kyc-aba-routing-number — the LP's US routing number, filtered like ifsc_code
  :aba_routing_number,
  # us-spv-investor-onboarding E23 — the US SSN / EIN, on KYCs and on the W-9 / W-8 form
  /\Atax_id\z/i
]

# CKYC 2.0 (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, Security item 21): the registration details (names, addresses,
# proof of address number), the face check photo, the consent form file and Digio's registration snapshot.
# \Aphoto\z is anchored so photo_document_id and other *photo* keys stay readable.
Rails.application.config.filter_parameters += [
  :ckyc_details, :ckyc_number, :kra_app_no, /\Aphoto\z/, :b64_photo, :base64_file, :poa_number, :request_snapshot
]

# M2 (OWASP 2026-11): request credentials in exception emails. The email's Environment section prints
# request.filtered_env, which these filters apply to, and none of them matched the cookie or bearer token, so a
# reader of the error inbox could take over the session (or 30-day API token) of whoever hit the error.
#   HTTP_COOKIE / HTTP_AUTHORIZATION — the raw headers
#   rack.request.cookie_* / action_dispatch.cookies / rack.session — the same values, parsed
#   signed_id — magic-link and shared-link tokens in params (also hidden from request logs)
Rails.application.config.filter_parameters += [
  /\AHTTP_COOKIE\z/, /\AHTTP_AUTHORIZATION\z/, /\Arack\.request\.cookie_(hash|string)\z/,
  /\Aaction_dispatch\.cookies\z/, /\Arack\.session\z/, :signed_id
]

# L8-H — the list above reaches ActiveRecord #inspect only through Rails' "set_filter_attributes"
# on_load hook, which copies config.filter_parameters as they stand when ActiveRecord::Base loads.
# Here that is at Bundler.require time (devise-api's `Devise::Api::Token < ActiveRecord::Base`),
# before any config/initializers run, so the copy was empty and #inspect printed PAN, passwords
# and every other key in clear. Re-sync once every initializer has added its keys.
Rails.application.config.after_initialize do
  ActiveRecord::Base.filter_attributes |= Rails.application.config.filter_parameters
end
# distribution-payout-files (design Security items 11, 21): the fund's own bank account on its payout file format
# (encrypted at rest) never appears in request logs, exception mail or #inspect.
Rails.application.config.filter_parameters += [:offset_account_number]
# ckyc-direct-cersai-1-3 (Security item 21): a fund's CERSAI signing key, pasted into Admin › CKYC connections.
# "_key" above happens to match it too; named here so it stays filtered if that entry ever narrows.
Rails.application.config.filter_parameters += [/signing_private_key/i]
# kra-direct-cvl (Security item 21): a fund's CVL login keys, typed into Admin › KRA connections. "_key" above
# happens to match them too; named here so they stay filtered if that entry ever narrows.
Rails.application.config.filter_parameters += [/aes_key/i, /api_key/i]

# Passkeys and Outbox approvals (add-jarvis-outbox, lld.md > External Integrations): the browser's credential / assertion JSON and
# the agent's note never appear in logs. (Exact keys, anchored: a bare :note would also hide notes, notification and every other *note* key.)
Rails.application.config.filter_parameters += [/\Aassertion\z/, /\Acredential\z/, /\Apublic_key\z/, /\Anote\z/]

# smart-email-filing (design Security): the random code in a record's address is the permission to file on it, so it never
# appears in logs, exception mail or #inspect.
Rails.application.config.filter_parameters += [/\Alocal_part\z/]

# Jarvis routing (add-jarvis-slow-brain, lld.md > Controllers): the question the user typed or said is posted as `text`; it never appears in logs.
Rails.application.config.filter_parameters += [/\Atext\z/]

# debt-fund-management (X31): a loan described in words, its corrections, and what went to the AI never appear in logs, exception
# mail or #inspect. The whole form is filtered; a bare :description or :input would hide those keys everywhere else too.
Rails.application.config.filter_parameters += [/\Aloan_terms_draft\z/, /\Asent_context\z/]

# us-spv-vehicle-and-conversion (Security item 21): an SPV's tax id. Anchored: a bare :ein would hide every *ein* key.
Rails.application.config.filter_parameters += [/\Aein\z/i]
