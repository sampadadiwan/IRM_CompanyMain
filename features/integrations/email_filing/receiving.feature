@email_filing @integrations
Feature: Email sent to a firm's address is filed on the record it belongs to
  An email from the firm's own staff is saved on the one stakeholder or KYC it is about. Anything less than certain
  waits in Needs Filing. Rules: openspec/changes/smart-email-filing/business-rules.md#1-receiving-and-matching--phase-1

  Background:
    Given Acme Capital files its email with the name "acme"

  # H1 — Happy path: a forwarded email goes to its stakeholder
  @rack_test
  Scenario: H1 Ravi forwards Meera's email and it is filed on Meera
    When Ravi forwards an email from "meera@shah.in" about "Address change"
    Then the email is filed on "Meera Shah" with its file

  # H2 — Happy path: the email mentions a KYC and Meera has one
  @rack_test
  Scenario: H2 An email about a KYC is filed on the KYC
    When Ravi forwards an email from "meera@shah.in" about "Signed KYC form"
    Then the email is filed on "KYC Meera Shah" with its file

  # H3 — Happy path: the company admin sets the firm's address
  Scenario: H3 Anita chooses the firm's filing address
    When Anita saves the filing name "Acme.Capital"
    Then the edit page shows the address "acme.capital"

  # E1 — Edge case: the firm's address is only in CC or BCC
  @rack_test
  Scenario Outline: E1 The firm address in <field> works too
    When Ravi writes to "meera@shah.in" about "Our call" with the firm address in <field>
    Then the email is filed on "Meera Shah" with its file

    Examples:
      | field |
      | CC    |
      | BCC   |

  # E2 — Edge case: Meera has two KYCs
  @rack_test
  Scenario: E2 Two KYCs are never guessed between
    Given Meera Shah also has a KYC "Shah Family Trust"
    When Ravi forwards an email from "meera@shah.in" about "Signed KYC form"
    Then the email waits because "many_kycs", suggesting "KYC Meera Shah, KYC Shah Family Trust"

  # E3 — Edge case: two stakeholders are on the email
  @rack_test
  Scenario: E3 Two stakeholders on one email
    When Ravi writes to "meera@shah.in, accounts@oaktrust.com" about "Introduction" with the firm address in CC
    Then the email waits because "many_stakeholders", suggesting "Meera Shah, Oak Trust"

  # E4 — Edge case: only the company's email domain matches
  @rack_test
  Scenario: E4 The same company is a suggestion, not a match
    When Anita forwards an email from "legal@oaktrust.com" about "Side letter"
    Then the email waits because "no_match", suggesting "Oak Trust"

  # E5 — Edge case: someone outside the firm writes to the firm's address
  @rack_test
  Scenario: E5 An investor writing to the firm address waits for a person
    When "meera@shah.in" writes to the firm address about "Address change"
    Then the email waits because "outside_sender", suggesting "Meera Shah"

  # E6 — Edge case: the sender can't see the stakeholder
  Scenario: E6 Ravi is not told about a stakeholder he cannot see
    When Ravi forwards an email from "accounts@oaktrust.com" about "Wire confirmation"
    Then the email waits because "no_access", suggesting "Oak Trust"
    When Ravi opens Needs Filing
    Then they see "Wire confirmation" and not "Oak Trust"

  # E7 — Edge case: SendGrid delivers the same email twice
  @rack_test
  Scenario: E7 A repeat delivery changes nothing
    When Ravi forwards an email from "meera@shah.in" about "Address change"
    And the same email arrives again
    Then there is 1 incoming email with 1 file

  # E8 — Edge case: only the file name mentions a KYC
  @rack_test
  Scenario: E8 A KYC file name counts
    When Ravi forwards an email from "meera@shah.in" about "As discussed" with the file "KYC_form.pdf"
    Then the email is filed on "KYC Meera Shah" with its file

  # E9 — Edge case: a KYC is mentioned but there is none
  @rack_test
  Scenario: E9 A KYC email for a stakeholder without one waits
    Given Meera Shah has no KYC
    When Ravi forwards an email from "meera@shah.in" about "KYC form"
    Then the email waits because "no_kyc", suggesting "Meera Shah"

  # X1 — Error case: a stranger writes a colleague's address as the sender
  @rack_test
  Scenario: X1 A forged staff sender does not file anything
    When someone at "evil.com" writes as Ravi about "Address change"
    Then the email waits because "not_verified", suggesting "Meera Shah"

  # X2 — Error case: names that can't be used
  Scenario: X2 A filing name that is taken or misleading is refused
    Given another firm files its email with the name "birch"
    And a deal uses the address "series-b"
    When Anita saves the filing name "birch"
    Then the name is refused with "is already used by another firm"
    When Anita saves the filing name "series-b"
    Then the name is refused with "is already used by a deal"
    When Anita saves the filing name "2026"
    Then the name is refused with "can't be only numbers"
    When Anita saves the filing name "kyc-23-abc"
    Then the name is refused with "looks like the address of a single record"

  # X3 — Error case: nobody uses the address
  @rack_test
  Scenario: X3 Mail to an unknown address is accepted, logged and not kept
    When Ravi writes to the unused address "nobody"
    Then no email is saved and SendGrid is told all is well
    And the unused address was logged

  # X4 — Error case: the webhook is not verified on this site
  Scenario: X4 Without verification nothing is filed by itself and no address is offered
    Given incoming email is not verified on this site
    When Ravi forwards an email from "meera@shah.in" about "Address change"
    Then the email waits because "filing_off", suggesting "Meera Shah"
    Given Anita is signed in for email filing
    Then the edit page shows no address and says filing is not switched on

  # X5 — Error case: an out-of-office reply
  @rack_test
  Scenario: X5 An automatic reply is ignored
    When an out-of-office reply arrives from "meera@shah.in"
    Then no email is saved and SendGrid is told all is well
