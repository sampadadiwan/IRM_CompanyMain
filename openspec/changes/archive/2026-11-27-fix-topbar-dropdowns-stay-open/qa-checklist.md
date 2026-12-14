# Topbar dropdowns stay open and overlap — Manual QA Checklist

> **Audience:** Testers running the fix by hand on a deployed build. No code knowledge needed.
> **Companion document:** [Report](report.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the report's Verification table (H/E/X), so a
> failure maps straight to the automated scenario that should have caught it.

**ID legend:** **B** = the original bug, reproduced · **H** = Happy path · **E** = Edge case ·
**X** = Error case · **R** = Regression (from Blast Radius) · **C** = Cross-cutting check ·
**(dev)** = needs a developer or a config change

**The four topbar icons**, top right, left to right: **Notifications** (bell), **Help** (question mark), **Company** (house), **Profile** (person).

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
| Environment | Staging (IN), desktop browser at full width (Chrome) |
| Accounts | One fund employee (company admin); one investor user for R3 |
| Seed data | A document you can open whose page shows **Send Document**; an approval with at least one response (for **Preview Notifications**) |
| Background work | None |
| Developer-assisted rows | X1, X2 (dev) — automated checks; ask the developer for the green run |

---

## The Original Bug

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | B1 | Opening Company closes Profile | 1. Log in. 2. Click **Profile**. 3. Click **Company** | Only the Company menu is open; Profile menu has gone. No two menus overlap | | |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Next menu closes the previous | Logged in | 1. Click **Profile**. 2. Click **Company** | Company open, Profile closed | | |
| ☐ | H2 | Clicking the page closes the menu | Logged in | 1. Click **Help**. 2. Click an empty part of the page | Help menu closes | | |
| ☐ | H3 | Icon names still show on hover | Logged in, no menu open | 1. Rest the mouse on each of the four icons in turn, including the edge of the round button, not just the centre | A small label appears below each: "Notifications", "Help", "Company menu", "Profile menu" | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Cycle through all four | Logged in | 1. Click **Notifications**, then **Help**, then **Company**, then **Profile** | After each click only the menu just clicked is open | | |
| ☐ | E2 | No label covers an open menu | Logged in | 1. Click **Profile**. 2. Move the mouse away, then back onto the Profile icon | No label appears over the open menu; the menu stays open | | |
| ☐ | E3 | Send Document menu closes | Document page open | 1. Click **Send Document**. 2. Click an empty part of the page. 3. Hover **Send Document** | Menu closes at step 2; hover label "Email this document to the people who can see it…" appears at step 3 | | |
| ☐ | E4 | Preview Notifications menu closes | Approval response page open | 1. Click **Preview Notifications**. 2. Click an empty part of the page. 3. Hover the button | Menu closes at step 2; hover label "See the emails this investor receives…" appears at step 3 | | |
| ☐ | E5 | Same icon opens and closes | Logged in | 1. Click **Company**. 2. Click **Company** again | Opens, then closes | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message shown, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | (dev) No screen repeats the mistake | — | Developer shares the green run of the "no dropdown button carries a hover label" check | Check green | | |
| ☐ | X2 | (dev) A future mistake can't break menus | — | Developer shares the green run of the runtime safety-net scenario | Check green | | |

---

## Regression

| ☐ | ID | What still has to work | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | R1 | Log out from the Profile menu | 1. Click **Profile**. 2. Click **Log Out** | Logged out | | |
| ☐ | R2 | Menu contents still work | 1. In each of the four menus, click one link (e.g. Profile → My Profile, Company → company settings, Help → FAQs, Notifications → a notification) | Each opens the right page | | |
| ☐ | R3 | Investor sees the topbar fine | 1. Log in as the investor. 2. Repeat B1 and H2 | Same results as for the employee | | |
| ☐ | R4 | Other hover labels unaffected | 1. On a fund page and a capital remittance page, hover a few buttons that showed labels before | Labels still appear and disappear when you click | | |
| ☐ | R5 | Admin screens topbar | 1. Open an admin page (staff account). 2. Click **Profile**, then **Company** | Menus open and close as before this release | | |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Dates on any screen the fix touched | N/A — no dates changed | | |
| ☐ | C2 | Dates in any email the fix touched | N/A — no emails changed | | |
| ☐ | C3 | Narrow / mobile width | Shrink the window below tablet width, open the **⋯** menu, then repeat B1: one menu at a time, no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | N/A — no data or access changes; menus show only the signed-in user's own company | | |
| ☐ | C5 | Screens the fix touched | Topbar, document page and approval response page do everything they did before | | |
| ☐ | C6 | Screens the fix touched still look like CapHive | Icons in the same place and size; round hover highlight unchanged; labels look like other labels | | |
| ☐ | C7 | Speed | N/A — no lists or queries changed | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
