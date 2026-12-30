# US SPV investor onboarding, phase 2: the US tax ID in place of PAN, and W-9 / W-8 forms, on the US site only
# (openspec/changes/us-spv-investor-onboarding/business-rules.md, section 2).
@kyc @us_spv
Feature: US tax ID and tax forms

  Background:
    Given Juniper Ventures runs the US SPV "Northstar SPV I"

  # H6 — Happy path: a W-9 with its PDF shows on the card with the tax ID
  @us_site
  Scenario: Add a W-9
    Given "Maya Chen" is an individual investor of "US" with the tax ID "123456789"
    When I add a "W-9" to "Maya Chen" signed on "2026-12-01" with the tax ID type "SSN"
    Then the eligibility card shows the tax form "W-9 123456789"

  # H7 — Happy path: a W-8 runs to the end of the third year after it was signed
  @us_site
  Scenario: W-8 expiry
    Given "Wei Tan" is an individual investor of "SG" with the tax ID "S1234567D"
    When I add a "W-8BEN" to "Wei Tan" signed on "2026-03-10" with the tax ID type "Foreign tax ID"
    Then the tax form of "Wei Tan" expires on "2029-12-31"

  # H8 — Happy path: the KYC form asks for the SSN / EIN, not a PAN, and the KYC page shows it
  @us_site
  Scenario: US label
    Given "Maya Chen" is an individual investor with a KYC
    And the firm has the SPV feature
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    When I open the KYC form of "Maya Chen"
    Then the KYC form has the field "SSN / EIN / Tax ID" and no PAN field
    When I set the residence of "Maya Chen" to "United States", "New York" on the KYC form
    And I save the tax ID "123-45-6789" on the KYC form of "Maya Chen"
    Then the KYC page of "Maya Chen" shows the tax ID "123-45-6789"

  # H15 — Happy path: the KYC sheet brings the tax ID and the residence
  @us_site
  Scenario: Imported tax ID
    Given "Maya Chen" is an individual investor with a KYC
    When I upload a KYC sheet for "Maya Chen" with the tax ID "123-45-6789", country "United States" and state "NY"
    Then the imported KYC "Maya Chen Trust" has the tax ID "123-45-6789", country "US" and state "NY"

  # H16 — Happy path: a number saved in PAN before this release is the KYC's tax ID, as it was typed
  @us_site
  Scenario: Existing tax IDs
    Given "Maya Chen" is an individual investor with a KYC
    And the KYC of "Maya Chen" was saved with "123-45-6789" in PAN before this release
    Then the KYC page of "Maya Chen" shows the tax ID "123-45-6789"
    When I start onboarding "New LP" with the email "new-lp@example.com"
    And I go on to the KYC step and enter the Tax ID "123456789"
    Then the KYC step should warn that the Tax ID is on the KYC of "Maya Chen"
    When I add a "W-9" to "Maya Chen" signed on "2026-12-01" with the tax ID type "SSN"
    Then the eligibility card shows the tax form "123-45-6789"

  # E7 — Edge case: the card and the tax form page show the number in full, never masked
  @us_site
  Scenario: New screens show the tax ID in full
    Given "Maya Chen" is an individual investor of "US" with the tax ID "123456789"
    When I add a "W-9" to "Maya Chen" signed on "2026-12-01" with the tax ID type "SSN"
    Then the eligibility card shows the tax form "123456789"
    And the tax form page of "Maya Chen" shows "123456789" and never "•••••"

  # E23 — Edge case: the KYC's JSON has the full number as PAN, as before the US SPV work
  @us_site
  Scenario: JSON unchanged
    Given "Maya Chen" is an individual investor of "US" with the tax ID "987654321"
    When I save the tax ID "123-45-6789" on the KYC form of "Maya Chen"
    Then the JSON of "Maya Chen" has the PAN "123-45-6789"

  # E41 — Edge case: a client's own system still saves the number under its old name, PAN
  @us_site
  Scenario: Saved under the old name
    Given "Maya Chen" is an individual investor of "US" with the tax ID "987654321"
    When the KYC of "Maya Chen" is saved with the PAN "123-45-6789"
    Then the JSON of "Maya Chen" has the PAN "123-45-6789"

  # E24 — Edge case: the onboarding wizard finds the same number, dashes or not
  @us_site
  Scenario: Duplicate found
    Given "Maya Chen" is an individual investor of "US" with the tax ID "123456789"
    When I start onboarding "New LP" with the email "new-lp@example.com"
    And I go on to the KYC step and enter the Tax ID "123-45-6789"
    Then the KYC step should warn that the Tax ID is on the KYC of "Maya Chen"

  # E25 — Edge case: the India site has PAN as before and nothing of the US tax ID
  Scenario: No trace on the India site
    Given "Asha Rao" is an individual investor with a KYC
    Then the India KYC form, page and Excel of "Asha Rao" have PAN and nothing of the US tax ID

  # X4 — Error case: a W-9 needs nine digits
  @us_site
  Scenario: Short SSN
    Given "Maya Chen" is an individual investor of "US" with the tax ID "12345678"
    When I add a "W-9" to "Maya Chen" signed on "2026-12-01" with the tax ID type "SSN"
    Then the tax form is refused with "A W-9 needs a 9-digit SSN, EIN or ITIN on the KYC"

  # X5 — Error case: another investor of the same fund cannot open it
  @us_site
  Scenario: Another investor refused
    Given "Maya Chen" is an individual investor of "US" with the tax ID "123456789"
    And "Wei Tan" is an individual investor of "SG" with the tax ID "S1234567D"
    And the investor "Maya Chen" has a W-9
    When the investor "Wei Tan" opens the tax form of "Maya Chen"
    Then the tax form is not shown
