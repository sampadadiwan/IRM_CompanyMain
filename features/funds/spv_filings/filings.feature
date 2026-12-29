# What a US SPV files, by when, and the proof that it did.
# Worked examples: openspec/changes/us-spv-filings/business-rules.md
@funds
Feature: US SPV filings

  # H1 — Happy case: the first signature proposes the first sale
  Scenario: H1 first sale proposed from the first signature
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | signed     |
      | Asha     | US-CA | 2027-03-01 |
    When I refresh the filings
    Then the first sale is proposed as "2027-03-01" from "Asha"
    And the Filings tab lists:
      | filing            | due        | status | note        |
      | Form D            | 2027-03-16 | Due    | Provisional |
      | California notice | 2027-03-16 | Due    | Provisional |

  # H12 — Happy case: a person confirms it; H2 — then changes it with a reason; X1, X2 — Error cases: no reason, future date
  Scenario: H12, X1, X2, H2 confirm the first sale, then change it
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | signed     |
      | Asha     | US-CA | 2027-03-01 |
    And the SPV's filings were worked out
    When I open the Filings tab of the SPV
    And I confirm the first sale
    Then the first sale of the SPV is "2027-03-01", confirmed by me
    And the Filings tab lists:
      | filing            | due        | status | note           |
      | Form D            | 2027-03-16 | Due    | no Provisional |
      | California notice | 2027-03-16 | Due    | no Provisional |
    When I use "Change first sale date" with date "2027-03-02" and reason ""
    Then the filing form says "Say why the date is changing"
    And the first sale stays "2027-03-01"
    When I open the Filings tab of the SPV
    And I use "Change first sale date" with date "2027-03-03" and reason "Typing error"
    Then the filing form says "The date can't be in the future"
    And the first sale stays "2027-03-01"
    When I open the Filings tab of the SPV
    And I use "Change first sale date" with date "2027-03-02" and reason "Countersigned the next day"
    Then the change of first sale is recorded from "2027-03-01" to "2027-03-02" because "Countersigned the next day"
    And the Filings tab lists:
      | filing            | due        | status |
      | Form D            | 2027-03-17 | Due    |
      | California notice | 2027-03-17 | Due    |

  # E1 — Edge case: the earliest of several signatures; E27 — Edge case: it was not a sale, so the next is proposed
  Scenario: E1, E27 the earliest signature is proposed, and the next one when it was not a sale
    Given the firm's US SPV "Northstar SPV I" on "2027-03-04"
    And these investors committed to the SPV:
      | investor | place | signed     |
      | Asha     | US-CA | 2027-03-03 |
      | Ben      | US-NY | 2027-03-01 |
    When I refresh the filings
    Then the first sale is proposed as "2027-03-01" from "Ben"
    When I say the signature is not a sale because "It was a side letter"
    Then the first sale is proposed as "2027-03-03" from "Asha"
    And the Filings tab lists:
      | filing            | due        | status | note        |
      | Form D            | 2027-03-18 | Due    | Provisional |
      | California notice | 2027-03-18 | Due    | Provisional |
      | New York notice   | 2027-03-18 | Due    | Provisional |

  # E2 — Edge case: a signature older than the confirmed date warns once and changes nothing
  Scenario: E2 an earlier signature appears after confirmation
    Given the firm's US SPV "Northstar SPV I" on "2027-03-08"
    And the first sale of the SPV is confirmed as "2027-03-05"
    And these investors committed to the SPV:
      | investor | place | signed     |
      | Asha     | US-CA | 2027-03-01 |
    When I refresh the filings
    And I refresh the filings
    Then the tab warns that an earlier signature exists on "2027-03-01"
    And the first sale stays "2027-03-05"
    And "Priya" has 1 notice about "An earlier signature exists"

  # E3 — Edge case: signed on paper only
  Scenario: E3 no signed document asks for the date
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
    When I refresh the filings
    Then the tab asks for the first sale date and lists no filings
    When I use "Enter first sale date" with date "2027-03-01" and reason ""
    Then the first sale of the SPV is "2027-03-01", confirmed by me
    And the Filings tab lists:
      | filing            | due        | status |
      | Form D            | 2027-03-16 | Due    |
      | California notice | 2027-03-16 | Due    |

  # E25 — Edge case: chased daily until confirmed; E26 — Edge case: late, so admins are told too
  Scenario: E25, E26 an unconfirmed first sale is chased every day
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And Sam, an employee of my firm who is not an admin
    And Sam can view the SPV
    And "Sam" is tagged Compliance
    And these investors committed to the SPV:
      | investor | place | signed     |
      | Asha     | US-CA | 2027-03-01 |
    And the SPV's filings were worked out
    When the daily filing reminder runs on "2027-03-03"
    And the daily filing reminder runs on "2027-03-03"
    And the daily filing reminder runs on "2027-03-04"
    Then "Sam" has 3 notices about "Confirm the first sale date of Northstar SPV I"
    And "Priya" has 0 notices about "Confirm the first sale date"
    When the daily filing reminder runs on "2027-03-17"
    Then "Priya" has 1 notice about "Confirm the first sale date"
    And "Asha" has 0 notices about "first sale"
    When I open the Filings list
    Then the Filings list asks me to confirm the first sale of "Northstar SPV I"
    And the Filings list shows 2 filings with cards due 0, overdue 2, verified 0, evidenced 0

  # X13 — Error case: proof before anyone confirmed the first sale
  Scenario: X13 proof is refused before the first sale is confirmed
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | signed     |
      | Asha     | US-CA | 2027-03-01 |
    And the SPV's filings were worked out
    When I upload proof for "California notice" filed on "2027-03-02" by "Counsel" with accession ""
    Then the filing form says "Confirm the first sale date first"
    And "California notice" is still open with no proof

  # H3 — Happy case: Form D and one notice per state; E4 — Edge case: repeating it adds nothing
  # E7 — Edge case: outside the US; E8 — Edge case: in the US with no state; H4 — Happy case: a new state later
  Scenario: H3, E4, E7, E8, H4 filings follow the investors' states
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
      | Ben      | US-NY | 2027-03-01 |
      | Chen     | US-TX | 2027-03-01 |
      | Devi     | SG    | 2027-03-01 |
      | Eli      | US    | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    When I refresh the filings
    And I refresh the filings
    Then the Filings tab lists:
      | filing            | due        | status | note                     |
      | Form D            | 2027-03-16 | Due    | First sale               |
      | California notice | 2027-03-16 | Due    | 1 investor in California |
      | New York notice   | 2027-03-16 | Due    | 1 investor in New York   |
      | Texas notice      | 2027-03-16 | Due    | 1 investor in Texas      |
    And the tab warns that "Eli" has no country or US state
    Given it is now "2027-04-02"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Gus      | US-WA | 2027-04-01 |
    When I refresh the filings
    Then the Filings tab lists:
      | filing            | due        | status  |
      | Form D            | 2027-03-16 | Overdue |
      | California notice | 2027-03-16 | Overdue |
      | New York notice   | 2027-03-16 | Overdue |
      | Texas notice      | 2027-03-16 | Overdue |
      | Washington notice | 2027-04-16 | Due     |

  # E5 — Edge case: day 15 is a Saturday; E6 — Edge case: day 15 is Martin Luther King Jr. Day
  Scenario Outline: <case> a deadline moves to the next business day
    Given the firm's US SPV "Northstar SPV I" on "<today>"
    And the first sale of the SPV is confirmed as "<sold>"
    When I refresh the filings
    Then the Filings tab lists:
      | filing | due   | status |
      | Form D | <due> | Due    |

    Examples:
      | case | today      | sold       | due        |
      | E5   | 2027-03-06 | 2027-03-05 | 2027-03-22 |
      | E6   | 2027-01-04 | 2027-01-03 | 2027-01-19 |

  # E9 — Edge case: the state's only investor left; E10 — Edge case: but proof was already uploaded
  # E24 — Edge case: an investor who moves later changes nothing
  Scenario: E9, E10, E24 investors who leave or move
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
      | Ben      | US-NY | 2027-03-01 |
      | Chen     | US-TX | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    And the "Texas notice" filing was filed on "2027-03-02" with proof
    And "Chen" is no longer an investor in the SPV
    And "Ben" is no longer an investor in the SPV
    And the KYC of "Asha" now says "US-WA"
    When I refresh the filings
    Then the Filings tab lists:
      | filing            | due        | status       |
      | Form D            | 2027-03-16 | Due          |
      | California notice | 2027-03-16 | Due          |
      | New York notice   | 2027-03-16 | Not required |
      | Texas notice      | 2027-03-16 | Evidenced    |

  # H6 — Happy case: a state's receipt; H7 — Happy case: Form D filed starts the yearly amendment
  # X5, X6 — Error cases: no file, bad accession number, a date in the future; E11 — Edge case: the offering is closed
  Scenario: H6, X5, X6, H7, E11 proof is uploaded and the next filing appears
    Given the firm's US SPV "Northstar SPV I" on "2027-03-15"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Ben      | US-NY | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    When I save proof for "New York notice" without a file
    Then the filing form says "Upload the proof"
    When I upload proof for "New York notice" filed on "2027-03-10" by "Counsel" with accession ""
    Then the proof is saved
    When I upload proof for "Form D" filed on "2027-03-12" by "Counsel" with accession "123"
    Then the filing form says "Enter the accession number as on the SEC receipt"
    When I upload proof for "Form D" filed on "2027-03-16" by "Counsel" with accession "0001999999-27-000001"
    Then the filing form says "The date can't be in the future"
    And "Form D" is still open with no proof
    When I upload proof for "Form D" filed on "2027-03-12" by "Counsel" with accession "0001999999-27-000001"
    Then the proof is saved
    And the Filings tab lists:
      | filing             | due        | status    | note    |
      | Form D             | 2027-03-16 | Evidenced | Counsel |
      | New York notice    | 2027-03-16 | Evidenced | Counsel |
      | Form D amendment 1 | 2028-03-12 | Scheduled |         |
    When I mark the offering closed
    Then the Filings tab lists:
      | filing             | due        | status       |
      | Form D             | 2027-03-16 | Evidenced    |
      | New York notice    | 2027-03-16 | Evidenced    |
      | Form D amendment 1 | 2028-03-12 | Not required |

  # H9 — Happy case: the cards count the rows below them, also after a search
  Scenario: H9 the list and its counts
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And another US SPV "Zenith SPV"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
      | Ben      | US-NY | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    And the "New York notice" filing was filed on "2027-03-02" with proof
    And the first sale of "Zenith SPV" is confirmed as "2027-02-01"
    When I open the Filings list
    Then the Filings list shows 4 filings with cards due 2, overdue 1, verified 0, evidenced 1
    When I search the Filings list for "Zenith"
    Then the Filings list shows 1 filings with cards due 0, overdue 1, verified 0, evidenced 0
    And the calendar shows the deadline "Filing due: Form D"

  # E17 — Edge case: one reminder, to the compliance people only
  Scenario: E17 a filing due within a week is reminded about once
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And Sam, an employee of my firm who is not an admin
    And Sam can view the SPV
    And "Sam" is tagged Compliance
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
    And the first sale of the SPV is confirmed as "2027-03-01"
    When the daily filing reminder runs on "2027-03-09"
    And the daily filing reminder runs on "2027-03-09"
    Then "Sam" has 1 notice about "2 filings of Northstar SPV I due in 7 days or less"
    And "Priya" has 0 notices about "due in 7 days"
    And "Asha" has 0 notices about "Northstar"

  # E12 — Edge case: any other fund is untouched
  Scenario: E12 an ordinary fund has no filings
    Given I am the admin of an SPV firm
    And the fund "Flagship I" with a commitment template
    Then the fund "Flagship I" has no Filings tab, no menu entry and no filings

  Scenario Outline: the Filings <screen> asks the database the same however many filings it shows
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    When I count the queries of the Filings <screen> with 3 and then 12 filings
    Then the number of queries stays the same

    Examples:
      | screen |
      | list   |
      | tab    |

  # H1 — Happy case: the proposal is there as soon as the last signer signs, without the nightly run or Refresh
  Scenario: H1 the first sale is proposed at signing
    Given the firm's US SPV "Northstar SPV I" on "2027-03-02"
    And these investors committed to the SPV:
      | investor | place | committed  |
      | Asha     | US-CA | 2027-03-01 |
    When the last signer signs the agreement of "Asha"
    And I open the Filings tab of the SPV
    Then the first sale is proposed as "2027-03-02" from "Asha"
