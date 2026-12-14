# Distribution Payout Files — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the defect link in
> Notes. Row IDs match [business-rules.md](business-rules.md) and the design's UI journeys, so a failure maps straight
> to its automated test. Names and figures are the **Shared setup** in business-rules.md.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep ·
**C** = Cross-cutting check · **[P2]/[P3]** = only once Phase 2 / Phase 3 is deployed

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in (52.66.163.132), entity "Alpha Capital" created for QA |
| Accounts | Meera Shah (fund admin + Approver), Anil Rao (Approver), Ravi Menon (Approver), Priya Nair (fund update, no Approver), Vikram Das (view-only), Lena Park (investor contact of LP "Meera Shah") |
| Second entity | Beta Partners, user Omar Haddad (admin + Approver) |
| Seed data | Funds "Alpha Growth Fund I" (USD) and "Bharat Fund II" (INR); KYC form fields "ABA Routing Number" (marked payout: bank code), "IBAN" (payout: account), "Notes" (unmarked); distribution "Q3 2026 Income" with the 6 payments P1–P6 exactly as in business-rules.md Shared setup, approved; "Q4 2026 Special" not approved; "Q4 2026 Return" approved |
| Bank change for P4 | As Priya, change Blue Pine LP's account number on its KYC (leave it unconfirmed) |
| Template files | `bulk_ach_upload.xlsx`, `bulk_neft_upload.csv`, `with_preamble.xlsx` from `test/fixtures/payout_files/` (ask a developer) |
| NACHA check | Open downloaded `.ach` files in a plain text editor (monospace) to read line lengths |
| Background work | Approver emails and Mark Completed run in the background within ~1 minute; refresh. "Job runs twice" rows (E22, E76, E87): ask a developer to re-run the job from the Sidekiq console |
| Emails | staging mail catcher; every email date reads like `Dec 10, 2026` |
| Dates | Rows assume "today" Thu Dec 10, 2026; on another day, expect the next weekday instead of 12/11/2026 |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Admin opens an unset USD fund | Alpha Growth Fund I has no format | 1. Meera opens Fund › Actions › Payout File Format | Badge "No format"; choices NACHA (selected) and Bank template | | |
| ☐ | H2 | Valid NACHA settings saved | H1 | 1. Meera fills the active NACHA values from Shared setup and saves | Saved as NACHA; badge "Awaiting confirmation"; note "Changed by Meera Shah on Dec 10, 2026" | | |
| ☐ | H3 | Account types pre-filled | Firm types as in Shared setup | 1. Meera opens NACHA for the first time | Savings Account → Savings, Current Account → Checking, NRO Account → Not ACH | | |
| ☐ | H4 | Balancing debit saved | H2 page | 1. Meera turns on the balancing debit with fund account 88004400, saves | Saved; page shows "••4400"; the audit entry shows the value filtered | | |
| ☐ | H5 | [P2] Template uploaded and columns read | Alpha Growth Fund I, Bank template chosen | 1. Meera uploads bulk_ach_upload.xlsx | The 9 columns of row 1 are listed, each with a "Fill with" choice | | |
| ☐ | H6 | [P2] Example row shown | H5 | 1. Meera fills Amount ← Net payable, Payment Method = ACH | Example row (Meera Shah) shows 400000.00 under Amount and ACH under Payment Method | | |
| ☐ | H7 | Another approver confirms | H2 (awaiting, maker Meera) | 1. Anil opens the page, clicks Confirm Format; popup cards: format NACHA, settings set, made by Meera; confirms | Badge "Active"; "confirmed by Anil Rao on Dec 10, 2026" | | |
| ☐ | H8 | Approvers alerted on save | Anil and Ravi are Approvers with fund update | 1. Meera saves H2 | Anil and Ravi each get one email "Payout file format for Alpha Growth Fund I needs a second approver" and one bell; Meera gets none | | |
| ☐ | H9 | Only approver confirms own change | Firm where Ravi lacks fund update and Anil is deactivated | 1. Meera saves, then clicks Confirm Format | Popup shows "You are the only approver at Alpha Capital — this is recorded as confirmed by the person who made the change."; after confirming, badge Active, "confirmed by Meera Shah (also made the change)" | | |
| ☐ | H10 | [P2] Popup shows fixed values | Meera saved Account No = fixed 99999999 | 1. Anil opens Confirm Format | Red card "Account No is filled with the same value for every LP: 99999999" | | |
| ☐ | H11 | Mixed ready and left out | Shared setup | 1. Meera opens Download Payout File | Ready: Meera Shah $400,000.00, Oak Trust LLC $350,000.00, R. Iyer $250,000.00 — total $1,000,000.00. Left out: Blue Pine "Bank change awaiting a second approver", Harbor "Routing number 02100002 is not valid", Cedar "Account type 'NRO Account' is not set up for ACH" — total $250,000.00. Effective date 12/11/2026 | | |
| ☐ | H12 | [P2] Bank template has no routing or type check | Bank template active | 1. Meera opens the preview | Ready: P1, P2, P3, P5, P6 — $1,130,000.00; left out: Blue Pine only | | |
| ☐ | H13 | Two ACH batches in one file | H11 | 1. Meera downloads | Matches `alpha-q3-batch-1.ach`: PPD batch with codes 22 (Meera, 40000000 cents… shown as 0040000000) and 32 (Iyer, 0025000000), control credit 0065000000; CCD batch with code 22 (Oak Trust, 0035000000); effective 261211; file control 2 batches, 3 entries, credit 000000100000000 | | |
| ☐ | H14 | Line length and blocking | H13 | 1. Inspect the file | Every line 94 characters; 9 records + 1 line of 9s = 10 lines | | |
| ☐ | H15 | Mapped row written | H12 | 1. Meera downloads | xlsx; row 2 = Meera Shah, 021000021, 12884421, C, 400000.00, ACH, 12/11/2026, AGF-0012, (blank) | | |
| ☐ | H16 | CSV stays CSV | Template is bulk_neft_upload.csv | 1. Download | `.csv` file; line 1 equals the template's header line | | |
| ☐ | H17 | Batch recorded | H11 | 1. Meera downloads | Batch #1 Open by Meera, 3 payments, $1,000,000.00, file `alpha-growth-fund-i-q3-2026-income-batch-1.ach` | | |
| ☐ | H18 | Second download leaves held payments out | H17 | 1. Meera opens the preview again | P1–P3 "Already in open Batch #1"; nothing else ready → "Nothing ready to pay" | | |
| ☐ | H19 | Security event | H17 | 1. Check Security events | "Data exported" for Meera: what "payout_batches#download", name "Batch #1 — Q3 2026 Income" | | |
| ☐ | H20 | Download again after format change | H17; Meera changes the description and Anil confirms | 1. Download again on Batch #1 | File identical byte for byte to H17's | | |
| ☐ | H21 | [P3] Cancel frees unpaid payments | H17; P1 and P3 completed | 1. Meera cancels Batch #1 with "Oak Trust returned R03" | Batch #1 "Cancelled — Oak Trust returned R03"; preview now lists Oak Trust as ready | | |
| ☐ | H22 | Menu enabled | Active format, Q3 2026 Income approved | 1. Meera opens Actions | "Download Payout File" enabled; opens the preview popup | | |
| ☐ | H23 | Tab lists batches | Batch #1 Cancelled, Batch #2 Open | 1. Meera opens the Payout Files tab | #2 then #1; #1 shows "Cancelled — Oak Trust returned R03" | | |
| ☐ | H24 | Download alerts approvers | H17 | 1. Check the result | Anil and Ravi each get "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00" by email and bell; Meera gets none | | |
| ☐ | H25 | Mark two of three | H17 | 1. Meera opens Mark Completed on Batch #1, unticks Oak Trust, confirms | Meera Shah and R. Iyer Completed, payment date Dec 11, 2026; Oak Trust not completed; Batch #1 "2 of 3 completed", Open; Meera's bell "2 of 2 payments marked completed for Batch #1" | | |
| ☐ | H26 | All completed closes | H25 | 1. Mark Completed with Oak Trust ticked | Batch #1 Closed | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Non-USD fund | Bharat Fund II (INR) | 1. Meera opens its Payout File Format | NACHA disabled with tooltip "NACHA files are for US dollar payments only"; Bank template selectable | | |
| ☐ | E2 | Routing typed with spaces | H1 | 1. Meera enters "021 000 021" and saves | Stored and shown as 021000021 | | |
| ☐ | E3 | Company name exactly 16 | H1 | 1. Company name "ALPHA GROWTH FND" (16) | Accepted | | |
| ☐ | E4 | Company name default | H1 | 1. Meera opens NACHA for the first time | Company name pre-filled "ALPHA GROWTH FUN" (fund name cut to 16) | | |
| ☐ | E5 | Entry description exactly 10 | H1 | 1. Entry description "DISTRIB Q3" | Accepted | | |
| ☐ | E6 | Routing source = IFSC/SWIFT box | H1 | 1. Meera picks "Swift Code (KYC)" as the routing source | Accepted | | |
| ☐ | E7 | Firm with no account-type setting | Firm setting blank | 1. Meera opens NACHA | Default list: Savings Account → Savings; Current Account → Checking; NRO, NRE, Foreign Bank Account, Other → Not ACH | | |
| ☐ | E8 | Pre-fill is case-insensitive | Firm types "SAVINGS, Checking Account, current a/c" | 1. Meera opens NACHA | Savings, Checking, Checking | | |
| ☐ | E9 | Save without changes | Format Active (confirmed by Anil) | 1. Meera clicks Save without changing anything | Stays Active; no email or bell to approvers | | |
| ☐ | E10 | Routing source list | KYC form has the three fields from Shared setup | 1. Meera opens the routing source select | Lists "Swift Code (KYC)" and "ABA Routing Number" only | | |
| ☐ | E11 | [P2] Header row below a preamble | Template rows 1–2 = bank title + blank; row 3 = names | 1. Meera sets header row 3 | Columns read from row 3; note "Rows 1–2 are copied into every file" | | |
| ☐ | E12 | [P2] CSV template | bulk_neft_upload.csv | 1. Meera uploads it | Columns listed; file type shown as CSV | | |
| ☐ | E13 | [P2] Duplicate column names | Row 1 has "Amount" in E and H | 1. Meera uploads | Listed as "Amount (column E)" and "Amount (column H)", each with its own filling | | |
| ☐ | E14 | [P2] Header row exactly 2 names | Row 1 = "Account", "Amount" | 1. Meera uploads and maps both | Accepted | | |
| ☐ | E15 | [P2] Switch kind | Active NACHA format | 1. Meera switches to Bank template, maps, saves | Badge "Awaiting confirmation"; downloads refused until confirmed | | |
| ☐ | E16 | [P2] Template exactly 2 MB | xlsx of 2,097,152 bytes | 1. Meera uploads | Accepted | | |
| ☐ | E17 | Change after confirmation | Active format | 1. Meera changes entry description to DIVIDEND, saves | Badge "Awaiting confirmation"; distribution menu item greyed "This fund's payout file format is awaiting confirmation" | | |
| ☐ | E18 | Popup shows old → new | E17 | 1. Anil opens Confirm Format | Card "Entry description: DISTRIB → DIVIDEND" | | |
| ☐ | E19 | Maker sees greyed button | H2, Anil active | 1. Meera views the page | Confirm Format greyed, tooltip "You changed this format. Another approver must confirm it." | | |
| ☐ | E20 | Approver without fund update not counted | Ravi is Approver without fund update; Anil deactivated | 1. Meera views her own awaiting change | Confirm Format enabled for Meera (only approver) | | |
| ☐ | E21 | Confirmer becomes maker | Active; Anil edits and saves | 1. Meera confirms | Active; maker Anil, confirmer Meera | | |
| ☐ | E22 | Alert sent once on job retry | H8 | 1. PayoutNotifyJob runs twice for the same save | Anil has exactly one email and one bell | | |
| ☐ | E23 | Two saves, two alerts | H2 | 1. Meera saves a second change before anyone confirms | Anil gets a second email for the second change | | |
| ☐ | E24 | Reason order | P4 also marked Completed | 1. Preview | Blue Pine "Already completed" only | | |
| ☐ | E25 | Zero net payable | P3 net payable $0.00 | 1. Preview | R. Iyer "Nothing to pay" | | |
| ☐ | E26 | Negative net payable | P3 net payable −$500.00 | 1. Preview | "Nothing to pay" | | |
| ☐ | E27 | Sub-cent net payable | P3 net payable 0.004 | 1. Preview | "Nothing to pay" (truncates to $0.00) | | |
| ☐ | E28 | No KYC on folio | P3's commitment has no KYC | 1. Preview | "No KYC on this folio" | | |
| ☐ | E29 | Account number blank | P3 account blank | 1. Preview | "Account number missing" | | |
| ☐ | E30 | Account with dashes | P1 account "1288-4421" | 1. Preview + download | Ready; written as 12884421 | | |
| ☐ | E31 | Account 3 characters | P1 account "123" | 1. Preview | "Account number 123 is not valid" | | |
| ☐ | E32 | Account 17 characters | P1 account of 17 digits | 1. Preview | Ready | | |
| ☐ | E33 | Account 18 characters | P1 account of 18 digits | 1. Preview | "Account number … is not valid" | | |
| ☐ | E34 | Routing blank | P1 ABA blank | 1. Preview | "Routing number missing" | | |
| ☐ | E35 | Routing with spaces | P1 ABA "021 000 021" | 1. Preview | Ready; written 021000021 | | |
| ☐ | E36 | Account type mapped Not ACH | P6 (NRO Account) | 1. Preview | Cedar "Account type 'NRO Account' is not set up for ACH" | | |
| ☐ | E37 | Account type added after setup | P1's type "Money Market" (not in the map) | 1. Preview | "Account type 'Money Market' is not set up for ACH" | | |
| ☐ | E38 | Amount exactly the ACH maximum | P1 $99,999,999.99 | 1. Preview | Ready | | |
| ☐ | E39 | Amount over the ACH maximum | P1 $120,000,000.00 | 1. Preview | "Amount over $99,999,999.99 is too large for one ACH entry" | | |
| ☐ | E40 | Default date over a weekend | Today Friday Dec 11, 2026 | 1. Preview | Effective date 12/14/2026 | | |
| ☐ | E41 | Effective date today | Today Dec 10 | 1. Meera picks 12/10/2026 and downloads | Accepted; batch effective date Dec 10, 2026 | | |
| ☐ | E42 | Bank change confirmed after preview | Preview open showing Blue Pine left out | 1. Anil verifies Blue Pine's KYC; Meera clicks Download | File and Batch #1 hold 4 payments; after the tab reloads, flash "Batch #1 has 4 payments — 1 more than the preview showed" | | |
| ☐ | E43 | Fractional cents | P1 net payable 1234.567 | 1. Download | Entry amount 0000123456 | | |
| ☐ | E44 | Long name | KYC name "Harbor Family Office Holdings LLC" (valid ABA) | 1. Download | Name field "HARBOR FAMILY OFFICE H" (22) | | |
| ☐ | E45 | Non-ASCII name | KYC name "José Ñúñez" | 1. Download | Name field "JOSE NUNEZ" padded to 22 | | |
| ☐ | E46 | Individuals only | Only P1 and P3 ready | 1. Download | One PPD batch; file control batch count 1 | | |
| ☐ | E47 | Companies only | Only P2 ready | 1. Download | One CCD batch; no PPD batch | | |
| ☐ | E48 | Balancing debit | Balancing debit on, fund account 88004400 | 1. Download H11 | PPD batch adds code 27 to 88004400 for 0065000000; batch control debit = credit = 0065000000; service class 200 | | |
| ☐ | E49 | Entry hash over 10 digits | 150 ready payments, ABA 121000358 | 1. Download | Entry hash = last 10 digits of 150 × 12100035 (1815005250) | | |
| ☐ | E50 | Exactly 10 records | 6 individual payments ready | 1. Download | 10 lines, no 9-padding line | | |
| ☐ | E51 | 11 records | 7 individual payments ready | 1. Download | 11 records + 9 lines of 9s = 20 lines | | |
| ☐ | E52 | Long folio | Folio "AGF-0012-EXTRA-LONG-ID" | 1. Download | Individual ID field "AGF-0012-EXTRA-" (15) | | |
| ☐ | E53 | Trace numbers | H13 | 1. Inspect | Trace numbers 021000020000001, 021000020000002, 021000020000003 in entry order across both batches | | |
| ☐ | E54 | Preamble kept | Header row 3 | 1. Download | Rows 1–3 equal the template's; payments start row 4 | | |
| ☐ | E55 | Unmapped column stays blank | Memo left blank | 1. Download | Memo cells empty | | |
| ☐ | E56 | Date format YYYYMMDD | Effective Date ← YYYYMMDD | 1. Download | 20261211 | | |
| ☐ | E57 | Account type outputs | Acct Type ← 22/32, second column ← KYC wording | 1. Download | Meera row "22" and "Current Account"; Iyer "32" and "Savings Account" | | |
| ☐ | E58 | Formula-like name | KYC name `=HYPERLINK("x")` | 1. Download | Cell written `'=HYPERLINK("x")` | | |
| ☐ | E59 | INR amount | Bharat Fund II, LP net payable ₹15,00,000.00 | 1. Download | Amount 1500000.00; no symbol or separators | | |
| ☐ | E60 | Header styling kept | Header row bold in the template | 1. Download | Header row still bold | | |
| ☐ | E61 | Investing entity vs investor name | Payee Name ← Investing entity; P2 KYC full name "Oak Trust LLC (Trustee: J. Oak)" | 1. Download | Oak Trust row shows "Oak Trust LLC (Trustee: J. Oak)" | | |
| ☐ | E62 | Simultaneous downloads | H11 open for Meera and Anil | 1. Both click Download at once | One Batch #1 with 3 payments; the other gets "Batch #1 was just created by Meera Shah — refresh to see what is left", no batch | | |
| ☐ | E63 | Double click | H11 | 1. Meera's Download is submitted twice | One batch; second response is the same message as E62 | | |
| ☐ | E64 | Payment deleted after batching | H17 | 1. P2 is deleted | Batch #1 still lists "Oak Trust LLC — $350,000.00 — Payment deleted" | | |
| ☐ | E65 | Re-download recorded | H17 | 1. Download again | Second "Data exported" event | | |
| ☐ | E66 | Numbers per distribution | H17 | 1. Batch downloaded for Q4 2026 Return | That batch is #1 | | |
| ☐ | E67 | Un-completing reopens a closed batch | Batch #1 Closed | 1. Meera unticks Completed on P1 | Batch #1 Open; P1 "Already in open Batch #1" | | |
| ☐ | E68 | Bulk completion closes the batch | H17 | 1. Actions › Mark Payments Completed | Batch #1 Closed | | |
| ☐ | E69 | [P3] Reason exactly 10 characters | H17 | 1. Cancel with "Bank error" (10) | Cancelled | | |
| ☐ | E70 | [P3] Cancelled batch still downloadable | H21 | 1. Download again on Batch #1 | The original file | | |
| ☐ | E71 | Unapproved distribution | Q4 2026 Special | 1. Meera opens Actions | Greyed, tooltip "Approve the distribution before downloading a payout file" | | |
| ☐ | E72 | Fund without a format | No format | 1. Meera opens Actions | "Set up this fund's payout file format first" linking to the setup page | | |
| ☐ | E73 | Format awaiting | H2 | 1. Meera opens Actions | Greyed "This fund's payout file format is awaiting confirmation" | | |
| ☐ | E74 | Tab hidden | No format, no batch | 1. Meera opens Q3 2026 Income | No Payout Files tab | | |
| ☐ | E75 | Investors not notified | H8, H17, H21 | 1. Check Lena's emails and bells | None from these actions | | |
| ☐ | E76 | Download alert once on retry | H17 | 1. PayoutNotifyJob runs twice | Anil has one email | | |
| ☐ | E77 | Support signed in as Meera | Support user impersonates Meera | 1. Downloads | Batch created by Meera; security event records the support user | | |
| ☐ | E78 | Preview query budget | 25 payments, 3 KYC types, 2 batches | 1. Open preview | At most 10 database queries | | |
| ☐ | E79 | Tab query budget | 2 batches, 25 items | 1. Open Payout Files tab | At most 6 queries | | |
| ☐ | E80 | Batch view query budget | Batch with 25 items | 1. Open the batch | At most 8 queries | | |
| ☐ | E81 | Format page query budget | Template with 9 columns | 1. Open Payout File Format | At most 12 queries | | |
| ☐ | E82 | Tab refreshes after download | H11 | 1. Meera downloads | Popup closes; Payout Files tab shows Batch #1 without a page reload | | |
| ☐ | E83 | Investors notified as today | H25 | 1. Check the result | Lena receives the same completion email as when P1 is ticked by hand | | |
| ☐ | E84 | Already-completed payment skipped | P1 completed by hand after the popup opened | 1. Confirm with P1 ticked | P1's payment date unchanged; bell "1 of 2 payments marked completed (1 was already completed)" | | |
| ☐ | E85 | Typed payment date overwritten | P3 has payment date Dec 1, 2026, not completed | 1. Mark Completed | P3 payment date Dec 11, 2026 | | |
| ☐ | E86 | Journey moves on | Q3 2026 Income has a journey on its pay step | 1. Mark Completed for all | Journey panel moves past the pay step | | |
| ☐ | E87 | Job retry is idempotent | H25 | 1. PayoutBatchCompleteJob runs twice | Payments completed once; one completion email per investor | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | NACHA on INR fund by direct request | Bharat Fund II | 1. PATCH with kind nacha | Refused "NACHA files are for US dollar payments only"; nothing stored | | |
| ☐ | X2 | Routing checksum fails | H1 | 1. Bank routing 021000022 | "021000022 is not a valid ABA routing number" | | |
| ☐ | X3 | Company name 17 | H1 | 1. "ALPHA GROWTH FUNDS" (17) | "Company name is too long (maximum is 16 characters)" | | |
| ☐ | X4 | Entry description blank | H1 | 1. Clears entry description, saves | "Entry description can't be blank" | | |
| ☐ | X5 | Routing source not marked | H1 | 1. PATCH routing_source "field:notes" | "Routing number field must be the IFSC/SWIFT box or a bank-code payout field" | | |
| ☐ | X6 | Routing source is an account-kind field | H1 | 1. PATCH routing_source "field:iban" | Same message as X5 | | |
| ☐ | X7 | Balancing debit without account | H1 | 1. Balancing debit on, account blank | "Fund account number can't be blank" | | |
| ☐ | X8 | Unknown account-type choice | H1 | 1. PATCH account_type_map {"Savings Account" => "wire"} | "Account type map: wire is not Checking, Savings or Not ACH" | | |
| ☐ | X9 | [P2] PDF upload | Bank template chosen | 1. Uploads statement.pdf | "Upload the bank's .xlsx or .csv template (up to 2 MB)" | | |
| ☐ | X10 | [P2] Over 2 MB | Bank template chosen | 1. Uploads a 2.1 MB xlsx | Same message as X9 | | |
| ☐ | X11 | [P2] Header row with one name | Row 1 = "Payments" only | 1. Uploads | "Row 1 doesn't look like a header row — choose the row with the column names" | | |
| ☐ | X12 | [P2] No Net payable column | H5 | 1. Saves without any column ← Net payable | "Map at least one column to Net payable" | | |
| ☐ | X13 | [P2] No Account number column | H5 | 1. Saves without any column ← Account number | "Map at least one column to Account number" | | |
| ☐ | X14 | [P2] Unknown source | H5 | 1. PATCH Payee Name source "investor.user.email" | "Payee Name: unknown value to fill with"; nothing stored | | |
| ☐ | X15 | [P2] Fixed value too long | H5 | 1. Payment Method fixed value of 101 characters | "Payment Method: fixed value is too long (maximum is 100 characters)" | | |
| ☐ | X16 | [P2] Header row 21 | H5 | 1. Header row 21 | "Header row must be between 1 and 20" | | |
| ☐ | X17 | Maker confirms by direct request | H2, Anil active | 1. Meera PATCHes confirm | Refused; status stays Awaiting; no audit row | | |
| ☐ | X18 | User without Approver role | H2 | 1. Priya PATCHes confirm | Refused; status stays Awaiting | | |
| ☐ | X19 | Nothing to confirm | Active format | 1. Anil PATCHes confirm | Refused "Nothing to confirm"; no audit row | | |
| ☐ | X20 | Status smuggled in a save | H1 | 1. Meera PATCHes update with status=active, confirmed_by_id=Anil | Ignored; badge "Awaiting confirmation" | | |
| ☐ | X21 | Nothing ready | Every payment completed | 1. Preview | Download button disabled "Nothing ready to pay" | | |
| ☐ | X22 | Nothing ready by direct request | X21 | 1. POST create | Refused "Nothing ready to pay"; no batch | | |
| ☐ | X23 | Past effective date | Preview | 1. Meera picks 12/09/2026 and downloads | "Effective date can't be in the past"; no batch | | |
| ☐ | X24 | Stored template unreadable | Template file corrupted in storage | 1. Meera downloads | Flash "Couldn't write the file: the stored bank template can't be read — upload it again"; no batch; developers emailed | | |
| ☐ | X25 | Format changed between preview and download | H11 open; Priya saves a format change | 1. Meera clicks Download | "This fund's payout file format is awaiting confirmation"; no batch | | |
| ☐ | X26 | Storage fails | File storage raises | 1. Meera downloads | Flash "Couldn't save the payout file — nothing was recorded, try again"; no batch, no event; developers emailed | | |
| ☐ | X27 | [P3] Reason too short | H17 | 1. Cancel with "returned" | "Reason is too short (minimum is 10 characters)" | | |
| ☐ | X28 | [P3] Cancel a Closed batch | Batch #1 Closed | 1. PATCH cancel | Refused; no Cancel Batch button | | |
| ☐ | X29 | [P3] Cancel twice | H21 | 1. PATCH cancel again | Refused; reason unchanged | | |
| ☐ | X30 | Investor refused | Lena signed in | 1. GET preview, POST create, GET tab, GET batch download | All refused; no batch | | |
| ☐ | X31 | Other firm refused | Omar signed in | 1. GET Alpha Growth's format page, PATCH confirm, GET Batch #1 download | All refused | | |
| ☐ | X32 | View-only user refused | Vikram | 1. GET format page, PATCH update | Refused; nothing stored | | |
| ☐ | X33 | Direct create on unapproved | Q4 2026 Special | 1. Meera POSTs create | Refused "Approve the distribution before downloading a payout file"; no batch | | |
| ☐ | X34 | Direct preview without a format | No format | 1. Meera GETs new | Refused "Set up this fund's payout file format first" | | |
| ☐ | X35 | Cancelled batch | H21 | 1. PATCH complete | Refused; no Mark Completed button | | |
| ☐ | X36 | Access lost before the job ran | H25 clicked; Meera's fund access removed before the job runs | 1. Job runs | Nothing completed; bell "Couldn't mark payments completed: you no longer have access to Q3 2026 Income" | | |
---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Fund › Actions | Open the Actions menu on Alpha Growth Fund I | "Payout File Format" item with an icon | | |
| ☐ | J1.2 | Payout File Format | Open it | Breadcrumbs Funds › Alpha Growth Fund I › Payout File Format; title with ⓘ tooltip; badge "No format" | | |
| ☐ | J1.3 | Payout File Format | Switch NACHA ↔ Bank template | Settings card swaps without page reload | | |
| ☐ | J1.4 | Payout File Format | Hover each field's ⓘ | Each field explains itself (what the bank calls it) | | |
| ☐ | J1.5 | Payout File Format | Save | Badge "Awaiting confirmation"; note names the maker and date | | |
| ☐ | J1.6 | Confirm popup | As Anil, click Confirm Format | Action-summary cards (format, changes, fixed values, maker), Cancel / Confirm buttons | | |
| ☐ | J2.1 | Distribution › Actions | Open Actions on Q3 2026 Income | "Download Payout File" ① enabled | | |
| ☐ | J2.2 | Download popup | Click it ② | Popup: format line, effective date, "Will be in this file" list + total, "Left out" list + reasons + total | | |
| ☐ | J2.3 | Download popup | Click Download File ③ | Browser downloads the file; popup closes | | |
| ☐ | J2.4 | Payout Files tab | (automatic) ④ | Tab shows Batch #1 Open without reloading the page | | |
| ☐ | J3.1 | Payout Files tab | Click View on Batch #1 | Batch view: payments with routing, ••last 4, amount, completed; buttons Download again, Mark Completed, Cancel Batch | | |
| ☐ | J3.2 | [P3] Mark Completed popup | Click Mark Completed | Every not-completed payment ticked; a card says the payment date becomes the effective date | | |
| ☐ | J3.3 | [P3] Cancel Batch popup | Click Cancel Batch | Reason box + cards ("payments not yet completed can go in a new file", "the file stays downloadable") | | |
| ☐ | J3.4 | Payout Files tab | After cancel / complete | Only the batch row updates; flash shown; no full reload | | |

---

## Role Sweep

✓ = allowed and works · ✗ = correctly refused (also by pasting the URL) · ! = wrong

| ID | Screen / action | Meera (admin + Approver, maker) | Anil (Approver) | Priya (update, no Approver) | Vikram (view-only) | Lena (investor) | Omar (other firm) |
|---|---|---|---|---|---|---|---|
| R1 | Open Payout File Format | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |
| R2 | Save format | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |
| R3 | Confirm a change made by Meera | ✗ (greyed) | ✓ | ✗ | ✗ | ✗ | ✗ |
| R4 | Confirm own change when the only approver | ✓ (recorded) | — | — | — | — | — |
| R5 | Download Payout File (approved, active) | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |
| R6 | Payout Files tab + Download again | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |
| R7 | [P3] Cancel Batch | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |
| R8 | [P3] Mark Completed (approved distribution) | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | "Payout file format for Alpha Growth Fund I needs a second approver" and "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00" reach Anil and Ravi only; links open the page after sign-in; dates like `Dec 10, 2026`; no attachment, no account numbers | | |
| ☐ | C2 | Screen dates | Batch created/effective dates follow the user's locale (`10/12/2026` en, `12/10/2026` en-US) | | |
| ☐ | C3 | Narrow width | Format page, popup and tab usable at 390 px; tables scroll inside their card | | |
| ☐ | C4 | Tenant isolation | Omar can't open Alpha's format page, batch view or batch download by pasting their URLs | | |
| ☐ | C5 | Regression | Distribution page: Approve, Mark Payments Completed, Payments tab, Excel export unchanged; Fund Actions menu unchanged apart from the new item; KYC form's Account Type list unchanged | | |
| ☐ | C6 | Empty states | Payout Files tab with no batches: "No payout files yet — Actions › Download Payout File"; preview with nothing ready: "Nothing ready to pay" | | |
| ☐ | C7 | Looks like CapHive | Format page = FormCard like Fund Unit Settings; popups = Request Updates style cards; tab = standard pills + table with View buttons; badges subtle theme colours | | |
| ☐ | C8 | Direct link without the role | Vikram and Lena refused on every URL in the Role Sweep | | |
| ☐ | C9 | Support signed in as Meera | Download works; Security Events shows "Data exported" with the support person recorded | | |
| ☐ | C10 | Maker can't confirm | Meera can't confirm her own change while Anil is active (R3) | | |
| ☐ | C11 | Names with HTML | An investor named `<b>Test</b>` shows tags as text in the popup, tab, batch view and emails | | |
| ☐ | C12 | Security events | Each download and Download again shows "Data exported — Batch #n — Q3 2026 Income" on Security Events | | |
| ☐ | C13 | No full reloads | Tab loads lazily; cancel/complete update only the batch row | | |
| ☐ | C14 | Explains itself | Title ⓘ on the format page; tooltips on Effective date, Routing source, each status badge | | |
| ☐ | C15 | Speed | Preview for a 2,000-payment distribution opens in under ~2 s | | |
| ☐ | C16 | Bank acceptance | A NACHA file from staging passes the bank's file validator (first client, with CS) | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
