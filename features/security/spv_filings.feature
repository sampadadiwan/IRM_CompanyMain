# Who may reach US SPV filings (openspec/changes/us-spv-filings/business-rules.md X4, X7, X12).
@funds
Feature: SPV filings access

  Background:
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"

  # X7 — Error case: another firm; X12 — Error case: another firm starting an SEC check
  Scenario: X7, X12 another firm is refused
    Given Orion Capital, another firm with the SPV feature
    And Orion's US SPV "Orion SPV" sold to an investor in "CA" on "2027-03-01"
    When Orion's admin is signed in
    Then every action I post on the filing and the SPV is refused
    And Orion sees only its own filings

  # X7 — Error case: an investor of the SPV
  Scenario: X7 an investor is refused
    When the LP "Asha" is signed in
    Then the filings screens of the SPV are refused to me
    And every action I post on the filing and the SPV is refused

  # X7 — Error case: staff who may only look
  Scenario: X7 a viewer can look but not act
    Given Sam, an employee of my firm who is not an admin
    And Sam can view the SPV
    When Sam is signed in
    Then I can see the filings of the SPV but no buttons to change them
    And every action I post on the filing and the SPV is refused

  # X7 — Error case: staff without access to this SPV
  Scenario: X7 an employee without access to the SPV is refused
    Given Sam, an employee of my firm who is not an admin
    When Sam is signed in
    Then every action I post on the filing and the SPV is refused

  # X7 — Error case: an investor who was given the SPV still can't open the proof
  Scenario: X7 proof is not open to investors
    When I upload proof for "California notice" filed on "2027-03-02" by "Counsel" with accession ""
    Then the proof is saved
    And the proof of "California notice" can't be opened by "Asha"

  # X4 — Error case: an employee writing a rule, and an admin writing a default
  Scenario: X4 state rules are kept from the wrong hands
    Given Sam, an employee of my firm who is not an admin
    And Sam can view the SPV
    When I post a state rule for "CA" with 1 days, asking for the default too
    Then no state rule was added
    When Sam is signed in
    And I post a state rule for "CA" with 1 days, asking for the default not
    Then no state rule was added
