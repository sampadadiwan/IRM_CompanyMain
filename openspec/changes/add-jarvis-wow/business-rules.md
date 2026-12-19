# Jarvis Wow (Phase 3) — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Spec](specs/ai/jarvis-voice/spec.md)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Noticing briefing events — Phase 1](#1-noticing-briefing-events--phase-1)
- [2. Briefing card, Brief me and switches — Phase 2](#2-briefing-card-brief-me-and-switches--phase-2)
- [3. IC deck — Phase 3](#3-ic-deck--phase-3)
- [4. Stage mode and speech-timed charts — Phase 4](#4-stage-mode-and-speech-timed-charts--phase-4)
- [5. Ghost navigation and carry-over — Phase 5](#5-ghost-navigation-and-carry-over--phase-5)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Noticing<br/>events"]
    end
    subgraph P2["Phase 2"]
        G2["2 Card, Brief me,<br/>switches"]
    end
    subgraph P3["Phase 3"]
        G3["3 IC deck"]
    end
    subgraph P4["Phase 4"]
        G4["4 Stage, chart<br/>reveal"]
    end
    subgraph P5["Phase 5 (stretch)"]
        G5["5 Ghost<br/>navigation"]
    end
    G1 & G2 & G3 & G4 & G5 --> S["ai/jarvis-voice"]
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs continue the Jarvis series: Phase 0 H1…, Phase 1 H101…, Phase 2a/2b H201…/H301…; this change H401–H415, E401–E429, X401–X416.
- **Spec scenario** column: `JV: <scenario name>` (JV = `ai/jarvis-voice`, this change's delta).
- **Feature** column: the planned Cucumber file under `features/ai/jarvis/` (or `features/security/jarvis_wow_isolation.feature` for refusal rows).
- Every scenario carries a comment above it: `# E412 — Edge case: …`.
- Money: INR, shown as the app shows it (₹4,20,00,000.00); spoken in the house-rules style ("4.2 crore"). Times IST. "Now" is 18/12/2026 08:30 unless a row says otherwise.
- Gemini is never called: Phase 0's token stub, text harness and fake Live client; the briefing sweep runs inline (`perform_now`).

---

## Shared setup

Phase 0's and Phase 1's shared setup apply ([spike](../add-jarvis-voice-spike/business-rules.md#shared-setup), [console](../add-jarvis-console/business-rules.md#shared-setup)), plus:

| Record | Name | Key data |
|---|---|---|
| Firm | Demo Capital | `enable_jarvis` on; Jarvis allowed on stage (seed); house rules: overdue calls, expired KYCs, large payments on; documents off unless a row switches it on; large payment from ₹1,00,00,000 |
| Firm admin | Arjun Mehta | Company admin, Demo Capital |
| GP user | Meera Iyer | Demo Capital; access to Fund II and Fund III, **not** Fund IX; last heard a briefing 17/12/2026 18:05 |
| CapHive presenter | Priya | Demo Capital GP user, used on stage |
| CapHive super admin | Ravi | Owns "Allowed on stage" |
| Fund | Fund II | Call 4: due 17/12/2026, ₹4,20,00,000 called and outstanding from 7 investors (Anil Kulkarni ₹1,10,00,000 … Gita Nair ₹30,00,000) |
| Fund | Fund IX | Demo Capital; Meera has no access; Call 1 due 16/12/2026, outstanding ₹50,00,000 |
| KYC | Bhavna Shah KYC | expiry 17/12/2026 |
| Other firm | Northwind Capital | `enable_jarvis` on, not allowed on stage; user Kabir Rao (company admin); Call 2 overdue |

---

## 1. Noticing briefing events — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H401 | Overdue call noticed | Call 4 due 17/12/2026, ₹4,20,00,000 outstanding | the sweep runs at 18/12/2026 00:15 | one `call_overdue` event for Call 4, occurred 18/12/2026 00:00 | JV: Overdue call noticed once | jarvis_briefing_events |
| H402 | Large payment noticed | — | Anil Kulkarni's ₹1,10,00,000 payment dated 18/12/2026 is entered at 08:12; sweep at 08:15 | one `payment_large` event for that payment | JV: Large payment at the threshold | jarvis_briefing_events |
| H403 | Expired KYC noticed | Bhavna Shah KYC expiry 17/12/2026 | sweep at 18/12/2026 00:15 | one `kyc_expired` event | JV: Overdue call noticed once | jarvis_briefing_events |
| H404 | Documents grouped per record and hour | documents switched on | 9 documents uploaded to Fund II between 10:00 and 10:40 | one `documents_added` event for Fund II, hour 10:00 | JV: Kind switched off | jarvis_briefing_events |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E401 | Re-run records nothing new | H401 done | the sweep runs again at 00:30 and 00:45 | still one event for Call 4 | JV: Overdue call noticed once | jarvis_briefing_events |
| E402 | Payment exactly at the line | — | a ₹1,00,00,000 payment dated today is entered | event recorded | JV: Large payment at the threshold | jarvis_briefing_events |
| E403 | Payment one rupee below | — | a ₹99,99,999 payment is entered | no event | JV: Large payment at the threshold | jarvis_briefing_events |
| E404 | Payment date 2 vs 3 days back | — | two ₹2,00,00,000 payments entered today, dated 16/12/2026 and 15/12/2026 | event for the 16/12 one only | JV: Backdated payment ignored | jarvis_briefing_events |
| E405 | Generated and template documents ignored | documents on | 40 remittance notices generated from a template on Call 4; a template document added to Fund II | no event | JV: Generated documents ignored | jarvis_briefing_events |
| E406 | Due today or paid up is not overdue | Call 5 due 18/12/2026; Call 3 due 10/12/2026 fully collected | sweep 18/12/2026 | no event for either | JV: Overdue call noticed once | jarvis_briefing_events |
| E407 | Kind switched off, firm without Jarvis | documents off at Demo Capital; firm Eastgate has `enable_jarvis` off with an overdue call | 9 documents added; sweep | no events for either | JV: Kind switched off | jarvis_briefing_events |
| E408 | Outside the 7-day window | Fund III Call 2 due 10/12/2026, outstanding; overdue calls just switched on | first sweep | no event (due more than 7 days ago) | JV: Overdue call noticed once | jarvis_briefing_events |
| E409 | 200 per firm per run | 230 qualifying payments entered in one import | one sweep | 200 events; warning logged with firm and count; next sweep continues from where it stopped | JV: Large payment at the threshold | jarvis_briefing_events |
| E410 | Events kept 7 days | an event occurred 11/12/2026 08:00 | the nightly retention job runs 18/12/2026 | it is deleted; one from 12/12/2026 stays | JV: Overdue call noticed once | jarvis_briefing_events |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X401 | One firm failing doesn't stop others | Demo Capital's sweep raises | the sweep job runs | Northwind's events still recorded; error reported once with firm id; Demo Capital's check time not moved, so the next run retries | JV: Overdue call noticed once | jarvis_briefing_events |

---

## 2. Briefing card, Brief me and switches — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H405 | Card waiting, silent | H401, H402 recorded | Meera opens the panel at 08:30 | card "2 things since 17/12/2026 18:05"; no audio chunk played; no session started | JV: Card waiting | jarvis_briefing_card |
| H406 | Brief me reads figures now | H405; Gita Nair paid ₹10,00,000 at 08:12 | Meera presses Brief me | `read_briefing` returns Call 4 "₹3,00,00,000 owed by 6", Anil's payment "1.1 crore rupees"; a later panel open shows no card | JV: Brief me | jarvis_briefing_card |
| H407 | Dismiss | H405 | Meera presses Dismiss | nothing spoken; her next panel open shows no card | JV: Dismiss | jarvis_briefing_card |
| H408 | Firm admin sets switches | Arjun on Jarvis house rules | switches on documents, sets ₹2,00,00,000, saves | "House rules saved. They apply from the next Jarvis session."; history shows the switch and amount change | JV: Switch on with an amount | jarvis_briefing_card |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E411 | Nothing new | no events since 17/12/2026 18:05 | Meera opens the panel | no card; `read_briefing` answers "Nothing new since 17/12/2026 18:05." | JV: Card waiting | jarvis_briefing_card |
| E412 | Caps | 26 unheard events | panel open; Brief me | 20 lines and "and 6 more"; `for_model` holds 5 items and "21 more on screen" | JV: More than the caps | jarvis_briefing_card |
| E413 | Record she can't open | Fund IX Call 1 overdue event | Meera opens the panel | not listed, not counted | JV: Record the user cannot open | jarvis_briefing_card |
| E414 | Kind switched off later, record deleted | a `kyc_expired` event, then Arjun switches KYCs off; a `call_overdue` event whose call was deleted | Meera opens the panel | neither listed | JV: Card waiting | jarvis_briefing_card |
| E415 | Window at most 7 days | Meera last heard 08/12/2026 | she opens the panel | "since" shows 11/12/2026 08:30 | JV: Card waiting | jarvis_briefing_card |
| E416 | Heard is per user | Meera heard H405 | Arjun opens the panel | Arjun still sees both lines | JV: Dismiss | jarvis_briefing_card |
| E417 | Second Brief me in the same session | H406 | Meera says "brief me" again | "Nothing new since 18/12/2026 08:12." (newest heard event) | JV: Brief me | jarvis_briefing_card |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X402 | Zero amount refused | Arjun on house rules | saves large payment 0 | "Large payment must be more than 0"; nothing saved | JV: Zero amount refused | jarvis_briefing_card |
| X403 | Dismiss someone else's | Arjun's open session id | Meera posts dismiss for it directly | refused (not found); Arjun's marker unchanged | JV: Dismiss | jarvis_wow_isolation |
| X404 | Other firm's events never shown | Northwind Call 2 event | Meera opens the panel; Kabir opens his | Meera never sees Northwind; Kabir never sees Demo Capital | JV: Record the user cannot open | jarvis_wow_isolation |

---

## 3. IC deck — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H409 | Three slides | session showed: Call 4 late table (call_ref fc_1), Fund II called vs paid bar chart (fc_2), revenue comparison table (fc_3) | `build_deck` with three slides | Draft deck "Fund II IC notes · 18/12/2026" with 3 slides; slide 3 has the Change column; `for_model` "deck ready" with its link | JV: Three slides | jarvis_deck |
| H410 | Edit title, review, download | H409 | Meera retitles slide 2 "Fund II drawdowns", confirms Mark reviewed, clicks Download PowerPoint | "Reviewed by Meera Iyer · 18/12/2026 10:41"; a `.pptx` with 3 slides is downloaded | JV: Review unlocks downloads | jarvis_deck (@javascript) |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E418 | Thirteen asked, twelve built | answers shown | `build_deck` naming 13 slides | twelve built from the first twelve; Jarvis told "12 slides at most" (cap raised from 3 to 12, owner, Dec 19, 2026) | JV: Thirteen asked, twelve built | jarvis_deck |
| E419 | Lookup no longer held | fc_1 evicted from the session cache | `build_deck` naming fc_1, fc_2 | 1-slide deck from fc_2; Jarvis told "fc_1 is no longer held — left out" | JV: Lookup no longer held | jarvis_deck |
| E420 | Edit after review | H410 reviewed | Meera changes slide 1's title | Draft again; downloads stay available (owner, Dec 19, 2026) | JV: Edit after review | jarvis_deck |
| E421 | Figures fixed at build time | H409 | Bhavna Shah pays ₹85,00,000 after the deck was built | slide 1 still shows Bhavna ₹0.85 Cr and the header "as of 18/12/2026 10:02" | JV: Three slides | jarvis_deck |
| E422 | Deck deleted with retention | deck built 19/09/2026; retention 90 days | retention job 18/12/2026 | the deck is gone | JV: Review unlocks downloads | jarvis_deck |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X405 | No answers yet | new session, nothing shown | `build_deck` | no deck; "I make slides only from answers in this sitting — ask me the questions first." | JV: No answers yet | jarvis_deck |
| X406 | Title too long or blank | H409 | saves an 81-character title; then a blank one | "Slide titles can be at most 80 characters"; "Slide titles can't be blank"; old title kept | JV: Long title | jarvis_deck |
| X407 | Another user's deck | Meera's deck | Arjun opens it, updates it, deletes it (direct requests); Kabir likewise | all refused "You are not authorized to perform this action." | JV: Another user | jarvis_wow_isolation |
| X408 | Figures can't be posted | H409 | Meera posts an update with `slides[0][rows]` and `status: reviewed` | only titles change; figures and status untouched | JV: Edit after review | jarvis_wow_isolation |

---

## 4. Stage mode and speech-timed charts — Phase 4

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H411 | Stage opens on the demo firm and briefs at Start | Priya, Demo Capital allowed; H401 event unheard | opens `/jarvis/stage`, presses Start | full-screen view with "Demo firm · Demo Capital"; session surface `stage`; "brief me" sent at once | JV: Demo firm on stage | jarvis_stage (@javascript) |
| H412 | Chart reveals as labels are spoken | a 4-bar Calls chart arrives | the fake client speaks "Call 3 is the largest" | bars 1–3 visible before bar 4 | JV: Point revealed when spoken | jarvis_chart_reveal (@javascript) |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E423 | Only the latest screen on stage | stage session | two tables then a chart arrive | only the chart is shown; no history | JV: Demo firm on stage | jarvis_stage (@javascript) |
| E424 | Allowed-on-stage recorded | Ravi on Admin › Entities › Northwind | ticks "Allowed on stage", saves | security event `jarvis_stage_allowed` for Northwind | JV: Real firm refused | jarvis_stage |
| E425 | No label spoken | 4-bar chart | spoken text names no call | all 4 bars visible within 6 s | JV: Nothing spoken about the points | jarvis_chart_reveal (@javascript) |
| E426 | Reduced motion or voice off | `prefers-reduced-motion` emulated; then Speak answers off | chart arrives | drawn complete at once | JV: Reduced motion | jarvis_chart_reveal (@javascript) |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X409 | Firm not allowed | Kabir (Northwind) | opens `/jarvis/stage` | "Stage mode is for firms CapHive has allowed on stage."; no session | JV: Real firm refused | jarvis_wow_isolation |
| X410 | Direct stage session refused | Kabir | posts a session with `surface: stage` | refused with the same message; nothing counted | JV: Real firm refused | jarvis_wow_isolation |
| X411 | No navigation on stage | stage session; Call 4 in a lookup | `navigate_to` Call 4 | nothing opens; "opening records is off on stage" | JV: Navigation off on stage | jarvis_stage |
| X412 | Only super admins set the switch | Arjun (company admin) | posts `jarvis_stage_allowed: 1` to his entity settings | value unchanged | JV: Real firm refused | jarvis_wow_isolation |

---

## 5. Ghost navigation and carry-over — Phase 5

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H413 | Open Call 4 | floating session; Call 4 id in fc_1 | `navigate_to(capital_call, <id>)` | answer carries Call 4's path; browser visits it; same session id, mic still open | JV: Open Call 4 | jarvis_ghost_navigation (@javascript) |
| H414 | Ring the outstanding | on Call 4's page | `highlight("call-outstanding")` | the Outstanding card gets the ring class, removed after 4 s | JV: Known key | jarvis_ghost_navigation (@javascript) |
| H415 | User clicks a link mid-session | floating session on the dashboard | Meera clicks Fund II in the menu | session continues; `current_page` returns Fund II | JV: Link clicked mid-session | jarvis_ghost_navigation (@javascript) |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E427 | Full reload offers resume | floating session | the page reloads fully; Meera clicks Resume Jarvis within 2 min | mic released on reload; resume reconnects the same session (one reconnect counted); after 2 min no button | JV: Full reload | jarvis_ghost_navigation (@javascript) |
| E428 | Inline dashboard card | session started from the dashboard card | `navigate_to` Call 4 | nothing opens; "Opening records works from the Alt+J panel." | JV: Open Call 4 | jarvis_ghost_navigation |
| E429 | Key from another page | on Fund II's page | `highlight("call-outstanding")` | nothing ringed; "There's nothing called that I can point to on this page." | JV: Unknown key | jarvis_ghost_navigation |
| E430 | Pill follows the page | floating session started on a list | Meera clicks through to Fund II | the "This page" pill reads Fund II and the session's page limit is Fund II (the on/off choice is kept) | JV: Link clicked mid-session | jarvis_ghost_navigation (@javascript) |
| E431 | Overdue call with no remittances | An overdue call whose remittances are not issued yet (owner's dev firm, 2026-12-19) | Meera opens the panel | The line reads "… overdue · ₹… outstanding" with no "owed by"; with unpaid remittances it ends "owed by 6 investors" (H405) | Jarvis briefing card | jarvis_briefing_card.feature |
| E432 | Slides without their arguments | Three answers drawn on the panel (a table, a chart, a comparison) | Gemini calls build_deck with `args: {}` for each slide, naming the lookups, or naming the screens | Deck of 3 slides: each copies the arguments that answer was drawn with (JarvisDrawnScreens, Redis jarvis:drawn:<sid>); a slide naming a screen keeps that screen's kind. Seen on the owner's dev firm, Dec 19, 2026 | Jarvis panel | jarvis_deck.feature |
| E433 | Deck of the whole sitting | a table, a chart and a comparison drawn on the panel, in that order | Meera says "put this in an IC deck"; Gemini calls `build_deck` with no slides | one slide per answer drawn, in the order drawn (a lookup drawn again the same way is one slide, newest arguments); "deck ready: 3 slides" (owner, Dec 19, 2026: the deck held only the last chart) | JV: Deck of the whole sitting | jarvis_deck |
| E434 | Chart in several currencies | a lookup of Ace Limited's investments, some in INR and some in USD | Jarvis charts gains and FMV (show_chart once) | one chart per currency in the same card, each on its own axis, headed "· INR" / "· USD"; with currency "USD" only the dollar rows; a currency the lookup lacks is named ("no EUR amounts to chart; the lookup has INR and USD"). Replaces X106's refusal (owner, Dec 19, 2026) | JV: Mixed currencies, One currency of a mixed lookup | jarvis_chart |
| E435 | Voice tail | Meera holds the talk key and lets go while still saying the last word | the microphone delivers audio 400 ms after release | the word is sent to Gemini before the end of the turn, then the turn ends (CFO review B1; "Open fund ID" / "11" no longer split into two turns) | CFO review B1 | jarvis_panel (@javascript) |
| E436 | Pressing again inside the tail | Meera lets go, then presses again within 400 ms | she speaks on and lets go | one start and one end for the turn: the pending end was cancelled and the same turn continued (CFO review B1) | CFO review B1 | jarvis_panel (@javascript) |
| E437 | Screen tool leaves a row | a lookup `fc_2` of 7 remittances | Gemini calls `show_table` for it | a jarvis_lookups row `show_table` outcome ok; the session's lookup count stays 1: screen actions take no slot (CFO review B4) | CFO review B4 | jarvis_cfo_review_fixes |
| E438 | Screen tool retried | same call | the browser relays `show_table` `fc_3` twice | one row, not two (B4) | CFO review B4 | jarvis_cfo_review_fixes |
| E439 | Unknown top-level key | Meera's session | Gemini calls a list tool with `filter: {...}` | "list_… does not take filter. It takes: … Conditions go inside query…"; recorded error/invalid_arguments; no slot used (CFO review B7) | CFO review B7 | jarvis_cfo_review_fixes |
| E440 | Instruction rules | Meera starts Jarvis | the instruction is read | it says: claim an action only when its tool said so; rephrase refusals in one sentence; one answer per turn (no filler plus result); filter in the lookup so the table is the answer; use `fund_id_eq` not `fund_id` (CFO review B4, B5, B7, B8) | CFO review B4/B5/B7/B8 | jarvis_cfo_review_fixes |
| E441 | Spoken parts glued | Gemini's transcript parts "...about a minute." and "The detailed table..." | the turn is reported | the recorded text reads "...about a minute. The detailed table..." (B5) | CFO review B5 | jarvis_panel (@javascript) |
| E442 | Screen action on the activity page | a turn that put a table on screen | an admin opens the turn page | the row reads "Shown on screen", not "Read"; the sitting list names it "show_table (screen)"; the Lookups counts and the evidence card leave it out (B4) | CFO review B4 | jarvis_activity |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X413 | Id not from this session | Call 9 never looked up | `navigate_to(capital_call, <Call 9 id>)` | nothing opens; "I can only open records from this conversation's answers." | JV: Id not from session | jarvis_wow_isolation |
| X414 | No access, or type not allowed | Fund II was in a lookup, then Meera's access to Fund II is removed; separately `navigate_to(document, <id>)` | each call | "I can't open that for you."; "I can't open that kind of record." | JV: No access | jarvis_wow_isolation |
| X415 | Made-up selector | on Call 4's page | `highlight("#delete-button")` and `highlight("button.btn-danger")` | nothing ringed; browser never queries those strings | JV: Unknown key | jarvis_wow_isolation |
| X416 | Resume past the cap | reconnects used up | Meera clicks Resume Jarvis | "Jarvis has reconnected too many times in this session — start a new one." | JV: Resume after the cap | jarvis_ghost_navigation |
| X417 | Screen tool refused | no lookup `never_ran` exists | Gemini calls `show_chart` for it | refused; a row `show_chart` outcome refused, reason not_shown; a made-up "I've plotted it" can be audited against it (B4) | CFO review B4 | jarvis_cfo_review_fixes |
| X418 | Bare field in query | Meera's session | Gemini calls a list tool with `query: {capital_call_id: 4}` | the answer names `capital_call_id_eq`; recorded error/invalid_arguments (B7) | CFO review B7 | jarvis_cfo_review_fixes |
| H421 | Long list carries words | 60 rows each with a rupee amount | lookup returns | every money cell is replaced by its `_spoken` words, no raw rupee figure reaches the model, the total has words (B2) | CFO review B2 | jarvis_amounts_and_names |
| E444 | Short list keeps both | 3 rows | lookup returns | exact figure and `_spoken` side by side (B2) | CFO review B2 | jarvis_amounts_and_names |
| E445 | KPI in crores | KPI 7,560, denomination crores, INR | lookup returns | `value_spoken` "7,560 crore rupees", never billions (B2) | CFO review B2 | jarvis_amounts_and_names |
| E446 | KPI without a unit | KPI 9,300 with no unit | lookup returns | `value_spoken` "9,300, units not recorded" and the summary says so (B2) | CFO review B2 | jarvis_amounts_and_names |
| E447 | KPI percentage, dollars, count | three KPIs | lookup returns | "12.5 percent", "42 million dollars", "120" (B2) | CFO review B2 | jarvis_amounts_and_names |
| E448 | Fund one | Fund 1, Showcase Fund I, Fund II | resolve "fund one" | Fund 1 alone (B3) | CFO review B3 | jarvis_amounts_and_names |
| E449 | Private Limited | S Pvt Ltd, SS | resolve "S Private Limited" | S Pvt Ltd alone (B3) | CFO review B3 | jarvis_amounts_and_names |
| E450 | Investor A | Investor A, Arjun Mehta | resolve "Investor A" / "Investor C" | A matches as a whole word only; Arjun Mehta never listed (B3) | CFO review B3 | jarvis_amounts_and_names |
| E451 | Page breaks the tie | Fund 1 and Fund I, on Fund I's page | resolve "fund one" | Fund I (B3) | CFO review B3 | jarvis_amounts_and_names |
| X419 | Two exact names | Fund 1 and Fund I, no page | resolve "fund one" | several, asks which (B3) | CFO review B3 | jarvis_amounts_and_names |

---

## Coverage

```mermaid
flowchart LR
    S["33 spec scenarios<br/>(1 spec)"] --> R["Every scenario named in<br/>≥ 1 Spec scenario cell"]
    R --> F["Every row → 1 Cucumber scenario<br/>with '# ID — path' comment"]
```

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Noticing events | 4 | 10 | 1 | 15 |
| 2 Card, Brief me, switches | 4 | 7 | 3 | 14 |
| 3 IC deck | 2 | 5 | 4 | 11 |
| 4 Stage, chart reveal | 2 | 4 | 4 | 10 |
| 5 Ghost navigation | 3 | 3 | 4 | 10 |
| **Total** | **15** | **29** | **16** | **60** |

- `features/security/jarvis_wow_isolation.feature` gathers X403, X404, X407, X408, X409, X410, X412, X413, X414, X415 — other firm, other user, direct requests.
- An edge case found during apply gets a new row here **and** a scenario, never a scenario alone.
