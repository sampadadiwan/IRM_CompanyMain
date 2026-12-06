# Quick Capture — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match design.md's worked examples (H/E/X) and UI journeys (J).

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging_in (52.66.163.132) |
| Accounts | Meera — employee, can edit fund "Alpha AIF I", view-only on "Beta Fund", no access to "Delta"; Arjun — employee, same firm; a company admin; Priya — investor login |
| Second entity | A user in another firm owning fund "Gamma" |
| Seed data | Funds Alpha AIF I, Beta Fund, Delta (same firm); capital call "Q3 2026 Drawdown" on Alpha AIF I; investor "Kotak Mahindra Trustee"; Alpha AIF I with 2 open tasks and 1 note |
| Background work | None — emails are sent automatically within a minute |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Task with T | Meera on Alpha AIF I | 1. Click empty page area 2. Press `T` 3. Type "Chase Kotak for signed side letter" 4. Click Tomorrow 5. Assign Arjun 6. Ctrl+Enter | Popup closes; "Task added to Alpha AIF I · View"; page did not reload; task due tomorrow assigned to Arjun | | |
| ☐ | H2 | Note with N | Meera on Alpha AIF I | 1. `N` 2. Type "LPAC wants the Q3 valuation memo before the meeting" 3. Ctrl+Enter | "Note added to Alpha AIF I · View" | | |
| ☐ | H3 | Event with E | Meera on Alpha AIF I | 1. `E` 2. Title "LPAC call", a date next week, 15:00, 60 min 3. Ctrl+Enter | Popup showed "ends 16:00"; event appears 15:00–16:00 on the fund's calendar | | |
| ☐ | H4 | Capital call page links the call | Meera on "Q3 2026 Drawdown" | `T` | Chip "Capital call · Q3 2026 Drawdown" | | |
| ☐ | H5 | Switch to the fund | As H4 | 1. Click change 2. Pick "Fund · Alpha AIF I" 3. Type text, Ctrl+Enter | Task is on Alpha AIF I (check fund's View tasks) | | |
| ☐ | H6 | Text carries across tabs | Popup open on Task | 1. Type "Call Meera re LPAC" 2. Click Note | Note box shows "Call Meera re LPAC" | | |
| ☐ | H7 | Next week chip | Popup on Task | Click Next week | Date shown is next Monday | | |
| ☐ | H8 | More options | Popup with text, Tomorrow, Arjun | Click More options | Full task form with the same text, date, assignee, and Alpha AIF I | | |
| ☐ | H9 | Quick menu on a fund | Alpha AIF I | Click `+` | Add task T, Add note N, Add event E, Quick view Q; a number on `+` when something is due in 30 days | | |
| ☐ | H10 | Personal task | Popup on Alpha AIF I | 1. Click ✕ on chip 2. Type, save | "Task added · View"; task on Meera's own list, not on the fund | | |
| ☐ | H11 | Add note from menu | Alpha AIF I | `+` › Add note | Popup on Note tab | | |
| ☐ | H12 | Fund notes in Quick view | A note added on Alpha AIF I | 1. `+` › Quick view 2. Notes › See all (1) | Sidebar lists the note; the notes list for the fund shows it | | |
| ☐ | H13 | Palette | Alpha AIF I | Ctrl+K, type "add task", Enter | Popup on Task tab | | |
| ☐ | H14 | Popup speed | Capital call page | Press `T` | Popup appears in under ~1 s | | |
| ☐ | H15 | Quick view speed | Alpha AIF I | `+` › Quick view | Sidebar appears in under ~1 s | | |
| ☐ | H16 | Shortcuts help | Any page | Press `?` | Lists T add task, N add note, E add event, Ctrl+Enter save | | |
| ☐ | H17 | Note More options | Popup on Note tab with text | More options, then Save | Full note form shows "Linked to: Fund · Alpha AIF I" read-only; the note is saved on the fund | | |
| ☐ | H18 | Quick view tasks | Fund with 7 open tasks due on different days, 1 done | Open Quick view | 5 tasks, soonest due first; "7 open"; "See all (7)"; done task not shown | | |
| ☐ | H19 | Quick view events | Fund with one past and 6 future events | Open Quick view | Next 5 events, soonest first; "6 upcoming"; past event not shown | | |
| ☐ | H20 | Note tags dropdown | A note on the fund tagged "LPAC, Valuation" | 1. `N` 2. type 3. Tags ▾ › LPAC 4. Ctrl+Enter | Tags box reads "LPAC"; note saved with tag LPAC | | |
| ☐ | H21 | Quick view refreshes | Quick view open, no tasks | Tasks › + Add, type, Ctrl+Enter | The new task appears in the open sidebar | | |
| ☐ | H22 | Fund deadlines in Quick view | A capital call due within 30 days | Open Quick view | "Fund deadlines - next 30 days" lists "Capital call due: …" | | |
| ☐ | H23 | Q key | Alpha AIF I | Press `q`, then `q` again | Quick view opens, then closes | | |
| ☐ | H24 | Task on an approval | An approval you can open | On the approval's page press `T`, type, save | Linked to shows the approval's title; the task is on the approval | | |
| ☐ | H25 | Task on a valuation | A valuation on a fund | On the valuation's page press `T`, type, save | Linked to shows the valuation; the task is on it | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Typing a "t" in a box | Any page | Click the search box, type `t` | "t" typed; no popup | | |
| ☐ | E2 | Popup already open | Any confirm popup open | Press `T` | Nothing | | |
| ☐ | E3 | `g` then `t` | Any page | Press `g`, then `t` | Goes to the Tasks list; no popup | | |
| ☐ | E4 | Rich-text editor | Full task form open | Click the details editor, type `n` | Letter typed | | |
| ☐ | E5 | Ctrl+T | Any page | Ctrl+T | Browser opens a new tab; no popup in the app | | |
| ☐ | E6 | List page | Investors list | `T`; then open `+` | Linked to "Just for me"; menu has only the Add entries | | |
| ☐ | E7 | Page with no attachable record | A fund formula page | `T`, click change | Chip "Just for me"; change offers "Fund · Alpha AIF I" | | |
| ☐ | E8 | Edit page | Edit Alpha AIF I | `T` | Chip "Fund · Alpha AIF I" | | |
| ☐ | E9 | Name with HTML | Investor named `<b>Kotak</b>` | Open it, `T` | Chip shows `<b>Kotak</b>` as text | | |
| ☐ | E10 | Long text to event | Task text 140 characters | Click Event | Title holds the first 100 characters | | |
| ☐ | E11 | Esc discards | Text typed | Esc, then `T` | Empty popup; nothing saved | | |
| ☐ | E12 | Double save | Valid task | Press Ctrl+Enter twice quickly | Exactly one task saved | | |
| ☐ | E13 | Investor login | Priya | Press `T`; look for `+` | Nothing opens; no `+` | | |
| ☐ | E14 | Other firm's fund in the change list | Developer edits popup URL to add Gamma | Open change | Gamma not offered | | Needs a developer |
| ☐ | E15 | Investor notes list | Kotak investor | Open its notes | Works as before | | |
| ☐ | E16 | Today chip | Popup | Click Today, save | Due today; not shown as delayed | | |
| ☐ | E17 | Empty Quick view | Fund with no tasks, notes or events | Open Quick view | "No open tasks. Press T to add one.", "No notes yet. Press N to add one.", "Nothing coming up. Press E to add an event." | | |
| ☐ | E18 | Esc closes Quick view | Quick view open | Click the page, press Esc | Sidebar closes (with a popup open over it, Esc closes the popup first) | | |
| ☐ | E19 | Q on a list page | Funds list | Press `q` | Nothing opens | | |
| ☐ | E20 | Individual KYC | An Individual-type KYC | On its page press `T`, save; open Quick view | Task listed in the KYC's Quick view and its Tasks list | | |
| ☐ | E21 | Keys with Quick view open | Quick view open | Press `n`, type, Ctrl+Enter | The note appears in the open sidebar | | |
| ☐ | E22 | Task on my company | Your company's page | Press `T`, type, Ctrl+Enter | "Task added to <your company>"; the task is on the company | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | View-only fund | Meera on Beta Fund | `T`, type, save | Popup stays: "You can view Beta Fund but can't add tasks to it. Pick Just for me in the Linked to menu to save it for yourself."; nothing saved | | |
| ☐ | X2 | Other firm by direct request | Developer helps | Send a quick task for Gamma as Meera | Refused; nothing saved | | Needs a developer |
| ☐ | X3 | Unknown record type | Developer edits popup URL to an unlisted type | Open | Chip "Just for me" | | Needs a developer |
| ☐ | X4 | Empty text | Popup on Task | Ctrl+Enter with empty box | "Please type the task."; popup stays | | |
| ☐ | X5 | Note on a fund with no access | Developer helps | Send a quick note for Delta as Meera | Refused | | Needs a developer |
| ☐ | X6 | Event on other firm's fund | Developer helps | Send a quick event for Gamma | Not found; nothing saved | | Needs a developer |
| ☐ | X7 | Investor opens popup link | Priya | Paste `/quick_capture/new` | Access denied | | |
| ☐ | X8 | End before start | Event tab | Set end before start | "End before start" message; popup stays | | |
| ☐ | X9 | Another firm's record in Quick view | Developer helps | Open the Quick view address for another firm's fund | "This record can't be shown here."; its name not shown | | Needs a developer |
| ☐ | X10 | Another firm's company | Developer helps | Open the popup address for another firm's company | Linked to "Just for me" | | Needs a developer |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Capital call "Q3 2026 Drawdown" | Click `+` (①) | Menu with Add task / note / event and keys (②), View tasks (③) | | |
| ☐ | J1.2 | Same | Click Add task | Popup on Task tab, chip "Capital call · Q3 2026 Drawdown" | | |
| ☐ | J1.3 | Same | `+` › View tasks | Task list filtered to the capital call | | |

---

## Role Sweep

✓ = allowed and works, ✗ = correctly blocked, ! = wrong.

| ID | Screen / action | Company admin | Employee (edit on fund) | Employee (view-only) | Investor | Other-firm user |
|---|---|---|---|---|---|---|
| R1 | See `+` / press T | ✓ | ✓ | ✓ | ✗ | ✓ (own pages only) |
| R2 | Add task to fund | ✓ | ✓ | ✗ (message X1) | ✗ | ✗ |
| R3 | Add note to fund | ✓ | ✓ | ✓ | ✗ | ✗ |
| R4 | Add event to fund | ✓ | ✓ | ✓ | ✗ | ✗ |
| R5 | View notes for fund | ✓ | ✓ | ✓ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Arjun's task email (H1) | Arrives; due date shown like `Dec 05, 2026` | | |
| ☐ | C2 | Dates in popup | Locale format (`05/12/2026` for en) | | |
| ☐ | C3 | Phone width | Popup fits; no horizontal scroll; Add button reachable | | |
| ☐ | C4 | Tenant isolation | Other-firm user cannot see or add to Alpha AIF I, even by link | | |
| ☐ | C5 | Regression | Full task / note / event forms; calendar button's old "Coming up" now in `+`; Investor notes | | |
| ☐ | C6 | Empty states | Fund with no tasks shows "View tasks (0 open)" | | |
| ☐ | C7 | Looks like CapHive | Popup matches the existing "Add an event" popup | | |
| ☐ | C8 | Direct link without the role | Investor refused at `/quick_capture/new` (X7) | | |
| ☐ | C9 | Support signed in as a client | Can add items; nothing privileged involved | | |
| ☐ | C10 | Maker–checker | N/A — no money | | |
| ☐ | C11 | Names with HTML | E9 | | |
| ☐ | C12 | Security events | N/A — none raised | | |
| ☐ | C13 | No full page reloads | Saving keeps scroll position | | |
| ☐ | C14 | Explains itself | `+` tooltip lists keys; popup title ⓘ lists keys | | |
| ☐ | C15 | Speed on large entity | Popup and menu open in under ~2 s on the largest firm | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
