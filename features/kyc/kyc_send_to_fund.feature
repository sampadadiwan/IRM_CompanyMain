@kyc
Feature: KYC document check on Submit, and Send To Fund
  As an investor filling my KYC with the KYC doc extractor on
  I want my documents checked when I submit, and to confirm before the KYC goes to the fund
  So that I can fix a mismatch or a wrong document before the fund sees it

  # Design: docs/kyc_doc_extractor/extract_before_form_verify_on_save.md
  # Jobs run inline in tests, so the check has finished by the time the page after Submit loads.

  Background:
    Given Im logged in as a user "first_name=FundAdmin" for an entity "name=KycCheckFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=CheckInvestor" with "1" users
    And the email queue is cleared

  # E2 — Edge case: clean check, the investor stays on the page: Send To Fund opens by itself, and only the
  # popup's confirmation sends the KYC. A tick left from a cancelled attempt does not count: each opening starts empty
  Scenario: A clean check opens Send To Fund, which sends the KYC
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN saved on the KYC
    When I open the KYC edit page as the investor via a valid signed link
    Then the KYC form has no confirmation tick
    Given I fill the kyc form
    And I click "Submit KYC"
    Then the "Send To Fund?" popup is open
    And the investor kyc submission_status should be "draft_saved"
    And the popup's "Send To Fund" button is disabled
    When I tick the send confirmation
    And I press "Cancel" in the open popup
    Then no popup is open
    When I open the send popup from the document check bar
    Then the popup's "Send To Fund" button is disabled
    When I tick the send confirmation
    And I press "Send To Fund" in the open popup
    Then I should see "KYC sent to the fund"
    And the investor kyc submission_status should be "completed"
    And the fund admin receives a KYC submission notification email
    And the KYC's send is recorded with no acknowledged issues
    And the document check bar says "Sent to the fund on"

  # E1 — Edge case: the CML disagrees with the PAN on the form: the issue is listed with where to fix it, and
  # sending anyway needs the tick AND the typed "confirm"; the acknowledged issue is recorded for the fund
  Scenario: A mismatch is listed, and sending anyway needs the typed confirm
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN "ZZZZZ9999Z"
    When I open the KYC edit page as the investor via a valid signed link
    Given I fill the kyc form
    And I click "Submit KYC"
    Then the "Before you send your KYC" popup is open
    And I should see "Mismatch — PAN does not match CML"
    When I press "Send anyway…" in the open popup
    Then the "Send To Fund anyway?" popup is open
    When I tick the send confirmation
    Then the popup's "Send To Fund anyway" button is disabled
    When I type "confirm" in the send confirmation
    And I press "Send To Fund anyway" in the open popup
    Then I should see "KYC sent to the fund"
    And the investor kyc submission_status should be "completed"
    And the KYC's send is recorded with the acknowledged issue "Mismatch: PAN"

  # Edge case: Save Draft only saves — no AI check, no popup; the page says the documents are not checked yet
  Scenario: Save Draft does not check the documents
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN saved on the KYC
    When I open the KYC edit page as the investor via a valid signed link
    And I click "Save Draft"
    Then the investor kyc submission_status should be "draft_saved"
    And the document check bar says "have not been checked yet"
    And no popup is open
    And the KYC's documents were not checked

  # E6 / R4 — Edge case: required details are missing: the page lists them and Send To Fund is greyed out with why
  Scenario: Missing required details grey out Send To Fund
    Given there is a KYC for the investor with submission_status "link_sent" and no mandatory fields filled in
    And the KYC doc extractor checks the PAN against the CML for the KYC
    When I open the KYC show page as the investor via a valid signed link
    Then the document check bar says "Complete the form first"
    And the Send To Fund button is disabled with the reason "Complete the form first"

  # R3 / R6 — Edge case: fund staff re-open a sent KYC from its page (the form's tick no longer does it); no email
  # when its tick is removed, and the earlier send moves to the KYC's history
  Scenario: Fund staff re-open a sent KYC
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the KYC was sent to the fund through Send To Fund
    And the email queue is cleared
    When I open the KYC page as the fund admin
    And I click "Re-open KYC"
    Then the "Re-open KYC" popup is open
    And I untick the email to the investor
    When I press "Re-open KYC" in the open popup
    Then I should see "KYC re-opened"
    And the investor kyc submission_status should be "draft_saved"
    And the earlier send is kept in the KYC's history
    And the Extraction Report tab lists the earlier send with "Mismatch: PAN"
    And the investor user receives no email

  # E8 / D-C — Edge case: the AI call that compares two values fails: the check "could not finish" — it is not
  # reported as a mismatch — and a KYC sent anyway tells the fund its documents were not checked
  Scenario: A failed comparison is not a mismatch, and the fund sees the KYC was sent unchecked
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN "ZZZZZ9999Z" but the comparison call fails
    When I open the KYC edit page as the investor via a valid signed link
    Given I fill the kyc form
    And I click "Submit KYC"
    Then the "Before you send your KYC" popup is open
    And I should see "The document check could not finish"
    And the document check found no mismatch
    When I press "Send anyway…" in the open popup
    And I tick the send confirmation
    And I type "confirm" in the send confirmation
    And I press "Send To Fund anyway" in the open popup
    Then I should see "KYC sent to the fund"
    And the document check bar says "The document check could not finish before it was sent"

  # XV-1 — Edge case: the AI cannot read the PAN on the CML ("Not visible"): the check could not finish — it is not a
  # mismatch — and the answer is not kept, so Check again reads the CML anew and, now readable, finds no issues
  Scenario: An unreadable second document is not a mismatch, and is read again
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN "Not visible"
    When I open the KYC edit page as the investor via a valid signed link
    Given I fill the kyc form
    And I click "Submit KYC"
    Then the "Before you send your KYC" popup is open
    And I should see "The document check could not finish"
    And the document check found no mismatch
    When I press "Close" in the open popup
    Then no popup is open
    Given the CML shows the PAN saved on the KYC
    When I press Check again and the page answers
    Then the document check bar says "no issues"

  # E5 — Edge case: the popup is bypassed (its Send button enabled by hand): the server refuses without the tick,
  # and without the typed word when the documents are not known to be clean
  Scenario: The server refuses a send the popup would not allow
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    When I open the KYC show page as the investor via a valid signed link
    And I open the send popup from the document check bar
    And I force the send popup's Send button
    Then I should see "Tick the confirmation to send the KYC"
    When I open the send popup from the document check bar
    And I tick the send confirmation
    And I force the send popup's Send button
    Then I should see "to send anyway"
    And the investor kyc submission_status should be "link_sent"

  # Edge case: the KYC was sent meanwhile, but this page still shows "Check again": no check starts on a sent KYC
  Scenario: Check again does nothing once the KYC is sent
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN saved on the KYC
    When I open the KYC show page as the investor via a valid signed link
    Then the document check bar says "have not been checked yet"
    Given the KYC was sent to the fund through Send To Fund
    When I press Check again and the page answers
    Then the KYC's documents were not checked

  # E16 — Edge case: the check's job died (a restart): after 5 minutes the page stops saying "Checking…"
  Scenario: A check that never finished is reported, not left running
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And a document check started 6 minutes ago and never finished
    When I open the KYC show page as the investor via a valid signed link
    Then the document check bar says "We could not finish checking your documents"
    And the document check bar says "Check again"

  # E18 / E19 — Edge case: the KYC changes in the database while the check runs: the custom field saved meanwhile is
  # kept, and the result shows as out of date instead of judging a value that is no longer there
  Scenario: A change made while the check runs is kept and makes the result out of date
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN saved on the KYC
    And the KYC's PAN and a custom field change while the check runs
    When I open the KYC edit page as the investor via a valid signed link
    Given I fill the kyc form
    And I click "Submit KYC"
    Then the document check bar says "changed after the last check"
    And no popup is open
    And the custom field saved while the check ran is kept

  # R9 — Edge case: a fund staff Save checks the documents too, but opens no popup: staff must not submit the
  # investor's KYC by reflex
  Scenario: A fund staff save checks the documents without a popup
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN saved on the KYC
    When I open the KYC edit page as the fund admin
    Given I fill the kyc form
    And I click "Save"
    Then the document check bar says "no issues"
    And no popup is open
    And the investor kyc submission_status should be "link_sent"

  # VD-1 — Edge case: fund staff see the issues in full from the bar — View details opens the Extraction Report tab
  # (each field's saved value and what the document shows), with no detour through Edit
  Scenario: The document check bar's View details opens the Extraction Report
    Given there is a KYC for the investor with submission_status "link_sent"
    And the KYC doc extractor checks the PAN against the CML for the KYC
    And the CML shows the PAN "ZZZZZ9999Z"
    When I open the KYC edit page as the fund admin
    Given I fill the kyc form
    And I click "Save"
    Then the document check bar says "PAN does not match CML."
    When I press View details on the document check bar
    Then the Extraction Report tab is open and shows the CML's PAN "ZZZZZ9999Z"
