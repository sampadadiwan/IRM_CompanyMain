# US SPV investor onboarding, phase 1: residence and the eligibility declaration, on the US site only
# (openspec/changes/us-spv-investor-onboarding/business-rules.md, section 1).
@kyc @us_spv
Feature: US eligibility declaration

  Background:
    Given Juniper Ventures runs the US SPV "Northstar SPV I"

  # H1 — Happy path: the investor sends answers and evidence, and the fund's approver is told
  @us_site
  Scenario: Investor sends a declaration
    Given "Maya Chen" is an individual investor with a KYC
    When the investor "Maya Chen" sends a declaration from "United States", "New York"
    Then the declaration of "Maya Chen" is waiting for review with its evidence
    And the reviewer's bell says "Maya Chen sent an eligibility declaration to review"

  # H2 — Happy path: the residence saved on the KYC form shows in the members list
  @us_site
  Scenario: US residence saved on the KYC form
    Given "Maya Chen" is an individual investor with a KYC
    And the firm has the SPV feature
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    When I set the residence of "Maya Chen" to "United States", "New York" on the KYC form
    Then the KYC of "Maya Chen" has the residence "US-NY"
    And the members tab shows "Maya Chen" in "New York"

  # H3 — Happy path: a KYC approver accepts, for 12 months
  @us_site
  Scenario: Approver accepts
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has a declaration waiting for review
    When I accept the declaration of "Maya Chen"
    Then the declaration of "Maya Chen" is accepted for 12 months
    And the security log has "eligibility.accepted"

  # H4 — Happy path: the fund records a company's answers and accepts them
  @us_site
  Scenario: Staff records for an investor
    Given "Cedar Ridge LLC" is a company investor with a KYC
    When I record and accept a declaration for the company "Cedar Ridge LLC"
    Then the declaration of "Cedar Ridge LLC" is accepted for 12 months
    And the card says it was entered by and accepted by "Priya"

  # H5 — Happy path: one accepted declaration covers every US SPV of the KYC
  @us_site
  Scenario: Reused on a second SPV
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And there is the US SPV "Juniper SPV III"
    And "Maya Chen" has committed $50000 to "Juniper SPV III"
    Then the member "Maya Chen" of "Juniper SPV III" is "Eligible"

  # E1 — Edge case: a non-US investor has no state
  @us_site
  Scenario: Non-US investor
    Given "Wei Tan" is an individual investor with a KYC
    And the firm has the SPV feature
    And "Wei Tan" has committed $100000 to "Northstar SPV I"
    When I set the residence of "Wei Tan" to "Singapore", "" on the KYC form
    Then the KYC of "Wei Tan" has the residence "SG"

  # E2 — Edge case: the India site's KYC form has none of the new fields and saves as before
  Scenario: India KYC form unchanged
    Given "Asha Rao" is an individual investor with a KYC
    Then the KYC form of "Asha Rao" saves with no US fields

  # E3 — Edge case: valid through its last day
  @us_site
  Scenario: Last valid day
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration valid until 0 days from today
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    Then the member "Maya Chen" of "Northstar SPV I" is "Eligible"

  # E4 — Edge case: blocked the day after, with the date
  @us_site
  Scenario: Expired
    Given "J. Romero" is an individual investor with a KYC
    And the investor "J. Romero" has an accepted declaration valid until -1 days from today
    And "J. Romero" has committed $100000 to "Northstar SPV I"
    Then the member "J. Romero" of "Northstar SPV I" is "Blocked" with yesterday's expiry

  # E6 — Edge case: a newer rejected declaration beats an older accepted one
  @us_site
  Scenario: Reject after acceptance
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And the investor "Maya Chen" has a declaration waiting for review
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    When I reject the declaration of "Maya Chen" with "Letter is unsigned"
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "Declaration rejected: Letter is unsigned"

  # X1 — Error case: a state that is not on the list is refused, whoever sends it
  @us_site
  Scenario: Invalid state
    Given "Maya Chen" is an individual investor with a KYC
    When I post a declaration for "Maya Chen" with the state "ZZ"
    Then "Maya Chen" has no declaration and no residence

  # X2 — Error case: an investor cannot accept their own declaration
  @us_site
  Scenario: Investor cannot accept
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has a declaration waiting for review
    When the investor "Maya Chen" posts an acceptance of their own declaration
    Then the declaration of "Maya Chen" is still waiting for review

  # X3 — Error case: another firm sees and decides nothing
  @us_site
  Scenario: Other firm refused
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has a declaration waiting for review
    And a user of another firm on the US site
    When the user of another firm opens the declaration form of "Maya Chen"
    Then the page does not show the KYC of "Maya Chen"
    When the user of another firm posts an acceptance for "Maya Chen"
    Then the declaration of "Maya Chen" is still waiting for review

  # E26 — Edge case: on the India site a member of a US SPV gives country and state, never a US tax ID
  Scenario: India-site member of a US SPV
    Given "Asha Rao" is an individual investor with a KYC
    And the firm has the SPV feature
    And "Asha Rao" has committed $100000 to "Northstar SPV I"
    When I set the residence of "Asha Rao" to "United States", "New York" on the India KYC form
    Then the KYC of "Asha Rao" has the residence "US-NY"
    And the India KYC page of "Asha Rao" shows "New York" and no tax ID or eligibility card

  # E26 — Edge case: another investor of the same firm, not in the SPV, sees the form as before
  Scenario: India-site investor outside the SPV
    Given "Asha Rao" is an individual investor with a KYC
    And the firm has the SPV feature
    And "Vik Shah" is an individual investor with a KYC
    And "Vik Shah" has committed $100000 to "Northstar SPV I"
    Then the KYC form of "Asha Rao" saves with no US fields

  # E40 — Edge case: a US investor in the firm's ordinary fund is never asked for country and state, though the firm also
  # runs an SPV; the SPV's own member is
  @us_site
  Scenario: US investor in an ordinary fund
    Given "Asha Rao" is an individual investor with a KYC
    And the firm has the SPV feature
    And "Asha Rao" has committed $100000 to the ordinary fund "Juniper Growth Fund"
    And "Maya Chen" is an individual investor with a KYC
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    Then the US KYC form and page of "Asha Rao" have the tax ID and no country or state
    When the investor "Asha Rao" opens their KYC form
    Then the KYC form asks for the tax ID and not for a country or state
    When the investor "Maya Chen" opens their KYC form
    Then the KYC form asks for the tax ID, and the country is compulsory

  # E40 — Edge case: the KYC Excel and the blank sheet have the two columns only while the firm runs a US SPV
  @us_site
  Scenario: Country and state columns only for a firm with a US SPV
    Given "Maya Chen" is an individual investor with a KYC
    Then the KYC Excel and blank sheet have country and state columns
    When the firm has no SPV
    Then the KYC Excel and blank sheet omit country and state columns

  # E27 — Edge case: a US firm that runs no SPV
  @us_site
  Scenario: No SPV, no eligibility card
    Given "Maya Chen" is an individual investor with a KYC
    Then the KYC page of "Maya Chen" has the eligibility card
    When the firm has no SPV
    Then the KYC page of "Maya Chen" has no eligibility card
