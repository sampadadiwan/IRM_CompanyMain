# Favorites: report pages, editing, and favorites for everyone — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Saved reports open a filtered list, e.g. Commitments where Fund = "Horizon Growth Fund II" and Committed > ₹1 Cr.
  These lists have no heart button, so a report can't be added to Favorites.
- Favorites can be added and deleted, but not renamed. Every list favorite is titled after the screen
  ("Capital commitments"), so five of them look the same.
- Each person keeps their own favorites. An admin can't put "the reports everyone should use" in every employee's
  Favorites menu.
- Long filtered links can be too long to save as a favorite at all.

## What Changes

- **Heart on every filtered list:** the Filter bar gets the same heart button the page header has.
- **Report favorites follow the report:** a favorite made from an unchanged report opens the report as it is now, so
  later edits to the report carry through.
- **Edit a favorite:** rename it from Favorites › View All.
- **Filled heart:** the heart shows when the page is already a favorite; clicking it removes your favorite.
- **Pinned for everyone:** a company admin can pin a favorite for every employee of the firm. Everyone sees it; only
  admins can rename or remove it.
- **Favorites belong to a firm:** you see the favorites made in the firm you're signed in to.
- No breaking changes for everyday use. Existing favorites stay, attached to their creator's firm.

### Key concepts

```mermaid
flowchart LR
    U["My favorite<br/>only I see it"] -- "admin pins" --> E["Pinned for everyone<br/>all employees see it"]
    R["Saved report"] -- "favorite of an<br/>unchanged report" --> F["Follows the report"]
    L["Any page / filtered list"] -- "favorite" --> S["Saved link"]
    F --> U
    S --> U
```

| Concept | What it means for you | Example |
|---|---|---|
| Favorite | A shortcut in the top bar's Favorites menu | "Big tickets — Fund II" |
| My favorite | Only you see it | Meera's "My follow-ups" |
| Pinned for everyone | Every employee of the firm sees it; only admins change it | "Unverified KYCs" for all of Horizon Capital |
| Report favorite | Opens a saved report as it is today | Favorite of the report "Big tickets — Fund II" |
| Saved link | Opens exactly the page and filters you saved | Commitments filtered by hand to Farah Ali |

**Pinned for everyone**
- **What:** a favorite every employee of the firm sees in their Favorites menu.
- **Why:** admins want the team to use the same reports and lists.
- **Does NOT cover:** investors, advisors or other firms; they never see it.
- **Example:** Meera pins "Unverified KYCs". Sam sees it in his menu and can open it, but has no Edit or Delete for it.

**Report favorite**
- **What:** a favorite made from a report whose filters you haven't changed.
- **Why:** when someone fixes a report's filters, every favorite of it picks up the fix.
- **Does NOT cover:** a report you changed the filters on before favoriting. That is saved as the page you see.
- **Example:** "Big tickets — Fund II" changes from Committed > ₹1 Cr to > ₹2 Cr. The favorite opens the new filter.

### Flow Diagram

Favoriting a report, before:

```mermaid
flowchart LR
    A["Open a report"] --> B["Filtered list<br/>no heart"] --> C["Copy the link<br/>into a bookmark"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

After:

```mermaid
flowchart LR
    A["Open a report"] --> B["Filtered list<br/>with heart"] --> D{"Filters changed?"}
    D -- "no" --> E["Report favorite<br/>follows the report"]
    D -- "yes" --> F["Saved link<br/>exact filters"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,E,F new
```

Sharing a favorite, after (new):

```mermaid
flowchart LR
    A["Admin: Favorites<br/>View All"] --> B["Edit"] --> C["Tick 'Pin for everyone'"] --> D["Every employee<br/>sees it"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Company admin, Horizon Capital | Favorites a report, renames it, pins it for everyone |
| Sam | Employee, Horizon Capital | Sees the pinned favorite and keeps his own |
| Farah | Investor | Sees none of Horizon Capital's favorites |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Report 'Big tickets — Fund II'<br/>Reports page"]
    end
    subgraph PA["Part A — once"]
        A1["A1 Open the report"] --> A2["A2 Click the heart<br/>in the Filter bar"] --> A3["A3 Favorites › View All › Edit"]
        A3 --> A4["A4 Rename, tick<br/>'Pin for everyone'"]
    end
    subgraph PB["Part B — every time"]
        B1["B1 Sam opens Favorites"] --> B2["B2 Clicks the pinned favorite"] --> B3{"B3 Report still there?"}
        B3 -- "yes" --> B4["B4 Report opens<br/>with today's filters"]
        B3 -- "no" --> B5["B5 Favorite gone<br/>with the report"]
    end
    subgraph PC["Part C — later"]
        C1["C1 Meera edits the report filters"] --> B2
    end
    P0 --> A1
    A4 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4 once
    class B1,B2,B3,B4,B5 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A saved report | It is what gets favorited | Filter bar › Save Report |
| Company admin role | Only admins pin for everyone | Users › roles |

### Part A — once

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Reports › "Big tickets — Fund II" | Open | Shows the filtered Commitments list | Filter bar with the heart |
| A2 | Meera | Filter bar › ♡ | Click | Saves a report favorite titled after the report | "Favorited!"; heart filled |
| A3 | Meera | Favorites › View All › Edit | Open | Shows the edit form | Title, "Pin for everyone in Horizon Capital" |
| A4 | Meera | Edit form › Save | Rename to "Big tickets", tick the pin | Saves; the favorite moves to everyone's menu | "Favorite updated." |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Sam | Top bar › Favorites | Open | Lists pinned favorites, then his own | "Pinned for everyone: Big tickets" |
| B2 | Sam | Favorites › Big tickets | Click | Opens the report as it is now | The filtered Commitments list |
| B3 | Sam | Favorites › View All | Open | Shows all his favorites | "Big tickets" has no Edit or Delete for Sam |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Reports › Edit | Change Committed > ₹1 Cr to > ₹2 Cr | Report saved | — |
| C2 | Sam | Favorites › Big tickets | Click | Opens the edited report | Only commitments over ₹2 Cr |
| C3 | Meera | Reports › Delete | Delete the report | Its favorites are removed | "Big tickets" no longer in anyone's menu |

### What you see

```
 Commitments                                          [Filter bar]
 Fund = Horizon Growth Fund II   Committed > 1,00,00,000   [+] [db] [♥] [search]
                                                                ^ filled: already a favorite

 Favorites v
 +---------------------------------------------+
 | Pinned for everyone                          |
 |   [*] Big tickets                            |
 |   [*] Unverified KYCs                        |
 | Mine                                         |
 |   [*] Horizon Growth Fund II Dashboard       |
 |                                 [View All]   |
 +---------------------------------------------+

 Favorites › View All (Sam)
 | Title                 | Shown to        | By    | Created     | Actions        |
 | Big tickets           | Everyone        | Meera | 28 Nov 2026 |                |
 | Fund II Dashboard     | Only me         | Sam   | 02 Oct 2026 | Edit  Delete   |
```

### What goes wrong

- Sam changes the report's filters (adds Investor = Farah Ali), then clicks the heart.
- That's a saved link, not a report favorite. When Meera later edits the report, Sam's favorite keeps his filters.
- Fix: to follow the report, open it from Reports and favorite it without changing the filters.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Favorite a report | Anyone | Once per report |
| 2 | Pin for everyone | Company admin | Once per favorite |
| 3 | Open from Favorites | Anyone | Every time |

---

## User Stories

### US-1: Favorite a report

**As an** employee, **I want** a heart on report pages, **so that** I can reach a report in one click.

**Acceptance criteria:**
- Every page with the Filter bar shows the heart in the Filter's header; the page header shows it on other pages.
- Clicking it shows "Favorited!"; clicking it on a page already in my favorites removes it: "Removed from favorites."
- The favorite's title is the report's name.

### US-2: Report favorites follow the report

**As an** employee, **I want** my report favorite to show the report as it is now, **so that** fixes reach me.

**Acceptance criteria:**
- Favorite of an unchanged report opens the report's current filters.
- Favorite made after changing filters opens the filters I saw.
- Deleting the report removes its favorites.

### US-3: Rename a favorite

**As an** employee, **I want** to rename my favorites, **so that** I can tell them apart.

**Acceptance criteria:**
- Favorites › View All has Edit on my own favorites; saving shows "Favorite updated."
- A blank title is refused: "Title can't be blank".

### US-4: Pin for everyone

**As a** company admin, **I want** to pin favorites for every employee, **so that** the team uses the same reports.

**Acceptance criteria:**
- The edit form shows "Pin for everyone in <firm>" to company admins only.
- Pinned favorites appear in every employee's Favorites menu under "Pinned for everyone".
- Employees can open them but have no Edit or Delete; a direct request is refused.
- Investors and other firms never see them.

---

## UI Behavior

### Filter bar

```
┌──────────────────────────────────────────────────────────────┐
│ Filter                          [1 filter applied] [♡] [▾]   │
│ [condition rows…]                           [+] [db] [search]│
└──────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The heart sits in the Filter's header, beside the collapse button, so it shows even when the Filter is collapsed.
  The page header leaves its heart out on these pages, so a page never shows two.
- ♡ = not a favorite: click adds. ♥ = in my favorites: click removes. ♥ with tooltip "Pinned for everyone" = only a
  pinned one exists: click does nothing for employees; admins manage it from View All.

### Favorites › View All

- Columns: Title, Shown to ("Only me" / "Everyone"), By, Created, Actions.
- Edit and Delete appear only where I may change the row.

### Edit favorite

```
┌─────────────────────────────────────────────┐
│  Edit favorite                              │
│  Title  [Big tickets                      ] │
│  [x] Pin for everyone in Horizon Capital ⓘ  │  (company admins, own favorites)
│                                 [Save]      │
└─────────────────────────────────────────────┘
```

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Reordering favorites | Later |
| Favorites for investors' portal users shared by a firm | Not planned |
| Hiding a pinned favorite from one employee's menu | Later |
| Changing a favorite's link by hand | Not planned (delete and re-favorite) |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Title | Required | Report name, or the page's title |
| Link | Must be a page inside CapHive (starts with "/") | The page you are on |
| Pin for everyone | Company admins only | Off |
| Duplicate | One favorite per page per person; one pinned favorite per page per firm | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Add a favorite | "Favorited!" |
| Add one that exists | "Already in favorites." |
| Remove | "Removed from favorites." |
| Rename | "Favorite updated." |
| Blank title | "Title can't be blank" |
| Report of a favorite deleted | Favorite disappears from every menu |
| Report no longer visible to me (different role) | "This report is no longer available." |
| Employee edits a pinned favorite by direct link | Access refused, as for any page they can't edit |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Report favorite or saved link? | Follows the report when filters are unchanged; saved link otherwise |
| 2 | How is "for everyone" stored? | The favorite records its firm and a level (mine / everyone) |
| 3 | Who pins? | Company admins |
| 4 | Which favorites do I see? | Mine in this firm, plus pinned ones in this firm |
| 5 | Report deleted | Its favorites are deleted |
| 6 | Unused old fields on favorites | Removed |

---

## Capabilities

### New Capabilities

- `ui/favorites`: favoriting pages and reports, editing favorites, and favorites pinned for the whole firm.

### Modified Capabilities

None. Favorites has no spec yet.

---

## Impact

- Top bar Favorites menu, Favorites › View All, a new Edit favorite page.
- The Filter bar on every filtered list (about 55 screens) and the page-header heart.
- Saved reports: deleting one removes its favorites.

---

## Benefits

1. Reports are one click away from the top bar.
2. Favorites have meaningful names.
3. Admins give the whole team the same shortcuts without asking each person.
4. Fixing a report fixes everyone's favorite of it.

---

## FAQ

| Question | Answer |
|---|---|
| Do my existing favorites stay? | Yes. They are kept and attached to the firm you belonged to when you made them |
| I switch between firms (support). Where did my favorites go? | Each firm shows the favorites made in it; switch back to see the others |
| Can an employee remove a pinned favorite from their menu? | Not in this release |
| Do investors see pinned favorites? | No. Only employees of the firm |
| Does anything get emailed? | No |

---

## Design Principle for the Next Phase

- One heart partial for the page header and the Filter bar.
- Visibility and edit rules in the favorites policy only; the menu, list and buttons ask it.
- Risky spots: long links need a different uniqueness check, and pinned favorites must refresh everyone's cached
  top bar. The design must solve both simply.
