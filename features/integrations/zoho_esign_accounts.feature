@zoho-http @integrations
Feature: Zoho eSign — the company's own Zoho account

  Sending, tracking, extending, reminding and cancelling documents through Zoho Sign. Zoho is a
  WebMock fake (features/support/zoho_sign_stub.rb). Each scenario names its worked example in
  openspec/changes/zoho-esign-production-ready/design.md#worked-examples.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  And the user has role "company_admin"
  And the esign provider is "Zoho"
  And there is an approved Zoho document "Arka Fund I - Q3 Statement"

# H5 — zoho-esign/Successful send; zoho-sign-connections/Sent after connecting; Calls go to the chosen region
Scenario: A company with its own Zoho account in the US sends through it
  Given the company has connected its Zoho account in "com"
  And the document is to be signed by "rohan@example.com,priya@example.com"
  And the document's Zoho expiration is set to "30" days with reminders every "7" days
  When the document is sent for Zoho eSign
  Then the Zoho request was created at "sign.zoho.com"
  And every Zoho call went to "accounts.zoho.com" or "sign.zoho.com"
  And the document's eSign expiry date is "D+30"

# E9 — zoho-sign-connections/Sent before connecting
Scenario: A document sent before the company connected keeps using CapHive's account
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And the company has connected its Zoho account in "com"
  And the document was sent 60 seconds before the company connected
  And Zoho's call log is cleared
  When the daily eSign status check runs
  Then every Zoho call went to "accounts.zoho.in" or "sign.zoho.in"
  And the document's eSign status is "inprogress"

# E10 — zoho-sign-connections/Sent after connecting (exactly at the cutover)
Scenario: A document sent at the moment the company connected uses the company's account
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And the company has connected its Zoho account in "com"
  And the document was sent exactly when the company connected
  And Zoho's call log is cleared
  When the daily eSign status check runs
  Then every Zoho call went to "accounts.zoho.com" or "sign.zoho.com"

# E11 — zoho-sign-connections/Sent before connecting (one second before)
Scenario: A document sent one second before the company connected uses CapHive's account
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And the company has connected its Zoho account in "com"
  And the document was sent 1 second before the company connected
  And Zoho's call log is cleared
  When the daily eSign status check runs
  Then every Zoho call went to "accounts.zoho.in" or "sign.zoho.in"

# E12 — zoho-esign/Token not reused after reconnect
Scenario: New credentials get a new access token
  Given Zoho access tokens are cached
  And the company has connected its Zoho account in "com"
  And the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the daily eSign status check runs
  And the company reconnects with new credentials
  And the daily eSign status check runs
  Then Zoho issued access tokens for refresh tokens "arka-refresh-token,arka-refresh-token-2"

# X8 — zoho-sign-connections/Credentials revoked
Scenario: Zoho rejecting the company's credentials during the daily check
  Given the company has connected its Zoho account in "com"
  And 3 documents are out for signature on the company's Zoho account
  And Zoho will refuse "get" with status 401
  When the daily eSign status check runs
  Then the company's Zoho connection is "needs_reauth"
  And the company admins are emailed once that the Zoho account needs reconnecting
  And the documents out for signature keep their status "inprogress"

# X11 — zoho-sign-connections/Sending blocked while reconnect is needed
Scenario: Sending is refused while the company's Zoho account needs reconnecting
  Given the company has connected its Zoho account in "com"
  And the company's Zoho account needs reconnecting
  And the document is to be signed by "rohan@example.com,priya@example.com"
  When the document is sent for Zoho eSign
  Then nothing was sent to Zoho
  And the sender is alerted with "Zoho account needs to be reconnected. Contact CapHive support to reconnect it."
