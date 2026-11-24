# Custom-field Date & Money Filters — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step · **R** = Role sweep · **C** = Cross-cutting check

> **Why this checklist matters more than usual:** automated tests run on a different database from
> staging and production. The "empty values wrongly match" problem only happens on the real
> database, so rows H3, H4, E6, E8, E9 and E10 are the **only** proof that part works. Run them on
> staging (staging_in).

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
| Environment | staging_in, **with the new build deployed** |
| Accounts | Company admin and an employee of the test firm; a company admin of a second firm |
| Browser locale | English (India/UK) — dates `dd/mm/yyyy`. One row (C2) also uses an English (US) browser |
| Form setup | Commitment form type: add *KYC Date* (Date), *Placement Fee* (Money), *Region* (Text); tick **Show in Filter** on all three. Investor form type: add *Onboarded On* (Date) with Show in Filter |
| Seed data | Fund "QA Filter Fund". Commitments below |
| Developer help | Rows marked **(dev)** need a developer to set a value in the console, because the new build no longer saves such values from screens |

Commitments to create (amount is only to tell them apart in the list):

| Commitment | Amount | KYC Date | Placement Fee | Region | How to create |
|---|---|---|---|---|---|
| A | 1,00,000 | 01/03/2025 | 50000 | West | Commitment form |
| B | 2,00,000 | 15/06/2024 | 200000 | East | Commitment form |
| C | 3,00,000 | (blank) | (blank) | (blank) | Commitment **import** with those three cells empty |
| D | 4,00,000 | `2025-01-01T00:00:00+05:30` | (field never set) | West | **(dev)** set KYC Date raw, remove Placement Fee key |
| G | 5,00,000 | `20/02/2025` as text | 75000 | North | **(dev)** set KYC Date raw (old-style imported value) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Date custom field shows the date box | Setup | 1. Commitments › Filter 2. In the first row's field list pick *KYC Date* | Value position shows a text box with placeholder `dd/mm/yyyy` and a calendar icon | | |
| ☐ | H2 | Date typed in local format filters | Setup | 1. *KYC Date* · greater than · type `01/01/2025` 2. Search | **Only A** listed (G holds an old-style value until the clean-up; D's date is 1 Jan itself) | | |
| ☐ | H3 | Empty date not in "greater than" | Setup | Same as H2 | C (blank date) is **not** listed | | |
| ☐ | H4 | Empty fee not in "less than" | Setup | 1. *Placement Fee* · less than · `100000` 2. Search | A and G listed; C and D **not** listed | | |
| ☐ | H5 | Money field shows a number box | Setup | 1. Pick *Placement Fee* 2. Try typing `1,00,000` | Number box; commas can't be entered (or the browser marks it invalid) | | |
| ☐ | H6 | Import of a text date `20/02/2025` | Setup | 1. Import a commitment with KYC Date cell formatted as **Text** `20/02/2025` 2. Open it | Shows KYC Date `20/02/2025`; filter *KYC Date equals 20/02/2025* finds it | | |
| ☐ | H7 | Form save shows the same date | A | 1. Edit A 2. Save without changes 3. View A | KYC Date still `01/03/2025` | | |
| ☐ | H8 | Clean-up dry run | G exists | **(dev)** run the script in `docs/operations/custom_field_date_cleanup.md` with dry run | Prints `WOULD FIX CapitalCommitment #<G> (entity …) kyc_date: "20/02/2025" -> "2025-02-20"`; G's KYC Date unchanged on screen | | |
| ☐ | H9 | Clean-up apply | After H8 | **(dev)** run with apply; then repeat H2 | Prints `FIX …` for G; H2 now lists **A and G** | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Reload keeps the date box | After H2 | Look at the filter row on the results page; reload the browser | Row still shows the date box with `01/01/2025` | | |
| ☐ | E2 | Investor date field on the Commitments filter | Investor with *Onboarded On* 10/01/2025 linked to A | 1. Pick *Investor › Onboarded On* | Date box shown; greater than `01/01/2025` lists A | | |
| ☐ | E3 | Switching field resets the value | H1 done, date entered | Pick *Region* in the same row | Plain text box, empty | | |
| ☐ | E4 | Date with a time part, "greater than" | D | *KYC Date* greater than `01/01/2025` | D **not** listed | | |
| ☐ | E5 | Date with a time part, "greater than or equal" | D | *KYC Date* greater than or equal `01/01/2025` | A and D listed | | |
| ☐ | E6 | Empty fee not in "greater than -1" | Setup | *Placement Fee* greater than `-1` | A, B, G listed; C and D **not** | | |
| ☐ | E7 | Auto-assignment rule skips empty numbers | Rule "Ticket Size less than 100" on a workflow; an investor with Ticket Size blank | Trigger the rule (create/update the investor) | Rule does **not** assign | | |
| ☐ | E8 | "Is null" finds empty dates | Setup | *KYC Date* · is null · (any value) | Only C listed | | |
| ☐ | E9 | "Is not null" excludes empty fees | Setup | *Placement Fee* · is not null | A, B, G listed; C, D not | | |
| ☐ | E10 | Empty text not in "not equals" | Setup | *Region* · not equals · `West` | B and G listed; C (blank) not | | |
| ☐ | E11 | Import of a date-formatted cell with time | Setup | Import a commitment whose KYC Date cell is a date-time `01/03/2025 00:00` | KYC Date shows `01/03/2025` | | |
| ☐ | E12 | Ambiguous text read day-first | Setup | Import a commitment with KYC Date text `03/01/2025` | Shows `03/01/2025` (3 January) | | |
| ☐ | E13 | Saving A doesn't change history | A | Edit A, save unchanged; open A's audit/history | No new change recorded for KYC Date | | |
| ☐ | E14 | Doubtful value flagged | **(dev)** set a record's KYC Date to `01-03-25` | Dry run | Line ends with `CHECK`, reading `2001-03-25` | | |
| ☐ | E15 | Second clean-up run does nothing | After H9 | **(dev)** run with apply again | Totals show 0 fixed | | |
| ☐ | E16 | "Is null" is applied and kept | Setup | 1. *Region* · is null 2. Search | Value box becomes a true / false choice set to true; only C listed; row still shows *Region* · is null · true | | |
| ☐ | E17 | "Is blank" on a date field | Setup | 1. *KYC Date* · is blank 2. Search | Only C listed; row still shows *KYC Date* · is blank | | |
| ☐ | E18 | Standard column keeps the row | Setup | 1. *Commitment Date* · is not null 2. Search | Row still shows *Commitment Date* · is not null | | |
| ☐ | E19 | Back from "is null" | Setup | *Region* · is null, then change to equals | Empty text box shown | | |
| ☐ | E20 | "Is blank" false | Setup | 1. *Region* · is blank · false 2. Search | A, B, D and G listed (records with a Region); row still shows is blank · false | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Import of a non-date | Setup | Import a commitment with KYC Date `TBD` | Row fails: `KYC Date must be a valid date`; nobody alerted | | |
| ☐ | X2 | Form/API save of a non-date | Setup | **(dev)** or API: save a commitment with KYC Date `TBD` | Not saved: `KYC Date must be a valid date` | | |
| ☐ | X3 | Clean-up skips a non-date | **(dev)** set a record's KYC Date raw to `TBD` | Dry run, then apply | `SKIP … "TBD"` both times; value unchanged | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Commitments › Filter | Open the panel | One empty row: field, comparison, value | | |
| ☐ | J1.2 | Filter row | Pick *KYC Date* | Date box with calendar icon; tooltip "Enter date in dd/mm/yyyy format" | | |
| ☐ | J1.3 | Filter row | Click the calendar icon, pick 1 Jan 2025 | Box shows `01/01/2025` | | |
| ☐ | J1.4 | Filter › + | Add a row, pick *Placement Fee*, `less than`, `100000` | Number box | | |
| ☐ | J1.5 | Filter › Search | Submit | Results: A (and G after clean-up) | | |
| ☐ | J1.6 | Results page | Reopen Filter | Both rows keep their field, comparison, input type and value | | |

---

## Role Sweep

| ID | Screen / action | Company admin | Employee | Investor (LP login) | Other-firm admin |
|---|---|---|---|---|---|
| R1 | Commitments › Filter shows *KYC Date* with date box | ✓ | ✓ (if they can see commitments) | — (no access to this list) | ✗ field not offered |
| R2 | Filter by URL with `kyc_date_gt` | ✓ | ✓ | — | ✗ ignored, not filtered by our field |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — this change sends none | | |
| ☐ | C2 | Dates follow the locale | English (US) browser: date box placeholder `mm/dd/yyyy`; typing `01/15/2025` filters on 15 Jan 2025 | | |
| ☐ | C3 | Narrow / mobile width | Filter row with the date box fits; calendar icon reachable | | |
| ☐ | C4 | Tenant isolation | Other-firm admin's Commitments filter does not list *KYC Date* / *Placement Fee* | | |
| ☐ | C5 | Regression: standard date column | *Commitment Date* (standard field) still shows the date box and filters correctly | | |
| ☐ | C5b | Regression: standard number column | *Committed Amount* still shows a **plain text** box and filters as before | | |
| ☐ | C5c | Regression: Text/Select custom fields | *Region* contains `We` lists A and D | | |
| ☐ | C6 | Empty states | Filter with no matches shows the normal empty list | | |
| ☐ | C7 | Looks like the rest of CapHive | Date box identical to the standard date column's | | |
| ☐ | C8 | Direct link without the role | N/A — no new pages or actions | | |
| ☐ | C9 | Support signed in as a client | N/A — no privileged actions | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money approvals | | |
| ☐ | C11 | Names with HTML | Custom field labelled `<b>Fee</b>` shows tags as text in the field list | | |
| ☐ | C12 | Security events | N/A — none | | |
| ☐ | C13 | Speed on a large firm | Commitments list with a custom-field filter opens as fast as before | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
