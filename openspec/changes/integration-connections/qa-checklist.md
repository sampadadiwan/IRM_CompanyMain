# Integration Connections: Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail. For a Fail, put the
> defect link in Notes. Row IDs match [business-rules.md](business-rules.md), so a failure maps
> straight to its automated scenario.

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
| Environment | staging IN, with the staging Slack app configured (post-deploy step `slack-app-staging-in`) |
| Accounts | Meera (company admin, Alpha), Kiran (company admin, Alpha), Raj (employee, Alpha), Bo (company admin, Beta), a Gamma admin (Integrations off), a support login that can "Login as" Meera |
| Second entity | Beta Partners with its own Slack connection to `#beta-ops` |
| Seed data | Fund "Alpha Growth Fund I" (INR); call "Q3 2026 Drawdown" INR 25,00,00,000 due Dec 15, 2026 with 20 remittances, 13 Paid; distribution "Q3 2026 Income" INR 4,20,00,000 |
| Slack | A test workspace "Alpha Capital" with channels `#fund-ops`, `#deals`; tester can install apps and remove them |
| Background work | Deliveries run within a minute. For "24 hours" and "10 minutes" rows, ask a developer to backdate the timestamps and run the sweep (`IntegrationSweepJob.perform_now`) |
| Test fetcher rows | H8, H9, E13–E18, E20, E21, X8–X10 use a test-only connector and are **automated only**. Mark them N/A here and check the green Cucumber run instead |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Integrations page | Meera, no connections | 1. Company menu › Integrations | Slack card with Connect; Salesforce, Dynamics 365, HubSpot, Xero "Coming soon" with no button; "No connections yet. Connect a system below to get started." | | |
| ☐ | H2 | Connect Slack | H1 | 1. Connect on Slack 2. In Slack pick `#fund-ops`, Allow | Back in CapHive: "Slack connected to #fund-ops"; row "Slack · #fund-ops", workspace "Alpha Capital", Connected; Security Events shows "Integration connected" by Meera | | |
| ☐ | H3 | Second connection | H2 | 1. Connect Slack again, pick `#deals` | Two rows, both Connected | | |
| ☐ | H4 | Pause and resume | H2 | 1. Actions › Pause 2. Approve a call (Raj) 3. Actions › Resume | After pause: banner "Paused by Meera Shah on <today>. Nothing is sent or fetched while paused."; nothing posted in Slack; after resume: "Slack (#fund-ops) resumed" | | |
| ☐ | H5 | Disconnect | H2 with some activity | 1. Actions › Disconnect 2. Read the confirmation 3. Confirm | Confirmation text "Disconnect Slack (#fund-ops)? CapHive will delete its access and stop all syncing. The activity history is kept."; then "Slack (#fund-ops) disconnected. Its activity history is kept."; Activity still visible; in Slack the app's access is removed; Security Events "Integration disconnected" | | |
| ☐ | H6 | Reconnect keeps settings | Connection Needs reconnecting (see X2) with 2 events ticked | 1. Click Reconnect on the banner 2. Allow in Slack | Same row Connected; events still ticked; history unchanged; Security Events "Integration reconnected" | | |
| ☐ | H7 | Activity list | A connection with 30+ entries (ask dev to seed) | 1. Open Activity tab 2. Go to page 2 | Newest first, 25 per page; columns Time, Event, Result, Detail | | |
| ☐ | H8 | Scheduled pass | — | Automated only | — | N/A | |
| ☐ | H9 | Matched record reused | — | Automated only | — | N/A | |
| ☐ | H10 | Call approved to two channels | `#fund-ops` and `#deals` both subscribed to Capital call approved | 1. Raj approves Q3 2026 Drawdown | One message in each channel; two Delivered entries | | |
| ☐ | H11 | Payment received | `#fund-ops` subscribed | 1. Raj records Rhea Family Trust's full payment | One message in `#fund-ops` | | |
| ☐ | H12 | Distribution approved | subscribed to Distribution approved | 1. Raj approves Q3 2026 Income | One message | | |
| ☐ | H13 | Events tab | new connection | 1. Events tab 2. Tick two 3. Save 4. Reload | 3 events listed with descriptions, all off at first; "Events saved"; two still on after reload | | |
| ☐ | H14 | Call approved message text | H10 | Read the Slack message | "Capital call **Q3 2026 Drawdown** approved for **Alpha Growth Fund I**: INR 25,00,00,000 due on Dec 15, 2026." + "Open in CapHive" link that opens the call after sign-in | | |
| ☐ | H15 | Paid count | 13 of 20 paid before | H11 | Message ends "14 of 20 investors paid." | | |
| ☐ | H16 | Distribution message | H12 | Read it | "Distribution **Q3 2026 Income** approved for **Alpha Growth Fund I**: INR 4,20,00,000." | | |
| ☐ | H18 | Payment message with investor details | Investor details on for #fund-ops | 1. Raj records Rhea's full payment | "**Rhea Family Trust** paid INR 1,25,00,000 in full on **Q3 2026 Drawdown** (Alpha Growth Fund I): 14 of 20 investors paid." | | |
| ☐ | H17 | Test message | Connected | 1. Send test message | Slack shows "CapHive is connected to this channel."; flash "Test message sent"; Activity entry "Test message · Delivered" | | |

| ☐ | H19 | Built-in data feeds | Alpha with ECB FX and NSE + AMFI prices on | Open Integrations | "Built-in data feeds" section: ECB · FX rates (Healthy, 14 loaded), NSE · Prices (Partial, 2 missing), AMFI · Prices (Not run yet), NSE · Corporate actions; each Settings link opens Market Data settings | | |

| ☐ | H20 | Simulated Slack | Ask a developer to run `EXECUTE=1 bin/rails "integrations:simulate:connect[slack,<Alpha id>]"` on staging | Open Integrations | "Slack · #simulated (simulated)" with a grey Simulated badge, Connected | | |

| ☐ | H21 | Simulators page: create | Sign in as a CapHive super or mapped support user | Profile menu › Simulators › enter the firm's entity id › Show › Slack tab › Create simulated Slack connection | Row "Slack · #simulated (simulated)" Connected; message "Created …" | | |
| ☐ | H22 | Simulators page: fail and recover | H21 | Refusal, then Recover | Needs reconnecting (firm admins get one alert), then Connected | | |
| ☐ | H23 | Simulators page: remove | H21 | Remove › read the Immediate Actions › Remove | Disconnected | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Cancel in Slack | — | 1. Connect 2. Cancel in Slack | "Connection cancelled. Nothing was saved."; no new row | | |
| ☐ | E2 | Link older than 10 minutes | — | 1. Connect 2. Wait 11 minutes on Slack's page 3. Allow | "That connection link has expired or isn't yours. Please click Connect again." | | |
| ☐ | E3 | Replay | H2 just done | 1. Browser Back to the Slack return URL and reload it | Same expired message; still one connection | | |
| ☐ | E4 | Someone else's link | Kiran started Connect | 1. Kiran copies the Slack return URL after allowing 2. Meera opens it | Expired message for Meera; no connection | | |
| ☐ | E5 | Revoke fails | Ask dev to block slack.com from staging briefly | 1. Disconnect | Still shows Disconnected with the normal message | | |
| ☐ | E6 | One alert only | Connected, subscribed | 1. Remove the CapHive app in Slack 2. Approve 4 calls | Connection Needs reconnecting; Meera and Kiran each get exactly 1 email and 1 bell alert | | |
| ☐ | E7 | Failing 24 hours | Ask dev to backdate first failure 25 h and run sweep twice | — | Amber Sync failing; one alert each "Alpha Capital's Slack connection has been failing since <date>" (email date like `Nov 19, 2026`); no second alert | | |
| ☐ | E8 | Silent recovery | E7 state | 1. Approve a call (Slack working) | Back to Connected; no alert | | |
| ☐ | E9 | Not configured | Ask dev for an environment without Slack credentials | Open Integrations | Slack "Coming soon", no Connect | | |
| ☐ | E10 | Connect after disconnect | H5 | 1. Connect Slack again | New row Connected; old row Disconnected with history; no Reconnect on the old row | | |
| ☐ | E36 | Switch on investor details | Off | 1. Events tab 2. Tick "Include investor names and amounts" 3. Read the warning 4. Confirm | Warning "Everyone in #fund-ops will see investor names and amounts, including guests and shared-channel members. Messages stay in Slack after you disconnect. Include them?"; flash "Investor names and amounts will be included in #fund-ops"; page shows "On, switched on by Meera Shah on <today>"; Security Events entry | | |
| ☐ | E37 | Switch it off | On | 1. Untick, save 2. Record another full payment | "Investor names and amounts will no longer be included in #fund-ops"; next message has no name or amount | | |
| ☐ | E38 | Call message unchanged | On | 1. Approve a call | Fund-level call message, no investor names | | |
| ☐ | E39 | Only feeds in use | BSE not selected, derivatives off | Open Integrations | No BSE or F&O rows | | |
| ☐ | E40 | Not run yet | — | — | AMFI row "Not run yet" | | |
| ☐ | E41 | Market-data-only firm | Delta (market data on, Integrations off) | Open Integrations | Only the feeds section; no Connect anywhere | | |
| ☐ | E42 | Need attention includes feeds | NSE partial | Read the stats | "need attention" counts the NSE feed | | |
| ☐ | E43 | Failed feed | ask dev to fail an ECB run | Open Integrations | "Failed · provider unavailable"; no raw error text or URL | | |
| ☐ | E44 | Simulator dry run | — | Developer runs the task without EXECUTE | Output says "Dry run…"; nothing appears | | |
| ☐ | E45 | Simulated refusal | H20 | Developer runs `simulate:fail[<id>,refused]`; then click Reconnect | Red banner and one alert; Reconnect returns straight to Connected without visiting Slack | | |
| ☐ | E46, X19 | Simulator coverage, bad input | — | Automated only | — | N/A | |
| ☐ | E47 | Only simulated rows | Firm has a real Slack connection too | Open the Slack tab | Only simulated rows listed | | |
| ☐ | E48 | Integrations off | Firm without Integrations | Enter its id | Badge "Integrations is off for this firm"; create still works | | |
| ☐ | E49 | Mapped support user | Support user with a mapping | Use the page for that firm | Works | | |
| ☐ | X20, X22, X24 | Who can't use it | A company admin; an unmapped support user; support signed in as a client | Open Profile menu › Simulators, or the URL | No menu item / refused / "You can't simulate for …" | | |
| ☐ | X21, X23 | Unknown tab, real connection | — | Automated only | — | N/A | |
| ☐ | E34, E35 | Owner checks | — | Automated only | — | N/A | |
| ☐ | E11 | Support may pause | Support "Login as" Meera | 1. Pause the connection | Paused; audit shows the support user | | |
| ☐ | E12 | Feature-off firm | Gamma (flag off) had a connection | 1. Approve a call at Gamma | Nothing posted; no activity | | |
| ☐ | E13–E18, E20, E21 | Passes and matched records | — | Automated only | — | N/A | |
| ☐ | E19 | Stuck entry requeued | Ask dev to create a Queued entry 11 min old and run the sweep | — | Delivered once in Slack | | |
| ☐ | E22 | Edit approved call | H10 | 1. Edit the approved call's notes, save | No new message | | |
| ☐ | E23 | Rollback | — | Automated only | — | N/A | |
| ☐ | E24 | Paid, reversed, Paid | H11 | 1. Delete Rhea's payment 2. Record it again | Two messages in total for Rhea's remittance | | |
| ☐ | E25 | Two saves, one transaction | — | Automated only | — | N/A | |
| ☐ | E26 | No subscribers | Distribution approved not ticked anywhere | 1. Approve a distribution | No message, no entry | | |
| ☐ | E27 | Paused gets Skipped | Paused, subscribed | 1. Approve a call | Activity entry "Skipped · Paused"; nothing in Slack | | |
| ☐ | E28 | Unhealthy gets nothing | one Needs reconnecting, one Disconnected | 1. Approve a call | No entries on either | | |
| ☐ | E29 | Unknown event | — | Automated only (crafted request) | — | N/A | |
| ☐ | E30 | No investor data | H11 | Read the message | Does not contain "Rhea Family Trust" or "1,25,00,000" | | |
| ☐ | E31 | Name with formatting | Fund renamed `<b>Alpha</b> & *Co*` | 1. Approve a call | Slack shows `<b>Alpha</b> & *Co*` literally, no bold from the asterisks, no HTML | | |
| ☐ | E32 | Rate limit | — | Automated only | — | N/A | |
| ☐ | E33 | No test when paused | Paused | Open the connection | No Send test message button | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Code rejected | Automated only (stubbed) | — | — | N/A | |
| ☐ | X2 | Access removed | Connected | 1. Remove the CapHive app in Slack 2. Approve a call | Red badge; banner "Slack refused CapHive's access on <today>. Reconnect to resume."; alert "Alpha Capital's Slack connection needs to be reconnected" linking to the page | | |
| ☐ | X18 | Other firm's feeds | Beta's ECB failed | Open Alpha's Integrations | Alpha's own ECB status only | | |
| ☐ | X3 | Feature off | Gamma admin (no market data either) | 1. Paste `/integration_connections` | Refused; no menu entry | | |
| ☐ | X4 | Non-admin | Raj | 1. Paste `/integration_connections` | Refused; no menu entry | | |
| ☐ | X5 | Other firm | Bo | 1. Paste Alpha's connection URL | Refused / not found | | |
| ☐ | X6 | Support connect | Support as Meera | 1. Connect on Slack 2. Reconnect on a broken one | "Connections can't be made while CapHive support is signed in as you." | | |
| ☐ | X7 | Unknown system | — | Automated only | — | N/A | |
| ☐ | X8–X10 | Pass failures | — | Automated only | — | N/A | |
| ☐ | X11 | Failed entry reason | X2 | Open Activity | Failed entry Detail "Slack refused CapHive's access" | | |
| ☐ | X12 | Queue down | Automated only | — | — | N/A | |
| ☐ | X13 | Other firm's channel | Beta subscribed | 1. Approve Alpha's call | Nothing in `#beta-ops` | | |
| ☐ | X14 | Channel archived | Archive `#fund-ops` in Slack | 1. Approve a call | Failed "Slack refused CapHive's access"; Needs reconnecting; one alert | | |
| ☐ | X15 | Test refused | App removed | 1. Send test message | "Slack refused the message: CapHive's access was removed. Reconnect to fix this." | | |
| ☐ | X17 | Support can't switch on investor details | Support as Meera | 1. Tick the setting | "Investor details can't be switched on while CapHive support is signed in as you."; stays off | | |
| ☐ | X16 | Slack down | Automated only | — | — | N/A | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Integrations | hover title ⓘ | "Connect CapHive to the other systems your firm uses…" | | |
| ☐ | J1.2 | Integrations | read stats | Total / Connected / Need attention equal the rows | | |
| ☐ | J1.3 | Integrations | open a row's Actions | Open, Pause or Resume, Reconnect only when Needs reconnecting, Disconnect | | |
| ☐ | J1.4 | Integrations | Connect | Slack consent; back with the flash; no full reload for row actions | | |
| ☐ | J2.1 | Alert email | click the link | Connection page with the red banner | | |
| ☐ | J2.2 | Connection | Reconnect | Slack consent | | |
| ☐ | J2.3 | Connection | Allow | Green badge; "Slack connected to #fund-ops" | | |

---

## Role Sweep

| ID | Screen / action | Company admin | Employee (Raj) | Support as admin | Other-entity admin | Firm with flag off |
|---|---|---|---|---|---|---|
| R1 | Open Integrations | ✓ | ✗ | ✓ | ✗ | ✗ |
| R2 | Connect / Reconnect | ✓ | ✗ | ✗ | ✗ | ✗ |
| R3 | Change events | ✓ | ✗ | ✓ | ✗ | ✗ |
| R4 | Pause / Resume | ✓ | ✗ | ✓ | ✗ | ✗ |
| R5 | Disconnect | ✓ | ✗ | ✓ | ✗ | ✗ |
| R6 | Send test message | ✓ | ✗ | ✓ | ✗ | ✗ |
| R7 | Switch on investor details | ✓ | ✗ | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Alert emails | Right recipients (company admins only), subject and link; dates like `Nov 19, 2026` | | |
| ☐ | C2 | Screen dates | Activity times and banners in the user's locale (e.g. `20/11/2026` for en) | | |
| ☐ | C3 | Narrow width | No horizontal scroll; Actions reachable | | |
| ☐ | C4 | Tenant isolation | Beta users see none of Alpha's connections, even by URL | | |
| ☐ | C5 | Regression | Approving calls and distributions and recording payments behave as before, at the same speed | | |
| ☐ | C6 | Empty states | "No connections yet…" and "Nothing sent or fetched yet." | | |
| ☐ | C7 | Looks like CapHive | Matches the reference screens in design.md *Screen standards* | | |
| ☐ | C8 | Direct link without the role | Refused, not just hidden | | |
| ☐ | C9 | Support signed in as client | Connect refused with the message; Security Events shows the support session | | |
| ☐ | C10 | Maker can't approve own change | N/A: no money approvals in this feature | N/A | |
| ☐ | C11 | Names with HTML | A connection or fund named `<b>Test</b>` shows tags as text in CapHive | | |
| ☐ | C12 | Security events | Connected / reconnected / disconnected appear with sensible "What to do" | | |
| ☐ | C13 | No full reloads | Pause, resume, disconnect, save events update in place; tabs load lazily | | |
| ☐ | C14 | Explains itself | ⓘ on titles, tooltips on each event, empty states | | |
| ☐ | C15 | Credentials never shown | No token or webhook URL anywhere in pages, page source, emails or Activity | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
