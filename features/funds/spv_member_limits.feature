# US SPV investor onboarding, phase 4: the Members eligibility tab, the investor and retirement-plan limits, and their
# alerts (openspec/changes/us-spv-investor-onboarding/business-rules.md, section 4; E5 is from section 1).
@funds @us_spv @us_site
Feature: US SPV members and limits

  Background:
    Given Juniper Ventures runs the US SPV "Northstar SPV I"

  # H12 — Happy path: the cards add up to every member, and the filter narrows the table only
  Scenario: Counts
    Given 15 more eligible investors have committed to "Northstar SPV I"
    And "Wei Tan" is an individual investor with a KYC
    And the investor "Wei Tan" has a declaration waiting for review
    And "Wei Tan" has committed $1000 to "Northstar SPV I"
    And "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has a declaration waiting for review
    And "Maya Chen" has committed $1000 to "Northstar SPV I"
    And "J. Romero" is an individual investor with a KYC
    And "J. Romero" has committed $1000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the member cards show 15 eligible, 2 to review and 1 blocked
    And the members tab of "Northstar SPV I" takes at most 12 queries
    When I filter the members by "Blocked"
    Then 1 member is listed

  # H13 — Happy path: the 90th counted investor brings a warning and one alert, however often the job runs
  Scenario: Near the investor limit
    Given Dana is tagged Compliance at the firm
    And "Cedar Ridge LLC" is a company investor with a KYC
    And the investor "Cedar Ridge LLC" has an accepted declaration counting 89 owners
    And "Cedar Ridge LLC" has committed $1000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the SPV counts 89 of 100 investors, "no warning"
    When the nightly SPV compliance job runs
    Then Dana has 0 notices saying "investor limit"
    Given "Maya Chen" is an individual investor with a KYC
    And "Maya Chen" has committed $1000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the SPV counts 90 of 100 investors, "Near limit"
    When the nightly SPV compliance job runs
    And the nightly SPV compliance job runs
    Then Dana has 1 notice saying "Northstar SPV I is near its investor limit: 90 of 100"
    And Dana sees the notice "Northstar SPV I is near its investor limit: 90 of 100" in her notifications

  # H14 — Happy path: $400,000 of $2,000,000 is 20.0%, near the 25% line
  Scenario: Near the ERISA limit
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration of retirement-plan money
    And "Maya Chen" has committed $400000 to "Northstar SPV I"
    And "Wei Tan" is an individual investor with a KYC
    And "Wei Tan" has committed $1600000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the retirement-plan share is "20.0%", "Near limit"

  # E5 — Edge case: evidence about to run out is announced once
  Scenario: One expiry alert
    Given Dana is tagged Compliance at the firm
    And "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration valid until 20 days from today
    And "Maya Chen" has committed $1000 to "Northstar SPV I"
    When the nightly SPV compliance job runs
    And the nightly SPV compliance job runs
    Then Dana has 1 notice saying "the eligibility evidence of Maya Chen expires on"

  # E17 — Edge case: exactly the limit is near it, one more is over
  Scenario: At and over the limit
    Given "Cedar Ridge LLC" is a company investor with a KYC
    And the investor "Cedar Ridge LLC" has an accepted declaration counting 100 owners
    And "Cedar Ridge LLC" has committed $1000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the SPV counts 100 of 100 investors, "Near limit"
    Given "Maya Chen" is an individual investor with a KYC
    And "Maya Chen" has committed $1000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the SPV counts 101 of 100 investors, "Over limit"

  # E18 — Edge case: two commitments of one investor count once
  Scenario: One investor twice
    Given "Maya Chen" is an individual investor with a KYC
    And "Maya Chen" has committed $1000 to "Northstar SPV I"
    And "Maya Chen" has committed $2000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the SPV counts 1 of 100 investors, "no warning"

  # E19 — Edge case: a company formed to invest counts as its owners
  Scenario: Look-through
    Given "Cedar Ridge LLC" is a company investor with a KYC
    And the investor "Cedar Ridge LLC" has an accepted declaration counting 5 owners
    And "Cedar Ridge LLC" has committed $1000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the SPV counts 5 of 100 investors, "no warning"

  # E20 — Edge case: exactly 25% is over
  Scenario: At 25 percent
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration of retirement-plan money
    And "Maya Chen" has committed $500000 to "Northstar SPV I"
    And "Wei Tan" is an individual investor with a KYC
    And "Wei Tan" has committed $1500000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the retirement-plan share is "25.0%", "Over limit"

  # E21 — Edge case: the manager's own money changes nothing
  Scenario: Affiliates excluded
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration of retirement-plan money
    And "Maya Chen" has committed $400000 to "Northstar SPV I"
    And "Wei Tan" is an individual investor with a KYC
    And "Wei Tan" has committed $1600000 to "Northstar SPV I"
    And "Juniper GP LLC" is a company investor with a KYC
    And the investor "Juniper GP LLC" has an accepted declaration as the manager's affiliate
    And "Juniper GP LLC" has committed $100000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the retirement-plan share is "20.0%", "Near limit"

  # E22 — Edge case: no money yet is 0.0%, not an error
  Scenario: No money yet
    Given "Maya Chen" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration of retirement-plan money
    And "Maya Chen" has committed $0 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the retirement-plan share is "0.0%", "no warning"
