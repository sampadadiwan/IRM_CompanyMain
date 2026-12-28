# Slack: each firm's own Slack app — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys (J).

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
| Environment | staging_in |
| Slack | A test Slack workspace where the tester can create apps (free plan is fine), with channels #fund-ops and #ir-team |
| Accounts | Meera (company admin, Alpha Capital); Raj (employee, Alpha Capital; his Slack email equals his CapHive email); CapHive support user able to sign in as Meera |
| Second entity | Beta Partners with its own company admin |
| Seed data | Alpha Capital: Integrations on, Slack enabled; fund "Alpha Growth Fund I" with a capital call ready to approve; investor "Rhea Family Trust" visible to Raj |
| Background work | Slack alerts are sent by background jobs; wait up to a minute after approving, or ask a developer to drain the queue |
| Crafted requests | Rows marked "developer" need a request sent to CapHive outside Slack; ask a developer to run it and watch the result with you |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | App description | Alpha has no Slack app | 1. As Meera: Settings › Integrations › Slack › Set up your Slack app 2. Click Create app in Slack 3. Back in CapHive, click Download (.yaml) and open it 4. Reload the page and download again | Slack's create-app page opens prefilled; the file's addresses use the staging host and end with the same random code both times | | |
| ☐ | H2 | Keys saved | H1 done; app created in Slack | 1. In Slack copy Client ID, Client Secret, Signing Secret 2. Paste into CapHive, Save app details 3. View page source | "Slack app details saved. Next: connect a channel."; page shows Client ID, "••••" for both secrets, "saved by Meera Shah on <today>"; secrets not in page source; Security Events shows "Slack app details saved" | | |
| ☐ | H3 | Replace Signing Secret | H5 done | 1. Replace secrets › paste the same Signing Secret › save | "Slack app secrets replaced. Type /caphive help in Slack to check saving still works."; Saving check back to "not checked yet"; security event | | |
| ☐ | H4 | Connect and welcome | H2 done | 1. Connect a channel 2. Allow in Slack, pick #fund-ops | "Slack connected to #fund-ops"; in #fund-ops: "CapHive is connected to this channel. Alerts for Alpha Capital will appear here." and "To save Slack messages to CapHive, a company admin first switches it on in CapHive: Settings › Integrations › Slack · #fund-ops › Capture. Then type /caphive help"; Activity shows a test message entry | | |
| ☐ | H5 | Saving check working | H4 done | 1. As Raj in Slack type `/caphive help` 2. Meera reloads Your Slack app | Raj privately sees the help; page shows "Saving from Slack: working · checked <date, time>" | | |
| ☐ | H6 | Second channel | H4 done | 1. Connect a channel › pick #ir-team | Second connection "Slack · #ir-team"; welcome message in #ir-team | | |
| ☐ | H7 | Save a note | H5; capture switched on | 1. Raj: `/caphive note Rhea Family Trust: wants Q3 statement early` | "Saved to Rhea Family Trust as a note dated <date>. Open in CapHive"; note on the investor | | |
| ☐ | H8 | Alert | #fund-ops connected | 1. Approve the capital call | #fund-ops: "Capital call *<call>* approved for *Alpha Growth Fund I*: INR … due on …" with Open in CapHive | | |
| ☐ | H9 | Test message with saving on | capture switched on for #fund-ops | 1. Send test message | Welcome ends "To check saving to CapHive works, type /caphive help" | | |
| ☐ | H10 | Form switched to a task | capture on | 1. Save to CapHive on a message 2. Type some text 3. Save as › Task | Form shows Save as, Investor, Due date, Text, Assign to; the text is kept | | |
| ☐ | H11 | Form switched to an event | H10 form open | 1. Save as › Calendar event | Form shows Save as, Investor, Day, Text, Starts, Ends | | |
| ☐ | H12 | Saving off until switched on | fresh connect (capture off) | 1. Open Your Slack app 2. Click "switch it on" 3. Allow saving from Slack › Save 4. Back to Your Slack app | Before: "saving from Slack is off: switch it on" and "Saving from Slack starts switched off…"; the link opens the Capture tab; after: "saving from Slack is on" | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | New Client ID with no channels | all Slack channels disconnected | 1. Replace secrets with a different app's Client ID and secrets | Saved; next connect may use any workspace | | |
| ☐ | E2 | Blank secrets keep old ones | keys saved | 1. Replace secrets with both secret boxes empty | Secrets unchanged; Connect still works | | |
| ☐ | E3 | Odd firm name | firm renamed `<b>Alpha</b> & Co` (test entity) | 1. Open Your Slack app; view the description | Name shows as text; description still valid YAML | | |
| ☐ | E4 | Remove app | #fund-ops and #ir-team connected | 1. Remove app › confirm | Dialog: "Remove your Slack app from CapHive? This disconnects 2 Slack channels and deletes the app's details from CapHive. Messages already posted stay in Slack."; then "Slack app removed. 2 channels disconnected."; both Disconnected; security event | | |
| ☐ | E5 | Not checked yet | fresh connect, nobody used `/caphive` | 1. Open Your Slack app | "Saving from Slack: not checked yet. Type /caphive help in Slack to check." | | |
| ☐ | E6 | Wrong Signing Secret | H5 done | 1. Replace Signing Secret with a wrong 32-char value 2. Raj types `/caphive help` 3. Reload page | Slack shows an error to Raj; page: "Slack's last request couldn't be verified (<date, time>). The Signing Secret saved here is probably wrong — replace it." | | |
| ☐ | E7 | Many requests | developer | 1. Developer sends 20 genuine requests in 30 s | Page time changes at most once a minute; no errors | | |
| ☐ | E8 | Reconnect posts welcome | a connection in Needs reconnecting | 1. Reconnect | Welcome message posted again; events and settings unchanged | | |
| ☐ | E9 | Old address after removal | E4 done | 1. Raj types `/caphive help` in Slack | Slack shows an error; nothing appears in Alpha's Activity | | |
| ☐ | E10 | Burst of bad requests | developer | 1. Developer sends 61 badly signed requests in a minute | Later ones refused as too many; page warning time changes at most once a minute | | |
| ☐ | E11 | Two firms, one workspace | Beta Partners also set up its own app in the same test workspace | 1. Raj uses Alpha's `/caphive` command | Note saved to Alpha's investor only; nothing in Beta's Activity | | |
| ☐ | E12 | Kind not saved | Capture tab: only Notes ticked | 1. Save to CapHive 2. Save as › Task (if offered) | Form stays as it is (Task isn't offered at all when unticked) | | |
| ☐ | E13 | Quick switching | capture on | 1. Save to CapHive 2. Switch Save as quickly Task › Event › Note | Form ends on Note's fields; no error shown | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Wrong format | page open | 1. Enter a 20-character Client Secret, save | "Client Secret should be 32 letters and numbers — copy it from Basic Information › App Credentials in Slack."; nothing saved | | |
| ☐ | X2 | Employee by URL | — | 1. As Raj paste the Your Slack app URL | Refused | | |
| ☐ | X3 | Support signed in | support as Meera | 1. Save app details | "Slack app details can't be changed while CapHive support is signed in as you." | | |
| ☐ | X4 | Client ID change with channels | #fund-ops connected | 1. Replace with a different Client ID | "Disconnect your Slack channels before switching to a different Slack app." | | |
| ☐ | X5 | Connect without app | Beta Partners, no app details | 1. Developer posts the Slack connect request directly as Beta's admin | "Set up your Slack app first: Integrations › Slack › Set up." | | |
| ☐ | X6 | Slack refuses keys | keys saved with Client Secret and Signing Secret swapped | 1. Connect a channel, allow in Slack | "Slack didn't accept your app's Client ID or Client Secret. Check them on Your Slack app, then click Connect again."; no connection | | |
| ☐ | X7 | Other workspace | app fixed to the test workspace; developer distributes the app | 1. Connect from a second workspace | "This Slack app is set up for the <name> workspace. Connect from that workspace, or remove the app and set up a new one." | | |
| ☐ | X8 | Bad signature | developer | 1. Request to Alpha's address signed wrongly | Refused; no Activity entry; page warning | | |
| ☐ | X9 | Other firm's secret | developer | 1. Request signed with Beta's secret to Alpha's address | Refused | | |
| ☐ | X10 | Unknown address | developer | 1. Request to a made-up address | Refused (not found); nothing logged for any firm | | |
| ☐ | X11 | No address / stale | developer | 1. Real-signed request to the address without the firm code 2. A 6-minute-old request | Both refused | | |
| ☐ | X12 | Catalogue on a region with no shared Slack keys | — | 1. Open Integrations as Meera before and after saving keys | No "Not set up in this region"; "Set up your Slack app", then "Connect a channel" and "Your Slack app" | | |
| ☐ | X13 | Capture refusals | capture off / connection paused / integrations off (one at a time) | 1. Raj uses `/caphive note …` | The existing messages, e.g. "Saving from Slack isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations." | | |
| ☐ | X14 | Same-firm guard | developer | 1. Developer queues a delivery for Beta's connection carrying Alpha's event | Activity: Failed "Not sent: this event belongs to another firm"; developer alert received; connection stays Connected | | |
| ☐ | X15 | Test refused | app uninstalled in Slack | 1. Send test message | "Slack refused the message: CapHive's access was removed. Reconnect to fix this."; Needs reconnecting | | |
| ☐ | X16 | Another form's change | — | Covered by `slack_capture.feature` X16 (needs a forged request) | N/A — not doable by hand | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Your Slack app ① | Click Create app in Slack | Slack's create-app page, prefilled | | |
| ☐ | J1.2 | Your Slack app ② | Paste keys, save | Saved line with masked secrets; step 3 enabled | | |
| ☐ | J1.3 | Your Slack app ③ | Connect a channel | Connected channel listed with its health badge | | |
| ☐ | J1.4 | Your Slack app ④ / Capture tab | After `/caphive help` | Working line on both screens | | |

---

## Role Sweep

| ID | Screen / action | Company admin | Employee | Support as admin | Other-entity admin |
|---|---|---|---|---|---|
| R1 | Open Your Slack app | ✓ | ✗ | ✓ (view) | ✗ (sees own firm's) |
| R2 | Save / replace keys | ✓ | ✗ | ✗ | ✗ |
| R3 | Remove app | ✓ | ✗ | ✗ | ✗ |
| R4 | Download description | ✓ | ✗ | ✓ | ✗ |
| R5 | Connect a channel | ✓ | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — no emails; Slack welcome checked in H4 | | |
| ☐ | C2 | Dates on changed screens | "saved on" and check times in the locale format | | |
| ☐ | C3 | Narrow / mobile width | Your Slack app usable; long description scrolls inside its box | | |
| ☐ | C4 | Tenant isolation | Beta's admin never sees Alpha's Client ID, channels or check | | |
| ☐ | C5 | Regression | Integrations page, Slack connection page (events, investor names, capture), Teams and webhook connect unchanged | | |
| ☐ | C6 | Empty states | No channels yet: step 3 says what to do | | |
| ☐ | C7 | Looks like the rest of CapHive | Page matches the webhook add form: breadcrumbs, FormCard, header button | | |
| ☐ | C8 | Direct link without the role | Employee refused on every Your Slack app URL (R1–R3) | | |
| ☐ | C9 | Support signed in as a client | Save, replace, remove and connect refused | | |
| ☐ | C10 | Maker can't approve own change | N/A — no money approvals | | |
| ☐ | C11 | Names with HTML | E3 | | |
| ☐ | C12 | Security events | Saved, secrets replaced, removed — each with a "What to do" | | |
| ☐ | C13 | Explains itself | Title ⓘ; each key field's tooltip says where it is in Slack | | |
| ☐ | C14 | Speed | Your Slack app opens in under ~2 s | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
