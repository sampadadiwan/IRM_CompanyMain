@email_filing @integrations
Feature: Confirmations: staff are told where their email went
  Rules: openspec/changes/smart-email-filing/business-rules.md#3-confirmations--phase-2

  Background:
    Given Acme Capital files its email with the name "acme"

  # H7 — Happy path: filed, with links to view and to move it
  Scenario: H7 Ravi is told his email was filed, and opens it from the email
    When Ravi forwards an email from "meera@shah.in" about "Signed KYC form"
    Then "ravi@acmecap.com" gets 1 email "Filed: Signed KYC form" saying "KYC: Meera Shah"
    When Ravi follows "Wrong place? Move it" in that email
    Then they see "Attach to"

  # H8 — Happy path: not filed, with the reason
  Scenario: H8 Ravi is told his email needs filing, and why
    Given Meera Shah also has a KYC "Shah Family Trust"
    When Ravi forwards an email from "meera@shah.in" about "Signed KYC form"
    Then "ravi@acmecap.com" gets 1 email "Needs filing: Signed KYC form" saying "Meera Shah has 2 KYCs"
    When Ravi follows "Choose where it goes" in that email
    Then they see "KYC: Shah Family Trust"

  # E15 — Edge case: the job runs twice
  Scenario: E15 A repeated confirmation is sent once
    When Ravi forwards an email from "meera@shah.in" about "Signed KYC form"
    And the confirmation runs again
    Then "ravi@acmecap.com" gets 1 email "Filed: Signed KYC form" saying "KYC: Meera Shah"

  # E16 — Edge case: outsiders get no answer
  Scenario: E16 A sender from outside the team is not answered
    When "meera@shah.in" writes to the firm address about "Quick question"
    Then "meera@shah.in" gets no email

  # E17 — Edge case: the sender can't see the stakeholder
  Scenario: E17 The reason does not name a stakeholder Ravi cannot see
    When Ravi forwards an email from "accounts@oaktrust.com" about "Address change"
    Then "ravi@acmecap.com" gets 1 email "Needs filing: Address change" saying "does not have access"
    And the confirmation does not say "Oak Trust"
