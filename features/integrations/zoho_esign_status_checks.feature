@zoho-http @integrations
Feature: Zoho eSign — status checks

  Sending, tracking, extending, reminding and cancelling documents through Zoho Sign. Zoho is a
  WebMock fake (features/support/zoho_sign_stub.rb). Each scenario names its worked example in
  openspec/changes/zoho-esign-production-ready/design.md#worked-examples.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  And the user has role "company_admin"
  And the esign provider is "Zoho"
  And there is an approved Zoho document "Arka Fund I - Q3 Statement"

# H9 — zoho-esign/Partially signed
Scenario: A status check finds one signer signed and the other not yet
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And Zoho reports "rohan@example.com" as "SIGNED"
  And Zoho reports "priya@example.com" as "YET_TO_SIGN"
  When the user fetches the eSignature updates
  Then the signer "rohan@example.com" has eSign status "signed"
  And the signer "priya@example.com" has eSign status "requested"
  And the document's eSign status is "inprogress"

# H9 — zoho-esign/Partially signed (signer statuses on the page)
Scenario: The document is partially signed via Zoho
  And the document has "2" e_signatures by Zoho
  Then the document is partially signed via Zoho

# H10 — zoho-esign/Completed once (through a status check)
Scenario: The Zoho eSign completes and the completion certificate is attached
  And the document has "2" e_signatures by Zoho
  Then the document is signed by Zoho and the completion certificate is attached

# E25 — zoho-esign/Expiry reconciled
Scenario: A status check takes Zoho's expiry date
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And Zoho reports the expiry as "15 Dec 2026 18:00"
  When the user fetches the eSignature updates
  Then the document's eSign expiry date is "15 Dec 2026"

# E30 — zoho-esign/Recalled in Zoho
Scenario: A request recalled directly in Zoho shows Cancelled and can be resent
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And Zoho reports the request as "recalled"
  When the user fetches the eSignature updates
  Then the document's eSign status is "cancelled"
  And the document can be sent again

# X23 — zoho-esign/Unknown status
Scenario: A Zoho status the app does not know changes nothing and is logged
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And Zoho reports the request as "paused"
  And Zoho reports "rohan@example.com" as "ON_HOLD"
  When the user fetches the eSignature updates
  Then the document's eSign status is "inprogress"
  And the signer "rohan@example.com" has eSign status "requested"
  And the Zoho response with "paused" is in the eSign log

# X9 — zoho-esign/Zoho slow during a background check
Scenario: Zoho not answering the daily check leaves the document unchanged and retries
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And Zoho will time out on "get"
  When the daily eSign status check runs
  Then the document's eSign status is "inprogress"
  And Zoho was asked 6 times for the request

# X10 — zoho-esign/Rate limited
Scenario: Zoho rate limiting the daily check does not fail the document
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And Zoho will refuse "get" with status 429
  When the daily eSign status check runs
  Then the document's eSign status is "inprogress"
  And Zoho was asked 6 times for the request
