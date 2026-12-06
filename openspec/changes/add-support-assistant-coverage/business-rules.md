# Support Assistant Coverage — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Area gate — Phase 1](#1-area-gate--phase-1)
- [2. Deals, tasks, notes, templates — Phase 2](#2-deals-tasks-notes-templates--phase-2)
- [3. Open-ended funds — Phase 3](#3-open-ended-funds--phase-3)
- [4. Side letters and fees — Phase 3](#4-side-letters-and-fees--phase-3)
- [5. Ledger and statements — Phase 4](#5-ledger-and-statements--phase-4)
- [6. List rules — Phase 1](#6-list-rules--phase-1)
- [7. Record finder and AI clients — Phase 1](#7-record-finder-and-ai-clients--phase-1)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Area gate"]
        G6["6 List rules"]
        G7["7 Record finder<br/>and AI clients"]
    end
    subgraph P2["Phase 2"]
        G2["2 Deals, tasks,<br/>notes, templates"]
    end
    subgraph P3["Phase 3"]
        G3["3 Open-ended funds"]
        G4["4 Side letters<br/>and fees"]
    end
    subgraph P4["Phase 4"]
        G5["5 Ledger and<br/>statements"]
    end
    G1 --> FG["ai/mcp-feature-gating"]
    G7 --> FG
    G7 --> DT["ai/mcp-domain-tools"]
    G2 --> DT
    G3 --> DT
    G4 --> DT
    G5 --> DT
    G6 --> DT
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across
  the whole file.
- **Spec scenario** column: `FG` = ai/mcp-feature-gating, `DT` = ai/mcp-domain-tools.
- **Feature** column, short names:
  - `gate` = `features/api/mcp_feature_gating.feature` (bearer token over `/mcp`)
  - `tools` = `features/api/mcp_domain_tools.feature` (bearer token over `/mcp`)
  - `sa` = `features/ai/support_assistant/coverage_gating.feature` (the chat window, scripted model)
  - `iso` = `features/security/support_assistant_coverage_isolation.feature` (another firm's ids over `/mcp`)
  - `lists` = `features/security/list_scope_fixes.feature` (the screens, in the browser)
  - `drift` = `features/ai/mcp_server/mcp_ontology.feature` (existing drift guard)
- Every scenario carries `# H7 — Happy path: …` above it.
- A section's phase is when its rule lands; a row that needs a lookup from a later phase (e.g. H2's deal
  lookups) is written and run in that later phase — tasks.md names the phase of every row.
- Money in ₹, Indian grouping; dates `dd/mm/yyyy` as the app shows them (`en` locale).

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Golden Angels | Investment Fund; Funds, Deals, Investors, Documents, Account entries on; Open-ended funds on only where a row says so; side-letter agent on |
| Firm (other tenant) | Blue Peak | Investment Fund; same features; its own deal, fund, call, remittance, journal, task |
| Group firm | Golden Group | Group Company; Golden Angels is its child |
| User | Priya Nair | CapHive admin; switches firm features
| User | Meera Iyer | Golden Angels company admin; every module |
| User | Kiran Rao | Golden Angels employee; Funds and Investors only (no Deals); access right on Golden Angels Fund I only |
| User | Arun Shah | Investor advisor; grant into Golden Angels without Deals; also assigned a Blue Peak task |
| User | Zoya Khan | LP (investor persona) of Blue Peak Fund I and of Golden Angels Open Fund |
| Fund | Golden Angels Fund I | Closed-ended; Class A management fee 2%, setup fee 1%, carry 20% |
| Fund | Golden Angels Fund II | Closed-ended; Kiran has no access |
| Fund | Golden Angels Open Fund | Open-ended (evergreen setting); NAVs 31/10, 30/11 (approved), 31/12 (draft); gate 10%; lock-up 12 months; payment instructions set |
| Deal | Nova Robotics Series B (id 41) | Target ₹25 Cr; stagnant_days 14; 12 pipeline rows: 5 at "Term sheet sent" (₹9.0 Cr, idle 15 days), 4 at "Due diligence" (₹6.5 Cr), 3 "Committed" (₹3.0 Cr) |
| Investor | Ravi Menon | Golden Angels investor; commitment ₹1,00,00,000 in Fund I (Class A); redemption 1,000 units in Open Fund on 31/12 |
| Capital call | Capital Call 3 | Fund I; covers 01/04/2026–30/09/2026; call fee "Management Fees", Fees Part Of Capital |
| Remittance | Ravi's remittance in Capital Call 3 | Fee lines: Management Fees ₹1,00,000 + GST on fees ₹18,000 = ₹1,18,000 |
| Side letter | Ravi's side letter | 3 obligations: quarterly report (next due 15/01/2027, IR), MFN notice (ongoing, Legal), fee rebate (one-time, Finance, fulfilled 01/11/2026) |
| Tasks | Ravi's tasks | "Collect FATCA form" due 28/11/2026 (Meera, To do); "Send Q3 statement" due 30/11/2026 (Kiran, In progress) |
| Note | Ravi's note | 01/12/2026, Meera, 420 characters, reminder 10/12/2026 to meera@goldenangels.example |
| Templates | Capital call notices | Fund I template "Golden Angels call notice"; Capital Call 3's own template "Call 3 notice" (where a row says so); entity KYC template |
| Statement | Fund I Q3 2026 | Checks: cash check failed (bank ₹4,72,000 vs ledger ₹4,70,000), balance ✓ |
| Journal | Fund I JV-17 | 15/09/2026, payment, submitted, prepared by Kiran, 2 lines, imbalance ₹0 |

---

## 1. Area gate — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Every lookup has a known area | The catalogue | The drift guard loads it | Every lookup reports an area named in the area map | FG: A lookup without an area is refused at load | drift |
| H2 | Meera's lookups | Meera's token | Lists lookups | Fund and deal lookups listed | FG: User without Deals in a firm with Deals | gate |
| H3 | Kiran's lookups | Kiran's token | Lists lookups | Fund lookups listed; no deal lookups | FG: User without Deals in a firm with Deals | gate |
| H4 | Side letters follow the agent switch | Side-letter agent on | Meera lists lookups | `list_side_letters`, `list_side_letter_obligations` listed | FG: Firm-only area | gate |
| H5 | Ungated lookups always listed | Deals off for Golden Angels | Kiran lists lookups | `list_notifications`, `list_tasks`, `list_notice_templates` listed | FG: Firm without Deals | gate |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Tool-level area | Account entries off for Golden Angels | Meera lists lookups | `list_account_entries`, `explain_account_entry` absent; `list_capital_calls` present | FG: Firm-only area | gate |
| E2 | Firm switch beats user bit | Deals off for the firm; Meera's user bit on | Meera lists lookups | No deal lookups | FG: Firm without Deals | gate |
| E3 | Firm-only feature off | Open-ended funds off | Meera lists lookups | No open-ended lookups | FG: Firm-only area | gate |
| E4 | Needs both | Open-ended on; a user without Funds | They list lookups | No open-ended lookups | FG: Firm-only area | gate |
| E5 | Advisor's grant decides | Arun switched into Golden Angels, grant without Deals | Arun lists lookups | No deal lookups | FG: User without Deals in a firm with Deals | gate |
| E6 | Group company | A Golden Group admin with Deals | Lists lookups | Deal lookups listed (group's switches) | FG: User without Deals in a firm with Deals | gate |
| E7 | Switch changes between questions | Meera's conversation open; Open-ended off | Priya turns it on; Meera asks again | Second question offered open-ended lookups; first answer unchanged | FG: Feature switched on mid-conversation | sa |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Lookup without an area | A test entity file with no `area:` | The catalogue loads | Fails naming the lookup | FG: A lookup without an area is refused at load | drift |
| X2 | Unknown area name | A test entity file with `area: dealz` | The catalogue loads | Fails naming the area and lookup | FG: A lookup without an area is refused at load | drift |
| X3 | Area map names a missing flag | A test area map with `user_flag: enable_dealz` | The area map loads | Fails naming the area and flag | FG: A lookup without an area is refused at load | drift |
| X4 | Gated lookup called by name | Kiran's token | Calls `list_deal_pipeline` | Same JSON-RPC error as an unknown lookup; nothing read | FG: Gated lookup over MCP | gate |
| X5 | Deal question without Deals | Kiran in the chat window | Asks "Why is Nova Robotics Series B stuck?" | Model offered no deal lookup; answer says it can't look up deal records here and offers escalation; no figures | FG: Deal question without Deals | sa |
| X6 | Model invents a gated call | Kiran; scripted model calls `list_deals` | Kiran asks | "unknown tool"; read log has no deal read | FG: Gated lookup over MCP | sa |

---

## 2. Deals, tasks, notes, templates — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | Deals | Meera | `list_deals` with `name_cont: "Nova"` | Nova Robotics Series B, Open, ₹25 Cr, view link `/deals/41` | DT: Why is a deal stuck | tools |
| H7 | Pipeline | Meera | `list_deal_pipeline(deal_id: 41)` | 12 rows; 5 at "Term sheet sent" with days_idle 15; amounts sum to ₹18.5 Cr | DT: Why is a deal stuck | tools |
| H8 | Steps | Meera | `list_deal_steps(deal_id: 41, deal_investor_id: Ravi's row)` | Steps with title, status, due date, in order | DT: Why is a deal stuck | tools |
| H9 | Tasks about an investor | Meera | `list_tasks(record_type: Investor, record_id: Ravi)` | Both tasks with due date, status, assignee | DT: What is overdue for an investor | tools |
| H10 | Notes about an investor | Meera | `list_notes(record_type: Investor, record_id: Ravi)` | The note: date, author, first 300 characters, reminder 10/12/2026; no email address | DT: What is overdue for an investor | tools |
| H11 | Call's own template | Capital Call 3 has "Call 3 notice" | `explain_notice_template(CapitalCall, 3, notify_capital_remittance)` | "Call 3 notice", from "capital call", enabled, subject, first 500 characters; no attachment-password setting | DT: Which template a call notice used | tools |
| H12 | Templates list | Meera | `list_notice_templates` with `for_type_eq: CapitalCall` | Both call templates with subject, enabled, owner | DT: Which template a call notice used | tools |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E8 | Deal without access right | Golden Angels employee with Deals, no access to deal 41 | `list_deals` | Deal 41 not listed | DT: Why is a deal stuck | tools |
| E9 | Idle uses the deal's threshold | A row idle 10 days; stagnant_days 14 | `list_deal_pipeline` | days_idle 10, `stagnant: false` | DT: Why is a deal stuck | tools |
| E10 | Fund's template as fallback | Capital Call 3 has no own template | `explain_notice_template(CapitalCall, 3, …)` | "Golden Angels call notice", from "fund" | DT: Which template a call notice used | tools |
| E11 | No enabled template | Both templates disabled | `explain_notice_template` | "No custom template applies; CapHive's default text is used" | DT: Which template a call notice used | tools |
| E12 | Long note cut | Ravi's note 420 characters | `list_notes` | 300 characters then "…"; plain text, no HTML | DT: What is overdue for an investor | tools |
| E13 | Task without an owner | A general task "Board pack" | `list_tasks` | Listed; "about" shown as "—" | DT: What is overdue for an investor | tools |
| E14 | Limit capped | 120 tasks | `list_tasks(limit: 500)` | 100 rows | DT: What is overdue for an investor | tools |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X7 | Another firm's deal | Blue Peak deal 77 | Meera: `list_deal_pipeline(deal_id: 77)` | "not found or no access" | DT: Another firm's record | iso |
| X8 | Another firm's call template | Blue Peak call | Meera: `explain_notice_template(CapitalCall, Blue Peak's, …)` | "not found or no access" | DT: Another firm's record | iso |
| X9 | Unadvertised search field | — | `list_deals` with `entity_id_eq: Blue Peak` | Refused, naming the allowed fields; no rows | DT: Another firm's record | tools |
| X10 | Record type not allowed | — | `explain_notice_template(User, 1, …)` | Refused, naming the allowed types | DT: Which template a call notice used | tools |
| X11 | Firm template for a non-admin | Kiran; entity KYC template | `explain_notice_template(Entity…)` / `list_notice_templates` | Not listed / "not found or no access" (same as the screen) | DT: Another firm's record | tools |

---

## 3. Open-ended funds — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H13 | NAVs | Open-ended on | `list_fund_navs(Open Fund, 01/10–31/12/2026)` | 3 NAVs with NAV per unit and units; 31/12 labelled draft | DT: Part-filled redemption | tools |
| H14 | Part-filled redemption | Ravi's 1,000-unit redemption; gate 10% dealt 600 | `list_dealing_orders(Open Fund, kind: redemption)` | Requested 1,000, dealt 600, status partially_filled, dealing day 31/12 | DT: Part-filled redemption | tools |
| H15 | Terms | — | `get_evergreen_terms(Open Fund)` | Calendars, notice, lock-up 12 months, gate 10%, minimums, early-redemption fee | DT: Terms without bank details | tools |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E15 | Window too long | — | `list_fund_navs` over 400 days | Refused: at most 366 days | DT: Part-filled redemption | tools |
| E16 | Default window | — | `list_dealing_days(Open Fund)` with no dates | Last 90 days only | DT: Part-filled redemption | tools |
| E17 | Not an open-ended fund | Fund I | `get_evergreen_terms(Fund I)` | "Golden Angels Fund I is not an open-ended fund" | DT: Terms without bank details | tools |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X12 | Another firm's fund | Blue Peak fund | Meera: `list_dealing_days(Blue Peak's)` | "not found or no access" | DT: Another firm's record | iso |
| X13 | Dealing days to an investor | Zoya's token (LP of Open Fund; her firm has MCP on) | `list_dealing_days(Open Fund)` | Empty list | DT: Dealing days not listed to investors | iso |
| X14 | No bank details | Payment instructions set | `get_evergreen_terms` | No payment instructions in the result | DT: Terms without bank details | tools |

---

## 4. Side letters and fees — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H16 | Obligations | Ravi's side letter | `list_side_letter_obligations` for it | 3 obligations: type, next due, owner team, review status, status, fulfilment count | DT: What is due under a side letter | tools |
| H17 | Fee rates | Fund I | `list_fee_rates(Fund I)` | Class A: management 2%, setup 1%, carry 20% | DT: Why is a call fee this amount | tools |
| H18 | Remittance fee lines | Ravi's remittance in Call 3 | `explain_remittance_fees` | Management Fees ₹1,00,000 + GST on fees ₹18,000 = ₹1,18,000 | DT: Why is a call fee this amount | tools |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E18 | Call fees | Capital Call 3 | `list_call_fees(Call 3)` | "Management Fees", Fees Part Of Capital, 01/04–30/09/2026 | DT: Why is a call fee this amount | tools |
| E19 | No fee lines | A remittance with no fees | `explain_remittance_fees` | ₹0 with "no fee lines on this remittance" | DT: Why is a call fee this amount | tools |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X15 | Another firm's remittance | Blue Peak remittance | Meera: `explain_remittance_fees` | "not found or no access" | DT: Another firm's record | iso |

---

## 5. Ledger and statements — Phase 4

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H19 | Journals | Fund ledger on | `list_ledger_journals(Fund I, 01/07–30/09/2026)` | JV-17: payment, submitted, prepared by Kiran, lines by account, imbalance ₹0 | DT: Why a statement can't be locked | tools |
| H20 | Statement checks | Q3 statement | `get_statement_checks(Q3)` | Cash check failed: bank ₹4,72,000 vs ledger ₹4,70,000 (₹2,000 apart); balance passed | DT: Why a statement can't be locked | tools |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E20 | Unbalanced journal | A draft journal: debits ₹10,500, credits ₹10,000 | `list_ledger_journals` | Imbalance ₹500, "not balanced" | DT: Why a statement can't be locked | tools |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X16 | Ledger off, statements on | Fund ledger off; account entries on | Meera lists lookups | No journal lookup; statement lookups listed | FG: Firm-only area | gate |

---

## 6. List rules — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H21 | Admin's tasks unchanged | Meera | Opens Tasks | Every Golden Angels task, as before | DT: Task assigned in another firm | lists |
| H22 | Employee's assigned tasks | Kiran | Opens Tasks › Assigned to me | "Send Q3 statement" | DT: Task assigned in another firm | lists |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E21 | Task assigned in another firm | Arun assigned a Blue Peak task; working in Golden Angels | Opens Tasks › Assigned to me | Blue Peak task not listed | DT: Task assigned in another firm | lists |
| E22 | Note written in another firm | Arun wrote a note at Blue Peak; now in Golden Angels (non-admin) | Opens Notes | Only his Golden Angels notes | DT: Note written in another firm | lists |
| E23 | Statements by fund access | Kiran (Fund I only); Q3 statements for Fund I and Fund II | `list_financial_statements` | Fund I's statement only (the screens already refuse Fund II) | DT: Statement of a fund without access | iso |
| E24 | GP dealing days unchanged | Meera; dealing day 29/01/2027 | Opens Open Fund › Dealing | 29/01/2027 listed, as before | DT: Dealing days not listed to investors | lists |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X17 | Investor opens dealing days directly | Zoya signed in | Visits `/funds/:id/evergreen/dealing` | Refused (as before) | DT: Dealing days not listed to investors | lists |
| X18 | Other firm's task over MCP | Arun's token in Golden Angels | `list_tasks` | Blue Peak task absent | DT: Task assigned in another firm | iso |
| X19 | Other firm's note over MCP | Arun's token in Golden Angels | `list_notes` | Blue Peak note absent | DT: Note written in another firm | iso |
| X20 | Statement of a fund without access | Kiran | `get_statement_checks(Fund II Q3)` | "not found or no access" | DT: Statement of a fund without access | iso |

---

## 7. Record finder and AI clients — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H23 | Pipeline move notices | Ravi moved to "Due diligence" on deal 41; step notifies employees | `list_notifications(DealInvestor, Ravi's row)` | The step-move notice to Meera | DT: Who was notified about a pipeline move | tools |
| H24 | Deal history | Deal 41's target changed ₹20 Cr → ₹25 Cr | `list_record_history(Deal, 41)` | The change, who, when | DT: Who was notified about a pipeline move | tools |
| H25 | Dealing day workflow | Open Fund's dealing day 29/01/2027 (its journey starts with the day) | `get_workflow_status(DealingDate, 29/01/2027)` | "Evergreen Dealing Date" journey, its steps to "Close dealing date" and the current step | DT: Who was notified about a pipeline move | tools |
| H26 | Reads only, logged | Meera in the chat window; scripted model calls `list_deal_pipeline` | Meera asks | No business record changed; the read log has the call | DT: Nothing changes | sa |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E25 | Type with no notices | An obligation | `list_notifications(SideLetterObligation, …)` | Empty list | DT: Who was notified about a pipeline move | tools |
| E26 | Type with no history | Q3 statement | `list_record_history(FinancialStatement, …)` | "FinancialStatement keeps no change history" | DT: Who was notified about a pipeline move | tools |
| E27 | Investor access: admin vs non-admin | Ravi's investor access | Meera / Kiran: `list_record_history(InvestorAccess, …)` | Meera: history; Kiran: "not found or no access" (as on screen) | DT: Another firm's record | tools |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X21 | Another firm's deal history | Blue Peak deal 77 | Meera: `list_record_history(Deal, 77)` | "not found or no access" | DT: Another firm's record | iso |
| X22 | Type not in the list | — | `list_record_history(DealActivity, 1)` / `(Kernel, 1)` | Refused, naming the allowed types; nothing constantized | DT: Who was notified about a pipeline move | tools |
| X23 | Type in a closed area | Deals off for Golden Angels; deal 41 exists | `list_record_history(Deal, 41)` | "not found or no access" | FG: Deal history in a firm without Deals | gate |
| X24 | Prompt names no switch | Kiran (no Deals) | Asks any question | The system prompt and answer name no area, switch or permission | FG: Deal question without Deals | sa |

---

## Coverage

| Group | Phase | H | E | X | Features |
|---|---|---|---|---|---|
| 1 Area gate | 1 | H1–H5 | E1–E7 | X1–X6 | drift, gate, sa |
| 2 Deals, tasks, notes, templates | 2 | H6–H12 | E8–E14 | X7–X11 | tools, iso |
| 3 Open-ended funds | 3 | H13–H15 | E15–E17 | X12–X14 | tools, iso |
| 4 Side letters and fees | 3 | H16–H18 | E18–E19 | X15 | tools, iso |
| 5 Ledger and statements | 4 | H19–H20 | E20 | X16 | tools, gate |
| 6 List rules | 1 | H21–H22 | E21–E24 | X17–X20 | lists, iso |
| 7 Record finder and AI clients | 1 | H23–H26 | E25–E27 | X21–X24 | tools, sa, iso, gate |
| **Total** | | **26** | **27** | **24** | **77 scenarios** |
