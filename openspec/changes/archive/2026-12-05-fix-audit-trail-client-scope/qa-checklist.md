# Audit trail shows other clients' changes and hides the client's own — Manual QA Checklist

> **Audience:** Testers running the fix by hand on a deployed build. No code knowledge needed.
> **Companion document:** [Report](report.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the report's Verification table (H/E/X), so a
> failure maps straight to the automated scenario that should have caught it.

**ID legend:** **B** = the original bug, reproduced · **H** = Happy path · **E** = Edge case ·
**X** = Error case · **R** = Regression (from Blast Radius) · **C** = Cross-cutting check ·
**(dev)** = needs a developer or a config change

---

## Contents

- [Test Setup](#test-setup)
- [The Original Bug](#the-original-bug)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [Regression](#regression)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in (52.66.163.132) |
| Accounts | **Admin A**: company admin of fund firm A · **User A**: non-admin of firm A · **Admin B**: company admin of fund firm B · **Asha**: advisor user with grants on A and B · **LP**: an investor user of a fund in A · **Support S**: support user mapped to A only (support enabled on A) · a super user |
| Seed data | Firm A with one fund, one investor, one commitment; firm B with one commitment. A group company with two child firms (for E1) |
| Background work | Excel download is emailed by a background job: wait for the email (about a minute) |
| Developer-assisted rows | E4, E6: a developer runs the backfill check (`audits:backfill_entity_id`) and prepares old-style rows. H1: a developer triggers a background job that changes the commitment (e.g. an allocation run) |

---

## The Original Bug

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | B1 | Another firm's change no longer shows in the Audit Trail | 1. Sign in as Asha, switch to firm B. 2. Open B's commitment, change its units, save. 3. Switch back to firm A. 4. Sign in as Admin A. 5. Top menu → **Audit Trail** | Asha's change to B's commitment is **not** in the list | | |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | A record's full history, whoever changed it | User A changed A's commitment; LP changed their own details on it; a background job changed it **(dev)** | 1. Admin A opens the commitment. 2. Click **Audit Trail** (or open the Audit Trail menu and filter to the commitment) | All three changes are listed: User A's, LP's and the job's | | |
| ☐ | H2 | Audit Trail menu lists the firm's own records | User A changed A's fund name and A's investor | 1. Admin A → top menu → **Audit Trail** | Both changes listed, newest first | | |
| ☐ | H3 | Non-admin sees only their own changes | User A changed A's fund; Admin A changed A's investor | 1. User A → **Audit Trail** | User A's change listed; Admin A's change not listed | | |
| ☐ | H4 | Download matches the screen | H2 done | 1. Admin A → **Audit Trail** → **Download**. 2. Open the emailed Excel | "Your request is being processed. You will receive an email shortly." The Excel holds the same rows as the screen in H2 | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Group company sees its children and itself | Changes made in child firm 1 and child firm 2; the group admin renames the group (Settings) | 1. Group admin → **Audit Trail** | Changes from both child firms and the group's rename listed | | |
| ☐ | E2 | The firm's own settings changes, made by support | Support S, signed in for firm A, changes a firm setting (Settings page) | 1. Admin A → **Audit Trail** | The settings change is listed, with Support S as the user | | |
| ☐ | E3 | History of a deleted record | An investor is added to firm A by an import (Bulk Upload), then Admin A deletes it | 1. Open the deleted-records list. 2. On that investor, click **Audit Trail** | Both the create (by the import) and the delete rows are listed | | |
| ☐ | E4 | Old history filled in after the deploy **(dev)** | Developer has run the post-deploy backfill (`EXECUTE=1 rake audits:backfill_entity_id`) | 1. Developer runs the backfill check (dry run) on staging. 2. Admin A opens **Audit Trail** and looks for changes from before the deploy | Old changes to A's records are listed. The dry run shows left-overs only for deleted KPIs, old ledger edits, an old removed model and CapHive's FAQ entries | | |
| ☐ | E7 | History of a model no longer in the app **(dev)** | On staging after the backfill, a developer finds a firm with an old `Holding` or `FundingRound` audit row | 1. That firm's admin → **Audit Trail**, page to the row. 2. Press **Download** | The row shows (record as `#id`), the page has no error, and the emailed Excel has the row | | |
| ☐ | E8 | An advisor's old profile change stays hidden **(dev)** | On staging after the backfill, a developer finds an advisor user with old profile changes | 1. The admin of the firm the advisor is in now → **Audit Trail** | The advisor's old profile changes are not listed; the dry run counts them under `User` | | |
| ☐ | H5 | Download from one record's trail | Admin A has changed a commitment and a fund | 1. Open the commitment's **Audit Trail** (from Deleted records, or the ledger journal link). 2. Press **Download** | The emailed Excel holds only the commitment's changes | | |
| ☐ | E5 | CapHive's own FAQ changes stay hidden | A super user edits a FAQ entry | 1. Admin A → **Audit Trail** | The FAQ change is not listed | | |
| ☐ | E6 | A change that can't be traced stays hidden **(dev)** | Developer prepares an old change of a deleted record with no owner | 1. Admin A → **Audit Trail** | That change is not listed; the developer's dry run counts it | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message shown, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Advisor's other-firm change hidden from the admin | B1's setup | 1. Admin A → **Audit Trail** | Asha's B change not listed | | |
| ☐ | X2 | Advisor's own other-firm change hidden from themself | B1's setup; Asha is not an admin in A | 1. Asha (in firm A) → **Audit Trail** | Her B change not listed | | |
| ☐ | X3 | Typed URL for another firm's record | Note B's commitment id (ask Admin B) | 1. As Admin A, type `/audits?auditable_type=CapitalCommitment&auditable_id=<B's id>` in the address bar | Empty list, no B data | | |
| ☐ | X4 | Download with another firm's record id | Same id | 1. As Admin A, open the X3 URL. 2. Press **Download** | Emailed Excel has no rows from firm B | | |
| ☐ | X5 | Support sees only mapped firms | Support S mapped to A only | 1. Support S → Admin → **Audits** | Rows of firm A listed; none of firm B | | |
| ☐ | X6 | Support can't open an unmapped firm's audit | A super user gives you the id of one of B's audit rows | 1. Support S types `/admin/audited/audits/<id>` | "Access Denied", back on the home page | | |

---

## Regression

| ☐ | ID | What still has to work | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | R1 | Audit panel on a record's own page | Admin A opens A's fund page and scrolls to its audit panel | Same changes listed as before the fix | | |
| ☐ | R2 | Deal step timeline | Open a deal investor's details | "Step Movements Timeline" still shows the step changes | | |
| ☐ | R3 | Ledger journal audit link | Open a fund ledger journal → **Audit trail** | The journal's changes are listed | | |
| ☐ | R4 | Capital call and distribution approval checks | Open a capital call's journey and a distribution's journey | Approval checks show as before (they read change history) | | |
| ☐ | R5 | KYC journey checks | Open a KYC with a submission-status change | Its journey check still shows the change | | |
| ☐ | R6 | Super user's admin audit list | Super user → Admin → **Audits** | Rows from every firm are listed, as before | | |
| ☐ | R7 | Other admin lists for support | Support S → Admin → Reports and Quick Links | Same as before the fix | | |
| ☐ | R8 | Changes still recorded | Edit a commitment, a KYC and a document in firm A | Each edit appears in A's **Audit Trail** straight away | | |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Dates on the Audit Trail screen | Locale format (e.g. `19/08/2026` for en) | | |
| ☐ | C2 | Dates in the Excel download email | `Aug 19, 2026`, whatever the locale | | |
| ☐ | C3 | Narrow / mobile width | N/A: no layout change; the screen is unchanged | | |
| ☐ | C4 | Tenant isolation | Covered by B1, X1–X6: another firm's user can't see or reach these changes, even with a direct URL | | |
| ☐ | C5 | Screens the fix touched | Audit Trail list, one-record view, download and Admin → Audits still do everything they did | | |
| ☐ | C6 | Screens look like CapHive | N/A: no visual change | | |
| ☐ | C7 | Speed | **Audit Trail** opens as fast as before on the largest staging firm (first page under 3 s) | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | staging_in | | | |
