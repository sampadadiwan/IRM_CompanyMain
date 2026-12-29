# Granola Meeting Notes Sync — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Connect — Phase 1](#1-connect--phase-1)
- [2. Read, match and file — Phase 2](#2-read-match-and-file--phase-2)
- [3. Review — Phase 3](#3-review--phase-3)
- [4. Updates and health — Phase 4](#4-updates-and-health--phase-4)
- [5. Personal connections — Phase 5](#5-personal-connections--phase-5)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    G1["1 Connect"] --> S1["integrations/granola"]
    G2["2 Read, match, file"] --> S1
    G3["3 Review"] --> S1
    G4["4 Updates and health"] --> S1
    G5["5 Personal connections"] --> S1
    G5 --> S2["integrations/connections"]
```

- **ID legend:** **H** happy path · **E** edge case · **X** error case. IDs run across the file.
- H1–H6, E1–E11 and X1–X7 keep their meaning from the first version. New rows continue from there.
- **Spec scenario:** `GR:` = integrations/granola, `CN:` = integrations/connections.
- **Feature:** `connect`, `sync`, `review`, `updates`, `personal` = `features/integrations/granola_<name>.feature`; `sec` = `features/security/granola_security.feature`.
- Granola is always the **simulated** Granola (mock API). Nothing leaves CapHive.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Alpha Capital | Integrations on, Granola on |
| Company admin | Priya | priya@alphacap.com |
| Partner, not an admin | Raj | raj@alphacap.com; can open Acme Pension, Acme Co-invest SPV and Bluewater FO |
| Investor + approved contact | Acme Pension / Jane Doe | jane@acmepension.com |
| Investor + approved contact | Acme Co-invest SPV / Mark Lee | mark@acmepension.com |
| Investor + approved contact | Bluewater FO / Ann Roy | ann@bluewater.co, primary email info@bluewater.co |
| Other firm | Beta Partners | Admin Olivia |
| Connection, unless a row says otherwise | Workspace, by Priya | Connected 30/09/2026 |

---

## 1. Connect — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Connect the workspace | Not connected; Granola accepts the key ending `1a2b` | Priya connects from Settings › Integrations | Connected; `grn_••••1a2b`; first sync queued; listed in Integrations | GR: Workspace key accepted · Listed in Integrations | connect |
| H9 | Reconnect with a new key | Needs reconnecting, 2 Activity entries | Reconnect with the key ending `9z8y` | Same connection, Connected, history kept | GR: Reconnect keeps the connection | connect |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E11 | Disconnect keeps notes | A note was filed | Priya disconnects | Key erased; note and Activity remain | GR: Disconnect keeps notes | connect |
| E12 | One way | — | Connect, sync, file, disconnect | Every recorded request to Granola is a GET | GR: Only read requests | connect |
| E22 | Try it without Granola on | Granola off for the firm | **Try a simulated connection** on the card | Connected, marked Simulated; nothing sent to Granola | GR: Simulated connection | connect |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Key rejected | Granola rejects `grn_bad` | Priya clicks Connect | "Granola rejected this API key. Check it and try again."; nothing saved | GR: Key rejected | connect |
| X2 | Non-admin asks for the workspace | Raj | Posts the workspace form directly | Refused | GR: Not allowed to connect | sec |
| X3 | Second workspace connection | Connected | Priya posts another key | "Granola is already connected. Reconnect or disconnect it first." | GR: Already connected | connect |
| X8 | Support signed in as Priya | Support session | Posts the form | Refused; nothing saved | GR: Not allowed to connect | sec |
| X9 | Granola off for the firm | Switched off | Priya posts the form | "Granola isn't enabled for your firm…" | GR: Not allowed to connect | connect |

## 2. Read, match and file — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H2 | One investor, filed | "Q3 check-in", 28/09/2026, raj@ and jane@, "Reaffirmed Fund III" | Sync | One note on Acme Pension: author Raj, 28/09/2026, with Jane Doe, tag `granola`, Granola link; last interaction 28/09/2026; Activity 1 written | GR: New meeting read · One investor · Note content | sync |
| H3 | Nothing new | H2 ran | Sync | Still one note; the meeting is not fetched again | GR: Nothing new | sync |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E2 | Only staff | raj@ and priya@ | Sync | Ignored; no summary kept | GR: Nobody known | sync |
| E3 | Public domain | stranger@gmail.com; an investor's primary email is on gmail.com | Sync | Ignored | GR: Public email domain | sync |
| E4 | Old meeting | Last interaction 20/09/2026; meeting of 01/08/2026 | Sync | Filed; last interaction stays 20/09/2026 | GR: Old meeting | sync |
| E5 | Owner has no login | Owner advisor@consult.io, attendee jane@ | Sync | Author Priya; note names advisor@consult.io | GR: Owner without a login | sync |
| E13 | Author can't open the investor | Raj has no access to Acme Pension | Sync | To review: "the meeting's owner can't open this investor" | GR: Author without access | sync |
| E14 | Merged stakeholder | "Acme Old - Defunct/Inactive" has primary email old@acme.org | Sync a meeting with old@acme.org | Ignored | GR: Merged stakeholder | sync |
| E15 | Older meeting edited | Created 01/01/2026, edited today | Sync | Not read | GR: Older meeting edited | sync |
| E16 | Large first sync | 5 meetings; the fetch limit set to 2 | Three syncs | All 5 held, none twice | GR: Large first sync | sync |
| E17 | HTML in a summary | Summary has `<script>` and a `javascript:` link | Sync | Shown as text; no script and no such link | GR: Unsafe content | sync |
| E18 | Connected again | H2 ran, disconnected, connected again | Sync | Still one note | GR: Connected again | sync |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X10 | One meeting fails | Two meetings; saving one raises | Sync, then the fault is removed and Sync | First: one filed, Activity Failed "1 meeting couldn't be saved". Then: both filed | GR: One meeting fails | sync |

## 3. Review — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H4 | Two investors, filed to both | "Co-invest sync" with jane@ and mark@ | Sync; Priya ticks both, File | First: to review, two suggestions, no note. Then: one note each; filed by Priya | GR: Several investors · File to several investors | review |
| H5 | Domain only, filed to one | tom@bluewater.co | Sync; Priya picks Bluewater FO, File | First: "only the email domain matches". Then: one note | GR: Domain only · File to one investor | review |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E8 | Discard sticks | One to review | Discard; the meeting changes; Sync | Stays discarded | GR: Discard | review |
| E9 | Re-match | sam@startup.io ignored | Sam added to Bluewater FO and approved; Re-match | Filed on Bluewater FO | GR: Re-match | review |
| E19 | Waiting stays waiting | H4 waiting; mark@ removed from the meeting | Sync | Still to review; Acme Pension suggested | GR: Waiting meetings stay waiting | review |
| E21 | Meetings in Integrations | H4 waiting | Priya opens the connection from Settings › Integrations › **Meetings** | The meeting is there; filing it works | GR: Meetings on the connection page | review |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X6 | Another firm's investor or meeting | An investor of Beta; Olivia with Alpha's meeting id | File | "Investor not found" / not found; nothing created | GR: Another firm's investor or meeting | sec |
| X7 | Connection gone | Disconnected; one ignored | Re-match | "Reconnect Granola to do this." | GR: Connection gone | review |
| X11 | Nothing ticked | One to review | File posted with no investor | "Choose at least one investor."; nothing filed | GR: File to one investor | review |

## 4. Updates and health — Phase 4

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | Note follows Granola | H2's note not edited | Summary becomes "Reaffirmed Fund III and IV"; Sync | Note updated | GR: Unedited note | updates |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E6 | Edited note protected | Priya added "Follow up in Nov" | Summary changes; Sync | Note unchanged; Activity 1 skipped | GR: Edited note | updates |
| E7 | Deleted note stays deleted | Priya deleted it | Summary changes; Sync | No note | GR: Deleted note | updates |
| E24 | Contact has left the investor | Jane is no longer a contact of Acme Pension | Summary changes; Sync | Note unchanged, 1 skipped; the sync succeeds and the read point moves | GR: Note that can't be updated | updates |
| E26 | Corrected date kept | Priya changed only the note's date to 25/09/2026 | Summary changes; Sync | Note unchanged, date stays 25/09/2026 | GR: Edited note | updates |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X4 | Key revoked, reconnected | Granola answers 401 | Sync twice; Priya reconnects with a valid key | Needs reconnecting; one alert; then the gap is read | GR: Key revoked · Reconnect | updates |
| X5 | Down for a day | Granola answers 503 | 24 hours pass | Sync failing; exactly one alert | GR: Long outage | updates |
| X12 | Subscription lapsed | 403 `SUBSCRIPTION_INACTIVE` | Sync | "Granola says the workspace's subscription is not active" | GR: Subscription lapsed | updates |
| X15 | Unreadable answer | Granola answers 200 with something that isn't JSON | Sync | Not taken for "no meetings"; the read point stays | GR: Unreadable answer | updates |

## 5. Personal connections — Phase 5

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Raj connects his key | Not connected | My profile › Granola › Connect | Connected, belongs to Raj; he can sync, pause and disconnect it | GR: Personal key accepted · CN: Owner manages their own connection | personal |
| H8 | Private notes | Private notes "Pushy on fees" | Raj's connection syncs | Note has them under "Private notes" | GR: Private notes | personal |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Same meeting, two keys | Workspace filed H2 first | Raj connects and syncs; then the workspace syncs | One note, author Raj, with private notes, still there after the second sync | GR: Same meeting from two connections | personal |
| E10 | Who sees which | One to review on each connection | Raj, then Priya open Granola Meetings | Raj sees 1, Priya sees 2 | GR: Who sees which meetings | personal |
| E20 | Alert goes to Raj | His key is revoked | Sync | Raj alerted once; Priya not | CN: Alert goes to the owner | personal |
| E23 | Raj has left the firm | His login is inactive | Sync; Priya disconnects it | Activity Skipped "not signed in to Alpha Capital at the moment", no note; disconnected, key erased | CN: Owner has left the firm | personal |
| E25 | Workspace takes over | Raj's connection holds one to review; the workspace has synced since | Priya disconnects Raj's; the workspace syncs | The meeting, unchanged in Granola, waits in the workspace connection | GR: Another connection ends | personal |
| E27 | Moved while Raj was away | Raj's key filed it with private notes, then was disconnected; the meeting moves to 29/09/2026 | The workspace syncs; Raj connects again and syncs | First the note stays; then it is dated 29/09/2026, private notes kept | GR: Same meeting from two connections | personal |
| E28 | Raj's user deleted | His user record is deleted | Sync | Activity Skipped, no note | CN: Owner has left the firm | personal |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X13 | Admin replaces Raj's key | Raj's connection needs reconnecting | Priya posts a key to it | Refused | CN: Admin cannot replace a person's key | sec |
| X14 | Raj opens other connections | A Slack connection exists | Raj requests it and the Integrations page; he posts to the matches and mappings of his own connection | Refused; no investor names shown | CN: Employee without admin role | sec |

---

## Coverage

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Connect | 2 | 3 | 5 | 10 |
| 2 Read, match, file | 2 | 10 | 1 | 13 |
| 3 Review | 2 | 4 | 3 | 9 |
| 4 Updates and health | 1 | 4 | 4 | 9 |
| 5 Personal connections | 2 | 7 | 2 | 11 |
| **Total** | **9** | **28** | **15** | **52** |

- Unchanged scenarios of `integrations/connections` are already covered by `features/integrations/connections.feature`.
