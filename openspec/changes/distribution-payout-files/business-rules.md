# Distribution Payout Files — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Spec](specs/funds/distribution-payout-files/spec.md)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Format setup — Phase 1](#1-format-setup--phase-1)
- [2. Format confirmation — Phase 1](#2-format-confirmation--phase-1)
- [3. Ready or left out — Phase 1](#3-ready-or-left-out--phase-1)
- [4. NACHA file — Phase 1](#4-nacha-file--phase-1)
- [5. Bank template file — Phase 2](#5-bank-template-file--phase-2)
- [6. Payout batches — Phases 1 and 3](#6-payout-batches--phases-1-and-3)
- [7. Screens and alerts — Phases 1 and 3](#7-screens-and-alerts--phases-1-and-3)
- [8. Mark completed — Phase 3](#8-mark-completed--phase-3)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1 — NACHA end to end"]
        G1["1 Format setup"]
        G2["2 Confirmation"]
        G3["3 Ready or left out"]
        G4["4 NACHA file"]
        G6["6 Batches"]
        G7["7 Screens + alerts"]
    end
    subgraph P2["Phase 2 — bank template"]
        G5["5 Template file"]
    end
    subgraph P3["Phase 3 — cancel + complete"]
        G8["8 Mark completed"]
    end
    G1 --> S["funds/distribution-payout-files"]
    G2 --> S
    G3 --> S
    G4 --> S
    G5 --> S
    G6 --> S
    G7 --> S
    G8 --> S
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the whole file.
- **[P2]** / **[P3]** in a Scenario cell = the row belongs to Phase 2 / Phase 3 although its section is listed under
  another phase.
- **Spec scenario** column: `<requirement>: <scenario name>`. Requirement short names: **Setup** = Fund payout file
  format setup · **NACHA** = NACHA settings · **Template** = Bank template settings · **Confirm** = Payout format
  confirmation by a second person · **Avail** = Download Payout File availability · **Preview** = Payout preview with
  ready and left-out payments · **NachaFile** = NACHA file contents · **TplFile** = Bank template file contents ·
  **Batches** = Payout batches · **Cancel** = Cancel a payout batch · **Complete** = Mark a batch's payments completed
  · **Tab** = Payout Files tab and stored file · **Notify** = Payout notifications to approvers.
- **Feature** column: **F1** `features/funds/payout_files/payout_file_format.feature` · **F2**
  `features/funds/payout_files/payout_file_download.feature` · **F3** `features/funds/payout_files/payout_nacha_file.feature`
  · **F4** `features/funds/payout_files/payout_bank_template.feature` · **F5**
  `features/funds/payout_files/payout_batches.feature` · **F6** `features/security/payout_files_access.feature`.
- Every scenario has a comment above it: `# E12 — Edge case: …`.
- Money: USD, amounts compared as displayed (whole cents, truncated). "Today" is **Thursday, Dec 10, 2026** unless the row
  says otherwise. Firm time zone: America/New_York.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Alpha Capital | Account types setting: "Savings Account, Current Account, NRO Account" |
| Fund | Alpha Growth Fund I | USD; no payout format at start |
| Fund | Bharat Fund II | INR; same firm |
| User | Meera Shah | Fund admin (update on both funds), Approver role |
| User | Anil Rao | Approver role, update on both funds |
| User | Ravi Menon | Approver role, update on Alpha Growth Fund I |
| User | Priya Nair | Fund update, **no** Approver role |
| User | Vikram Das | View-only on Alpha Growth Fund I |
| Investor user | Lena Park | Contact of investor Meera Shah (LP), KYC emails on |
| Other firm | Beta Partners | User Omar Haddad (Approver, admin) |
| KYC form fields | "ABA Routing Number" (`aba_routing_number`, payout: code) · "IBAN" (`iban`, payout: account) · "Notes" (`notes`, not marked) | |
| Distribution | Q3 2026 Income | Alpha Growth Fund I, approved, Send Notification On Complete on, 6 payments below |
| Payment P1 | Meera Shah | Individual KYC; ABA 021000021; account 12884421; Current Account; $400,000.00; folio AGF-0012 |
| Payment P2 | Oak Trust LLC | Non Individual; ABA 121000358; account 7700339910; Current Account; $350,000.00; folio AGF-0031 |
| Payment P3 | R. Iyer | Individual; ABA 026009593; account 55501187; Savings Account; $250,000.00; folio AGF-0044 |
| Payment P4 | Blue Pine LP | Non Individual; valid bank details; **bank change awaiting** (made by Priya); $120,000.00 |
| Payment P5 | Harbor Family Office | Non Individual; ABA **02100002** (8 digits); $80,000.00 |
| Payment P6 | Cedar Partners | Non Individual; valid ABA; **NRO Account**; $50,000.00 |
| Distribution | Q4 2026 Special | Alpha Growth Fund I, **not approved**, 2 payments |
| Distribution | Q4 2026 Return | Alpha Growth Fund I, approved, P1-like 2 payments |
| Active NACHA format | (used from § 3 on) | routing 021000021, FIRST BANK OF AUSTIN, Company ID 1234567890, ALPHA GROWTH I, DISTRIB, source ABA Routing Number, map Savings/Checking/Not ACH, confirmed by Anil |
| Template | bulk_ach_upload.xlsx | Row 1: Payee Name, Routing No, Account No, Acct Type, Amount, Payment Method, Effective Date, Reference, Memo; header bold |
| Template mapping | (used in § 5) | Payee Name ← Investor name; Routing No ← ABA Routing Number; Account No ← Account number; Acct Type ← Account type as C/S; Amount ← Net payable; Payment Method = ACH; Effective Date ← Effective date MM/DD/YYYY; Reference ← Folio number; Memo blank |

---

## 1. Format setup — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Admin opens an unset USD fund | Alpha Growth Fund I has no format | Meera opens Fund › Actions › Payout File Format | Badge "No format"; choices NACHA (selected) and Bank template | Setup: Admin opens an unset fund | F1 |
| H2 | Valid NACHA settings saved | H1 | Meera fills the active NACHA values from Shared setup and saves | Saved as NACHA; badge "Awaiting confirmation"; note "Changed by Meera Shah on Dec 10, 2026" | NACHA: Valid NACHA settings saved | F1 |
| H3 | Account types pre-filled | Firm types as in Shared setup | Meera opens NACHA for the first time | Savings Account → Savings, Current Account → Checking, NRO Account → Not ACH | NACHA: Account types pre-filled | F1 |
| H4 | Balancing debit saved | H2 page | Meera turns on the balancing debit with fund account 88004400, saves | Saved; page shows "••4400"; the audit entry shows the value filtered | NACHA: Valid NACHA settings saved | F1 |
| H5 | [P2] Template uploaded and columns read | Alpha Growth Fund I, Bank template chosen | Meera uploads bulk_ach_upload.xlsx | The 9 columns of row 1 are listed, each with a "Fill with" choice | Template: Template uploaded and columns read | F4 |
| H6 | [P2] Example row shown | H5 | Meera fills Amount ← Net payable, Payment Method = ACH | Example row (Meera Shah) shows 400000.00 under Amount and ACH under Payment Method | Template: Example row shown | F4 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Non-USD fund | Bharat Fund II (INR) | Meera opens its Payout File Format | NACHA disabled with tooltip "NACHA files are for US dollar payments only"; Bank template selectable | Setup: NACHA disabled for a non-USD fund | F1 |
| E2 | Routing typed with spaces | H1 | Meera enters "021 000 021" and saves | Stored and shown as 021000021 | NACHA: Valid NACHA settings saved | F1 |
| E3 | Company name exactly 16 | H1 | Company name "ALPHA GROWTH FND" (16) | Accepted | NACHA: Over-long company name | F1 |
| E4 | Company name default | H1 | Meera opens NACHA for the first time | Company name pre-filled "ALPHA GROWTH FUN" (fund name cut to 16) | NACHA: Valid NACHA settings saved | F1 |
| E5 | Entry description exactly 10 | H1 | Entry description "DISTRIB Q3" | Accepted | NACHA: Valid NACHA settings saved | F1 |
| E6 | Routing source = IFSC/SWIFT box | H1 | Meera picks "Swift Code (KYC)" as the routing source | Accepted | NACHA: Routing source must be a bank-code payout field | F1 |
| E7 | Firm with no account-type setting | Firm setting blank | Meera opens NACHA | Default list: Savings Account → Savings; Current Account → Checking; NRO, NRE, Foreign Bank Account, Other → Not ACH | NACHA: Account types pre-filled | F1 |
| E8 | Pre-fill is case-insensitive | Firm types "SAVINGS, Checking Account, current a/c" | Meera opens NACHA | Savings, Checking, Checking | NACHA: Account types pre-filled | F1 |
| E9 | Save without changes | Format Active (confirmed by Anil) | Meera clicks Save without changing anything | Stays Active; no email or bell to approvers | Confirm: Change after confirmation | F1 |
| E10 | Routing source list | KYC form has the three fields from Shared setup | Meera opens the routing source select | Lists "Swift Code (KYC)" and "ABA Routing Number" only | NACHA: Routing source must be a bank-code payout field | F1 |
| E11 | [P2] Header row below a preamble | Template rows 1–2 = bank title + blank; row 3 = names | Meera sets header row 3 | Columns read from row 3; note "Rows 1–2 are copied into every file" | Template: Header row below a preamble | F4 |
| E12 | [P2] CSV template | bulk_neft_upload.csv | Meera uploads it | Columns listed; file type shown as CSV | Template: Template uploaded and columns read | F4 |
| E13 | [P2] Duplicate column names | Row 1 has "Amount" in E and H | Meera uploads | Listed as "Amount (column E)" and "Amount (column H)", each with its own filling | Template: Template uploaded and columns read | F4 |
| E14 | [P2] Header row exactly 2 names | Row 1 = "Account", "Amount" | Meera uploads and maps both | Accepted | Template: Header row with fewer than two names | F4 |
| E15 | [P2] Switch kind | Active NACHA format | Meera switches to Bank template, maps, saves | Badge "Awaiting confirmation"; downloads refused until confirmed | Confirm: Change after confirmation | F4 |
| E16 | [P2] Template exactly 2 MB | xlsx of 2,097,152 bytes | Meera uploads | Accepted | Template: Wrong file type | F4 |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | NACHA on INR fund by direct request | Bharat Fund II | PATCH with kind nacha | Refused "NACHA files are for US dollar payments only"; nothing stored | Setup: NACHA refused on a non-USD fund by direct request | F1 |
| X2 | Routing checksum fails | H1 | Bank routing 021000022 | "021000022 is not a valid ABA routing number" | NACHA: Routing number fails the checksum | F1 |
| X3 | Company name 17 | H1 | "ALPHA GROWTH FUNDS" (17) | "Company name is too long (maximum is 16 characters)" | NACHA: Over-long company name | F1 |
| X4 | Entry description blank | H1 | Clears entry description, saves | "Entry description can't be blank" | NACHA: Valid NACHA settings saved | F1 |
| X5 | Routing source not marked | H1 | PATCH routing_source "field:notes" | "Routing number field must be the IFSC/SWIFT box or a bank-code payout field" | NACHA: Routing source must be a bank-code payout field | F1 |
| X6 | Routing source is an account-kind field | H1 | PATCH routing_source "field:iban" | Same message as X5 | NACHA: Routing source must be a bank-code payout field | F1 |
| X7 | Balancing debit without account | H1 | Balancing debit on, account blank | "Fund account number can't be blank" | NACHA: Balancing debit needs the fund account | F1 |
| X8 | Unknown account-type choice | H1 | PATCH account_type_map {"Savings Account" => "wire"} | "Account type map: wire is not Checking, Savings or Not ACH" | NACHA: Valid NACHA settings saved | F1 |
| X9 | [P2] PDF upload | Bank template chosen | Uploads statement.pdf | "Upload the bank's .xlsx or .csv template (up to 2 MB)" | Template: Wrong file type | F4 |
| X10 | [P2] Over 2 MB | Bank template chosen | Uploads a 2.1 MB xlsx | Same message as X9 | Template: Wrong file type | F4 |
| X11 | [P2] Header row with one name | Row 1 = "Payments" only | Uploads | "Row 1 doesn't look like a header row — choose the row with the column names" | Template: Header row with fewer than two names | F4 |
| X12 | [P2] No Net payable column | H5 | Saves without any column ← Net payable | "Map at least one column to Net payable" | Template: Missing amount column | F4 |
| X13 | [P2] No Account number column | H5 | Saves without any column ← Account number | "Map at least one column to Account number" | Template: Missing amount column | F4 |
| X14 | [P2] Unknown source | H5 | PATCH Payee Name source "investor.user.email" | "Payee Name: unknown value to fill with"; nothing stored | Template: Unknown source refused | F4 |
| X15 | [P2] Fixed value too long | H5 | Payment Method fixed value of 101 characters | "Payment Method: fixed value is too long (maximum is 100 characters)" | Template: Template uploaded and columns read | F4 |
| X16 | [P2] Header row 21 | H5 | Header row 21 | "Header row must be between 1 and 20" | Template: Header row below a preamble | F4 |

---

## 2. Format confirmation — Phase 1

> **Removed 2026-12-09 (user decision).** A saved format is active at once: there is no Confirm Format button,
> popup, "awaiting" state or "needs a second approver" alert any more. H7, H9, E18–E23, X17–X19 and X38 no longer
> apply; H2, H8, E9, E15, E17, E73, E90, X20 and X25 were rewritten in the features to the new behaviour (saved =
> Active, nobody alerted; X25/E90 now refuse on a distribution unapproved meanwhile). Kept: who changed the format
> and when, and its audit history. `status`, `confirmed_by_id`, `confirmed_at`, `only_approver` stay as unused
> columns (no migration).


### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Another approver confirms | H2 (awaiting, maker Meera) | Anil opens the page, clicks Confirm Format; popup cards: format NACHA, settings set, made by Meera; confirms | Badge "Active"; "confirmed by Anil Rao on Dec 10, 2026" | Confirm: Another approver confirms | F1 |
| H8 | Approvers alerted on save | Anil and Ravi are Approvers with fund update | Meera saves H2 | Anil and Ravi each get one email "Payout file format for Alpha Growth Fund I needs a second approver" and one bell; Meera gets none | Notify: Format change notifies approvers | F1 |
| H9 | Only approver confirms own change | Firm where Ravi lacks fund update and Anil is deactivated | Meera saves, then clicks Confirm Format | Popup shows "You are the only approver at Alpha Capital — this is recorded as confirmed by the person who made the change."; after confirming, badge Active, "confirmed by Meera Shah (also made the change)" | Confirm: Only approver confirms own change | F1 |
| H10 | [P2] Popup shows fixed values | Meera saved Account No = fixed 99999999 | Anil opens Confirm Format | Red card "Account No is filled with the same value for every LP: 99999999" | Confirm: Popup shows fixed values | F4 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E17 | Change after confirmation | Active format | Meera changes entry description to DIVIDEND, saves | Badge "Awaiting confirmation"; distribution menu item greyed "This fund's payout file format is awaiting confirmation" | Confirm: Change after confirmation | F1 |
| E18 | Popup shows old → new | E17 | Anil opens Confirm Format | Card "Entry description: DISTRIB → DIVIDEND" | Confirm: Another approver confirms | F1 |
| E19 | Maker sees greyed button | H2, Anil active | Meera views the page | Confirm Format greyed, tooltip "You changed this format. Another approver must confirm it." | Confirm: Maker cannot confirm | F1 |
| E20 | Approver without fund update not counted | Ravi is Approver without fund update; Anil deactivated | Meera views her own awaiting change | Confirm Format enabled for Meera (only approver) | Confirm: Only approver confirms own change | F1 |
| E21 | Confirmer becomes maker | Active; Anil edits and saves | Meera confirms | Active; maker Anil, confirmer Meera | Confirm: Another approver confirms | F1 |
| E22 | Alert sent once on job retry | H8 | PayoutNotifyJob runs twice for the same save | Anil has exactly one email and one bell | Notify: Format change notifies approvers | F1 |
| E23 | Two saves, two alerts | H2 | Meera saves a second change before anyone confirms | Anil gets a second email for the second change | Notify: Format change notifies approvers | F1 |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X17 | Maker confirms by direct request | H2, Anil active | Meera PATCHes confirm | Refused; status stays Awaiting; no audit row | Confirm: Maker cannot confirm | F1 |
| X18 | User without Approver role | H2 | Priya PATCHes confirm | Refused; status stays Awaiting | Confirm: User without Approver role | F1 |
| X19 | Nothing to confirm | Active format | Anil PATCHes confirm | Refused "Nothing to confirm"; no audit row | Confirm: Another approver confirms | F1 |
| X20 | Status smuggled in a save | H1 | Meera PATCHes update with status=active, confirmed_by_id=Anil | Ignored; badge "Awaiting confirmation" | Confirm: Maker cannot confirm | F6 |

---

## 3. Ready or left out — Phase 1

Given for every row: the active NACHA format and Q3 2026 Income unless stated.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H11 | Mixed ready and left out | Shared setup | Meera opens Download Payout File | Ready: Meera Shah $400,000.00, Oak Trust LLC $350,000.00, R. Iyer $250,000.00 — total $1,000,000.00. Left out: Blue Pine "Bank change awaiting a second approver", Harbor "Routing number 02100002 is not valid", Cedar "Account type 'NRO Account' is not set up for ACH" — total $250,000.00. Effective date 12/11/2026 | Preview: Mixed ready and left-out payments | F2 |
| H12 | [P2] Bank template has no routing or type check | Bank template active | Meera opens the preview | Ready: P1, P2, P3, P5, P6 — $1,130,000.00; left out: Blue Pine only | Preview: Bank template has no routing check | F4 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E24 | Reason order | P4 also marked Completed | Preview | Blue Pine "Already completed" only | Preview: Reason order | F2 |
| E25 | Zero net payable | P3 net payable $0.00 | Preview | R. Iyer "Nothing to pay" | Preview: Zero net payable | F2 |
| E26 | Negative net payable | P3 net payable −$500.00 | Preview | "Nothing to pay" | Preview: Zero net payable | F2 |
| E27 | Sub-cent net payable | P3 net payable 0.004 | Preview | "Nothing to pay" (truncates to $0.00) | Preview: Zero net payable | F2 |
| E28 | No KYC on folio | P3's commitment has no KYC | Preview | "No KYC on this folio" | Preview: Mixed ready and left-out payments | F2 |
| E102 | KYC not verified (added 2026-12-09) | P2's KYC submitted, not verified | Preview | Oak Trust "KYC not verified" · what to do "Open KYC. Check its bank details and click Verify."; after "Bank change awaiting" in the order; NACHA and templates alike | Preview: Mixed ready and left-out payments | F2 |
| E29 | Account number blank | P3 account blank | Preview | "Account number missing" | Preview: Mixed ready and left-out payments | F2 |
| E30 | Account with dashes | P1 account "1288-4421" | Preview + download | Ready; written as 12884421 | Preview: Mixed ready and left-out payments | F2 |
| E31 | Account 3 characters | P1 account "123" | Preview | "Account number ending 123 is not valid (3 characters)" (only the last 4 are ever shown, B7) | Preview: Mixed ready and left-out payments | F2 |
| E32 | Account 17 characters | P1 account of 17 digits | Preview | Ready | Preview: Mixed ready and left-out payments | F2 |
| E33 | Account 18 characters | P1 account of 18 digits | Preview | "Account number ending 5678 is not valid (18 characters)" | Preview: Mixed ready and left-out payments | F2 |
| E34 | Routing blank | P1 ABA blank | Preview | "Routing number missing" | Preview: Mixed ready and left-out payments | F2 |
| E35 | Routing with spaces | P1 ABA "021 000 021" | Preview | Ready; written 021000021 | Preview: Mixed ready and left-out payments | F2 |
| E36 | Account type mapped Not ACH | P6 (NRO Account) | Preview | Cedar "Account type 'NRO Account' is not set up for ACH" | Preview: Account type not set up for ACH | F2 |
| E37 | Account type added after setup | P1's type "Money Market" (not in the map) | Preview | "Account type 'Money Market' is not set up for ACH" | Preview: Account type not set up for ACH | F2 |
| E38 | Amount exactly the ACH maximum | P1 $99,999,999.99 | Preview | Ready | Preview: Amount too large for one ACH entry | F2 |
| E39 | Amount over the ACH maximum | P1 $120,000,000.00 | Preview | "Amount over $99,999,999.99 is too large for one ACH entry" | Preview: Amount too large for one ACH entry | F2 |
| E40 | Default date over a weekend | Today Friday Dec 11, 2026 | Preview | Effective date 12/14/2026 | Preview: Default effective date over a weekend | F2 |
| E41 | Effective date today | Today Dec 10 | Meera picks 12/10/2026 and downloads | Accepted; batch effective date Dec 10, 2026 | Preview: Past effective date refused | F2 |
| E42 | Bank change confirmed after preview | Preview open showing Blue Pine left out | Anil verifies Blue Pine's KYC; Meera clicks Download | File and Batch #1 hold 4 payments; after the tab reloads, flash "Batch #1 has 4 payments — 1 more than the preview showed" | Preview: Mixed ready and left-out payments | F2 |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X21 | Nothing ready | Every payment completed | Preview | Download button disabled "Nothing ready to pay" | Preview: Nothing ready | F2 |
| X22 | Nothing ready by direct request | X21 | POST create | Refused "Nothing ready to pay"; no batch | Preview: Nothing ready | F2 |
| X23 | Past effective date | Preview | Meera picks 12/09/2026 and downloads | "Effective date can't be in the past"; no batch | Preview: Past effective date refused | F2 |

---

## 4. NACHA file — Phase 1

Golden files under `test/fixtures/payout_files/`. Effective date Dec 11, 2026; file created Dec 10, 2026 10:01.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H13 | Two ACH batches in one file | H11 | Meera downloads | Matches `alpha-q3-batch-1.ach`: PPD batch with codes 22 (Meera, 40000000 cents… shown as 0040000000) and 32 (Iyer, 0025000000), control credit 0065000000; CCD batch with code 22 (Oak Trust, 0035000000); effective 261211; file control 2 batches, 3 entries, credit 000000100000000 | NachaFile: Two batches in one file | F3 |
| H14 | Line length and blocking | H13 | Inspect the file | Every line 94 characters; 9 records + 1 line of 9s = 10 lines | NachaFile: Line length and blocking | F3 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E43 | Fractional cents | P1 net payable 1234.567 | Download | Entry amount 0000123456 | NachaFile: Fractional cents truncated | F3 |
| E44 | Long name | KYC name "Harbor Family Office Holdings LLC" (valid ABA) | Download | Name field "HARBOR FAMILY OFFICE H" (22) | NachaFile: Long name cut | F3 |
| E45 | Non-ASCII name | KYC name "José Ñúñez" | Download | Name field "JOSE NUNEZ" padded to 22 | NachaFile: Long name cut | F3 |
| E46 | Individuals only | Only P1 and P3 ready | Download | One PPD batch; file control batch count 1 | NachaFile: Two batches in one file | F3 |
| E47 | Companies only | Only P2 ready | Download | One CCD batch; no PPD batch | NachaFile: Two batches in one file | F3 |
| E48 | Balancing debit | Balancing debit on, fund account 88004400 | Download H11 | PPD batch adds code 27 to 88004400 for 0065000000; batch control debit = credit = 0065000000; service class 200 | NachaFile: Balancing debit | F3 |
| E49 | Entry hash over 10 digits | 150 ready payments, ABA 121000358 | Download | Entry hash = last 10 digits of 150 × 12100035 (1815005250) | NachaFile: Two batches in one file | F3 |
| E50 | Exactly 10 records | 6 individual payments ready | Download | 10 lines, no 9-padding line | NachaFile: Line length and blocking | F3 |
| E51 | 11 records | 7 individual payments ready | Download | 11 records + 9 lines of 9s = 20 lines | NachaFile: Line length and blocking | F3 |
| E52 | Long folio | Folio "AGF-0012-EXTRA-LONG-ID" | Download | Individual ID field "AGF-0012-EXTRA-" (15) | NachaFile: Long name cut | F3 |
| E53 | Trace numbers | H13 | Inspect | Trace numbers 021000020000001, 021000020000002, 021000020000003 in entry order across both batches | NachaFile: Two batches in one file | F3 |
| E89 | Balancing debit over the entry limit | Balancing debit on; 3 individual payments of $40,000,000.00 | Download | Two code-27 debits: 9999999999 and 2000000001 cents; batch control debit = credit = 012000000000 (B8) | NachaFile: Balancing debit | F3 |

### Error cases

- None of its own. The writer only receives rows that passed § 3, so a bad value can't reach it. Storage failure is X26.

---

## 5. Bank template file — Phase 2

Given for every row: Bank template active with the Shared setup mapping, effective date Dec 11, 2026.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H15 | Mapped row written | H12 | Meera downloads | xlsx; row 2 = Meera Shah, 021000021, 12884421, C, 400000.00, ACH, 12/11/2026, AGF-0012, (blank) | TplFile: Mapped row written | F4 |
| H16 | CSV stays CSV | Template is bulk_neft_upload.csv | Download | `.csv` file; line 1 equals the template's header line | TplFile: CSV template stays CSV | F4 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E54 | Preamble kept | Header row 3 | Download | Rows 1–3 equal the template's; payments start row 4 | TplFile: Preamble kept | F4 |
| E55 | Unmapped column stays blank | Memo left blank | Download | Memo cells empty | TplFile: Mapped row written | F4 |
| E56 | Date format YYYYMMDD | Effective Date ← YYYYMMDD | Download | 20261211 | TplFile: Mapped row written | F4 |
| E57 | Account type outputs | Acct Type ← 22/32, second column ← KYC wording | Download | Meera row "22" and "Current Account"; Iyer "32" and "Savings Account" | TplFile: Mapped row written | F4 |
| E58 | Formula-like name | KYC name `=HYPERLINK("x")` | Download | xlsx: a text cell `=HYPERLINK("x")`, never a formula (B16); csv: written `'=HYPERLINK("x")` | TplFile: Mapped row written | F4 |
| E59 | INR amount | Bharat Fund II, LP net payable ₹15,00,000.00 | Download | Amount 1500000.00; no symbol or separators | TplFile: Mapped row written | F4 |
| E60 | Header styling kept | Header row bold in the template | Download | Header row still bold | TplFile: Preamble kept | F4 |
| E61 | Investing entity vs investor name | Payee Name ← Investing entity; P2 KYC full name "Oak Trust LLC (Trustee: J. Oak)" | Download | Oak Trust row shows "Oak Trust LLC (Trustee: J. Oak)" | TplFile: Mapped row written | F4 |
| E91 | CSV line endings and a multi-line preamble | Template crlf_multiline.csv: CRLF lines; record 1 a quoted note over two lines; header row 2 | Download | Records 1–2 copied byte for byte; every payment line ends in CRLF (B17) | TplFile: CSV template stays CSV | F4 |
| E92 | Wide template, few columns filled | wide_75.csv (75 columns) | Meera fills Beneficiary Account and Amount, saves | Saved, awaiting confirmation (blank columns are not stored) | Template: Template uploaded and columns read | F4 |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X24 | Stored template unreadable | Template file corrupted in storage | Meera downloads | Flash "Couldn't write the file: the stored bank template can't be read — upload it again"; no batch; developers emailed | TplFile: Mapped row written | F4 |
| X39 | Template replaced under old fillings | bulk_ach_upload.xlsx active with Payee Name, Account No, Amount filled | Meera chooses bulk_neft_upload.csv; then a save sends it with the old fillings | The page shows the new columns blank; the save is refused "Payee Name: not a column in row 1 of this template — check the columns and save again"; the stored template is unchanged | Template: Template uploaded and columns read | F4 |
| X40 | Template that unpacks too large | An xlsx under 2 MB that unpacks to 11 MB | Meera uploads it | "The template is too large to read — upload the bank's sample with only its header rows"; nothing parsed | Template: Wrong file type | F4 |

---

## 6. Payout batches — Phases 1 and 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H17 | Batch recorded | H11 | Meera downloads | Batch #1 Open by Meera, 3 payments, $1,000,000.00, file `alpha-growth-fund-i-q3-2026-income-batch-1.ach` | Batches: Batch recorded | F2 |
| H18 | Second download leaves held payments out | H17 | Meera opens the preview again | P1–P3 "Already in open Batch #1"; nothing else ready → "Nothing ready to pay" | Batches: Second download leaves batch LPs out | F2 |
| H19 | Security event | H17 | Check Security events | "Data exported" for Meera: what "payout_batches#download", name "Batch #1 — Q3 2026 Income" | Batches: Security event | F2 |
| H20 | Download again after format change | H17; Meera changes the description and Anil confirms | Download again on Batch #1 | File identical byte for byte to H17's | Tab: Download again returns the stored file | F2 |
| H21 | [P3] Cancel frees unpaid payments | H17; P1 and P3 completed | Meera cancels Batch #1 with "Oak Trust returned R03" | Batch #1 "Cancelled — Oak Trust returned R03"; preview now lists Oak Trust as ready | Cancel: Cancel frees unpaid payments | F5 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E62 | Simultaneous downloads | H11 open for Meera and Anil | Both click Download at once | One Batch #1 with 3 payments; the other gets "Batch #1 was just created by Meera Shah — refresh to see what is left", no batch | Batches: Simultaneous downloads | F2 |
| E63 | Double click | H11 | Meera's Download is submitted twice | One batch; second response is the same message as E62 | Batches: Simultaneous downloads | F2 |
| E64 | Payment deleted after batching | H17 | P2 is deleted | Batch #1 still lists "Oak Trust LLC — $350,000.00 — Payment deleted" | Batches: Payment deleted after batching | F2 |
| E65 | Re-download recorded | H17 | Download again | Second "Data exported" event | Tab: Download again returns the stored file | F2 |
| E66 | Numbers per distribution | H17 | Batch downloaded for Q4 2026 Return | That batch is #1 | Batches: Batch recorded | F2 |
| E67 | Un-completing reopens a closed batch | Batch #1 Closed | Meera unticks Completed on P1 | Batch #1 Open; P1 "Already in open Batch #1" | Complete: All completed closes the batch | F2 |
| E68 | Bulk completion closes the batch | H17 | Actions › Mark Payments Completed | Batch #1 Closed | Complete: All completed closes the batch | F2 |
| E69 | [P3] Reason exactly 10 characters | H17 | Cancel with "Bank error" (10) | Cancelled | Cancel: Reason too short | F5 |
| E70 | [P3] Cancelled batch still downloadable | H21 | Download again on Batch #1 | The original file | Cancel: Cancel frees unpaid payments | F5 |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X25 | Format changed between preview and download | H11 open; Priya saves a format change | Meera clicks Download | "This fund's payout file format is awaiting confirmation"; no batch | Avail: Format awaiting confirmation | F2 |
| X26 | Storage fails | File storage raises | Meera downloads | Flash "Couldn't save the payout file — nothing was recorded, try again"; no batch, no event; developers emailed | Batches: Batch recorded | F2 |
| X27 | [P3] Reason too short | H17 | Cancel with "returned" | "Reason is too short (minimum is 10 characters)" | Cancel: Reason too short | F5 |
| X28 | [P3] Cancel a Closed batch | Batch #1 Closed | PATCH cancel | Refused with "Batch #1 can no longer be cancelled" (422); no Cancel Batch button | Cancel: Closed batch | F5 |
| X29 | [P3] Cancel twice | H21 | PATCH cancel again | Refused; reason unchanged | Cancel: Closed batch | F5 |

---

## 7. Screens and alerts — Phases 1 and 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H22 | Menu enabled | Active format, Q3 2026 Income approved | Meera opens Actions | "Download Payout File" enabled; opens the preview popup | Avail: Approved distribution with an active format | F2 |
| H23 | Tab lists batches | Batch #1 Cancelled, Batch #2 Open | Meera opens the Payout Files tab | #2 then #1; #1 shows "Cancelled — Oak Trust returned R03" | Tab: Tab lists batches | F2 |
| H24 | Download alerts approvers | H17 | — | Anil and Ravi each get "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00" by email and bell; Meera gets none | Notify: Download notifies approvers | F2 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E71 | Unapproved distribution | Q4 2026 Special | Meera opens Actions | Greyed, tooltip "Approve the distribution before downloading a payout file" | Avail: Unapproved distribution | F2 |
| E72 | Fund without a format | No format | Meera opens Actions | "Set up this fund's payout file format first" linking to the setup page | Avail: Fund without a format | F2 |
| E73 | Format awaiting | H2 | Meera opens Actions | Greyed "This fund's payout file format is awaiting confirmation" | Avail: Format awaiting confirmation | F2 |
| E74 | Tab hidden | No format, no batch | Meera opens Q3 2026 Income | No Payout Files tab | Tab: Tab hidden | F2 |
| E75 | Investors not notified | H8, H17, H21 | Check Lena's emails and bells | None from these actions | Notify: Investors not notified of format or file | F5 |
| E76 | Download alert once on retry | H17 | PayoutNotifyJob runs twice | Anil has one email | Notify: Download notifies approvers | F2 |
| E77 | Support signed in as Meera | Support user impersonates Meera | Downloads | Batch created by Meera; security event records the support user | Batches: Security event | F6 |
| E78 | Preview query budget | 25 payments, 3 KYC types, 2 batches | Open preview | At most 10 database queries | Preview: Mixed ready and left-out payments | F2 |
| E79 | Tab query budget | 2 batches, 25 items | Open Payout Files tab | At most 6 queries | Tab: Tab lists batches | F2 |
| E80 | Batch view query budget | Batch with 25 items | Open the batch | At most 8 queries | Tab: Tab lists batches | F2 |
| E81 | Format page query budget | Template with 9 columns | Open Payout File Format | At most 12 queries | Setup: Admin opens an unset fund | F1 |
| E82 | Tab refreshes after download | H11 | Meera downloads | Popup closes; Payout Files tab shows Batch #1 without a page reload | Batches: Batch recorded | F2 |
| E90 | Clicked after it stopped being allowed | Page open; then Priya saves a format change (awaiting) | Meera clicks Actions › Download Payout File | A popup says "This fund's payout file format is awaiting confirmation" with Open Payout File Format (B10) | Avail: Format awaiting confirmation | F2 |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X30 | Investor refused | Lena signed in | GET preview, POST create, GET tab, GET batch download | All refused; no batch | Avail: Investor or other firm refused | F6 |
| X31 | Other firm refused | Omar signed in | GET Alpha Growth's format page, PATCH confirm, GET Batch #1 download | All refused | Avail: Investor or other firm refused | F6 |
| X32 | View-only user refused | Vikram | GET format page, PATCH update | Refused; nothing stored | Setup: User without fund update rights | F6 |
| X33 | Direct create on unapproved | Q4 2026 Special | Meera POSTs create | Refused "Approve the distribution before downloading a payout file"; no batch | Avail: Unapproved distribution | F6 |
| X34 | Direct preview without a format | No format | Meera GETs new | Refused "Set up this fund's payout file format first" | Avail: Fund without a format | F6 |

---

## 8. Mark completed — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H25 | Mark two of three | H17 | Meera opens Mark Completed on Batch #1, unticks Oak Trust, confirms | Meera Shah and R. Iyer Completed, payment date Dec 11, 2026; Oak Trust not completed; Batch #1 "2 of 3 completed", Open; Meera's message "2 of 2 payments marked completed for Batch #1" | Complete: Mark two of three | F5 |
| H26 | All completed closes | H25 | Mark Completed with Oak Trust ticked | Batch #1 Closed | Complete: All completed closes the batch | F5 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E83 | Investors notified as today | H25 | — | As when P1 is ticked Completed by hand: completing emails no investor; Lena hears when the distribution's notices are sent (B19) | Notify: Completion notifies as today | F5 |
| E84 | Already-completed payment skipped | P1 completed by hand after the popup opened | Confirm with P1 ticked | P1's payment date unchanged; P1 is not sent to the job (the notice counts only unpaid payments); message "1 of 1 payments marked completed for Batch #1". A payment completed after the click is counted "already completed" by the job (E95) | Complete: Mark two of three | F5 |
| E85 | Typed payment date overwritten | P3 has payment date Dec 1, 2026, not completed | Mark Completed | P3 payment date Dec 11, 2026 | Complete: Mark two of three | F5 |
| E86 | Journey moves on | Q3 2026 Income has a journey on its pay step | Mark Completed | The distribution's journey is re-checked, so it moves past the pay step once every payment is completed | Complete: Mark two of three | F5 |
| E87 | Job retry is idempotent | H25 | PayoutBatchCompleteJob runs twice | The second run updates no payment; message "0 of 2 payments marked completed for Batch #1 (2 were already completed)" | Complete: Mark two of three | F5 |
| E88 | Fund account changed after confirmation | Active format with balancing debit, account 88004400 | Meera changes the fund account to 99112233; Anil opens Confirm Format | Card lists "Fund account number changed" (never the digits) | Confirm: Another approver confirms | F1 |
| E93 | Nothing ticked | H17 | Meera unticks all three payments in the Mark Completed popup | The button reads Mark Completed (0) and can't be clicked; a crafted request that leaves no payment to complete (or a hash in place of the list) is refused with "Tick at least one payment" | Complete: Mark two of three | F5 |
| E94 | Cancelled while completing | H17 | Meera confirms Mark Completed for all three; Anil cancels Batch #1 after the job completes Meera Shah | The job stops: Oak Trust and R. Iyer stay unpaid (free for a new file); message "1 of 3 payments marked completed for Batch #1. Stopped: Batch #1 was cancelled meanwhile" | Complete: Mark two of three | F5 |
| E95 | Another run got there first | H17 | A second run (double click, a colleague, a retry) completes R. Iyer on Dec 5 after this run loaded it | R. Iyer is skipped, keeping Dec 5 and counted once in the roll-ups; message "1 of 2 payments marked completed for Batch #1 (1 was already completed)" | Complete: Mark two of three | F5 |
| E96 | Payment deleted before the job ran | H17 | R. Iyer's payment is deleted after the click | Message "1 of 2 payments marked completed for Batch #1. Not completed: R. Iyer (deleted)"; a payment that fails to save is named the same way with its error | Complete: Mark two of three | F5 |
| E97 | Actions hidden while completing | H25 | Meera confirms Mark Completed | The card says the payments are being marked and offers no Mark Completed or Cancel Batch until refreshed, so neither popup is used with the payments as they were | Complete: Mark two of three | F5 |
| E98 | Batch of thousands | A batch holding 5,000 open payments | Meera unticks Oak Trust and confirms Mark Completed | The form sends only the unticked payment (never one field per ticked payment), so the request stays under the server's 4,096-parameter limit; the popup's list scrolls and name lists show the first five "and N more" | Complete: Mark two of three | F5 |
| E99 | Batch closed while the cancel popup was open | Every payment completed by hand after Meera opened Batch #1 | Meera submits Cancel Batch | Refused "Batch #1 can no longer be cancelled"; the card is redrawn as Closed · all completed, without Cancel Batch or Mark Completed | Cancel: Cancel frees unpaid payments | F5 |
| E100 | One payment fails to complete | Completing Meera Shah raises an error | Mark Completed for Meera Shah and R. Iyer | R. Iyer is still completed; message "1 of 2 payments marked completed for Batch #1. Not completed: Meera Shah (couldn't be saved)"; the developers get the exception | Complete: Mark two of three | F5 |
| E101 | Net payable changed since the file | A fee entry since the download makes Meera Shah's net payable $399,850.00 (the file paid $400,000.00) | Mark Completed | Completed as ticking by hand would (the net payable is recomputed); message names it: "Net payable changed since the file: Meera Shah ($400,000.00 in the file, now $399,850.00)" | Complete: Mark two of three | F5 |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X35 | Cancelled batch | H21 | PATCH complete | Refused; no Mark Completed button | Complete: Cancelled batch | F5 |
| X36 | Access lost before the job ran | H25 clicked; Meera's fund access removed before the job runs | Job runs | Nothing completed; bell "Couldn't mark payments completed: you no longer have access to Q3 2026 Income" | Complete: Mark two of three | F6 |
| X37 | Non-US server | Same firm on the India server (CURRENT_SITE=IN) | Meera opens Fund › Actions, then the page by its address | No "Payout File Format" item; page refused "Access Denied" | Setup: US servers only | F1 |
| X38 | Changed again while confirming | H2; Anil has the Confirm popup open | Meera saves entry description DIVIDEND; then Anil clicks Confirm | Refused "The format was changed again after you opened Confirm. Nothing was confirmed — check the changes and confirm again."; still Awaiting | Confirm: Another approver confirms | F1 |

---

## Coverage

| Section | H | E | X | Total |
|---|---|---|---|---|
| 1 Format setup | 6 | 16 | 16 | 38 |
| 2 Confirmation | 4 | 7 | 4 | 15 |
| 3 Ready or left out | 2 | 19 | 3 | 24 |
| 4 NACHA file | 2 | 11 | 0 | 13 |
| 5 Bank template file | 2 | 8 | 1 | 11 |
| 6 Payout batches | 5 | 9 | 5 | 19 |
| 7 Screens and alerts | 3 | 12 | 5 | 20 |
| 8 Mark completed | 2 | 5 | 2 | 9 |
| **Total** | **26** | **87** | **36** | **149** |

Every spec scenario appears in at least one row's Spec scenario column. This was checked against the spec's 63 scenarios.
