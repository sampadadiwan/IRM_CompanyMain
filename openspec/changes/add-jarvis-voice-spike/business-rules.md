# Jarvis voice spike (Phase 0) — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/ai/jarvis-voice/spec.md)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Gate — Phase 0](#1-gate--phase-0)
- [2. Start and sessions — Phase 0](#2-start-and-sessions--phase-0)
- [3. Lookups — Phase 0](#3-lookups--phase-0)
- [4. Answer table — Phase 0](#4-answer-table--phase-0)
- [5. Turn records — Phase 0](#5-turn-records--phase-0)
- [6. Panel and speech — Phase 0](#6-panel-and-speech--phase-0)
- [7. Spike score — Phase 0](#7-spike-score--phase-0)
- [8. Allowances per firm — Phase 0](#8-allowances-per-firm--phase-0)
- [9. Any page, Alt+J — follow-on](#9-any-page-altj--follow-on)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P0["Phase 0"]
        G1["1 Gate"]
        G2["2 Sessions"]
        G3["3 Lookups"]
        G4["4 Answer table"]
        G5["5 Turn records"]
        G6["6 Panel and speech"]
        G7["7 Spike score"]
        G8["8 Allowances"]
    end
    G1 --> S["JV: ai/jarvis-voice"]
    G2 --> S
    G3 --> S
    G4 --> S
    G5 --> S
    G6 --> S
    G7 --> S
    G8 --> S
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the whole file.
- **Spec scenario** column: `JV: <scenario name>` (JV = `ai/jarvis-voice`).
- **Feature** column: planned file under `features/ai/jarvis/` or `features/security/`.
- Every scenario carries a comment above it: `# E12 — Edge case: …`.
- Money in ₹; "crore" = 1,00,00,000; compared at ±1%. Times IST. Dates shown with the `en` locale (`%d/%m/%Y`).
- Gemini is never called in Cucumber: the token call is stubbed, and the text harness posts tool calls and turn reports as the browser would. Group 6 uses a fake Live client in the browser (test only).

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Demo Capital | `enable_jarvis` on, `enable_mcp` on, `mcp_enabled` on, allowed roles: employee; Gemini key set; Jarvis allowances blank (defaults 100 / 150 / 30 / 90) unless a row says otherwise |
| Firm (other tenant) | Other Capital | Same switches; its own Fund A; allowances blank |
| User | Ravi | CapHive super admin |
| User | Sam (support role) | CapHive support; can open the admin screens |
| User | Meera Rao | Demo Capital, employee, GP; access to Fund II, not Fund III |
| User | Arjun Shah | Demo Capital, company_admin |
| User | Support Sam | CapHive support, "Login as" Meera (`support_user_id` set) |
| User | Ina Investor | Demo Capital investor persona |
| User | Omar | Other Capital, employee |
| Fund | Fund II | Demo Capital; Call 4 due 06/12/2026 |
| Fund | Fund III | Demo Capital; Meera has no access |
| Remittances | Call 4 | 42 investors; 7 with outstanding > 0, total ₹4.20 Cr (Kotak 1.10, Arora 0.85, Nair 0.62, Bluepeak 0.55, Iyer 0.40, Sen 0.38, Mehta 0.30) |
| Remittances | Big call (Fund II, Call 5) | 62 rows outstanding |
| Session | #301 | Meera, open, expires in 15 min |
| Session | #302 | Arjun, open |

---

## 1. Gate — Phase 0

#### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Panel shown when every switch is on | Demo Capital setup | Meera opens the dashboard | Jarvis panel with "Start Jarvis" | JV: All switches on | jarvis_gate.feature |

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E17 | Toggling the switch records a security event | Ravi (CapHive admin) | Ticks Jarvis for Demo Capital | `SecurityEvents` row kind `jarvis_enabled`; firm admins alerted | JV: All switches on | jarvis_gate.feature |

#### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Firm switch off | `enable_jarvis` off | Meera opens dashboard; direct POST `/jarvis_sessions` | No panel; 403 "Jarvis is not available for your firm." | JV: Firm switch off | jarvis_gate.feature |
| X2 | AI client integration off | `enable_mcp` off | Direct POST | No panel; 403 with the MCP "not available" message | JV: AI client integration refused | jarvis_gate.feature |
| X3 | Role not allowed | Allowed roles: company_admin only | Meera POSTs | No panel; 403 with the MCP role message | JV: AI client integration refused | jarvis_gate.feature |
| X4 | Support using Login as | Sam logged in as Meera | Opens dashboard; POSTs | No panel; 403 | JV: Support using Login as | features/security/jarvis_isolation.feature |
| X5 | No Gemini key | Key blank | Meera clicks Start | 422 "Add your firm's Gemini key in Entity Settings to use Jarvis." | JV: No Gemini key | jarvis_gate.feature |
| X6 | Investor or RM persona | Ina as investor; an RM user | POST | No panel; 403 | JV: Investor or RM persona | features/security/jarvis_isolation.feature |

---

## 2. Start and sessions — Phase 0

#### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H2 | Start a session | Meera, no open session; token call stubbed | Clicks Start | Session open, `expires_at` = now + 15 min; JSON has token and model; token request carries uses = 1 and locked tools | JV: Start a session | jarvis_sessions.feature |
| H3 | Reconnect | Session #301 open | POST `/jarvis_sessions/301/reconnect` | New token, same session id | JV: Start a session | jarvis_sessions.feature |

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | 101st session today (default) | Meera started 100 today | Clicks Start | 429 "You've reached today's Jarvis limit of 100 sessions. Try again tomorrow." | JV: Daily session limit | jarvis_sessions.feature |
| E18 | Firm allowance raises the daily limit | Demo Capital sessions per day 200; Meera started 100 today | Clicks Start | Session opens | JV: Firm allowance raises a limit | jarvis_sessions.feature |
| E22 | Lowered daily limit applies at the next start | Meera started 7 today; Ravi sets sessions per day 5 | Clicks Start | 429 "You've reached today's Jarvis limit of 5 sessions. Try again tomorrow." | JV: Allowance change applies from the next session | jarvis_sessions.feature |
| E2 | Start while one is open | #301 open | Clicks Start | #301 ended; new session open | JV: Start a session | jarvis_sessions.feature |
| E3 | Session expired at 15 min | #301 created 15 min ago (time travel) | Lookup posted | 410; #301 shows expired; panel message "Jarvis session ended — click Start Jarvis to continue." | JV: Session ends after 15 minutes | jarvis_sessions.feature |
| E24 | Too many reconnects | #301 open; Meera reconnected 5 times | Reconnects a 6th time | 429 "Jarvis has reconnected too many times in this session — start a new one."; no Google call made | JV: Reconnects are capped | jarvis_sessions.feature |

#### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X7 | Another user's session | #302 is Arjun's | Meera posts a lookup to #302 | 404; nothing looked up; no lookup row | JV: Another user's session | features/security/jarvis_isolation.feature |
| X8 | Ended session | Meera ended #301 | Browser posts a lookup to #301 | 410; nothing looked up | JV: Ended session | jarvis_sessions.feature |
| X16 | Gemini token call fails | Token stub returns 500 | Meera clicks Start | "Jarvis couldn't connect — try again"; session not left open; error email to devs | JV: Start a session | jarvis_sessions.feature |

---

## 3. Lookups — Phase 0

#### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H4 | Allowed lookup | #301 open | POST `list_capital_remittances` (Call 4, outstanding > 0), call_ref fc_2, turn 1 | 7 rows in `for_model`; `jarvis_lookups` row ok, row_count 7, figures include 4,20,00,000 total; cache entry fc_2; ≤ budget queries | JV: Allowed lookup | jarvis_lookups.feature |

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E4 | Same call_ref twice (browser retry) | fc_2 done | POST fc_2 again | Same result; tool not run again; one lookup row; count not increased | JV: Allowed lookup | jarvis_lookups.feature |
| E5 | 151st lookup in a session | #301 started with 150, has 150 | POST another | Refused; `for_model` "I've hit this session's limit of 150 lookups — start a new one."; outcome refused | JV: Session lookup limit | jarvis_lookups.feature |
| E6 | 31st lookup in a minute | 30 in last 60 s | POST another; then after 61 s | First refused with "I've hit the limit of 30 lookups a minute — try again in a moment."; later accepted | JV: Per-minute limit | jarvis_lookups.feature |
| E21 | Allowance change mid-session | #301 open, started with 150; Ravi sets lookups per session 20 | 21st lookup in #301; then new session #303 makes 21 | #301 accepts; #303 refuses the 21st with "…limit of 20 lookups…" | JV: Allowance change applies from the next session | jarvis_lookups.feature |

#### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X9 | Fund the user can't see | Meera, Fund III | POST `get_fund_details` for Fund III | `for_model` "not found or no access"; no figures; outcome error | JV: Record the user may not see | features/security/jarvis_isolation.feature |
| X10 | Other firm's user, direct request | Omar | POST lookup to #301 | 404; no lookup row | JV: Another user's session | features/security/jarvis_isolation.feature |
| X11 | Tool not on the read list | `check_document_template` / `drop_tables` | POST | Refused "not allowed"; outcome refused; nothing run | JV: Tool not on the Jarvis list | jarvis_lookups.feature |
| X12 | Invalid filter | `list_capital_remittances` with `colour_eq` | POST | Refused with the tool's ontology message; no rows | JV: Invalid filter | jarvis_lookups.feature |
| X13 | Tool raises | Tool stubbed to raise | POST | `for_model` "lookup failed"; outcome error; request 200 | JV: Allowed lookup | jarvis_lookups.feature |

---

## 4. Answer table — Phase 0

#### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H5 | Table from a lookup | fc_2 cached | POST `show_table(fc_2, [investor, outstanding, due_date], "Late on Call 4")` | `screen_html` with header "Fund II · Call 4 · outstanding > 0 · 17/12/2026 09:11", 7 rows, Total (7) ₹4.20 Cr; "Jarvis: Late on Call 4" small | JV: Table from a lookup | jarvis_answer_table.feature |

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E7 | Column not returned | fc_2 cached | show_table with `[investor, irr]` | Table has investor only; `for_model` lists "irr not available" | JV: Column not returned | jarvis_answer_table.feature |
| E8 | 62 rows | Call 5 lookup fc_5 | show_table(fc_5) | 50 rows + "and 12 more" | JV: More than 50 rows | jarvis_answer_table.feature |
| E9 | Totals | fc_2 | show_table with outstanding | Total row = 1.10+0.85+0.62+0.55+0.40+0.38+0.30 = ₹4.20 Cr, "Total (7)" | JV: Totals | jarvis_answer_table.feature |

#### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X14 | Unknown or expired call_ref | fc_9 never ran / cache expired | show_table(fc_9) | No `screen_html`; `for_model` "unknown lookup reference" | JV: Unknown lookup reference | jarvis_answer_table.feature |
| X15 | Forged extras ignored | POST with `entity_id`, `user_id`, `page_path=https://evil` | Any tool call / Start | Extra params ignored; page reference dropped | JV: Another user's session | features/security/jarvis_isolation.feature |

---

## 5. Turn records — Phase 0

#### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | Turn recorded | Turn 1 had lookups fc_1, fc_2 | POST turn 1: heard "who is late on fund two's fourth call", spoken "Seven investors are late, 4.2 crore in total…", first_word_ms 1900 | Turn row with texts and timing; linked to 2 server lookups; figure_check ok | JV: Turn recorded | jarvis_turns.feature |

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E10 | Browser claims an extra lookup | Server ran fc_1, fc_2 | Turn report lists fc_1, fc_2, fc_7 | Turn shows only fc_1, fc_2 | JV: Browser reports a lookup that did not happen | jarvis_turns.feature |
| E11 | Spoken figure mismatch | Lookups total ₹4.20 Cr | Spoken "5.1 crore" | figure_check mismatch | JV: Spoken figure differs from looked-up figure | jarvis_turns.feature |
| E12 | 90-day retention | Turn and lookup 91 days old; another 89 | `JarvisRetentionJob` runs | 91-day rows deleted; 89-day kept | JV: Retention | jarvis_turns.feature |
| E20 | Retention per firm | Demo Capital retention 30 days; Other Capital blank; each has a 45-day-old turn | `JarvisRetentionJob` runs | Demo Capital's turn deleted; Other Capital's kept | JV: Retention uses each firm's own period | jarvis_turns.feature |
| E13 | Duplicate turn report | Turn 1 stored | POST turn 1 again | Still one row; 200 | JV: Turn recorded | jarvis_turns.feature |

---

## 6. Panel and speech — Phase 0

Uses a fake Live client injected in the test environment that emits transcripts, tool calls, audio and interruption events.

#### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Spoken answer with captions | Meera starts Jarvis; fake client scripted for "who is late" | Holds the mic button, releases | Captions show heard and spoken text; table of 7 appears; state returns to Listening | JV: Spoken answer with captions | jarvis_panel.feature |

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E14 | Space in a text field | Focus in the dashboard search box | Holds Space | Mic stays closed; space typed | JV: Hold to talk | jarvis_panel.feature |
| E15 | Interruption | Fake client speaking | Fake client emits "interrupted" | Playback flushed; state Hearing; new turn number | JV: Interruption | jarvis_panel.feature |

#### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X17 | Caption with markup | Fake client heard text `<img src=x onerror=alert(1)>` | Caption shown | Text shown literally; no element created | JV: Spoken answer with captions | jarvis_panel.feature |

---

## 7. Spike score — Phase 0

#### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H8 | Score report | 3 sessions with turns for the 30 questions (fixture) | `rake jarvis:score SESSION_IDS=…` | Table per question (expected vs actual tool, filters, figure, timing) and totals vs targets; CSV in `tmp/` | JV: Score report | jarvis_spike.feature |

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E16 | A question not asked | Q17 has no turn | Score run | Q17 "not asked", counted as a miss | JV: Unanswered question | jarvis_spike.feature |

#### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X18 | Seed in production | `Rails.env` production (stubbed) | `rake jarvis:seed_demo` | Aborts "refusing to seed in production"; nothing created | JV: Seed refused in production | jarvis_spike.feature |

---

## 8. Allowances per firm — Phase 0

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E19 | Blank allowances use the defaults | Other Capital: all four blank | Omar starts a session; `JarvisLimits` read for Other Capital | 100 sessions/day, 150 lookups/session, 30/min, 90 days | JV: Blank allowance uses the default | jarvis_limits.feature |
| E23 | Allowance change recorded | Ravi | Sets Demo Capital lookups per session 150 → 300 | Audit row on the firm's settings: Ravi, time, `jarvis_lookups_per_session` 150 → 300 | JV: Allowance change is recorded | jarvis_limits.feature |

#### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X19 | Out-of-range allowance refused | Ravi in Admin › Entity settings | Saves per minute 500 / retention 10 / sessions per day 0 (outline, 3 examples) | Refused: "Jarvis lookups per minute must be between 1 and 120" / "Jarvis retention must be between 30 and 3650 days" / "Jarvis sessions per day must be at least 1"; values unchanged | JV: Out-of-range allowance refused | jarvis_limits.feature |
| X20 | Firm admin cannot change allowances | Arjun | Opens Entity Settings; submits with `jarvis_lookups_per_session=999` added | No Jarvis fields shown; value unchanged (null) | JV: Firm admin cannot change allowances | features/security/jarvis_isolation.feature |
| X21 | Support role cannot change allowances | Sam in Admin › Entity settings | Saves sessions per day 500 | Refused "Only super admins can change Jarvis limits."; value unchanged | JV: CapHive support cannot change allowances | features/security/jarvis_isolation.feature |

---

## 9. Any page, Alt+J — follow-on

Alt+J opens Jarvis on any page a GP opens; the page's record is sent the way the Support Assistant window sends it and re-checked on the server as the user.

#### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H9 | Alt+J on a record page | Meera on Call 4's page (capital calls show); Jarvis on for her firm | Presses Alt+J | The floating panel opens and Jarvis starts listening; before the key only a small launcher showed | JV: Alt+J opens Jarvis on a record page | jarvis_any_page.feature |
| H10 | The model is told the record | Same page | Alt+J starts the session | The token request's system instruction names the capital call "Call 4", its id, and says to narrow lookups with `list_capital_remittances` and `capital_call_id_eq` | JV: The model is told the page's record | jarvis_any_page.feature |
| H11 | Dashboard keeps one panel | Meera on the dashboard | Presses Alt+J | Exactly one Jarvis controller on the page (the dashboard card, not the floating one); it starts; one open session | JV: Dashboard has one panel | jarvis_any_page.feature |

#### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E25 | Alt+J in a text field | Cursor in a text field | Presses Alt+J | Nothing happens: panel stays closed, no session | JV: Alt+J in a text field | jarvis_any_page.feature |
| E26 | Ending from the keyboard | Jarvis listening on Call 4's page | Escape, then Alt+J | Escape leaves Jarvis open and the session running (owner, Dec 19, 2026: Esc closes modals and dropdowns on the page and must not end the sitting); Alt+J ends the session and closes the panel | jarvis_any_page.feature |
| E27 | A list page | Meera on the capital calls list | Alt+J | Instruction names the screen only: no record type, no id | JV: A list page | jarvis_any_page.feature |
| E28 | Record without a lookup tool | Meera on a deal's page; no allowlisted tool narrows to a deal | Starts Jarvis from that page | Instruction names the deal and says "No lookup is available for deal records", so the model does not guess a filter | JV: Record without a lookup tool | jarvis_any_page.feature |
| E156 | Links open in a new tab | Jarvis has drawn an answer with a record link | Meera clicks the link | The record opens in a new tab; this page and its sitting carry on (Listening). The Approve card, modal toggles, actions, in-page, mailto and Ctrl/Shift clicks are left to the browser; navigate_to still moves the page (the floating panel survives it). Owner, Dec 19, 2026 | Jarvis panel | jarvis_panel.feature |

#### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X22 | Record the user may not see | Another firm's call, or id 999999 | Meera's browser claims to be on it (outline, 2 examples) | 201; no reference: the instruction has neither its name nor "looking at"; no message about access | JV: Record the user may not see | jarvis_any_page.feature |
| X23 | No panel for other roles | Meera is in the investor persona, or holds the RM role (outline) | Opens Call 4's page | No Jarvis panel and no launcher on the page (CapHive support using "Login as" is refused by the same policy, X4) | JV: No panel for other roles | jarvis_any_page.feature |
| X24 | Hostile page text | An address with a host; a screen label holding a new line and a "- Rule" line (outline) | Starts Jarvis from it | No page reference for the address; the label stays inside one quoted line, never a new rule | JV: Hostile page text | jarvis_any_page.feature |

---

## Coverage

| Spec scenario | Rows |
|---|---|
| All switches on | H1, E17 |
| Firm switch off | X1 |
| AI client integration refused | X2, X3 |
| No Gemini key | X5 |
| Support using Login as | X4 |
| Investor or RM persona | X6 |
| Start a session | H2, H3, E2, X16 |
| Session ends after 15 minutes | E3 |
| Reconnects are capped | E24 |
| Another user's session | X7, X10, X15 |
| Ended session | X8 |
| Allowed lookup | H4, E4, X13 |
| Record the user may not see | X9 |
| Tool not on the Jarvis list | X11 |
| Invalid filter | X12 |
| Session lookup limit | E5 |
| Per-minute limit | E6 |
| Daily session limit | E1 |
| Table from a lookup | H5 |
| Unknown lookup reference | X14 |
| Column not returned | E7 |
| More than 50 rows | E8 |
| Totals | E9 |
| Spoken answer with captions | H7, X17 |
| Interruption | E15 |
| Hold to talk | E14 |
| Turn recorded | H6, E13 |
| Browser reports a lookup that did not happen | E10 |
| Spoken figure differs from looked-up figure | E11 |
| Retention | E12 |
| Retention uses each firm's own period | E20 |
| Firm allowance raises a limit | E18 |
| Blank allowance uses the default | E19 |
| Allowance change applies from the next session | E21, E22 |
| Out-of-range allowance refused | X19 |
| Firm admin cannot change allowances | X20 |
| CapHive support cannot change allowances | X21 |
| Allowance change is recorded | E23 |
| Seed refused in production | X18 |
| Score report | H8 |
| Unanswered question | E16 |
| Alt+J opens Jarvis on a record page | H9 |
| The model is told the page's record | H10 |
| Dashboard has one panel | H11 |
| Alt+J in a text field | E25 |
| Ending from the keyboard | E26 |
| A list page | E27 |
| Record without a lookup tool | E28 |
| Record the user may not see | X22 |
| No panel for other roles | X23 |
| Hostile page text | X24 |

Totals: 11 happy, 28 edge, 24 error = **63 rows**, 51 of 51 spec scenarios covered, 10 feature files.
