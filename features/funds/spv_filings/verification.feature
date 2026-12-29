# The Form D compared with the SEC's public record. The SEC is stubbed: no request leaves the machine.
# Worked examples: openspec/changes/us-spv-filings/business-rules.md#4-phase-4--verification-sec-stubbed
@funds @edgar-http
Feature: Form D verification

  Background:
    Given the firm's US SPV "Northstar SPV I" on "2027-03-15"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Ben      | US-NY | 2027-03-01 |
    And the SPV has CIK "0001999999" and an offering of 2000000 dollars
    And the first sale of the SPV is confirmed as "2027-03-01"

  # H10 — Happy case: found and the same; E18 — Edge case: another investor count is information only
  Scenario: H10, E18 the record matches
    Given the "Form D" filing was filed on "2027-03-12" with proof
    And the SEC's record holds a matching Form D
    When I open the "Form D" filing
    And I press Check again
    Then the SEC check tells me "Verified"
    And the filing shows as "Verified"
    And the comparison shows:
      | field                 | sec        | result      |
      | Issuer name           | NORTHSTAR  | Matches     |
      | Federal exemption     | 506(b)     | Matches     |
      | Total offering amount | $2,000,000 | Matches     |
      | Investors             | 18         | Information |

  # H11 — Happy case: counsel filed it and told nobody
  Scenario: H11 the weekly check finds a Form D nobody recorded
    Given the SEC's record holds a matching Form D
    When the weekly SEC check runs on "2027-03-21"
    And I open the "Form D" filing
    Then the filing shows as "Verified"
    And the filing page shows "0001999999-27-000001"
    When I open the Filings tab of the SPV
    Then the Filings tab lists:
      | filing             | due        | status    | note                    |
      | Form D             | 2027-03-16 | Verified  | Found on the SEC record |
      | New York notice    | 2027-03-16 | Overdue   |                         |
      | Form D amendment 1 | 2028-03-12 | Scheduled |                         |

  # E19 — Edge case: 7% apart is fine; E20 — Edge case: 15% apart is not
  Scenario Outline: <case> an offering amount <words> the record
    Given the "Form D" filing was filed on "2027-03-12" with proof
    And the SPV has CIK "0001999999" and an offering of <ours> dollars
    And the SEC's record holds a matching Form D
    When I open the "Form D" filing
    And I press Check again
    Then the filing shows as "<status>"

    Examples:
      | case | words            | ours    | status   |
      | E19  | within 10% of    | 2150000 | Verified |
      | E20  | over 10% off     | 2300000 | Differs  |

  # E21 — Edge case: filed after the deadline
  Scenario: E21 a late filing is verified and says how late
    Given it is now "2027-03-19"
    And the "Form D" filing was filed on "2027-03-18" with proof
    And the SEC's record holds a Form D filed on "2027-03-18"
    When I open the "Form D" filing
    And I press Check again
    Then the filing shows as "Verified"
    And the comparison shows:
      | field | sec               | result      |
      | Filed | Filed 2 days late | Information |

  # E22 — Edge case: CapHive's own records change later; told once
  Scenario: E22 a verified filing that stops matching
    Given the "Form D" filing was filed on "2027-03-12" with proof
    And the SEC's record holds a matching Form D
    When the weekly SEC check runs on "2027-03-21"
    And CapHive now holds the exemption 506(c)
    And the weekly SEC check runs on "2027-04-25"
    And the weekly SEC check runs on "2027-05-30"
    And I open the "Form D" filing
    Then the filing shows as "Differs"
    And the check history has 2 earlier checks
    And "Priya" has 1 notice about "differs from the SEC record"

  # E23 — Edge case: states have no public record to check
  Scenario: E23 a state notice has no check
    Given the SPV's filings were worked out
    When I open the "New York notice" filing
    Then the filing page has no Check again button

  # X8 — Error case: a different exemption was claimed
  Scenario: X8 the exemption differs
    Given the "Form D" filing was filed on "2027-03-12" with proof
    And the SEC's record holds a Form D that claims 506(c)
    When I open the "Form D" filing
    And I press Check again
    Then the filing shows as "Differs"
    And the filing page shows "Ask counsel whether an amendment is needed"
    And the comparison shows:
      | field             | sec    | result  |
      | Federal exemption | 506(c) | Differs |

  # X9 — Error case: the number was typed wrong
  Scenario: X9 the accession number is not on the record
    Given the "Form D" filing was filed on "2027-03-12" with proof
    And the accession number entered for the Form D is wrong
    And the SEC's record holds a matching Form D
    When I open the "Form D" filing
    And I press Check again
    Then the SEC check tells me "The SEC has no matching Form D yet"
    And the filing shows as "Evidenced"

  # X10 — Error case: the SEC is down, says stop, or answers with nonsense
  Scenario Outline: X10 the SEC answers <answer>
    Given the "Form D" filing was filed on "2027-03-12" with proof
    And the SEC answers with "<answer>"
    When I open the "Form D" filing
    And I press Check again
    Then the SEC check tells me "<message>"
    And the filing shows as "Evidenced"

    Examples:
      | answer | message                                  |
      | 503    | Could not reach the SEC. Nothing changed |
      | 429    | Could not reach the SEC. Nothing changed |
      | 404    | The SEC has no record for CIK 0001999999 |
      | junk   | Could not reach the SEC. Nothing changed |

  # X10 — Error case: the Form D itself can't be read
  Scenario: X10 the Form D is not readable
    Given the "Form D" filing was filed on "2027-03-12" with proof
    And the SEC's Form D is not readable
    When I open the "Form D" filing
    And I press Check again
    Then the SEC check tells me "The SEC record could not be read. Nothing changed"
    And the filing shows as "Evidenced"

  # X11 — Error case: no CIK
  Scenario: X11 without a CIK the SEC is not asked
    Given the "Form D" filing was filed on "2027-03-12" with proof
    And the SPV has CIK "" and an offering of 2000000 dollars
    When I open the "Form D" filing
    Then the page asks for the CIK
    When I press Check again
    Then the SEC check tells me "Enter the SPV's CIK"
    And the SEC was not asked
    When I set the CIK "0001999999" and offering amount "2,000,000"
    And the SEC's record holds a matching Form D
    And I open the "Form D" filing
    And I press Check again
    Then the filing shows as "Verified"
