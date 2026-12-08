@funds @notification
Feature: Evergreen dealing-date documents — contract notes and redemption advices from templates — approving and sending
  With a "Contract Note Template" / "Redemption Advice Template" a confirmed dealing date generates the
  documents (Generate documents) and an approver emails them (Approve & send); without one the investor
  is emailed straight away and the document steps do not apply.
  Worked examples H57–H62, E66–E70, E149, E150, E224, E225, X26–X30, X91–X94 — openspec/changes/open-ended-funds/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Asha" for an entity "name=Caphive Demo;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has evergreen funds switched on
    And there is an approver "Ravi" in the entity
    And today is "2026-09-01"
    And the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly;gate_pct=5;gate_method=fifo"
    And "A Ltd" is an investor of the fund with a portal user
    And "B LLP" is an investor of the fund with a portal user
    And "P Family Trust" is an investor of the fund with a portal user
    And "A Ltd" holds "12000" units of class "A" in folio "F-012" issued "2025-09-01"
    And "B LLP" holds "7000" units of class "A" in folio "F-031" issued "2025-09-01"
    And "Others" holds "81000" units of class "A" in folio "F-099" issued "2025-09-01"
    And an approved NAV for class "A" on "2026-08-31" with NAV per unit "10,000" and units "100000"

  Scenario: Approvers are told documents await approval
    Given "Asha" is also an approver
    And the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    When the documents of dealing date "2026-11-02" were generated
    Then "Ravi" should get one documents awaiting approval alert for "2026-11-02" saying:
      | 1 contract note and 2 redemption advices to approve |
      | Open the dealing date and click Approve & send      |
    And "Asha" should get one documents awaiting approval alert for "2026-11-02" saying:
      | 1 contract note and 2 redemption advices to approve |
      | Open the dealing date and click Approve & send      |

  # H59 — Happy path: an approver's Approve & send approves all three documents, emails each investor with the PDF and lets the date close.
  Scenario: Approve and send
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    And the documents of dealing date "2026-11-02" were generated
    When the approver logs in
    And I click Approve & send on the dealing date "2026-11-02"
    Then the approve popup should say "1 contract note and 2 redemption advices"
    And the approve popup should say "Email investors"
    When I proceed in the confirm popup
    Then I should see "3 documents approved and sent"
    And the documents of dealing date "2026-11-02" should be approved by "Ravi"
    And "P Family Trust" should get the "contract note" email with the PDF attached
    And "A Ltd" should get the "redemption advice" email with the PDF attached
    And "B LLP" should get the "redemption advice" email with the PDF attached
    And every settled order of dealing date "2026-11-02" should have its email sent
    And the tracker row of "P Family Trust" on "2026-11-02" should read "Contract note sent"
    And the tracker row of "A Ltd" on "2026-11-02" should read "Redemption advice sent"
    And the tracker row of "B LLP" on "2026-11-02" should read "Redemption advice sent"
    And the step bar should show:
      | mark | task                       |
      | ✓    | Approve and send documents |
      | ●    | Close dealing date         |
    And Close dealing date should be enabled

  # H62 — Edge case: Regenerate on an unapproved document replaces only that document with a new unapproved one from the corrected template.
  @rack_test
  Scenario: Regenerate a document while it is unapproved
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    And the documents of dealing date "2026-11-02" were generated
    And the template "Alpha Redemption Advice" is corrected
    When I click Regenerate on the document of "B LLP" on "2026-11-02"
    Then I should see "Document regenerated"
    And the document of "B LLP" on "2026-11-02" should be replaced by a new unapproved one from "Alpha Redemption Advice"
    And the other documents of "2026-11-02" should be untouched

  # E69 — Edge case: investors cannot see generated documents in Documents or Transactions until they are approved and sent.
  @rack_test
  Scenario: Investors cannot see unapproved documents
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    And the documents of dealing date "2026-11-02" were generated
    When "P Family Trust" logs in to the portal
    And I open the fund as an investor
    Then the investor tab "Documents" should not list the "contract note" of "P Family Trust" on "2026-11-02"
    And the investor tab "Transactions" should not list the "contract note" of "P Family Trust" on "2026-11-02"
    When "Ravi" approves and sends the documents of dealing date "2026-11-02"
    And I open the fund as an investor
    Then the investor tab "Documents" should list the "contract note" of "P Family Trust" on "2026-11-02"
    And the investor tab "Transactions" should list the "contract note" of "P Family Trust" on "2026-11-02"

  # E70 — Edge case: with the documents-awaiting-approval alert switched off documents are still generated but approvers get no alert.
  @rack_test
  Scenario: Documents awaiting approval switched off
    Given the fund has switched off the documents awaiting approval alert
    And the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    When I click Generate documents on the dealing date "2026-11-02"
    Then I should see "Generating 3 documents"
    And the dealing date "2026-11-02" should have these documents:
      | investor       | folio | approved |
      | P Family Trust | F-101 | false    |
      | A Ltd          | F-012 | false    |
      | B LLP          | F-031 | false    |
    And "Ravi" should get no documents awaiting approval alert
    And I should get the job alert "3 documents generated for 02/11/2026"

  # X26 — Error case: a non-approver sees no Approve & send and a direct request is refused, leaving every document unapproved and unsent.
  @rack_test
  Scenario: Approve & send needs the approver role
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    And the documents of dealing date "2026-11-02" were generated
    And the email queue is cleared
    When I open the dealing date "2026-11-02"
    Then the dealing date actions should not offer Approve & send
    When "Asha" posts "approve_documents" for dealing date "2026-11-02" directly
    Then the direct request should be refused
    And no document of dealing date "2026-11-02" should be approved
    And no contract note or redemption advice email should have gone to investors

  # X27 — Error case: an approved document offers no Regenerate and a direct request is refused with "Approved documents can't be regenerated".
  @rack_test
  Scenario: An approved document cannot be regenerated
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    And the documents of dealing date "2026-11-02" were generated
    And "Ravi" approved and sent the documents of dealing date "2026-11-02"
    When I open the dealing date "2026-11-02"
    Then the tracker row of "P Family Trust" on "2026-11-02" should not offer Regenerate
    When "Asha" posts regenerate for the document of "P Family Trust" on "2026-11-02" directly
    Then the direct request should be refused with "Approved documents can't be regenerated"
    And the document of "P Family Trust" on "2026-11-02" should be unchanged

  # X28 — Error case: Close dealing date is disabled with "Send every contract note and redemption advice first" while generated documents are unsent.
  @rack_test
  Scenario: Close needs every document sent
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    And the documents of dealing date "2026-11-02" were generated
    When I open the dealing date "2026-11-02"
    Then Close dealing date should be disabled with "Send every contract note and redemption advice first"

  # X91 — Error case: Approve & send posted again after Ravi has already sent everything is refused with "No documents waiting for approval" and no investor gets a second email.
  @rack_test
  Scenario: Approve & send twice sends each document once
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    And the documents of dealing date "2026-11-02" were generated
    And "Ravi" approved and sent the documents of dealing date "2026-11-02"
    When "Ravi" posts "approve_documents" for dealing date "2026-11-02" directly
    Then the direct request should be refused with "No documents waiting for approval"
    And "P Family Trust" should have been sent 1 "contract note" email
    And "A Ltd" should have been sent 1 "redemption advice" email
    And "B LLP" should have been sent 1 "redemption advice" email

  # X92 — Error case: Regenerate posted for B LLP's redemption before it is paid is refused — no advice is generated for units not yet cancelled.
  Scenario: No advice can be regenerated for an unpaid redemption
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    When "Asha" posts regenerate for the document of "B LLP" on "2026-11-02" directly
    Then the direct request should not say "Document regenerated"
    And "B LLP" on "2026-11-02" should have no document

  # X94 — Error case: Close dealing date posted directly while the generated documents are unsent is refused with "Finish settling this dealing date before closing it" and the date stays confirmed.
  @rack_test
  Scenario: A direct close is refused while documents are unsent
    Given the fund has the "Contract Note Template" "Alpha Contract Note"
    And the fund has the "Redemption Advice Template" "Alpha Redemption Advice"
    And the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And the redemption of "A Ltd" on "2026-11-02" was marked paid on "2026-11-10"
    And the redemption of "B LLP" on "2026-11-02" was marked paid on "2026-11-12"
    And the documents of dealing date "2026-11-02" were generated
    When "Asha" posts close for dealing date "2026-11-02" directly
    Then the direct request should be refused with "Finish settling this dealing date before closing it"
    And the dealing date "2026-11-02" should be "confirmed"

  # E224 — Edge case: a sent document's Resend is a button in the row's Actions column that asks first ("Immediate Actions": email the investor again; nothing else changes); the Settlement column shows only status badges.
  @rack_test
  Scenario: Resend is a button that asks first
    Given the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And today is "2026-11-10"
    When I mark the redemption of "A Ltd" paid on "2026-11-10" with reference "UTR-A" in the tracker of "2026-11-02"
    Then the tracker row of "A Ltd" on "2026-11-02" should read "Redemption advice sent"
    And the Resend of "A Ltd" on "2026-11-02" should be a button asking "Email A Ltd again"

  # E225 — Edge case: the order page says what dealing did to the folio next to the amount ("Units cancelled … at ₹… on …") and has a Dealing card with what the order got on each dealing date and the same settlement badges and buttons — Resend works from there too.
  @rack_test
  Scenario: The order page shows its dealing and can resend
    Given the 2 Nov 2026 dealing date is confirmed with P Family Trust subscribing and A Ltd and B LLP redeeming
    And today is "2026-11-10"
    When I mark the redemption of "A Ltd" paid on "2026-11-10" with reference "UTR-A" in the tracker of "2026-11-02"
    And I open the "redemption" order of "A Ltd"
    Then the order's units dealt should read "Units cancelled"
    And the order page should link the investor, folio and dealing date
    And the order's dealing row for "2026-11-02" should read "Redemption advice sent"
    And the Resend of "A Ltd" on "2026-11-02" should be a button asking "Email A Ltd again"
