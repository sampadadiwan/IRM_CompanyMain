# US SPV investor onboarding, phase 3: AML for companies, and no document out for signature until its member is
# eligible (openspec/changes/us-spv-investor-onboarding/business-rules.md, section 3).
@funds @us_spv
Feature: US SPV countersignature gate

  Background:
    Given Juniper Ventures runs the US SPV "Northstar SPV I"
    And the e-sign provider accepts documents

  # H9 — Happy path: an eligible member's agreement goes out
  @us_site
  Scenario: Eligible member
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And "Maya Chen" has an approved agreement to sign for "Northstar SPV I"
    When I send the agreement of "Maya Chen" for signature
    Then the agreement of "Maya Chen" was sent

  # H10 — Happy path: once the provider's company value is set, a company is screened as one
  @us_site
  Scenario: Company type configured
    Given the firm screens its investors for AML
    And the provider's company type is set to "company"
    And "Cedar Ridge LLC" is a company investor with a KYC
    And "Cedar Ridge LLC" has committed $100000 to "Northstar SPV I"
    When I screen "Cedar Ridge LLC" for AML
    Then the AML request names a "company"

  # H11 — Happy path: recording the company's result opens the gate
  @us_site
  Scenario: Company result recorded
    Given the firm screens its investors for AML
    And "Cedar Ridge LLC" is a company investor with a KYC
    And the investor "Cedar Ridge LLC" has an accepted declaration
    And "Cedar Ridge LLC" has an approved agreement to sign for "Northstar SPV I"
    When I screen "Cedar Ridge LLC" for AML
    And I open the agreement of "Cedar Ridge LLC"
    Then there is no send button and the page says "Company screened as a person"
    When I record "No Match" for "Cedar Ridge LLC" with the reason "Screened by hand on 29 Dec"
    And I open the agreement of "Cedar Ridge LLC"
    Then the send button is offered

  # E8 — Edge case: without the provider's value a company is still sent as a person, so it needs review
  @us_site
  Scenario: Company screened as a person
    Given the firm screens its investors for AML
    And "Cedar Ridge LLC" is a company investor with a KYC
    And the investor "Cedar Ridge LLC" has an accepted declaration
    And "Cedar Ridge LLC" has committed $100000 to "Northstar SPV I"
    When I screen "Cedar Ridge LLC" for AML
    Then the AML request names an "individual"
    And the member "Cedar Ridge LLC" of "Northstar SPV I" is "Needs review" because "Company screened as a person"

  # E9 — Edge case: the India site sends the request it always has, even with the company value set
  Scenario: Indian screening unchanged
    Given the firm screens its investors for AML
    And the provider's company type is set to "company"
    And "Rao Holdings" is a company investor with a KYC
    And the KYC of "Rao Holdings" has the PAN "ABCDE1234F"
    When I screen "Rao Holdings" for AML
    Then the AML request of "Rao Holdings" is the one sent today

  # E10 — Edge case: a missing tax form warns and does not block
  @us_site
  Scenario: Missing tax form warns only
    Given "Wei Tan" is an individual investor with a KYC
    And the investor "Wei Tan" has an accepted declaration
    And "Wei Tan" has an approved agreement to sign for "Northstar SPV I"
    When I send the agreement of "Wei Tan" for signature
    Then the agreement of "Wei Tan" was sent
    And the member "Wei Tan" of "Northstar SPV I" is "Eligible" because "No tax form"

  # E11 — Edge case: an envelope already out stays out when the evidence runs out
  @us_site
  Scenario: Expiry after sending
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And "Maya Chen" has an approved agreement to sign for "Northstar SPV I"
    And the agreement of "Maya Chen" is out for signature
    When the declaration of "Maya Chen" runs out
    Then the agreement of "Maya Chen" is still out for signature
    And the member "Maya Chen" of "Northstar SPV I" is "Blocked" with yesterday's expiry

  # E12 — Edge case: a 3(c)(7) SPV needs a qualified purchaser
  @us_site
  Scenario: Qualified purchaser required
    Given the SPV "Northstar SPV I" is under 3(c)(7)
    And "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "This SPV needs a qualified purchaser"

  # E13 — Edge case: "None of these" does not qualify, even accepted
  @us_site
  Scenario: No accredited basis
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration with the basis "none"
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "Does not qualify as an accredited investor"

  # E14 — Edge case: a new disclosure stops an accepted member until it is reviewed
  @us_site
  Scenario: Disqualifying event pending
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And the investor "Maya Chen" has a newer declaration disclosing a disqualifying event
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    Then the member "Maya Chen" of "Northstar SPV I" is "Needs review" because "Declaration waiting for review"

  # E15 — Edge case: an open AML match holds the agreement back
  @us_site
  Scenario: AML match
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And the AML status of "Maya Chen" is "potential_match"
    And "Maya Chen" has an approved agreement to sign for "Northstar SPV I"
    When I open the agreement of "Maya Chen"
    Then there is no send button and the page says "Possible AML match not cleared"

  # E16 — Edge case: an ordinary fund's agreement goes out as before, with no declaration
  @us_site
  Scenario: Other funds unchanged
    Given there is a fund "name=Bharat Fund I" for the entity
    And "Asha Rao" is an individual investor with a KYC
    And "Asha Rao" has an approved agreement to sign for "Bharat Fund I"
    When I send the agreement of "Asha Rao" for signature
    Then the agreement of "Asha Rao" was sent

  # X6 — Error case: a blocked member's agreement has no send button and says why
  @us_site
  Scenario: Button hidden
    Given "J. Romero" is an individual investor with a KYC
    And "J. Romero" has an approved agreement to sign for "Northstar SPV I"
    When I open the agreement of "J. Romero"
    Then there is no send button and the page says "No eligibility declaration yet"

  # X7 — Error case: the send, resend and force-send requests are refused without the button
  @us_site
  Scenario: Direct request refused
    Given "J. Romero" is an individual investor with a KYC
    And "J. Romero" has an approved agreement to sign for "Northstar SPV I"
    When I post send, resend and force-send for the agreement of "J. Romero"
    Then the agreement of "J. Romero" was not sent

  # X8 — Error case: a folder send lets the eligible out and names the one it held back
  @us_site
  Scenario: Bulk send skips
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And "J. Romero" is an individual investor with a KYC
    And "Maya Chen" has an approved agreement to sign for "Northstar SPV I"
    And "J. Romero" has an approved agreement to sign for "Northstar SPV I"
    When I send the whole folder of the SPV "Northstar SPV I" for signature
    Then the agreement of "Maya Chen" was sent
    And the agreement of "J. Romero" was not sent
    And the person sending is told "Cannot send for e-signature: J. Romero"
