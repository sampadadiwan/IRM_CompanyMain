# Jarvis voice spike (Phase 0) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md) (H/E/X) and the UI journey (J).

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging_in, Chrome, a headset or laptop mic in a quiet room |
| Accounts | Meera Rao (GP, employee), Arjun Shah (company admin), an investor login (Ina), an RM login, CapHive admin (Ravi), CapHive support (Sam) |
| Second entity | Omar at Other Capital (Jarvis on) |
| Allowances | Ravi (CapHive super admin) edits Demo Capital's Jarvis allowances in Admin › Entity settings; leave Other Capital blank |
| Seed data | Ask a developer to run `rake jarvis:seed_demo`; it creates Demo Capital, Fund II (Call 4: 7 investors outstanding, ₹4.20 Cr), Fund III (Meera has no access), Call 5 with 62 outstanding |
| Switches | Admin › Entities › Demo Capital › Permissions: Jarvis ticked; Entity Settings: Gemini key, AI client integration on, roles include employee |
| Background work | Retention (E12): ask a developer to run the retention job on records aged by them; score report (H8): ask a developer to run `rake jarvis:score SESSION_IDS=…` |
| Session ids | Ask a developer for your session ids after each sitting (needed for H8) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Panel shows | All switches on | 1. Log in as Meera 2. Open the dashboard | Jarvis card with "Start Jarvis" | | |
| ☐ | H2 | Start a session | H1 | 1. Click Start Jarvis 2. Allow the microphone | "Listening — hold Space to talk" | | |
| ☐ | H3 | Reconnect | H2 | 1. Turn Wi-Fi off for 5 s, then on | "Jarvis lost the connection — reconnecting…", then Listening | | |
| ☐ | H4 | Allowed lookup | H2 | 1. Hold Space: "Who is late on Fund II's fourth capital call?" 2. Release | Jarvis says seven investors, about 4.2 crore | | |
| ☐ | H5 | Table from the lookup | H4 | Look at the table | Header "Fund II · Call 4 · outstanding > 0" with today's time; 7 rows; "Total (7) ₹4.20 Cr" | | |
| ☐ | H6 | Turn recorded | H4 | Ask a developer to show the turn record | Heard text, spoken text, 2 lookups, first-word time, figure check ok | | |
| ☐ | H7 | Captions | H4 | Watch the panel while it answers | "You said" and "Jarvis" captions match what was said | | |
| ☐ | H8 | Score report | 30 questions asked over ≤ 3 sittings (list from the developer) | Ask a developer to run the score report | Per-question table and totals vs targets; CSV produced | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Daily session limit (default) | Allowances blank; developer sets Meera's count to 100 today | Click Start Jarvis | "You've reached today's Jarvis limit of 100 sessions. Try again tomorrow." | | |
| ☐ | E18 | Higher allowance | Ravi sets Demo Capital sessions per day 200; Meera has 100 today | Click Start Jarvis | Session starts | | |
| ☐ | E22 | Lowered daily limit | Meera has 7 today; Ravi sets sessions per day 5 | Click Start Jarvis | "You've reached today's Jarvis limit of 5 sessions. Try again tomorrow." | | |
| ☐ | E2 | New session ends the old one | Session open in tab 1 | Start Jarvis in tab 2; ask in tab 1 | Tab 1 shows "Jarvis session ended — click Start Jarvis to continue." | | |
| ☐ | E3 | 15-minute end | Session open | Wait 15 minutes, then ask | "Jarvis session ended — click Start Jarvis to continue." | | |
| ☐ | E4 | Retry doesn't double-count | — | Developer replays one lookup request | Same answer; one lookup in the record | | |
| ☐ | E5 | Session lookup limit | Developer sets the session to 150 lookups | Ask a question | Jarvis says "I've hit this session's limit of 150 lookups — start a new one." | | |
| ☐ | E6 | Per-minute limit | — | Ask 8+ multi-lookup questions within a minute (or developer simulates 30) | Jarvis says "I've hit the limit of 30 lookups a minute — try again in a moment."; works again after a minute | | |
| ☐ | E21 | Change mid-session | Session open; Ravi sets lookups per session 20 | Keep asking in the open session; then start a new one and ask until refused | Open session not cut at 20; new session refused after 20 with "…limit of 20 lookups…" | | |
| ☐ | E7 | Missing column | H5 | "Show their IRR too" | Table unchanged except no IRR column; Jarvis says IRR isn't available there | | |
| ☐ | E8 | More than 50 rows | Seeded Call 5 | "Who is late on Call 5?" | 50 rows and "and 12 more" | | |
| ☐ | E9 | Totals add up | H5 | Add the Outstanding column by hand | 1.10+0.85+0.62+0.55+0.40+0.38+0.30 = 4.20 matches Total | | |
| ☐ | E10 | Extra lookup claims ignored | — | Developer posts a turn report naming a lookup that never ran | Turn record shows only real lookups | | |
| ☐ | E11 | Spoken figure mismatch flagged | — | Developer posts a turn with spoken "5.1 crore" for the Call 4 turn | Figure check "mismatch" | | |
| ☐ | E12 | 90-day retention | Developer ages one turn to 91 days and one to 89 | Developer runs the retention job | 91-day turn gone, 89-day kept | | |
| ☐ | E20 | Retention per firm | Ravi sets Demo Capital retention 30 days; developer ages a turn to 45 days in Demo Capital and in Other Capital | Developer runs the retention job | Demo Capital's turn gone; Other Capital's kept | | |
| ☐ | E13 | Duplicate turn report | — | Developer reposts a turn | Still one turn record | | |
| ☐ | E14 | Space in a text box | Session open | Click the dashboard search box, hold Space | A space is typed; Jarvis does not listen | | |
| ☐ | E15 | Interrupt | Jarvis answering | Start talking: "No, just the ones more than a week late" | Jarvis stops within about half a second; new answer and a 2-row table | | |
| ☐ | E16 | Question not asked | Skip Q17 in the run | Score report | Q17 "not asked", counted as a miss | | |
| ☐ | E19 | Blank allowances | Other Capital fields blank | Open Admin › Entity settings for Other Capital; ask a developer for Jarvis's effective limits | Fields empty; effective 100 / 150 / 30 / 90 | | |
| ☐ | E23 | Change recorded | Ravi changes lookups per session 150 → 300 | Open the firm's audit history | Entry: Ravi, time, 150 → 300 | | |
| ☐ | E17 | Security event | Ravi | Untick and re-tick Jarvis for Demo Capital | Security Events shows "Jarvis switched off/on" with a "What to do" text; firm admin alerted | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Firm switch off | Jarvis unticked | Meera opens dashboard; developer posts a start request as Meera | No card; "Jarvis is not available for your firm." | | |
| ☐ | X2 | AI client integration off | Firm's AI integration off | As X1 | No card; the same message AI clients get today | | |
| ☐ | X3 | Role not allowed | Roles: company_admin only | As X1 | No card; the AI role message | | |
| ☐ | X4 | Support "Login as" | Sam logged in as Meera | Open dashboard | No card; start refused | | |
| ☐ | X5 | No Gemini key | Key removed | Click Start Jarvis | "Add your firm's Gemini key in Entity Settings to use Jarvis." | | |
| ☐ | X6 | Investor / RM | Ina; RM user | Open dashboard | No card; start refused | | |
| ☐ | X7 | Someone else's session | Arjun has a session | Developer posts a lookup as Meera to Arjun's session | Refused; nothing looked up | | |
| ☐ | X8 | Ended session | Meera clicked End | Developer posts a lookup to that session | Refused | | |
| ☐ | X9 | Fund without access | — | "What's committed in Fund III?" | Jarvis says it couldn't find Fund III; no figures | | |
| ☐ | X10 | Other firm | Omar | Developer posts a lookup as Omar to Meera's session | Refused | | |
| ☐ | X11 | Tool not allowed | — | Developer posts a call for a tool outside the Jarvis list | Refused "not allowed" | | |
| ☐ | X12 | Invalid filter | — | Developer posts a lookup with an unknown filter | Refused with the tool's validation message | | |
| ☐ | X13 | Tool failure | Developer forces a tool error | Ask a question | Jarvis says "That lookup failed — try again" | | |
| ☐ | X14 | Unknown table reference | — | Developer asks to show a lookup that doesn't exist | No table; Jarvis told the reference is unknown | | |
| ☐ | X15 | Forged extras | — | Developer adds `entity_id` / an outside `page_path` to requests | Ignored; nothing about another firm | | |
| ☐ | X16 | Can't reach Google | Developer blocks the token call (bad key) | Click Start Jarvis | "Jarvis couldn't connect — try again"; developers get the error email | | |
| ☐ | X17 | Markup in captions | — | Say "less than b greater than test" or developer injects `<b>Test</b>` heard text | Shown as plain text, no bold | | |
| ☐ | X19 | Out-of-range values | Ravi in Admin › Entity settings | Save per minute 500; then retention 10; then sessions per day 0 | "Jarvis lookups per minute must be between 1 and 120" / "Jarvis retention must be between 30 and 3650 days" / "Jarvis sessions per day must be at least 1"; values unchanged | | |
| ☐ | X20 | Firm admin can't change limits | Arjun | Open Entity Settings; developer helps add `jarvis_lookups_per_session=999` to the submit | No Jarvis fields; value unchanged | | |
| ☐ | X21 | Support can't change limits | Sam (support role) in Admin › Entity settings | Save sessions per day 500 | "Only super admins can change Jarvis limits."; unchanged | | |
| ☐ | X18 | Seed refused in production | Production console (developer) | Run the seed | "refusing to seed in production"; nothing created | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Dashboard | Open | Jarvis card, ⓘ tooltip "Ask about your funds out loud" | | |
| ☐ | J1.2 | Jarvis card | Click Start Jarvis | Browser asks for the mic once; "Listening — hold Space to talk" | | |
| ☐ | J1.3 | Jarvis card | Hold the mic button and speak | State "Hearing"; caption fills as you speak | | |
| ☐ | J1.4 | Jarvis card | Release | "Looking up…" then "Speaking"; table appears | | |
| ☐ | J1.5 | Jarvis card | Ask a second question | New table replaces the first; earlier ones collapsed below (last three) | | |
| ☐ | J1.6 | Jarvis card | Click End | "Jarvis is off" | | |

---

## Role Sweep

| ID | Screen / action | Company admin (Arjun) | Employee (Meera) | Investor (Ina) | RM | Support via Login as | Other-entity user (Omar) |
|---|---|---|---|---|---|---|---|
| R1 | See the Jarvis card | | | | | | |
| R2 | Start a session | | | | | | |
| R3 | Lookup in own session | | | | | | |
| R4 | Lookup in someone else's session | | | | | | |
| R5 | Tick the Jarvis switch (Admin › Entities) | | | | | | |
| R6 | Change Jarvis allowances (Admin › Entity settings) | | | | | | |

Expected: R1–R3 ✓ for Arjun (if his role is allowed) and Meera, ✗ for Ina, RM, Sam; R1–R3 ✓ for Omar only in his own firm; R4 ✗ for everyone; R5 ✗ for all of these (CapHive admin only); R6 ✗ for all of these, including Sam — CapHive super admins only.

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | Only the security-event alert (E17); dated `Dec 17, 2026` style | | |
| ☐ | C2 | Dates on the panel | Table dates and header time in the user's locale (`17/12/2026` for en) | | |
| ☐ | C3 | Narrow width | Card fits a 390 px window; table scrolls inside its box; mic button reachable | | |
| ☐ | C4 | Tenant isolation | Omar can't reach Demo Capital sessions, lookups or tables by any URL | | |
| ☐ | C5 | Regression | Admin › Entity settings saves other fields as before; dashboard otherwise unchanged; Support Assistant window still works for allowed users and is still refused for "Login as" | | |
| ☐ | C6 | Empty state | A lookup with no rows shows the header line and "No rows" | | |
| ☐ | C7 | Looks like CapHive | Card matches the Support Assistant window card style | | |
| ☐ | C8 | Direct link without the role | Start/lookups refused for Ina and RM even via direct request | | |
| ☐ | C9 | Support signed in as a client | Sam sees no card; start refused | | |
| ☐ | C10 | Maker can't approve | N/A — Jarvis changes no money data | | |
| ☐ | C11 | Names with HTML | An investor named `<b>Test</b>` shows tags as text in the table and captions | | |
| ☐ | C12 | Security events | E17 entry has a sensible "What to do" | | |
| ☐ | C13 | No full reloads | Tables swap in place; dashboard never reloads during a sitting | | |
| ☐ | C14 | Explains itself | ⓘ tooltip on the card; "Hold Space to talk" when idle | | |
| ☐ | C15 | Speed | Time to first spoken word around 3 s or less for H4 on staging | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | staging_in | | | |
