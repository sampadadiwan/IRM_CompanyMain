@zoho-http @integrations
Feature: Zoho eSign — extending the expiry

  Sending, tracking, extending, reminding and cancelling documents through Zoho Sign. Zoho is a
  WebMock fake (features/support/zoho_sign_stub.rb). Each scenario names its worked example in
  openspec/changes/zoho-esign-production-ready/design.md#worked-examples.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  And the user has role "company_admin"
  And the esign provider is "Zoho"
  And there is an approved Zoho document "Arka Fund I - Q3 Statement"

# H11 — zoho-esign/Valid extension
Scenario: Extending the Zoho eSignature expiry with a valid date updates the document
  And the document has "2" e_signatures by Zoho
  Then the Zoho eSignature expiry is extended to a valid future date

# H11 — zoho-esign/Valid extension (Zoho told the chosen date)
Scenario: Extending to a date some weeks out
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the user extends the Zoho eSignature expiry to "D+47"
  Then the user sees "Document's eSignature expiry was extended"
  And the document shows eSignature Expires On "D+47"
  And Zoho was asked to "extend" 1 time

# E21 — zoho-esign/Valid extension (tomorrow is the earliest date)
Scenario: Extending to tomorrow is accepted
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the user extends the Zoho eSignature expiry to "D+1"
  Then the user sees "Document's eSignature expiry was extended"
  And the document shows eSignature Expires On "D+1"

# E22 — zoho-esign/Far-future date accepted
Scenario: Extending more than a year out is accepted and not shortened
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the user extends the Zoho eSignature expiry to "D+400"
  Then the user sees "Document's eSignature expiry was extended"
  And the document shows eSignature Expires On "D+400"

# E23 — zoho-esign/Past date refused
Scenario: Extending to a past date is refused without calling Zoho
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the user extends the Zoho eSignature expiry to "D-28"
  Then the user sees the extension refused
  And the document's eSign expiry is unchanged
  And Zoho was not asked to "extend"

# E24 — zoho-esign/Past date refused (today)
Scenario: Extending to today is refused
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the user extends the Zoho eSignature expiry to "D"
  Then the user sees the extension refused
  And the document's eSign expiry is unchanged
  And Zoho was not asked to "extend"

# X16 — zoho-esign/Tampered value
Scenario: Extending the Zoho eSignature expiry rejects a tampered, invalid date
  And the document has "2" e_signatures by Zoho
  Then extending the Zoho eSignature expiry with an invalid date is rejected without raising

# X16 — zoho-esign/Tampered value (through the page)
Scenario: A tampered extension date shows the refusal, not an error page
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the user extends the Zoho eSignature expiry to "not-a-real-date"
  Then the user sees the extension refused
  And the document's eSign expiry is unchanged
  And Zoho was not asked to "extend"

# X17 — zoho-esign/Valid extension (Zoho refuses)
Scenario: Zoho refusing the extension leaves the expiry unchanged
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And Zoho will refuse "extend" with status 400
  When the user extends the Zoho eSignature expiry to "D+47"
  Then the user sees "Error extending eSignature expiry"
  And the document's eSign expiry is unchanged
