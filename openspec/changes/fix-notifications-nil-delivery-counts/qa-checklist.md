# Notifications list 500s on a wildcard Accept header — Manual QA Checklist

<!-- STYLE: bullets and diagrams, not prose. -->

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
| Environment | Staging (an IN site, which runs MySQL like production). The Sent view cannot be checked in the automated tests, so it is checked here |
| Accounts | **A**: a fund-firm employee who has sent notifications (e.g. a KYC email) and also received some. **B**: an employee of a different firm. **C**: an investor-role user |
| Seed data | For account A: at least 3 received notifications (1 unread, 1 with an email sent) and at least 1 sent notification about an investor KYC. Ask a developer to create them if the account has none **(dev)** |
| How to send a "wildcard" request | Open any CapHive page signed in, open the browser's developer tools, go to Console, paste the line given in the row. The console prints the result code |
| Background work | None needed |
| Developer-assisted rows | Seed data only |

**What the console lines mean:** a normal page load tells the server "I want a web page". The console lines below tell it "I accept anything", which is how a script or an app's built-in fetch asks. Before the fix, the second kind got an error page.

---

## The Original Bug

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | B1 | The notifications list no longer fails when asked "accept anything" | 1. Sign in as **A**. 2. Open the Console. 3. Paste `fetch('/notifications?all=true', {headers: {Accept: '*/*'}}).then(r => console.log(r.status))` and press Enter | The console prints `200` (before the fix: `500`) | | |
| ☐ | B2 | The reported link works | 1. As **A**, open an investor KYC page. 2. Click the round bell button "Notifications sent for this record" in the top bar | The Sent Notifications list opens with six cards (Total, Unread, Email sent, Bounced, Skipped, WhatsApp) and a table; no error page | | |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | A normal page load still shows the cards | Account A with the seed data | 1. Open `/notifications?all=true` in the address bar | "Received Notifications — All"; six cards; the Total card equals the number of rows you can page through; the Unread card matches the unread rows | | |
| ☐ | H2 | An "accept anything" request gets the same page | Same | 1. Console: `fetch('/notifications?all=true', {headers: {Accept: '*/*'}}).then(r => r.text()).then(t => console.log(t.includes('Email sent'), t.includes('Bounced')))` | Prints `true true`: the page text contains the card labels | | |
| ☐ | H3 | The JSON list (used by the mobile app) is unchanged | Same | 1. Console: `fetch('/notifications.json?all=1').then(r => r.json()).then(j => console.log(Array.isArray(j), j.length))` | Prints `true` and the number of notifications; no error | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | "Notifications for one record" with the Received view | Seed data includes notifications about one KYC | 1. Console: `fetch('/notifications?all=true&q[event_record_type_eq]=InvestorKyc&q[event_record_id_eq]=<KYC id>', {headers: {Accept: '*/*'}}).then(r => console.log(r.status))` | `200` | | |
| ☐ | E2 | Unread-only default | Account A has at least 1 read and 1 unread notification | 1. Open `/notifications` (no `all`) in the address bar. 2. Note the Total card. 3. Console: `fetch('/notifications', {headers: {Accept: '*/*'}}).then(r => console.log(r.status))` | The page's Total equals the unread count; the console prints `200` | | |
| ☐ | E3 | A user with nothing to show | An account with no received notifications (ask a developer **(dev)**) | 1. Open `/notifications?all=true`. 2. Run the `B1` console line | Every card reads `0`, an empty table, no error; the console prints `200` | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message shown, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Totals only count my own notifications | Accounts **A** and **B** both have notifications | 1. As **B**, open `/notifications?all=true`, note the Total. 2. As **A**, do the same | Each total equals that user's own list. Neither includes the other's | | |
| ☐ | X2 | Signed out | Not signed in | 1. In a private window, open the site (any page), then in Console run `fetch('/notifications', {headers: {Accept: '*/*'}}).then(r => console.log(r.status, r.redirected))` | Not `500`: a `401`, or a redirect to the sign-in page | | |

---

## Regression

| ☐ | ID | What still has to work | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | R1 | Mobile app list and mark-all-as-read | **(dev)** In the LP mobile app (or a request tool), load notifications and use "mark all as read" | The list loads and unread items are cleared, as before | | |
| ☐ | R2 | Sent view (needs MySQL, so only checked here) | As **A**, open Notifications → Sent → View Sent | "Sent Notifications — All", six cards, table lists notifications sent by the firm | | |
| ☐ | R3 | Skipped view | As **A**, Sent → View Skipped | "Skipped Notifications", the Skipped card is highlighted and counts the rows | | |
| ☐ | R4 | Card quick filters | On the Received list, click the Unread card, then click it again, then Total | Unread: only unread rows and the card is outlined; second click removes the filter; Total clears all card filters | | |
| ☐ | R5 | Received menu: View Unread, View All, Mark All As Read, Filter | Use each item on the Received menu | Each opens the right list; Mark All As Read clears the unread count; no error page | | |
| ☐ | R6 | Pager | A list with more than one page | Go to page 2 and back | Rows change; cards keep the same totals | | |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Dates on the notifications list (the "At" and "Read At" columns) | Locale format (e.g. `19/08/2026` for en); unchanged by the fix | | |
| ☐ | C2 | Dates in any email the fix touched | N/A — the fix sends no email and changes none | N/A | |
| ☐ | C3 | Narrow / mobile width | The six cards stack two to a row; no horizontal scroll; the Received and Sent buttons are reachable | | |
| ☐ | C4 | Tenant isolation | As **B**, open `/notifications?all=true&entity_id=<firm A's id>`: B sees none of A's firm's notifications (an empty list or only their own firm's), whatever the card totals say | | |
| ☐ | C5 | Screens the fix touched | The notifications list and its popups (email, WhatsApp) still do everything they did before | | |
| ☐ | C6 | Screens still look like CapHive | Same breadcrumbs, buttons, tables, tooltips and card styling as before; clicking a card reloads the list as before | | |
| ☐ | C7 | Speed | The list opens as fast as before on the largest test firm | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | <!-- Pass / Pass with defects / Fail --> | |
