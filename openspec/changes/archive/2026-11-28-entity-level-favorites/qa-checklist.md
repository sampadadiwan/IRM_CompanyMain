# Favorites: report pages, editing, and favorites for everyone — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the defect
> link in Notes.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step ·
**R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging_in |
| Accounts | Horizon Capital: Meera and Priya (company admin), Sam (employee); Farah (investor login) |
| Second entity | Kai, employee of Acme Ventures |
| Seed data | Report "Big tickets — Fund II" (Commitments, committed above 1 Cr); an AI draft report of Meera's; a favorite Meera made before the release |
| Background work | None |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Heart on a report page | — | 1. Reports › Big tickets — Fund II 2. Click ♡ in the Filter header, beside the collapse button | "Favorited!"; Favorites menu lists "Big tickets — Fund II"; the heart shows filled after the page is reloaded | | |
| ☐ | H2 | Follows report edits | H1 | 1. Edit the report: committed above 2 Cr 2. Favorites › Big tickets — Fund II | Only commitments above 2 Cr | | |
| ☐ | H3 | Rename | H1 | 1. Favorites › View All › Edit 2. Title "Big tickets" › Save | "Favorite updated."; menu shows "Big tickets" | | |
| ☐ | H4 | Pin for everyone | H3 | 1. Meera: Edit › tick "Pin for everyone in Horizon Capital" › Save 2. Sam: reload any page › Favorites | Sam sees "Pinned for everyone" › "Big tickets" | | |
| ☐ | H5 | Filled heart removes | a fresh favorite of the report (not pinned) | 1. Open the report 2. Click ♥ | "Removed from favorites."; heart empty | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | One heart | — | 1. Open a fund page 2. Open KYCs with a filter | Exactly one heart on each: the fund page's in the header; the KYC list's in the Filter header beside the collapse button | | |
| ☐ | E2 | Duplicate | H1 | 1. Open the report in two tabs 2. Click ♡ in both | Second tab: "Already in favorites."; one favorite | | |
| ☐ | E3 | Long link | — | 1. Build a filter with 8+ conditions 2. ♡ 3. Open from Favorites | Saved; opens the same filtered list | | |
| ☐ | E4 | Changed filters | — | 1. Sam opens the report, adds Investor = Farah Ali, searches, ♡ 2. Edit the report 3. Sam opens his favorite | Sam's filters, not the edited report | | |
| ☐ | E5 | Page 2 | — | 1. Open the report, go to page 2, ♡ 2. Edit the report 3. Open favorite | Edited report | | |
| ☐ | E6 | Report deleted | H1 | 1. Delete the report 2. Open Favorites | Not listed | | |
| ☐ | E7 | Blank title | a favorite | 1. Edit › clear title › Save | "Title can't be blank"; old title kept | | |
| ☐ | E8 | Another admin deletes pin | H4 | 1. Priya: View All › Delete "Big tickets" › Proceed 2. Sam: reload | Gone from Sam's menu | | |
| ☐ | E9 | Same target pinned twice | H4; Priya favorites the same report | 1. Priya: Edit › tick pin › Save | "Already in favorites."; only one pinned | | |
| ☐ | E10 | AI draft | Meera favorites her AI draft report | 1. Edit › tick pin › Save | Stays "Only me" | | |
| ☐ | E11 | Switching firms | support user with favorites in Horizon | 1. Switch to Acme 2. Favorites | Horizon favorites not listed | | |
| ☐ | E12 | Existing favorites kept | favorite from before release | 1. Favorites › View All | Listed, "Only me" | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Report not visible | report favorite; switch your role so the report isn't saved for it | 1. Open the favorite | "This report is no longer available." on the favorites list | | |
| ☐ | X2 | Employee deletes pinned | H4 | 1. Ask a developer to send Sam's delete request for "Big tickets" | Refused; still pinned | | |
| ☐ | X3 | Employee sends pin | Sam's favorite | 1. Ask a developer to send Sam's update with the pin on | Stays "Only me" | | |
| ☐ | X4 | Investor / other firm | H4 | 1. Farah and Kai open Favorites 2. Paste the favorite's open link | Not listed; link refused | | |
| ☐ | X5 | Outside link | — | 1. Ask a developer to save a favorite with link "https://example.com/x" and "//example.com/x" | Not saved | | |
| ☐ | X6 | Someone else's favorite | Meera's personal favorite | 1. Sam pastes its open and edit links | Refused | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Filter header | Hover ♡ | Tooltip "Add to Favorites" | | |
| ☐ | J1.2 | Filter header on a favorite | Hover ♥ | Tooltip "Remove from favorites" | | |
| ☐ | J1.3 | Filter header on a pinned page (Sam) | Hover ♥ | Tooltip "Pinned for everyone"; click does nothing | | |
| ☐ | J2.1 | Top bar › Favorites | Open | "Pinned for everyone" then "Mine"; View All | | |
| ☐ | J3.1 | View All | Look at a pinned row as Sam | Shown to "Everyone"; no Edit/Delete | | |
| ☐ | J3.2 | Edit favorite (admin) | Hover ⓘ next to the pin | Tooltip explains everyone in the firm will see it | | |

---

## Role Sweep

| ID | Screen / action | Company admin (Meera) | Employee (Sam) | Investor (Farah) | Other-entity user (Kai) |
|---|---|---|---|---|---|
| R1 | Add / remove own favorite | ✓ | ✓ | ✓ | ✓ (own firm only) |
| R2 | Rename own favorite | ✓ | ✓ | ✓ | ✓ |
| R3 | Pin own favorite | ✓ | ✗ | ✗ | ✗ |
| R4 | See pinned favorites | ✓ | ✓ | ✗ | ✗ |
| R5 | Rename / delete a pinned favorite | ✓ | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails | N/A — none sent | | |
| ☐ | C2 | Dates | View All "Created" in the locale format | | |
| ☐ | C3 | Narrow width | Filter header heart stays beside the collapse button; menu readable | | |
| ☐ | C4 | Tenant isolation | Kai can't see or open Horizon favorites | | |
| ☐ | C5 | Regression | Page-header heart on fund and investor pages still adds; existing favorites open | | |
| ☐ | C6 | Empty states | View All with no favorites shows an empty table | | |
| ☐ | C7 | Looks like CapHive | Filter header heart matches the collapse button's size and outline style; Edit uses the standard form card | | |
| ☐ | C8 | Direct link without the role | X2, X3, X6 refused | | |
| ☐ | C11 | Names with HTML | A favorite titled `<b>Test</b>` shows the tags as text in the menu and View All | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
