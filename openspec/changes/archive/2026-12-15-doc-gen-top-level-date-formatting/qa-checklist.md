# Configurable Top-Level Date Fields in Document Templates — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X), so a failure
> maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **R** = Role sweep ·
**C** = Cross-cutting check

**Scope:** the new fields work in portfolio reports (per-company report and the consolidated
cover/summary/disclaimer pages), commitment agreements, distribution notices, drawdown/call
notices, investor statements, KYC documents and fund documents. They do **not** work yet in EOI,
evergreen, secondary-sale, offer/allocation SPA or interest documents (C6).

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
| Environment | Staging |
| Accounts | An account that can already generate portfolio reports today (Portfolio Reports → "Bulk Generate (Legacy)" → "Generate Report") |
| Second entity | A user belonging to a different entity, for the tenant isolation check (C4) |
| Seed data | Two portfolio companies (A and B) in the same entity, each with some KPIs, and a portfolio report with a Word template attached. For E6–E12: a fund with an investor who has an approved KYC, a commitment dated **30 September 2026**, an approved capital call whose remittance is dated **30 September 2026**, and a distribution whose payment is dated **30 September 2026**; plus each document type's Word template (commitment, distribution, call notice, investor statement, KYC, fund) |
| Report period | Unless a row says otherwise, generate with **Start date 1 July 2026** and **End date 30 September 2026**, for company A only |
| Template field to add | For each row below that needs a new field, ask a developer for the exact field-code text (e.g. `=dates.date_as_legal_end_date` — style first, the date field name always last) and add it to a **copy** of the portfolio report's Word template using Word's field editor (Insert → Quick Parts → Field, or toggle field codes with Alt+F9). Upload that copy as the template used for the run. Don't edit the production template in place |
| Regional date style | Rows marked **(regional)** render differently by deployment. Staging (both India and US) and US production show the US form ("September 30, 2026"); India production shows "30 September 2026". Expected results below give the **staging** form first. All other rows render the same everywhere |
| Single-date documents | Commitment agreements, distribution notices and call notices have no period: there, **end date** is the record's own date (commitment date, payment date, remittance date) and **start date** is blank |
| Background work | "Generate Report" queues the run. Wait for the run's summary notification, then open the company's documents ("Portfolio Reports" folder) to find the new file |

---

## Happy Path

Each row differs only in which field is added to the template copy and what's expected in the
resulting `.docx`. Steps for every row: 1. Portfolio Reports → "Bulk Generate (Legacy)". 2. Select
company A, Preview, pick the report and the template copy, enter the report period. 3. Click
"Generate Report". 4. Open the generated document and find the field's text.

| ☐ | ID | What to check | Preconditions | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | H1 | Existing date field is unchanged | Use the **unmodified** template (no new field added) | The existing current-date field shows the generation date exactly as it always has, e.g. "14/12/2026" — no visible difference from before this feature shipped | | |
| ☐ | H2 | Plain reference renders the default style **(regional)** | Field `=dates.date_format_end_date` | Staging: "September 30, 2026". India production: "30 September 2026" | | |
| ☐ | H3 | US style | Field `=dates.date_as_us_end_date` | "September 30, 2026" | | |
| ☐ | H4 | Global style | Field `=dates.date_as_global_end_date` | "30 September 2026" | | |
| ☐ | H5 | ISO style | Field `=dates.date_as_iso_end_date` | "2026-09-30" | | |
| ☐ | H6 | Short style | Field `=dates.date_as_short_end_date` | "30/09/2026" | | |
| ☐ | H7 | Banking style | Field `=dates.date_as_banking_end_date` | "30-Sep-26" | | |
| ☐ | H8 | Period style | Field `=dates.date_as_period_end_date` | "September 2026" | | |
| ☐ | H9 | Ordinal style (no comma) | Field `=dates.date_as_ordinal_end_date` | "30th September 2026" — confirm there is **no comma** before the year | | |
| ☐ | H10 | Legal style (with comma) | Field `=dates.date_as_legal_end_date` | "30th September, 2026" — confirm there **is** a comma before the year | | |
| ☐ | H11 | Custom ad-hoc style | Field `=dates.date_as_d_B_Y_end_date` | "30 September 2026" | | |
| ☐ | H12 | Style form with no style **(regional)** | Field `=dates.date_as_end_date` | Same as H2. Staging: "September 30, 2026". India production: "30 September 2026" | | |
| ☐ | H13 | A single part of the date | Fields `=dates.date_as_Y_end_date` and `=dates.date_as_B_end_date` | "2026" and "September" | | |
| ☐ | H14 | A record's own date in a chosen style | Commitment template copy has `=capital_commitment.date_as_legal_commitment_date`, `=capital_commitment.date_as_commitment_date` and `=capital_commitment.date_as_iso_created_at` | Generate the commitment agreement | The commitment date as e.g. "30th September, 2026", the same date in the plain long style, and the day the commitment was created as "2026-08-15" | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Today's date is available | Field `=dates.date_as_legal_today` | As the Happy Path steps | The date you ran the report, in legal style, e.g. "14th December, 2026" | | |
| ☐ | E2 | Start date is the report period's start **(regional)** | Field `=dates.date_format_start_date` | As the Happy Path steps | Staging: "July 01, 2026". India production: "01 July 2026". (This default style keeps the leading zero, same as existing date fields) | | |
| ☐ | E3 | Same dates for every company in one run | Template copy has `=dates.date_as_legal_start_date` and `=dates.date_as_legal_end_date` | As the Happy Path steps, but select **both** companies A and B | In the combined document, both company sections show "1st July, 2026" and "30th September, 2026" | | |
| ☐ | E4 | Single-digit day | Template copy has `=dates.date_as_us_start_date`, `=dates.date_as_global_start_date` and `=dates.date_as_short_start_date` | As the Happy Path steps | "July 1, 2026" and "1 July 2026" — **no** leading zero — and "01/07/2026" (two-digit day) | | |

### Other documents

Same field-adding approach: add the fields to a **copy** of that document type's template and use
the copy. "Same fields" means `=dates.date_as_legal_start_date`, `=dates.date_as_legal_end_date`
and `=dates.date_as_iso_today`. For the single-date documents use `=dates.date_format_start_date`
in place of the legal start date, to confirm it is blank.

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | E5 | Consolidated pages | Add the legal start and end fields to the cover/summary page template copy; generate a portfolio report for A and B that includes those pages | The cover/summary pages show "1st July, 2026" and "30th September, 2026" | | |
| ☐ | E6 | Commitment agreement | Generate the commitment's document from the template copy | End date "30th September, 2026" (the commitment date); start date blank; today in ISO form (the run date) | | |
| ☐ | E7 | Distribution notice | Generate the distribution notice for the payment | End date "30th September, 2026" (the payment date); start date blank | | |
| ☐ | E8 | Drawdown / call notice | Generate the call notice for the remittance | End date "30th September, 2026" (the remittance date); start date blank | | |
| ☐ | E9 | Investor statement | Generate the investor statement for 1 July 2026 – 30 September 2026 | "1st July, 2026" and "30th September, 2026" | | |
| ☐ | E10 | KYC document | Generate the KYC document for 1 July 2026 – 30 September 2026 | "1st July, 2026" and "30th September, 2026" | | |
| ☐ | E11 | Fund document | Generate the fund document for 1 July 2026 – 30 September 2026 | "1st July, 2026" and "30th September, 2026" | | |
| ☐ | E12 | Fund document without a period | Generate the fund document leaving start and end date empty, if the screen allows it | Both date fields blank; the document is still produced | | |
| ☐ | E13 | Template Check | Upload the commitment template copy (with `=dates.date_as_legal_end_date` and `=dates.date_as_xyz_end_date` added) to Template Check and run its check against the commitment | `date_as_legal_end_date` is not flagged; `date_as_xyz_end_date` is listed as could not be evaluated | | |
| ☐ | E14 | A record's date that is empty | Commitment template copy has `=capital_commitment.date_as_legal_commitment_date` on a commitment with no commitment date | Generate the commitment agreement | The field is blank; the document is still produced | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Referencing a date that doesn't exist fails cleanly | Template copy has `=dates.date_as_iso_reporting_date` (`reporting_date` isn't a supported field) | Generate for companies A and B | No report is produced with a blank or wrong date. The run's summary notification reports an error that names `reporting_date`; note its exact text. Companies that hit the error have no section in the output | | |
| ☐ | X2 | An unrecognized style fails cleanly | Template copy has `=dates.date_as_xyz_today` (`xyz` isn't a supported style) | Generate for company A | Same as X1 — no document with a guessed date; the summary notification names the bad style `xyz` | | |
| ☐ | X3 | A typo'd underscore fails cleanly | Template copy has `=dates.date_as__end_date` (two underscores), then, in a second run, `=dates.date_as_Y__end_date` | Generate for company A, once per field | No document either time. The summary notification says "Unrecognized date style: (blank)", then names `Y_` | | |
| ☐ | X4 | A field of a record that is not a date fails cleanly | Commitment template copy has `=capital_commitment.date_as_iso_committed_amount` | Generate the commitment agreement | No document; the error names `date_as_iso_committed_amount` | | |
| ☐ | X5 | A name the record does not have fails cleanly | Commitment template copy has `=capital_commitment.date_as_iso_no_such_date` | Generate the commitment agreement | No document; the error names `date_as_iso_no_such_date` | | |

---

## UI Journeys

N/A — this feature adds no screen, and changes no existing screen. The only interface is the
Word template's own field text (see Test Setup), which testers edit directly, not through a
CapHive screen.

---

## Role Sweep

N/A as a new-access sweep — this feature adds no new screen or action. Instead, confirm as a
**regression** that report generation still works for whoever could already do it:

| ID | Screen / action | Works as before? |
|---|---|---|
| R1 | Portfolio Reports → "Bulk Generate (Legacy)" → "Generate Report" (full report) | ☐ |
| R2 | A user without access to portfolio reports still cannot generate them (unchanged) | ☐ |
| R3 | Each of the other six document types (E6–E11) is generated by a user who could generate it before | ☐ |
| R4 | A user who could not generate those documents before still cannot | ☐ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | The existing notifications still fire | The portfolio run's summary and each document's existing generation notice look as before; no new email is introduced by this feature | | |
| ☐ | C2 | Dates on app screens (not generated documents) | N/A — this feature only changes text inside generated `.docx` files, not any app screen | | |
| ☐ | C3 | Narrow / mobile width | N/A — no screen changed | | |
| ☐ | C4 | Tenant isolation | A user in a different entity cannot generate or view another entity's portfolio reports, fund or investor documents, even by direct URL | | |
| ☐ | C5 | Regression on document content | With each **unmodified** template — portfolio report (and cover/summary pages), commitment, distribution, call notice, investor statement, KYC, fund — the generated document's existing content is unchanged | | |
| ☐ | C6 | Documents not covered are unchanged | Generating an EOI, secondary-sale or offer/allocation SPA document still works exactly as before (these did not get the new fields) | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| Shrikant (reported to the agent) | `4a8afba552` (branch `date-as-any-date-field`, staging release 20261215115243) | Staging | 2026-12-15 | Validated on staging; individual checklist rows were not recorded | None reported |
