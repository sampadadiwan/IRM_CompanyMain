@zoho-http @integrations
Feature: Zoho eSign — sending a document

  Sending, tracking, extending, reminding and cancelling documents through Zoho Sign. Zoho is a
  WebMock fake (features/support/zoho_sign_stub.rb). Each scenario names its worked example in
  openspec/changes/zoho-esign-production-ready/design.md#worked-examples.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  And the user has role "company_admin"
  And the esign provider is "Zoho"
  And there is an approved Zoho document "Arka Fund I - Q3 Statement"

# H6 — zoho-sign-connections/Not connected
Scenario: A company without its own Zoho account sends on CapHive's account in India
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  When the document is sent for Zoho eSign
  Then the Zoho request was created at "sign.zoho.in"
  And every Zoho call went to "accounts.zoho.in" or "sign.zoho.in"
  And the document's eSign status is "inprogress"

# H7 — zoho-esign/Configured values sent
Scenario: Sending a document for Zoho eSign includes the configured expiration and reminder settings
  Given the document's Zoho expiration is set to "30" days with reminders every "7" days
  When the document is sent for Zoho eSign
  Then the Zoho eSign request includes an expiration of "30" days and reminders every "7" days

# H7 — zoho-esign/Configured values sent (shown on the document page)
Scenario: Document show page displays the Zoho eSignature expiry and reminder details
  And the document has "2" e_signatures by Zoho
  Then the document shows its Zoho eSignature expiry and reminder details

# E13 — zoho-esign/Defaults applied
Scenario: Blank expiry and reminder period are sent as Zoho's defaults
  Given the document's Zoho expiry and reminder period are blank
  When the document is sent for Zoho eSign
  Then the Zoho eSign request includes an expiration of "90" days and reminders every "4" days

# E17 — zoho-esign/Too many signers (the limit itself is allowed)
Scenario: A document with 25 signers is sent
  Given the document has 25 Zoho signers
  When the document is sent for Zoho eSign
  Then the document's eSign status is "inprogress"

# X12 — zoho-esign/Too many signers
Scenario: A document with 26 signers is refused before anything reaches Zoho
  Given the document has 26 Zoho signers
  When the document is sent for Zoho eSign
  Then nothing was sent to Zoho
  And the sender is alerted with "Zoho allows at most 25 signers per document."

# X27 — zoho-esign/Aadhaar signer refused
Scenario: A document with an Aadhaar signer is refused before anything reaches Zoho
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the signer "priya@example.com" is set to sign with Aadhaar
  When the document is sent for Zoho eSign
  Then nothing was sent to Zoho
  And the sender is alerted with "Arka Fund I - Q3 Statement uses Aadhaar eSign, which Zoho does not support yet. Contact CapHive support."

# X28 — zoho-esign/Stamp papers refused
Scenario: A document with stamp papers is refused before anything reaches Zoho
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document has a stamp paper
  When the document is sent for Zoho eSign
  Then nothing was sent to Zoho
  And the sender is alerted with "Arka Fund I - Q3 Statement uses e-stamping, which Zoho does not support yet. Contact CapHive support."

# E18 — zoho-esign/Signature boxes on every page
Scenario: Signature boxes on every page for every signer, without overlapping
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document places signature boxes on the "All" page
  When the document is sent for Zoho eSign
  Then each signer gets a signature box on pages "1,2,3"

# E19 — zoho-esign/Signature boxes on every page (first page only)
Scenario: Signature boxes on the first page only
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document places signature boxes on the "First" page
  When the document is sent for Zoho eSign
  Then each signer gets a signature box on pages "1"

# E20 — zoho-esign/Forced signing order
Scenario: Forced signing order is sent as a sequential request
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document forces the signing order
  When the document is sent for Zoho eSign
  Then the Zoho request is sequential with signing orders "0,1"

# X13 — zoho-esign/Zoho unreachable
Scenario: Zoho not answering while sending fails the document, which can be resent
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And Zoho will time out on "create"
  When the document is sent for Zoho eSign
  Then the document's eSign status is "failed"
  And the sender is alerted with "Error sending Arka Fund I - Q3 Statement for eSigning"
  And the document can be sent again

# X14 — zoho-esign/Unreadable file
Scenario: A file that is not a readable PDF fails the document
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document's file is not a PDF
  When the document is sent for Zoho eSign
  Then the document's eSign status is "failed"
  And nothing was sent to Zoho
  And the sender is alerted with "Error sending Arka Fund I - Q3 Statement for eSigning"

# X15 — zoho-esign/Zoho unreachable (submit refused after the draft was created)
Scenario: Zoho refusing the submit fails the document and deletes the draft
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And Zoho will refuse "submit" with status 400
  When the document is sent for Zoho eSign
  Then the document's eSign status is "failed"
  And the Zoho draft was deleted
