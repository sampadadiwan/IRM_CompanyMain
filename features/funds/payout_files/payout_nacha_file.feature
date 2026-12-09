@payout_files
Feature: The NACHA file
  distribution-payout-files F3 — business-rules.md § 4. Each downloaded file is compared line by line with a golden
  file under test/fixtures/payout_files/, written independently of the app from the NACHA record layout. The file is
  created on Dec 10, 2026 at 10:01 for the effective date Dec 11, 2026.

  Background:
    Given the Alpha Capital payout setup
    And the distribution "Q3 2026 Income" with its payments
    And the payout clock reads "2026-12-10 10:01"

  # H13 — Happy path: a PPD batch (individuals) and a CCD batch (companies) in one file
  # H14 — Happy path: 94-character lines, padded with 9s to a block of 10
  # E53 — Edge case: trace numbers run across both batches in entry order
  Scenario: Two ACH batches in one file
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then the downloaded file matches "alpha-q3-batch-1.ach"
    And every line of the file is 94 characters and there are 10 lines
    And the file has 2 ACH batches with the SEC codes "PPD, CCD"

  # E48 — Edge case: a balancing debit to the fund's own account, service class 200
  Scenario: Balancing debit
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format with the fund account "88004400" confirmed by "Anil"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then the downloaded file matches "alpha-q3-batch-1-offset.ach"

  # E46 — Edge case: individuals only → one PPD batch
  Scenario: Individuals only
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the Q3 payments are changed:
      | payment | change | value |
      | P2      | no KYC |       |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then the downloaded file matches "alpha-q3-batch-1-ppd-only.ach"

  # E47 — Edge case: companies only → one CCD batch
  Scenario: Companies only
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the Q3 payments are changed:
      | payment | change    | value |
      | P1      | completed | yes   |
      | P3      | completed | yes   |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then the downloaded file matches "alpha-q3-batch-1-ccd-only.ach"

  # E43 — Edge case: fractional cents are truncated
  # E44 — Edge case: a long name is cut to 22
  # E45 — Edge case: accents are dropped
  # E52 — Edge case: a long folio is cut to 15
  # The written file also drops dashes in the account and spaces in the routing number (E30, E35 in F2)
  Scenario: Values cut and cleaned for the file
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the Q3 payments are changed:
      | payment | change      | value                             |
      | P1      | net payable | 1234.567                          |
      | P1      | name        | Harbor Family Office Holdings LLC |
      | P1      | account     | 1288-4421                         |
      | P3      | name        | José Ñúñez                        |
      | P3      | routing     | 026 009 593                       |
      | P2      | folio       | AGF-0012-EXTRA-LONG-ID            |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then the file's entry for "AGF-0012" has the amount "0000123456"
    And the file's entry for "AGF-0012" has the name "HARBOR FAMILY OFFICE H"
    And the file's entry for "AGF-0012" has the account "12884421         "
    And the file's entry for "AGF-0044" has the name "JOSE NUNEZ            "
    And the file's entry for "AGF-0044" has the routing "026009593"
    And the file's entry for "OAK TRUST LLC" has the id "AGF-0012-EXTRA-"

  # E49 — Edge case: an entry hash over 10 digits keeps its last 10
  # E50 — Edge case: exactly 10 lines need no 9-padding line
  # E51 — Edge case: 11 records are padded with 9 lines of 9s to 20
  # Record arithmetic at sizes the screen setup can't build quickly: the writer itself (pure, no database) is given
  # the rows, as the download would give it
  Scenario Outline: Blocking and entry hash at larger sizes
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    When the NACHA writer writes <entries> individual entries with the routing number "<routing>"
    Then every line of the file is 94 characters and there are <lines> lines
    And the file's batch control has the entry hash "<hash>"
    And the file's file control has the entry hash "<hash>"

    Examples:
      | entries | routing   | lines | hash       |
      | 6       | 021000021 | 10    | 0012600012 |
      | 7       | 021000021 | 20    | 0014700014 |
      | 150     | 121000358 | 160   | 1815005250 |

  # E89 — Edge case: a batch over the entry limit is balanced by several debits (written by the writer itself)
  Scenario: Balancing debit over the entry limit
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format with the fund account "88004400" confirmed by "Anil"
    When the NACHA writer writes 3 individual entries of "40000000.00" with the routing number "021000021"
    Then every line of the file is 94 characters and there are 10 lines
    And the file's balancing debits are "9999999999, 2000000001"
    And the file's batch control has the debit and credit "012000000000"
