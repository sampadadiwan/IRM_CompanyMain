# Report Builder: custom fields as columns — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step (J2.3 = journey 2, step 3) · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging (IN) after the build is deployed |
| Accounts | **Rahul** — Acme company admin (can create and edit reports); **Esha** — Acme employee, not an admin (any user of a firm may edit its saved reports); **Bob** — Beta company admin |
| Second entity | Beta (Bob) |
| Seed data — Acme KYC form (Settings › Form Types › InvestorKyc › Custom fields) | Risk rating (Select: Low, Medium, High); Relationship manager (Text); Annual income (Number); KYC review date (Date); PEP (Check box, options `PEP,Not PEP`); a GridColumns field named "layout"; a Calculation field "Risk score" |
| Seed data — Acme Commitment forms | default form: Source (Text), Fee waiver (Money); a second form tagged "Feeder": Feeder ref (Text) |
| Seed data — Beta KYC form | Sebi case ref (Text) |
| Seed data — Acme KYCs | Ravi: Low / Asha Iyer / 900000 / 31-03-2026 / PEP ticked · Meena: High / Vikram Rao / 10 / 30-06-2026 / PEP not ticked · Nikhil: no values; Annual income "n/a" (ask a developer to set this legacy value) |
| Seed data — Acme commitments | F-001 ₹50,00,000 Ravi (Source Direct, Fee waiver 50,00,000) · F-002 ₹75,00,000 Ravi (Fee waiver 75,00,000) · F-003 ₹25,00,000 Meena (Source Agent, Fee waiver 25,00,000) · F-004 ₹10,00,000, no KYC |
| Background work | Excel export: click **Export** and wait for the download / email. AI draft: Reports › Describe your report (Acme must have an AI model set). |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Own custom fields in Guided setup | Rahul signed in | 1. Reports › New report › Guided setup 2. Name "KYC risk", pick Investor KYC 3. Look at "Available on Investor KYC" | Risk rating, Relationship manager, Annual income, KYC review date, PEP, Risk score listed, each with a **Custom** tag | | |
| ☐ | H2 | Own custom fields in the builder | Report "KYC risk" | 1. Open Builder 2. Columns tab | Annual income under **Amounts**, KYC review date under **Dates**, Risk rating under **Names & text**, each tagged **Custom** | | |
| ☐ | H3 | Value shown everywhere | "KYC risk" | 1. Add Full name and Risk rating 2. Look at the preview 3. Open the report 4. Export to Excel | Ravi shows "Low" in preview, report and Excel | | |
| ☐ | H4 | KYC custom value on a commitment report | Rahul | 1. New Guided setup "Folios with KYC risk" on Capital Commitment 2. Add Folio, Committed amount 3. Related Data: add Investor KYC 4. Add its Risk rating 5. Preview | F-001 Low, F-002 Low, F-003 High; header "Investor KYC › Risk rating" | | |
| ☐ | H5 | Numeric sort | "KYC risk" with Annual income | 1. Sort Annual income ascending | Blanks first, then Meena (10), then Ravi (9,00,000.00) | | |
| ☐ | H6 | Money total | "Folios with KYC risk" + Fee waiver | 1. Add Fee waiver 2. Filter to F-001–F-003 (or remove F-004's value) 3. Look at the Total row | Fee waiver total **1,50,00,000.00** (50L + 75L + 25L) | | |
| ☐ | H7 | Date in Excel | "KYC risk" + KYC review date | 1. Export 2. Open the file, click Ravi's cell | Excel treats it as a date (31-Mar-2026), not text | | |
| ☐ | H8 | AI uses a custom field | Acme has an AI model | 1. Reports › Describe your report 2. Ask "each folio with its committed amount and the investor's KYC risk rating" | Draft on Capital Commitment with a column "Investor KYC › Risk rating" | | |
| ☐ | H9 | Edit columns button | "Folios with KYC risk" saved | 1. Reports list › open the report's page (not the builder) | **Edit columns** shown; **Configure Grids** not shown; clicking Edit columns opens the builder on the **Columns** tab | | |
| ☐ | H10 | Old Configure Grids link | Same | 1. Paste `/grid_view_preferences/configure_grids?owner_type=Report&owner_id=<id>` | Builder opens on the **Columns** tab; no "Access Denied" | | |
| ☐ | H11 | No false warning | "KYC risk" with Risk rating | 1. Open Builder 2. Look at the health panel | No warning about Risk rating | | |
| ☐ | H12 | Search the Columns step | "KYC risk" | 1. Guided setup › Columns 2. Type "annual" in the search box above the list | Only "Annual income" left to add | | |
| ☐ | H13 | Search the Summarize step | "Folios with KYC risk" with Investor KYC | 1. Guided setup › Summarize 2. Type "relationship" | Only "Relationship manager" left to add | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Two forms for one table | Default + Feeder commitment forms | 1. Columns step of "Folios with KYC risk" | Source and Feeder ref each listed **once** | | |
| ☐ | E2 | Layout, heading and file fields hidden, calculated shown | KYC form also has a Header and a File field "Birth certificate" | 1. Columns step of "KYC risk" | "layout", the Header and "Birth certificate" **not** listed; "Risk score" listed | | |
| ☐ | E3 | Field added later | "KYC risk" exists | 1. As admin add "Source of funds" to the KYC form 2. Reopen the Columns step (no server restart) | "Source of funds" listed | | |
| ☐ | E4 | No value | Nikhil has no Risk rating | 1. Preview "KYC risk" | Nikhil's Risk rating cell blank; page loads | | |
| ☐ | E5 | No related record | F-004 has no KYC | 1. Preview "Folios with KYC risk" | F-004's KYC cells blank | | |
| ☐ | E6 | Many-per-row not offered | "KYC risk" | 1. Related Data: add Capital commitments 2. Look at its columns | No **Custom** fields offered for commitments | | |
| ☐ | E7 | Field named like an id | Admin adds a Text field named "client_id" to the KYC form | 1. Columns step | "Client id" listed with **Custom** | | |
| ☐ | E8 | Unreadable number | Nikhil's Annual income is "n/a" | 1. Sort Annual income ascending | Nikhil shows "n/a" and sits with the blank rows | | |
| ☐ | E9 | Check box with its own labels | PEP options `PEP,Not PEP` | 1. Add PEP to "KYC risk" 2. Preview | Ravi "PEP", Meena "Not PEP" — same as on their KYC pages | | |
| ☐ | E10 | Deleted field | "KYC risk" has Relationship manager | 1. Admin deletes Relationship manager from the KYC form 2. Open Builder | Column blank; health warning "Relationship manager will be blank — rm_name isn't a custom field of investor kyc", pointing to Columns | | |
| ☐ | E11 | Classic report unchanged | An Acme report that is not a Report Builder report | 1. Open its report page 2. Click Configure Grids | Configure Grids shown and opens as before | | |
| ☐ | E12 | Descending sort | "KYC risk" with Annual income | 1. Sort descending | Ravi (9,00,000.00), Meena (10), then blanks | | |
| ☐ | E13 | Speed as rows grow | "KYC risk" with 2 own + 1 related custom column | 1. Open with 3 KYCs 2. Add 27 more KYCs 3. Open again | Opens in under ~2 s both times; no visible slowdown | | |
| ☐ | E14 | No total on a root custom column | "KYC risk" with Annual income | 1. Open Builder 2. Click the Annual income header in the preview | Menu offers Rename and Move, no Total | | |
| ☐ | E15 | AI draft card for a root custom column | Acme has an AI model | 1. Describe "Each KYC with its risk rating" | The draft's cards show Risk rating as one of the KYC's own columns (blue), not as related data (green) | | |
| ☐ | E16 | Search survives an Add | "KYC risk" | 1. Columns step, type "custom" 2. Click **Add** on Risk rating | Risk rating appears on the right; the search box still says "custom" and the list still shows only Custom fields — no jump back to the top | | |
| ☐ | E17 | Field from one KYC form type | Add "LEI code" only to the Non-individual KYC form | 1. Columns step of "KYC risk" | "LEI code" listed, tagged Custom, with "· Non individual" beside it | | |
| ☐ | E18 | Shared field, different types | Add "risk_rating" as a Text field labelled "Risk" to the Non-individual form | 1. Columns step 2. Hover the Custom tag of "Risk rating" 3. Preview | Listed once; tooltip ends 'Also labelled "Risk"'; Mehta HUF shows "High" | | |
| ☐ | E19 | Field on a tagged form | Add "FATCA status" to an Individual KYC form tagged "SEBI" | 1. Columns step 2. Type "sebi" | Only "FATCA status", with "· Individual (SEBI)" | | |
| ☐ | E20 | Multi-select values | A KYC with a multi-select "Sectors" = Equity and Debt | 1. Add Sectors to a KYC report 2. Add Investor KYC › Sectors to a commitment report | Both show "Equity, Debt" | | |
| ☐ | E21 | Related number as entered | A KYC's Annual income is "1,000" (ask a developer for this legacy value) | 1. Commitment report with Investor KYC › Annual income | "1,000", not "1.00" | | |
| ☐ | E22 | Sort by a check box | A Checkbox "Accredited": ticked, unticked, blank on three KYCs | 1. Sort Accredited ascending | Blank, then No, then Yes | | |
| ☐ | E23 | Sort by a calculated field | A Calculation field with 10.5, 9, "pending" | 1. Sort it ascending | 9, 10.5, "pending" | | |
| ☐ | E24 | Many-per-row custom column flagged | Ask a developer to add capital_commitments.custom_fields.source to a KYC report | 1. Open Builder | Warning "Source will be blank — custom fields are shown only for related data with one record per row" | | |
| ☐ | E25 | Excel header of a root custom column | A root custom column with a stored total (developer) | 1. Export | Header has no "(Sum)" | | |
| ☐ | E26 | Column order unchanged | A firm with no custom fields | 1. Open a KYC report's Columns step | Same order as before this release | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Another firm's field refused by direct request | Ask a developer to send the add-column request | 1. Send key `custom_fields.sebi_case_ref` to an Acme KYC report | "No columns added. 'custom_fields.sebi_case_ref' isn't available in this report." | | |
| ☐ | X2 | Many-per-row custom key refused | Same | 1. Send key `capital_commitments.custom_fields.source` to "KYC risk" | "… isn't available in this report."; nothing added | | |
| ☐ | X3 | Fields never cross firms | Rahul opened "KYC risk" first | 1. Bob signs in 2. Creates a Beta Investor KYC report 3. Columns step | Sebi case ref listed; Risk rating and other Acme fields **not** listed | | |
| ☐ | X4 | AI invents a field | Ask for "each KYC with net worth" (no such field) | 1. Describe your report | No Net worth column; the draft lists it under what it couldn't do | | |
| ☐ | X5 | No values sent to AI | Ask a developer to show the logged prompt | 1. Draft H8's question | Prompt has "risk_rating" / "Risk rating"; no "Low", "Asha Iyer" or other values | | |
| ☐ | X6 | Another firm's report | Beta Report Builder report id | 1. Rahul pastes the Configure Grids address for Beta's report | "Access Denied" | | |
| ☐ | X7 | Edit columns enforced at the builder | Beta Report Builder report id | 1. Rahul pastes `/report_builder/<Beta id>/edit?tab=columns` | "Access Denied" | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Guided setup › Columns | open it | ① one list, standard and custom fields together, sorted by name | | |
| ☐ | J1.2 | Guided setup › Columns | find Risk rating | ② **Custom** tag; hovering shows "A field your firm added to this form" | | |
| ☐ | J1.3 | Guided setup › Columns | click **Add** | ③ the column appears on the right, list counter goes up by 1 | | |
| ☐ | J1.4 | Guided setup › Columns | type "custom" in the search box | only fields tagged Custom remain; the text stays after an Add | | |
| ☐ | J2.1 | Reports › report page | look at the buttons | *Edit columns* with tooltip "Opens the builder on its Columns tab" | | |
| ☐ | J2.2 | Reports › report page | click *Edit columns* | builder, Columns tab active | | |

---

## Role Sweep

✓ = allowed and works, ✗ = correctly blocked, ! = wrong.

| ID | Screen / action | Rahul (Acme admin) | Esha (Acme employee) | Investor user | Bob (Beta) |
|---|---|---|---|---|---|
| R1 | See custom fields in Guided setup / builder | ✓ | ✓ | ✗ | ✗ for Acme reports; ✓ his own |
| R2 | Add a custom column | ✓ | ✓ | ✗ | ✗ |
| R3 | See custom columns on the report view | ✓ | ✓ | ✗ | ✗ |
| R4 | *Edit columns* on the report page | ✓ | ✓ | ✗ | ✗ |
| R5 | Configure Grids address for an Acme builder report | ✓ (redirected to builder) | ✓ (redirected to builder) | ✗ | ✗ Access Denied |
| R6 | AI draft using custom fields | ✓ | ✓ | ✗ | ✗ for Acme fields |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts sent by this feature arrive | N/A — no new emails; a scheduled report delivery's attachment now includes custom columns | | |
| ☐ | C2 | Dates on changed screens | KYC review date shows in the user's locale format (e.g. `31/03/2026` for en) | | |
| ☐ | C3 | Narrow / mobile width | Columns step and builder picker: *Custom* tag doesn't push the Add button off screen | | |
| ☐ | C4 | Tenant isolation | Bob can't see Acme's field names or values, even with a direct URL (X1, X3, X6) | | |
| ☐ | C5 | Regression on modified screens | Columns step, Related Data step, builder Columns / Related data tabs, report view, export, report page all work as before for reports with no custom columns | | |
| ☐ | C6 | Empty states | A table with no custom fields shows only standard fields, no empty "Custom" group | | |
| ☐ | C7 | Looks like the rest of CapHive | Badge matches other subtle badges; no layout shift in the picker | | |
| ☐ | C8 | Direct link without the role | Bob pasting an Acme builder URL is refused (X7) | | |
| ☐ | C9 | Support signed in as a client | N/A — no privileged action added | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money approval | | |
| ☐ | C11 | Names with HTML | A custom field labelled `<b>Test</b>` shows the tags as text in the picker, header and Excel | | |
| ☐ | C12 | Security events | N/A — no privileged actions | | |
| ☐ | C13 | No full page reloads for small actions | Adding a column updates the panels in place, as before | | |
| ☐ | C14 | Explains itself | *Custom* tag and *Edit columns* have tooltips | | |
| ☐ | C15 | Speed on a large entity | On the largest staging firm, a KYC report with 3 custom columns opens in under ~2 s (E13) | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
