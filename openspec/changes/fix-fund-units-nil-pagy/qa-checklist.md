# Fund Units list on a wildcard request — Manual QA Checklist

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
| Environment | Staging (`staging_in`) |
| Accounts | **A:** company admin of a fund firm · **B:** an LP (investor role) of a fund with no units yet · **C:** a company admin of a different firm |
| Seed data | A fund with **at least 30 fund units** (so there are two pages at 25 per page). Ask a developer to import them if needed **(dev)**. Keep a second, throwaway fund with 30 units for the bulk Delete rows, since those rows delete data |
| Background work | Bulk Delete runs as a background job; wait for the "Bulk action" notification, then reload |
| Developer-assisted rows | **X2** (throwaway fund with 30 units), **X3** (needs an API token and curl) |

**How to send a "wildcard" request by hand:** sign in, open the browser console (F12, Console) and run
`fetch('/fund_units?fund_id=<FUND ID>').then(r => r.status)`. A plain `fetch()` sends `Accept: */*`.
Before the fix this printed `500`.

---

## The Original Bug

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | B1 | A script-style request no longer fails | 1. Sign in as **A**. 2. Open any page on the site. 3. In the console run `fetch('/fund_units?fund_id=<FUND ID>').then(r => r.status)` | Prints `200` (before the fix: `500`) | | |
| ☐ | B2 | `all=true` on the list page no longer fails | 1. As **A**, open `/fund_units?fund_id=<FUND ID>&all=true` in the address bar | The Fund Units page opens with 25 rows and a pager ("Showing 1-25 of 30"). No error page | | |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H9 | A wildcard request returns the first page | Fund with 30 units | 1. As **A**, run `fetch('/fund_units?fund_id=<FUND ID>').then(r => r.text()).then(t => (t.match(/id="fund_unit_/g) \|\| []).length)` | Prints `25` | | |
| ☐ | H10 | The JSON list is still complete | Fund with 30 units | 1. As **A**, run `fetch('/fund_units.json?fund_id=<FUND ID>').then(r => r.json()).then(j => j.length)` | Prints `30` (not 25) | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E10 | `all=true` shows a page, not everything | Fund with 30 units | 1. As **A**, open `/fund_units?fund_id=<FUND ID>&all=true`. 2. Click page **2** | Page 1 has 25 rows; page 2 has 5 rows; the pager reads "Showing 26-30 of 30" | | |
| ☐ | E11 | An LP with no units sees the empty message on a wildcard request | Account **B**, whose fund has no units | 1. As **B**, run `fetch('/fund_units?fund_id=<FUND ID>').then(r => r.text()).then(t => t.includes('No units have been allotted to your folios yet.'))` | Prints `true` | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message shown, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X2 | **(dev)** Bulk Delete from the button still deletes every match | Throwaway fund with 30 units; account **A** | 1. Open the throwaway fund's Fund Units page. 2. Search or filter so the pager reads 30 results (the Bulk Actions menu only shows with a filter). 3. Bulk Actions, then Delete, then confirm. 4. Wait for the notification and reload | **All 30** units are gone, not just the first 25 | | |
| ☐ | X3 | **(dev)** Bulk Delete by script with a wildcard Accept is not cut to 25 | Throwaway fund with 30 units; an API token for **A** | 1. A developer posts `curl -X POST -H "Authorization: Bearer <token>" -H "Accept: */*" "https://<staging>/fund_units/bulk_actions?fund_id=<ID>&bulk_action=Delete"` (no `all`). 2. Reload the list | **All 30** units are gone (same as before the fix; it must not turn into 25) | | |

---

## Regression

| ☐ | ID | What still has to work | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | R1 | Normal list paging | As **A**, open Fund Units for the 30-unit fund, click page **2** | Shows 5 rows, "Showing 26-30 of 30", filter and search still apply | | |
| ☐ | R2 | The download still has every unit | Click **Download** on the 30-unit fund's list | The xlsx has 30 unit rows (not 25) | | |
| ☐ | R3 | Embedded lists still page in place | Open an investor page, then its Commitments dropdown, then Fund Units; click page **2** | The rows change inside the section, the page does not reload | | |
| ☐ | R4 | Import upload page still shows its units | Open an import upload that created fund units | The Fund Units section lists 25 rows with a pager | | |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Dates on any screen the fix touched | Locale format (e.g. `19/08/2026` for en) in the Issue Date column | | |
| ☐ | C2 | Dates in any email the fix touched | N/A — no email is sent or changed | N/A | |
| ☐ | C3 | Narrow / mobile width | Open the Fund Units page on a phone-width window: no horizontal scroll on the page itself; the table scrolls inside its box | | |
| ☐ | C4 | Tenant isolation | As **C** (a different firm), `fetch('/fund_units?fund_id=<FUND ID of A\'s fund>').then(r => r.text())` shows no units of A's fund | | |
| ☐ | C5 | Screens the fix touched | The Fund Units page does everything it did before: search, sort, filter, Download, Upload | | |
| ☐ | C6 | Look and feel | N/A — no markup changed | N/A | |
| ☐ | C7 | Speed | The 30-unit list opens as fast as before; the largest fund's list is not slower | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
