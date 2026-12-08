@zoho-http @integrations
Feature: Zoho eSign — reminders, recall and settings

  Sending, tracking, extending, reminding and cancelling documents through Zoho Sign. Zoho is a
  WebMock fake (features/support/zoho_sign_stub.rb). Each scenario names its worked example in
  openspec/changes/zoho-esign-production-ready/design.md#worked-examples.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  And the user has role "company_admin"
  And the esign provider is "Zoho"
  And there is an approved Zoho document "Arka Fund I - Q3 Statement"

# H12 — zoho-esign/Reminder sent
Scenario: Send Reminder asks Zoho to remind pending signers
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the user sends a Zoho reminder
  Then the user sees "Reminder was sent to pending signer(s)"
  And Zoho was asked to "remind" 1 time

# E26 — zoho-esign/Not offered on completed documents
Scenario: A completed document offers no reminder and refuses a direct request
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And the document's eSign status is set to "completed"
  Then the Send Reminder button is not offered
  When the user requests "send reminder" for the document directly
  Then Zoho was not asked to "remind"

# H13 — zoho-esign/Cancelled
Scenario: Cancelling recalls the request in Zoho
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  When the user cancels the eSignatures
  Then the user sees "Document's eSignature(s) was cancelled"
  And the document's eSign status is "cancelled"
  And the signer "rohan@example.com" has eSign status "cancelled"
  And the signer "priya@example.com" has eSign status "cancelled"

# H2 — Happy path: Cancel eSignatures while Zoho's recall notice lands; the cancellation succeeds
# (openspec/changes/remove-capital-commitment-optimistic-lock/design.md#worked-examples)
Scenario: Cancelling a commitment document while Zoho's recall notice lands
  Given there is an approved Zoho document "PPM - Axis Bank Limited - AFF I/D2/21" for a capital commitment
  And the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And the commitment is changed by Zoho's recall notice while the cancellation is saved
  When the user cancels the eSignatures
  Then the user sees "Document's eSignature(s) was cancelled"
  And the document's eSign status is "cancelled"
  And the signer "rohan@example.com" has eSign status "cancelled"
  And the signer "priya@example.com" has eSign status "cancelled"

# X25 — zoho-esign/Recall refused
Scenario: Zoho refusing the recall changes nothing
  Given the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is sent for Zoho eSign
  And Zoho will refuse "recall" with status 400
  When the user cancels the eSignatures
  Then the user sees "Error cancelling eSignature(s)"
  And the document's eSign status is "inprogress"
  And the signer "rohan@example.com" has eSign status "requested"

# E2 — zoho-esign/Hidden for Digio
Scenario: A Digio company sees none of the Zoho-only actions and cannot call them
  Given the esign provider is "Digio"
  And the document is to be signed by "rohan@example.com,priya@example.com"
  And the document is out for signature
  Then the Zoho-only eSign actions are not offered
  When the user requests "extend expiry" for the document directly
  Then Zoho was not asked to "extend"

# E14 — zoho-esign/Out-of-range expiry refused (the limits are allowed)
Scenario: Expiry of 99 and 1 days are saved
  When the document's eSign expiry is set to 99 days
  Then the document is saved
  When the document's eSign expiry is set to 1 days
  Then the document is saved

# E15 — zoho-esign/Out-of-range expiry refused
Scenario: Expiry of 0 or 100 days is refused
  When the document's eSign expiry is set to 0 days
  Then the document is not saved and shows "must be between 1 and 99"
  When the document's eSign expiry is set to 100 days
  Then the document is not saved and shows "must be between 1 and 99"

# E16 — zoho-esign/Out-of-range expiry refused (reminder period)
Scenario: Reminder period of 30 days is saved and 31 is refused
  When the document's eSign reminder period is set to 30 days
  Then the document is saved
  When the document's eSign reminder period is set to 31 days
  Then the document is not saved and shows "must be between 1 and 30"
