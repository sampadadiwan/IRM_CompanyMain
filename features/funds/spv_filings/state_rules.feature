# What each US state asks for, and who may change it.
# Worked examples: openspec/changes/us-spv-filings/business-rules.md#2-phase-2--generation-and-state-rules
@funds
Feature: US state filing rules

  # H5 — Happy case: the firm's own rule beats the default; E13 — Edge case: other firms keep the default
  # E16 — Edge case: a rule changed later moves open filings only
  Scenario: H5, E13, E16 a firm's own rule
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And Orion Capital, another firm with the SPV feature
    And Orion's US SPV "Orion SPV" sold to an investor in "CA" on "2027-03-01"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
      | Ben      | US-NY | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    When I save a firm rule for "CA" with "10" days in force from "2027-03-01"
    Then the state rule is saved
    When I open the Filings tab of the SPV
    Then the Filings tab lists:
      | filing            | due        | status |
      | California notice | 2027-03-11 | Due    |
      | Form D            | 2027-03-16 | Due    |
      | New York notice   | 2027-03-16 | Due    |
    And Orion's "CA" filing is due "2027-03-16"
    Given the "California notice" filing was filed on "2027-03-02" with proof
    When I save a firm rule for "CA" with "20" days in force from "2027-03-02"
    Then the state rule is saved
    When I save a firm rule for "NY" with "20" days in force from "2027-03-02"
    Then the state rule is saved
    When I open the Filings tab of the SPV
    Then the Filings tab lists:
      | filing            | due        | status    |
      | California notice | 2027-03-11 | Evidenced |
      | Form D            | 2027-03-16 | Due       |
      | New York notice   | 2027-03-22 | Due       |

  # E14 — Edge case: Florida asks for nothing; E15 — Edge case: no rule held for Ohio
  # E28 — Edge case: rules nobody has reviewed say so
  Scenario: E14, E15 states that need nothing or are not known
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Fay      | US-FL | 2027-03-01 |
      | Omar     | US-OH | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    When I refresh the filings
    Then the Filings tab lists:
      | filing         | due        | status       | note                 |
      | Florida notice |            | Not required |                      |
      | Form D         | 2027-03-16 | Due          | no Assumed           |
      | Ohio notice    | 2027-03-16 | Due          | Assumed — check rule |
    When I open the "Florida notice" filing
    Then the filing page shows "Florida asks for no notice"
    And the filing page shows "Open source"

  # E28 — Edge case: the badge goes once a lawyer's review is recorded; E29 — Edge case: Guam's need is not known
  Scenario: E28, E29 researched rules are pending legal review
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And CapHive's default rules are loaded from the research
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
      | Ben      | US-NY | 2027-03-01 |
      | Gia      | US-GU | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    When CapHive support records a legal review for "CA"
    And I open the Filings tab of the SPV
    Then the Filings tab lists:
      | filing            | due        | status | note                                       |
      | Form D            | 2027-03-16 | Due    | no Pending legal review                    |
      | California notice | 2027-03-16 | Due    | no Pending legal review                    |
      | Guam notice       | 2027-03-16 | Due    | Pending legal review, Assumed — check rule |
      | New York notice   | 2027-03-16 | Due    | Pending legal review                       |
    And loading the default rules again changes nothing

  # H8 — Happy case: a state that asks for a renewal
  Scenario: H8 a renewal follows a filed notice
    Given the firm's US SPV "Northstar SPV I" on "2027-03-15"
    And NY renews every 48 months
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Ben      | US-NY | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    When I upload proof for "New York notice" filed on "2027-03-10" by "Counsel" with accession ""
    Then the proof is saved
    And the Filings tab lists:
      | filing             | due        | status    |
      | Form D             | 2027-03-16 | Due       |
      | New York notice    | 2027-03-16 | Evidenced |
      | New York renewal 1 | 2031-03-10 | Scheduled |

  # X3 — Error case: too many days, or a second rule from the same day
  Scenario: X3 a rule with wrong values is refused
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    When I save a firm rule for "CA" with "400" days in force from "2027-03-02"
    Then the state rule is refused with "must be less than or equal to 365"
    When I save a firm rule for "CA" with "20" days in force from "2027-03-02"
    Then the state rule is saved
    When I save a firm rule for "CA" with "25" days in force from "2027-03-02"
    Then the state rule is refused with "already has a rule for this state"
