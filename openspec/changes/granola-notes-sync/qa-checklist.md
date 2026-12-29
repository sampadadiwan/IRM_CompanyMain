# Granola Meeting Notes Sync — QA Checklist

> **Audience:** Testers. Run by hand on a deployed staging build.
> **Sources:** [Business rules](business-rules.md) · [Proposal](proposal.md) · [Design](design.md)

---

## Contents

- [How to use this](#how-to-use-this)
- [Setup](#setup)
- [1. Connect](#1-connect)
- [2. Read, match and file](#2-read-match-and-file)
- [3. Review](#3-review)
- [4. Updates and health](#4-updates-and-health)
- [5. Personal connections](#5-personal-connections)
- [6. The main journey](#6-the-main-journey)
- [7. Role sweep](#7-role-sweep)
- [8. Cross-cutting checks](#8-cross-cutting-checks)
- [Sign-off](#sign-off)

---

## How to use this

- **IDs:** H happy path, E edge case, X error case (same IDs as the business rules), J journey step, R role, C cross-cutting.
- Mark each row Pass or Fail and link the defect.
- **Sync now** on the connection page runs a sync at once. Otherwise it runs about every 15 minutes.

## Setup

- [ ] Integrations and **Granola** are on for the test firm
- [ ] A **simulated** Granola connection for the firm (Simulators page). Add and change its meetings on the simulator's screen
- [ ] The people and investors in [Shared setup](business-rules.md#shared-setup)
- [ ] A second firm with its own admin

## 1. Connect

| ☐ | ID | Check | Precondition | Steps | Expected | Pass/Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H7 | Connect the workspace | Not connected; Granola accepts the key ending `1a2b` | Priya connects from Settings › Integrations | Connected; `grn_••••1a2b`; first sync queued; listed in Integrations | |  |
| ☐ | H9 | Reconnect with a new key | Needs reconnecting, 2 Activity entries | Reconnect with the key ending `9z8y` | Same connection, Connected, history kept | |  |
| ☐ | E11 | Disconnect keeps notes | A note was filed | Priya disconnects | Key erased; note and Activity remain | |  |
| ☐ | E12 | One way | — | Connect, sync, file, disconnect | Every recorded request to Granola is a GET | | Ask a developer to confirm from the simulator's request log |
| ☐ | E22 | Try it without Granola on | Granola off for the firm | **Try a simulated connection** on the card | Connected, marked Simulated; nothing sent to Granola | |  |
| ☐ | X1 | Key rejected | Granola rejects `grn_bad` | Priya clicks Connect | "Granola rejected this API key. Check it and try again."; nothing saved | |  |
| ☐ | X2 | Non-admin asks for the workspace | Raj | Posts the workspace form directly | Refused | |  |
| ☐ | X3 | Second workspace connection | Connected | Priya posts another key | "Granola is already connected. Reconnect or disconnect it first." | |  |
| ☐ | X8 | Support signed in as Priya | Support session | Posts the form | Refused; nothing saved | |  |
| ☐ | X9 | Granola off for the firm | Switched off | Priya posts the form | "Granola isn't enabled for your firm…" | |  |

## 2. Read, match and file

| ☐ | ID | Check | Precondition | Steps | Expected | Pass/Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H2 | One investor, filed | "Q3 check-in", 28/09/2026, raj@ and jane@, "Reaffirmed Fund III" | Sync | One note on Acme Pension: author Raj, 28/09/2026, with Jane Doe, tag `granola`, Granola link; last interaction 28/09/2026; Activity 1 written | |  |
| ☐ | H3 | Nothing new | H2 ran | Sync | Still one note; the meeting is not fetched again | |  |
| ☐ | E2 | Only staff | raj@ and priya@ | Sync | Ignored; no summary kept | |  |
| ☐ | E3 | Public domain | stranger@gmail.com; an investor's primary email is on gmail.com | Sync | Ignored | |  |
| ☐ | E4 | Old meeting | Last interaction 20/09/2026; meeting of 01/08/2026 | Sync | Filed; last interaction stays 20/09/2026 | |  |
| ☐ | E5 | Owner has no login | Owner advisor@consult.io, attendee jane@ | Sync | Author Priya; note names advisor@consult.io | |  |
| ☐ | E13 | Author can't open the investor | Raj has no access to Acme Pension | Sync | To review: "the meeting's owner can't open this investor" | |  |
| ☐ | E14 | Merged stakeholder | "Acme Old - Defunct/Inactive" has primary email old@acme.org | Sync a meeting with old@acme.org | Ignored | |  |
| ☐ | E15 | Older meeting edited | Created 01/01/2026, edited today | Sync | Not read | |  |
| ☐ | E16 | Large first sync | 5 meetings; the fetch limit set to 2 | Three syncs | All 5 held, none twice | | Ask a developer to lower the fetch limit |
| ☐ | E17 | HTML in a summary | Summary has `<script>` and a `javascript:` link | Sync | Shown as text; no script and no such link | | Ask a developer to add the simulated meeting |
| ☐ | E18 | Connected again | H2 ran, disconnected, connected again | Sync | Still one note | |  |
| ☐ | X10 | One meeting fails | Two meetings; saving one raises | Sync, then the fault is removed and Sync | First: one filed, Activity Failed "1 meeting couldn't be saved". Then: both filed | | Ask a developer to run the Cucumber scenario |

## 3. Review

| ☐ | ID | Check | Precondition | Steps | Expected | Pass/Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H4 | Two investors, filed to both | "Co-invest sync" with jane@ and mark@ | Sync; Priya ticks both, File | First: to review, two suggestions, no note. Then: one note each; filed by Priya | |  |
| ☐ | H5 | Domain only, filed to one | tom@bluewater.co | Sync; Priya picks Bluewater FO, File | First: "only the email domain matches". Then: one note | |  |
| ☐ | E8 | Discard sticks | One to review | Discard; the meeting changes; Sync | Stays discarded | |  |
| ☐ | E9 | Re-match | sam@startup.io ignored | Sam added to Bluewater FO and approved; Re-match | Filed on Bluewater FO | |  |
| ☐ | E19 | Waiting stays waiting | H4 waiting; mark@ removed from the meeting | Sync | Still to review; Acme Pension suggested | |  |
| ☐ | E21 | Meetings in Integrations | H4 waiting | Priya opens the connection from Settings › Integrations › **Meetings** | The meeting is there; filing it works | |  |
| ☐ | X6 | Another firm's investor or meeting | An investor of Beta; Olivia with Alpha's meeting id | File | "Investor not found" / not found; nothing created | |  |
| ☐ | X7 | Connection gone | Disconnected; one ignored | Re-match | "Reconnect Granola to do this." | |  |
| ☐ | X11 | Nothing ticked | One to review | File posted with no investor | "Choose at least one investor."; nothing filed | |  |

## 4. Updates and health

| ☐ | ID | Check | Precondition | Steps | Expected | Pass/Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H6 | Note follows Granola | H2's note not edited | Summary becomes "Reaffirmed Fund III and IV"; Sync | Note updated | |  |
| ☐ | E6 | Edited note protected | Priya added "Follow up in Nov" | Summary changes; Sync | Note unchanged; Activity 1 skipped | |  |
| ☐ | E7 | Deleted note stays deleted | Priya deleted it | Summary changes; Sync | No note | |  |
| ☐ | E24 | Contact has left the investor | Jane is no longer a contact of Acme Pension | Summary changes; Sync | Note unchanged, 1 skipped; the sync succeeds and the read point moves | |  |
| ☐ | E26 | Corrected date kept | Priya changed only the note's date to 25/09/2026 | Summary changes; Sync | Note unchanged, date stays 25/09/2026 | |  |
| ☐ | X4 | Key revoked, reconnected | Granola answers 401 | Sync twice; Priya reconnects with a valid key | Needs reconnecting; one alert; then the gap is read | |  |
| ☐ | X5 | Down for a day | Granola answers 503 | 24 hours pass | Sync failing; exactly one alert | | Ask a developer to run the Cucumber scenario |
| ☐ | X12 | Subscription lapsed | 403 `SUBSCRIPTION_INACTIVE` | Sync | "Granola says the workspace's subscription is not active" | |  |
| ☐ | X15 | Unreadable answer | Granola answers 200 with something that isn't JSON | Sync | Not taken for "no meetings"; the read point stays | |  |

## 5. Personal connections

| ☐ | ID | Check | Precondition | Steps | Expected | Pass/Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Raj connects his key | Not connected | My profile › Granola › Connect | Connected, belongs to Raj; he can sync, pause and disconnect it | |  |
| ☐ | H8 | Private notes | Private notes "Pushy on fees" | Raj's connection syncs | Note has them under "Private notes" | |  |
| ☐ | E1 | Same meeting, two keys | Workspace filed H2 first | Raj connects and syncs; then the workspace syncs | One note, author Raj, with private notes, still there after the second sync | |  |
| ☐ | E10 | Who sees which | One to review on each connection | Raj, then Priya open Granola Meetings | Raj sees 1, Priya sees 2 | |  |
| ☐ | E20 | Alert goes to Raj | His key is revoked | Sync | Raj alerted once; Priya not | |  |
| ☐ | E23 | Raj has left the firm | His login is inactive | Sync; Priya disconnects it | Activity Skipped "not signed in to Alpha Capital at the moment", no note; disconnected, key erased | |  |
| ☐ | E25 | Workspace takes over | Raj's connection holds one to review; the workspace has synced since | Priya disconnects Raj's; the workspace syncs | The meeting, unchanged in Granola, waits in the workspace connection | |  |
| ☐ | E27 | Moved while Raj was away | Raj's key filed it with private notes, then was disconnected; the meeting moves to 29/09/2026 | The workspace syncs; Raj connects again and syncs | First the note stays; then it is dated 29/09/2026, private notes kept | |  |
| ☐ | E28 | Raj's user deleted | His user record is deleted | Sync | Activity Skipped, no note | |  |
| ☐ | X13 | Admin replaces Raj's key | Raj's connection needs reconnecting | Priya posts a key to it | Refused | |  |
| ☐ | X14 | Raj opens other connections | A Slack connection exists | Raj requests it and the Integrations page; he posts to the matches and mappings of his own connection | Refused; no investor names shown | |  |

## 6. The main journey

| ☐ | ID | Step | Expected | Pass/Fail | Notes |
|---|---|---|---|---|---|
| ☐ | J1.1 | Settings › Integrations › Granola › Connect | Form with one key field and help on where the key is | | |
| ☐ | J1.2 | Paste a valid key, Connect | Connection page, **Connected**, `grn_••••` and 4 characters | | Real key needed |
| ☐ | J1.3 | Open Activity | One entry with counts | | |
| ☐ | J1.4 | Stakeholders › Granola Meetings | To review, Ignored, Filed, Discarded with counts | | |
| ☐ | J1.5 | File one meeting to two investors | Row leaves without a reload; counts change | | |
| ☐ | J1.6 | Open each investor's Notes | One note each with the Granola link and the "until someone edits it" line | | |
| ☐ | J2.1 | As the partner, My profile › Granola | Privacy warning before the key field | | |
| ☐ | J2.2 | Connect, then Open | Their own connection page; breadcrumbs lead to My profile | | |

## 7. Role sweep

| ☐ | ID | Role | Expected | Pass/Fail |
|---|---|---|---|---|
| ☐ | R1 | Company admin | Workspace: everything. Another person's connection: view, sync, pause, disconnect, but no Reconnect | |
| ☐ | R2 | Fund team member with a connection | Only their own connection and its meetings | |
| ☐ | R3 | Fund team member without one | No Granola Meetings link; the direct address is refused | |
| ☐ | R4 | Investor or advisor | No Granola anywhere; direct addresses refused | |
| ☐ | R5 | Support signed in as an admin | Can view; can't connect or reconnect | |

## 8. Cross-cutting checks

| ☐ | ID | Check | Expected | Pass/Fail |
|---|---|---|---|---|
| ☐ | C1 | Alert emails (X4, X5) | One each; links open signed-in pages | |
| ☐ | C2 | Dates on screens | In the browser's format | |
| ☐ | C3 | Phone width | Meetings page and profile card usable | |
| ☐ | C4 | Second firm's admin | Sees none of the first firm's connections, meetings or notes | |
| ☐ | C5 | Other connectors | Slack, HubSpot and Webhook pages, Reconnect and Review work as before | |
| ☐ | C6 | Manual notes | Creating and editing works as before | |
| ☐ | C7 | Security Events | Shows connected, reconnected, disconnected | |
| ☐ | C8 | A meeting title with HTML | Shown as text on the page and in the note | |
| ☐ | C9 | Granola itself | Nothing changed there after all the tests | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
