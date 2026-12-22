@email_filing @integrations
Feature: Needs Filing: a person chooses where an email belongs, or moves it
  Rules: openspec/changes/smart-email-filing/business-rules.md#2-needs-filing-and-moving--phase-1

  Background:
    Given Acme Capital files its email with the name "acme"

  # H4 — Happy path: one click on a suggestion
  Scenario: H4 Anita files an email with a suggestion
    Given Meera Shah also has a KYC "Shah Family Trust"
    When Ravi forwards an email from "meera@shah.in" about "Signed KYC form"
    And Anita opens Needs Filing
    Then they see "Meera Shah has 2 KYCs"
    When they click the suggestion "KYC: Shah Family Trust" for "Signed KYC form"
    Then the list says the email was filed on "KYC: Shah Family Trust" and no longer shows "Signed KYC form"
    And they see "Nothing waiting. Every email has been filed."
    And the email is filed on "KYC Shah Family Trust" with its file

  # E28 — Edge case: a plain-text email is readable as it was written
  Scenario: E28 Anita reads the whole email before she files it
    When Ravi forwards a plain-text email from "meera@shah.in" about "Quick question"
    And Anita opens the email "Fwd: Quick question"
    Then the message shows on separate lines with the address "<meera@shah.in>"
    And a plain-text email from "<p.shah@fund.com>" keeps that address
    And an email with a script and a style sheet shows only its words

  # E29 — Edge case: both lists are in the bell menu; the full list is for company admins
  Scenario: E29 Anita and Ravi open the email lists from the bell
    When Anita opens the bell menu
    Then it offers "Needs Filing" and "All Incoming Emails"
    And choosing "All Incoming Emails" there opens the page "/incoming_emails"
    When Ravi opens the bell menu
    Then it offers "Needs Filing" but not "All Incoming Emails"
    And choosing "Needs Filing" there opens the page "/needs_filing"
    When Meera opens the bell menu
    Then it offers neither email list

  # E30 — Edge case: finding one email among many
  Scenario: E30 Anita filters all incoming emails
    When Ravi forwards an email from "meera@shah.in" about "Signed form"
    And Ravi forwards an email from "stranger@nowhere.com" about "Introduction"
    And Anita filters all incoming emails where "Subject" "contains" "Signed"
    Then the filtered list shows only "Fwd: Signed form"
    When Anita filters all incoming emails where "Stakeholder" "contains" "Meera"
    Then the filtered list shows only "Fwd: Signed form"
    When Anita filters all incoming emails where "Filed on" "equals" "Needs filing"
    Then the filtered list shows only "Fwd: Introduction"
    When Anita filters all incoming emails where "How it was filed" "equals" "Automatically"
    Then the filtered list shows only "Fwd: Signed form"
    When they choose "Stakeholder: Oak Trust" under "Oak Trust" for "Fwd: Signed form"
    Then the row "Fwd: Signed form" now says "Stakeholder: Oak Trust"
    When Anita filters all incoming emails where "Received" "greater than or equal to" "tomorrow"
    Then the filtered list says nothing matches

  # E31 — Edge case: the rules are explained where the emails wait
  Scenario: E31 Ravi reads how it works before filing
    When Ravi opens How it works on Needs Filing
    Then the popup shows the firm's address and the matching rules
    And every reason an email can wait for a person is explained there

  # E32 — Edge case: deleting without access to the firm's whole list
  Scenario: E32 Ravi deletes a filed email and lands on its stakeholder
    When Ravi forwards an email from "meera@shah.in" about "Old note"
    And Ravi deletes the filed email "Fwd: Old note" from its page
    Then Ravi is on the page of Meera Shah and sees "Email deleted."
    And there is 0 incoming email with 0 file

  # E33 — Edge case: a moved file is not left open to the old stakeholder
  Scenario: E33 Meera can't open a file moved to Oak Trust
    When Ravi forwards an email from "meera@shah.in" about "Bank letter"
    And its file is shared with Meera Shah
    And Anita opens the Emails of Meera Shah
    And they choose "Stakeholder: Oak Trust" under "Oak Trust" for "Bank letter"
    Then the list says the email was filed on "Stakeholder: Oak Trust" and no longer shows "Bank letter"
    And Meera can no longer open its file

  # E34 — Edge case: a stakeholder merged into another
  Scenario: E34 An email is never filed on a merged stakeholder
    Given Oak Trust was merged into another stakeholder
    When Ravi forwards an email from "accounts@oaktrust.com" about "Statement"
    Then the email waits as "no_match" without a suggestion

  # E35 — Edge case: a mailbox saved before the new rules
  Scenario: E35 A firm with an older mailbox value can save its settings
    Given Acme Capital's mailbox is still "Incoming@MyEntity.com"
    When Anita saves the company page without changing it
    Then the company page is saved with the mailbox "incoming@myentity.com"

  # E36 — Edge case: a group company looks after its child firms
  Scenario: E36 The group's admin sees the emails on a child firm's stakeholder
    When Ravi forwards an email from "meera@shah.in" about "Group note"
    And Gita of the group company opens the Emails of Meera Shah
    Then the Emails tab shows "Fwd: Group note"

  # H5 — Happy path: choose the record yourself
  Scenario: H5 Anita picks a record in the popup
    When Ravi forwards an email from "stranger@nowhere.org" about "Quick question"
    And Anita opens Needs Filing
    And they choose "KYC: Meera Shah" under "Meera Shah" for "Quick question"
    Then the list says the email was filed on "KYC: Meera Shah" and no longer shows "Quick question"
    And the email is filed on "KYC Meera Shah" with its file

  # H6 — Happy path: move a wrongly filed email
  Scenario: H6 Anita moves an email to another stakeholder
    When Ravi forwards an email from "meera@shah.in" about "Address change"
    And Anita opens the Emails of Meera Shah
    And they choose "Stakeholder: Oak Trust" under "Oak Trust" for "Address change"
    Then the list says the email was filed on "Stakeholder: Oak Trust" and no longer shows "Address change"
    And the email is filed on "Oak Trust" with its file

  # E10 — Edge case: an employee sees only what they sent in
  Scenario: E10 Ravi's list has only his own emails
    When Anita forwards an email from "stranger@nowhere.org" about "Board pack"
    And Ravi forwards an email from "stranger@nowhere.org" about "Quick question"
    And Ravi opens Needs Filing
    Then they see "Quick question" and not "Board pack"

  # E11 — Edge case: two emails from one sender share a folder
  Scenario: E11 Moving one email leaves the other's file alone
    When Ravi forwards an email from "meera@shah.in" about "First note"
    And Ravi forwards an email from "meera@shah.in" about "Second note"
    And Anita opens the Emails of Meera Shah
    And they choose "Stakeholder: Oak Trust" under "Oak Trust" for "Second note"
    Then the list says the email was filed on "Stakeholder: Oak Trust" and no longer shows "Second note"
    And the other email "Fwd: First note" still has its file

  # E12 — Edge case: the same message is already on the target
  Scenario: E12 An email can't be on one record twice
    When Ravi forwards an email from "meera@shah.in" about "Address change"
    And the same message was already filed on Oak Trust from Outlook
    And Anita opens the Emails of Meera Shah
    And they choose "Stakeholder: Oak Trust" under "Oak Trust" for "Address change"
    Then the popup refuses with "This email is already filed there."

  # E13 — Edge case: nothing is waiting
  Scenario: E13 An empty list says so
    When Anita opens Needs Filing
    Then they see "Nothing waiting. Every email has been filed."

  # E14 — Edge case: delete an email nobody needs
  Scenario: E14 Deleting a waiting email removes its file too
    When Ravi forwards an email from "stranger@nowhere.org" about "Spam offer"
    And Anita opens Needs Filing
    And they delete the waiting email "Spam offer"
    Then they see "Email deleted."
    And there is 0 incoming email with 0 file

  # X6 — Error case: another firm's admin
  Scenario: X6 Another firm can neither open nor file the email
    When Ravi forwards an email from "stranger@nowhere.org" about "Quick question"
    And Brian asks for the email "Fwd: Quick question" directly
    Then they are refused the email
    When Brian sends a request to file "Fwd: Quick question" on "Meera Shah"
    Then they are refused and "Fwd: Quick question" has not moved

  # X7 — Error case: a record the employee can't see
  Scenario: X7 Ravi can't file on a stakeholder he cannot see
    When Ravi forwards an email from "stranger@nowhere.org" about "Quick question"
    And Ravi sends a request to file "Fwd: Quick question" on "Oak Trust"
    Then they are refused and "Fwd: Quick question" has not moved

  # X8 — Error case: a colleague's waiting email
  Scenario: X8 Ravi can't open the email Anita sent in
    When Anita forwards an email from "stranger@nowhere.org" about "Board pack"
    And Ravi asks for the email "Fwd: Board pack" directly
    Then they are refused the email
