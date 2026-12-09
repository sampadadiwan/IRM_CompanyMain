@payout_files
Feature: Bank template payout files
  distribution-payout-files F4 — business-rules.md § 1 (template rows), § 2 (H10, E15), § 3 (H12), § 5 (the written file).
  Templates are the fixtures in test/fixtures/payout_files. Q3 2026 Income has the 6 payments P1–P6 of "Shared setup".

  Background:
    Given the Alpha Capital payout setup
    And the distribution "Q3 2026 Income" with its payments

  # ── the format page ─────────────────────────────────────────────────────────

  # H5 — Happy path: the 9 columns of row 1 are listed, each with a "Fill with" choice
  # E13 — Edge case: the same name twice is listed with its column letter
  Scenario: Template uploaded and columns read
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "bulk_ach_upload.xlsx" on the payout format page of "Alpha Growth Fund I"
    Then the template columns are:
      | Payee Name     |
      | Routing No     |
      | Account No     |
      | Acct Type      |
      | Amount         |
      | Payment Method |
      | Effective Date |
      | Reference      |
      | Memo           |
    And the template summary says "XLSX template · 9 columns in row 1"
    When "Meera" chooses the bank template "duplicate_names.csv" on the payout format page of "Alpha Growth Fund I"
    Then the template columns are:
      | Name              |
      | Account           |
      | Routing           |
      | Type              |
      | Amount (column E) |
      | Bank              |
      | Memo              |
      | Amount (column H) |

  # E12 — Edge case: a CSV template is read the same way, and said to be CSV
  # E14 — Edge case: a header row of exactly two names is accepted
  Scenario: CSV template with two columns saved
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "bulk_neft_upload.csv" on the payout format page of "Alpha Growth Fund I"
    Then the template summary says "CSV template · 7 columns in row 1"
    When "Meera" chooses the bank template "two_names.csv" on the payout format page of "Alpha Growth Fund I"
    And "Meera" fills the column "Account" with "Account number"
    And "Meera" fills the column "Amount" with "Net payable"
    And "Meera" saves the payout format page
    Then the payout format badge says "Awaiting confirmation"

  # H6 — Happy path: the example row shows what the file would hold for the first LP
  Scenario: Example row shown
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "bulk_ach_upload.xlsx" on the payout format page of "Alpha Growth Fund I"
    And "Meera" fills the column "Amount" with "Net payable"
    And "Meera" fills the column "Payment Method" with "Fixed value" as "ACH"
    And "Meera" fills the column "Account No" with "Account number"
    And "Meera" fills the column "Acct Type" with "Account type" as "22 / 32"
    And "Meera" fills the column "Routing No" with "ABA Routing Number"
    Then the example row is for "Meera Shah"
    And the example row shows "021000021" under "Routing No"
    And the example row shows "400000.00" under "Amount"
    And the example row shows "ACH" under "Payment Method"
    And the example row shows "••4421" under "Account No"
    And the example row shows "22" under "Acct Type"
    And the example row shows "—" under "Memo"

  # E11 — Edge case: header row 3 under a bank title; rows 1–2 are copied into every file
  # X16 — Error case: header row 21 is refused
  Scenario: Header row below a preamble
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "with_preamble.xlsx" on the payout format page of "Alpha Growth Fund I"
    Then the template error says "Row 1 doesn't look like a header row — choose the row with the column names"
    When "Meera" sets the header row to 3
    Then the template summary says "XLSX template · 9 columns in row 3"
    And the template note says "Rows 1–2 are copied into every file."
    When "Meera" sets the header row to 21
    Then the template error says "Header row must be between 1 and 20"

  # X11 — Error case: a row with one name is a title, not a header row
  Scenario: Header row with fewer than two names
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "one_name.xlsx" on the payout format page of "Alpha Growth Fund I"
    Then the template error says "Row 1 doesn't look like a header row — choose the row with the column names"

  # X9 — Error case: a PDF is not a template
  # X10 — Error case: over 2 MB is refused
  # E16 — Edge case: exactly 2 MB is accepted
  Scenario: Wrong file type
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "statement.pdf" on the payout format page of "Alpha Growth Fund I"
    Then the template error says "Upload the bank's .xlsx or .csv template (up to 2 MB)"
    When "Meera" chooses the bank template "2202010 bytes" on the payout format page of "Alpha Growth Fund I"
    Then the template error says "Upload the bank's .xlsx or .csv template (up to 2 MB)"
    When "Meera" chooses the bank template "2097152 bytes" on the payout format page of "Alpha Growth Fund I"
    Then the template summary says "XLSX template · 9 columns in row 1"

  # X12 — Error case: no column filled with Net payable
  # X13 — Error case: no column filled with Account number
  Scenario: Missing amount column
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "bulk_ach_upload.xlsx" on the payout format page of "Alpha Growth Fund I"
    And "Meera" fills the column "Payee Name" with "Investor name"
    And "Meera" saves the payout format page
    Then the payout format page shows the error "Map at least one column to Net payable"
    And the payout format page shows the error "Map at least one column to Account number"
    And "Alpha Growth Fund I" has no stored payout format

  # X14 — Error case: a filling outside the catalogue is refused, nothing stored
  # X15 — Error case: a fixed value over 100 characters is refused
  Scenario: Unknown source refused
    Given the fund "Alpha Growth Fund I" has the bank template "bulk_ach_upload.xlsx" at header row 1 confirmed by "Anil", mapped as:
      | Payee Name     | Investor name  |     |
      | Account No     | Account number |     |
      | Amount         | Net payable    |     |
      | Payment Method | Fixed value    | ACH |
    When "Meera" sends the bank template mapping of "Alpha Growth Fund I" directly with "Payee Name" filled with "investor.user.email" ""
    Then the payout request is refused with "Payee Name: unknown value to fill with"
    And the stored payout format of "Alpha Growth Fund I" still fills "Payee Name" with "investor_name"
    When "Meera" sends the bank template mapping of "Alpha Growth Fund I" directly with "Payment Method" filled with "fixed" "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    Then the payout request is refused with "Payment Method: fixed value is too long (maximum is 100 characters)"

  # ── confirmation ────────────────────────────────────────────────────────────

  # H10 — Happy path: the confirm popup calls out a fixed value in an account column
  Scenario: Popup shows fixed values
    Given "Meera" saved the bank template "bulk_ach_upload.xlsx" of "Alpha Growth Fund I", mapped as:
      | Account No     | Fixed value    | 99999999 |
      | Memo           | Account number |          |
      | Amount         | Net payable    |          |
      | Payment Method | Fixed value    | ACH      |
    And payout user "Anil" is signed in
    When "Anil" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Anil" opens the Confirm Format popup
    Then the confirm popup says "Account No is filled with the same value for every LP: 99999999"
    And the confirm popup says "Same on every row: Payment Method = ACH"
    And the confirm popup says "Bank template: bulk_ach_upload.xlsx"
    And the confirm popup says "Columns: Account No ← Fixed value 99999999 · Memo ← Account number · Amount ← Net payable · Payment Method ← Fixed value ACH"

  # E15 — Edge case: switching an active NACHA format to a template needs confirming again; downloads wait for it
  Scenario: Change after confirmation
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And payout user "Meera" is signed in
    When "Meera" chooses the bank template "two_names.csv" on the payout format page of "Alpha Growth Fund I"
    And "Meera" fills the column "Account" with "Account number"
    And "Meera" fills the column "Amount" with "Net payable"
    And "Meera" saves the payout format page
    Then the payout format badge says "Awaiting confirmation"
    When "Meera" opens the distribution's Actions menu for "Q3 2026 Income"
    Then the Actions menu greys "Download Payout File" with the tooltip "This fund's payout file format is awaiting confirmation"

  # ── preview and the written file ────────────────────────────────────────────

  # H12 — Happy path: a template checks no routing number or account type; only Blue Pine (bank change) is left out
  # H15 — Happy path: each mapped column written
  # E55 — Edge case: an unmapped column (Memo) stays blank
  Scenario: Mapped row written
    Given the fund "Alpha Growth Fund I" has the bank template "bulk_ach_upload.xlsx" at header row 1 confirmed by "Anil", mapped as:
      | Payee Name     | Investor name      |            |
      | Routing No     | ABA Routing Number |            |
      | Account No     | Account number     |            |
      | Acct Type      | Account type       | C / S      |
      | Amount         | Net payable        |            |
      | Payment Method | Fixed value        | ACH        |
      | Effective Date | Effective date     | MM/DD/YYYY |
      | Reference      | Folio number       |            |
      | Memo           | Leave blank        |            |
    And the payout clock reads "2026-12-10 10:01"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    Then the preview lists as left out:
      | Blue Pine LP | $120,000.00 | Bank change awaiting a second approver |
    And the payout preview says "Will be in this file: 5 payments · $1,130,000.00"
    When "Meera" clicks Download File
    Then the downloaded file is named "alpha-growth-fund-i-q3-2026-income-batch-1.xlsx"
    And row 1 of the downloaded sheet is:
      | Payee Name | Routing No | Account No | Acct Type | Amount | Payment Method | Effective Date | Reference | Memo |
    And row 2 of the downloaded sheet is:
      | Meera Shah | 021000021 | 12884421 | C | 400000.00 | ACH | 12/11/2026 | AGF-0012 |
    And row 4 of the downloaded sheet is:
      | R. Iyer | 026009593 | 55501187 | S | 250000.00 | ACH | 12/11/2026 | AGF-0044 |
    And row 5 of the downloaded sheet is:
      | Harbor Family Office | 02100002 | 66778899 | C | 80000.00 | ACH | 12/11/2026 | AGF-0061 |
    And the downloaded sheet has 6 rows
    And the downloaded amount cells are numbers shown as "0.00"
    And "Q3 2026 Income" has 1 payout batch

  # E56 — Edge case: date as YYYYMMDD
  # E57 — Edge case: account type as 22/32 and as the KYC words
  # E58 — Edge case: a formula-like name is a text cell in xlsx (never a formula), with a leading ' in CSV
  # E61 — Edge case: Investing entity is the KYC's full name
  Scenario: Output formats and names
    Given the fund "Alpha Growth Fund I" has the bank template "bulk_ach_upload.xlsx" at header row 1 confirmed by "Anil", mapped as:
      | Payee Name     | Investing entity (KYC full name) |          |
      | Account No     | Account number   |          |
      | Acct Type      | Account type     | 22 / 32  |
      | Amount         | Net payable      |          |
      | Effective Date | Effective date   | YYYYMMDD |
      | Memo           | Account type     | As on the KYC |
    And the Q3 payments are changed:
      | payment | change | value                           |
      | P2      | name   | Oak Trust LLC (Trustee: J. Oak) |
      | P3      | name   | =HYPERLINK("x")                 |
    And the payout clock reads "2026-12-10 10:01"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then row 2 of the downloaded sheet is:
      | Meera Shah | | 12884421 | 22 | 400000.00 | | 20261211 | | Current Account |
    And row 3 of the downloaded sheet is:
      | Oak Trust LLC (Trustee: J. Oak) | | 7700339910 | 22 | 350000.00 | | 20261211 | | Current Account |
    And row 4 of the downloaded sheet is:
      | =HYPERLINK("x") | | 55501187 | 32 | 250000.00 | | 20261211 | | Savings Account |
    And cell "A4" of the downloaded sheet is the text "=HYPERLINK(\"x\")", not a formula

  # E59 — Edge case: an INR fund's ₹15,00,000.00 is written as 1500000.00
  Scenario: INR amount written plainly
    When the bank template writer writes a net payable of "1500000.00" for the fund "Bharat Fund II"
    Then line 2 of the downloaded file is "12884421,1500000.00"

  # H16 — Happy path: a CSV template gives a CSV file; its header line is the template's own
  Scenario: CSV template stays CSV
    Given the fund "Alpha Growth Fund I" has the bank template "bulk_neft_upload.csv" at header row 1 confirmed by "Anil", mapped as:
      | Beneficiary Name    | Investing entity (KYC full name) |            |
      | Beneficiary Account | Account number   |            |
      | IFSC                | IFSC/SWIFT box   |            |
      | Amount              | Net payable      |            |
      | Payment Mode        | Fixed value      | NEFT       |
      | Value Date          | Effective date   | DD-MM-YYYY |
    And the Q3 payments are changed:
      | payment | change | value           |
      | P3      | name   | =HYPERLINK("x") |
    And the payout clock reads "2026-12-10 10:01"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then the downloaded file is named "alpha-growth-fund-i-q3-2026-income-batch-1.csv"
    And line 1 of the downloaded file equals line 1 of the template "bulk_neft_upload.csv"
    And line 2 of the downloaded file is "Meera Shah,12884421,CHASUS33,400000.00,NEFT,11-12-2026,"
    And line 4 of the downloaded file is "\"'=HYPERLINK(\"\"x\"\")\",55501187,CHASUS33,250000.00,NEFT,11-12-2026,"
    # The batch records the bank code the file carries (the IFSC/SWIFT box), not a NACHA field
    And batch 1 of "Q3 2026 Income" recorded the bank code "CHASUS33" for "Meera Shah"

  # E54 — Edge case: the rows above the header are kept, payments start under the header
  # E60 — Edge case: the header's bold styling is kept
  Scenario: Preamble kept
    Given the fund "Alpha Growth Fund I" has the bank template "with_preamble.xlsx" at header row 3 confirmed by "Anil", mapped as:
      | Payee Name | Investor name  |
      | Account No | Account number |
      | Amount     | Net payable    |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then rows 1 to 3 of the downloaded sheet equal the template "with_preamble.xlsx"
    And row 1 of the downloaded sheet is bold
    And row 3 of the downloaded sheet is bold
    And row 4 of the downloaded sheet is:
      | Meera Shah | | 12884421 | | 400000.00 |
    And the downloaded sheet has 8 rows

  # E91 — Edge case: a CRLF template with a two-line quoted note above the header: the note is kept whole and the
  # payment lines end in CRLF too
  Scenario: CSV line endings and a multi-line preamble kept
    Given the fund "Alpha Growth Fund I" has the bank template "crlf_multiline.csv" at header row 2 confirmed by "Anil", mapped as:
      | Name    | Investor name  |
      | Account | Account number |
      | Amount  | Net payable    |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then the downloaded file is the first 2 CSV records of the template "crlf_multiline.csv", then the CRLF lines:
      | Meera Shah,12884421,400000.00           |
      | Oak Trust LLC,7700339910,350000.00      |
      | R. Iyer,55501187,250000.00              |
      | Harbor Family Office,66778899,80000.00  |
      | Cedar Partners,99887766,50000.00        |

  # E92 — Edge case: a 75-column bank template with 2 columns filled saves (blank columns are not stored)
  Scenario: Wide template with few columns filled
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "wide_75.csv" on the payout format page of "Alpha Growth Fund I"
    And "Meera" fills the column "Beneficiary Account" with "Account number"
    And "Meera" fills the column "Amount" with "Net payable"
    And "Meera" saves the payout format page
    Then the payout format badge says "Awaiting confirmation"

  # X39 — Error case: fillings made for one template never land on another's columns — dropped on the page, and
  # refused when sent with a new template
  Scenario: Template replaced under old fillings
    Given the fund "Alpha Growth Fund I" has the bank template "bulk_ach_upload.xlsx" at header row 1 confirmed by "Anil", mapped as:
      | Payee Name | Investor name  |
      | Account No | Account number |
      | Amount     | Net payable    |
    And payout user "Meera" is signed in
    When "Meera" chooses the bank template "bulk_neft_upload.csv" on the payout format page of "Alpha Growth Fund I"
    Then the example row shows "—" under "Beneficiary Name"
    And the example row shows "—" under "Payment Mode"
    When "Meera" sends the bank template "bulk_neft_upload.csv" for "Alpha Growth Fund I" directly with the stored fillings
    Then the payout request is refused with "Payee Name: not a column in row 1 of this template — check the columns and save again"
    And the stored payout format of "Alpha Growth Fund I" still uses the template "bulk_ach_upload.xlsx"

  # X40 — Error case: an xlsx that unpacks past 10 MB is refused before it is read
  Scenario: Template that unpacks too large
    Given payout user "Meera" is signed in
    When "Meera" chooses the bank template "an xlsx that unpacks to 11 MB" on the payout format page of "Alpha Growth Fund I"
    Then the template error says "The template is too large to read — upload the bank's sample with only its header rows"

  # X24 — Error case: the stored template can't be read; nothing recorded, developers told
  Scenario: Stored template unreadable
    Given the fund "Alpha Growth Fund I" has the bank template "bulk_ach_upload.xlsx" at header row 1 confirmed by "Anil", mapped as:
      | Account No | Account number |
      | Amount     | Net payable    |
    And the stored bank template of "Alpha Growth Fund I" is corrupted
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File and is refused
    Then the page shows the alert "Couldn't write the file: the stored bank template can't be read — upload it again"
    And "Q3 2026 Income" has 0 payout batches
    And developers were told about the failed payout file
