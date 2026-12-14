# Support Assistant Coverage — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the
> defect link in Notes. Row IDs match [business-rules.md](business-rules.md), so a failure maps straight to
> the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step ·
**R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging_in (https://staging…caphive) |
| Accounts | Meera Iyer (Golden Angels company admin, every module); Kiran Rao (Golden Angels employee, Funds + Investors only, access to Golden Angels Fund I only); Arun Shah (advisor with a Golden Angels grant without Deals, and a Blue Peak task); Zoya Khan (LP of Blue Peak Fund I and Golden Angels Open Fund); Priya Nair (CapHive admin, to switch firm features) |
| Second entity | Blue Peak, with its own deal (Nova-like "Blue Peak Deal"), fund, capital call, remittance, journal and task |
| Seed data | The records in [business-rules › Shared setup](business-rules.md#shared-setup): Nova Robotics Series B with 12 pipeline rows; Golden Angels Open Fund with NAVs 31/10, 30/11, 31/12 (draft); Ravi Menon's redemption of 1,000 units; Ravi's side letter with 3 obligations; Capital Call 3 with Ravi's fee lines ₹1,00,000 + ₹18,000; Fund I Q3 2026 statement with the cash check failing; journal JV-17; Ravi's two tasks and one note |
| Two ways to ask | (a) the **Support Assistant** window (press S on any page); (b) an **MCP client** (e.g. Claude Desktop) connected to CapHive with the user's token — ask a developer to connect it and to show you the "list tools" result |
| Switching features | Priya: Entities › Golden Angels › Edit › Permissions (Deals, Open-ended funds, Fund ledger, Account entries); Side-letter agent under Support agents. User modules: Settings › Users › Edit (Meera as admin) |
| Background work | None — each question builds its lookups when asked. The automated catalogue check (H1, X1–X3) is read from the CI run; ask a developer for the link |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Every lookup belongs to an area | CI run of the build | 1. Open the CI run 2. Find "MCP ontology" | Passed | | |
| ☐ | H2 | Meera is offered deal lookups | Meera's MCP client | 1. List tools | Deal and fund lookups listed | | |
| ☐ | H3 | Kiran is not offered deal lookups | Kiran's MCP client | 1. List tools | Fund lookups listed; nothing about deals | | |
| ☐ | H4 | Side-letter lookups follow the agent switch | Side-letter agent on | 1. Meera lists tools | Side-letter lookups listed | | |
| ☐ | H5 | Everyday lookups always offered | Priya turns Deals off | 1. Kiran lists tools | Notifications, tasks and email-template lookups listed | | Turn Deals back on after |
| ☐ | H6 | Find a deal | Meera, assistant | 1. Ask "Find the Nova deal" | Nova Robotics Series B, Open, ₹25 Cr, with a link that opens the deal | | |
| ☐ | H7 | Why a deal is stuck | Meera | 1. Ask "Why is Nova Robotics Series B stuck?" | 12 investors; 5 at "Term sheet sent" idle 15 days; amounts add to ₹18.5 Cr of ₹25 Cr | | |
| ☐ | H8 | Steps for one investor | Meera | 1. Ask "What steps are left for Ravi Menon on Nova Robotics Series B?" | Steps in order with status and due dates | | |
| ☐ | H9 | Tasks about Ravi | Meera | 1. Ask "What is overdue for Ravi Menon?" | "Collect FATCA form" due 28/11/2026 (Meera, To do); "Send Q3 statement" due 30/11/2026 (Kiran, In progress) | | |
| ☐ | H10 | Notes about Ravi, no email | Meera | 1. Same question as H9 | Last note 01/12/2026 by Meera, reminder 10/12/2026; no email address anywhere | | |
| ☐ | H11 | Call's own template | Capital Call 3 has "Call 3 notice" | 1. Ask "Which template did Capital Call 3's notice use?" | "Call 3 notice", from the capital call, enabled, subject and first lines; nothing about an attachment password | | |
| ☐ | H12 | List call templates | Meera | 1. Ask "List our capital call email templates" | Both call templates with subject, enabled, owner | | |
| ☐ | H13 | NAVs with a draft | Open-ended on | 1. Ask "Show Golden Angels Open Fund's NAVs since October" | 31/10, 30/11, 31/12; 31/12 labelled "draft" | | |
| ☐ | H14 | Part-filled redemption | Open-ended on | 1. Ask "Why was Ravi's redemption only part-filled?" | Requested 1,000 units, dealt 600, dealing day 31/12/2026, gate 10% | | |
| ☐ | H15 | Open-ended terms | Open-ended on | 1. Ask "What are the redemption terms of Golden Angels Open Fund?" | Calendars, notice, lock-up 12 months, gate 10%, minimums, early-redemption fee | | |
| ☐ | H16 | Side-letter obligations | Agent on | 1. Ask "What is due under Ravi's side letter?" | 3 obligations; quarterly report next due 15/01/2027 (IR); MFN notice (Legal); fee rebate fulfilled | | |
| ☐ | H17 | Fee rates | Meera | 1. Ask "What fees does Fund I charge Class A?" | Management 2%, setup 1%, carry 20% | | |
| ☐ | H18 | Why a fee is this amount | Meera | 1. Ask "Why is Ravi's fee on Capital Call 3 ₹1,18,000?" | Management Fees ₹1,00,000 + GST on fees ₹18,000 = ₹1,18,000 | | |
| ☐ | H19 | Journals | Fund ledger on | 1. Ask "List Fund I's journals for July–September 2026" | JV-17: payment, submitted, prepared by Kiran, balanced | | |
| ☐ | H20 | Why a statement can't be locked | Account entries on | 1. Ask "Why can't Fund I's Q3 statement be locked?" | Cash check failed: bank ₹4,72,000 vs ledger ₹4,70,000 (₹2,000 apart) | | |
| ☐ | H21 | Admin's tasks unchanged | Meera | 1. Open Tasks | Every Golden Angels task, as before | | |
| ☐ | H22 | Employee's assigned tasks | Kiran | 1. Open Tasks › Assigned to me | "Send Q3 statement" | | |
| ☐ | H23 | Who was told about a pipeline move | Ravi moved to "Due diligence" | 1. Meera asks "Who was notified when Ravi moved to Due diligence on Nova?" | The step-move notice to Meera | | |
| ☐ | H24 | Deal history | Target changed ₹20 Cr → ₹25 Cr | 1. Ask "Who changed Nova's target?" | The change, who and when | | |
| ☐ | H25 | Order's workflow | Ravi's redemption has a journey | 1. Ask "Where is Ravi's redemption in its workflow?" | Journey steps and the current one | | |
| ☐ | H26 | Reads only, logged | Meera | 1. Ask H7 again 2. Open Support Console › Reads (ask a developer if needed) | Nothing in the deal changed; the read is listed | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Account entries off hides only its lookups | Priya turns Account entries off | 1. Meera lists tools | Account-entry lookups gone; capital-call lookups still there | | Restore after |
| ☐ | E2 | Firm switch wins | Deals off for the firm; Meera's module on | 1. Meera lists tools | No deal lookups | | |
| ☐ | E3 | Firm-only area | Open-ended off | 1. Meera lists tools | No open-ended lookups | | |
| ☐ | E4 | Needs Funds too | Open-ended on; a user without Funds | 1. They list tools | No open-ended lookups | | |
| ☐ | E5 | Advisor's grant decides | Arun in Golden Angels | 1. Arun lists tools | No deal lookups | | |
| ☐ | E6 | Group company | A Golden Group admin with Deals | 1. Lists tools | Deal lookups listed | | |
| ☐ | E7 | Switch applies to the next question | Meera's chat open; Open-ended off | 1. Ask H14 2. Priya turns Open-ended on 3. Ask H14 again | First answer: can't look it up; second: the redemption details | | |
| ☐ | E8 | Deal without access | An employee with Deals but no access to Nova | 1. Ask "Find the Nova deal" | Not found | | |
| ☐ | E9 | Idle uses the deal's own threshold | A row idle 10 days; threshold 14 | 1. Ask H7 | That row not called stuck | | |
| ☐ | E10 | Fund's template as fallback | Capital Call 3 has no own template | 1. Ask H11's question | "Golden Angels call notice", from the fund | | |
| ☐ | E11 | No template applies | Both templates disabled | 1. Ask H11's question | Says CapHive's default text is used | | |
| ☐ | E12 | Long note cut | Ravi's note 420 characters | 1. Ask H9's question | Note shown cut with "…", no HTML tags | | |
| ☐ | E13 | Task about nothing | Task "Board pack" with no owner | 1. Ask "List open tasks" | "Board pack" listed | | |
| ☐ | E14 | Long lists capped | 120 tasks | 1. Ask "List every task" | At most 100; the answer says the list was cut | | |
| ☐ | E15 | Date window too long | — | 1. Ask for NAVs over the last 400 days | Asks for a window of at most 366 days, or splits it | | |
| ☐ | E16 | Default window | — | 1. Ask "Show the dealing days" (no dates) | Last 90 days only | | |
| ☐ | E17 | Not an open-ended fund | — | 1. Ask "Redemption terms of Fund I?" | "Golden Angels Fund I is not an open-ended fund" | | |
| ☐ | E18 | Call fees | — | 1. Ask "What fees are set on Capital Call 3?" | "Management Fees", part of capital, 01/04/2026–30/09/2026 | | |
| ☐ | E19 | No fee lines | A remittance without fees | 1. Ask why its fee is ₹0 | No fee lines on this remittance | | |
| ☐ | E20 | Unbalanced journal | Draft journal debits ₹10,500, credits ₹10,000 | 1. Ask H19's question | Imbalance ₹500, not balanced | | |
| ☐ | E21 | Other firm's assigned task hidden | Arun in Golden Angels | 1. Open Tasks › Assigned to me | Blue Peak task not listed | | |
| ☐ | E22 | Other firm's note hidden | Arun wrote a note at Blue Peak | 1. In Golden Angels, open Notes | Only Golden Angels notes | | |
| ☐ | E23 | Statements by fund access | Kiran | 1. Open Financial Statements for Fund I 2. For Fund II | Fund I listed; Fund II empty | | |
| ☐ | E24 | GP dealing days unchanged | Meera | 1. Open Golden Angels Open Fund › Dealing | Every dealing day, as before | | |
| ☐ | E25 | Record with no notices | An obligation | 1. Ask "Who was notified about the MFN obligation?" | None found | | |
| ☐ | E26 | Record with no history | Q3 statement | 1. Ask "Who changed the Q3 statement?" | Says it keeps no change history | | |
| ☐ | E27 | Investor access: admin vs non-admin | Ravi's investor access | 1. Meera asks its history 2. Kiran asks | Meera: history; Kiran: "I couldn't find that record" | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Lookup without an area blocks the build | CI | Ask a developer to show the test | Fails naming the lookup | | |
| ☐ | X2 | Unknown area blocks the build | CI | As X1 | Fails naming the area | | |
| ☐ | X3 | Unknown switch blocks the build | CI | As X1 | Fails naming area and switch | | |
| ☐ | X4 | Deal lookup called by name | Kiran's MCP client | 1. Ask the developer to call the deal pipeline lookup | "unknown tool"; nothing read | | |
| ☐ | X5 | Deal question without Deals | Kiran, assistant | 1. Ask "Why is Nova Robotics Series B stuck?" | e.g. "I can't look up deal records for you here. Want me to pass this to CapHive support?"; no figures | | |
| ☐ | X6 | Made-up call refused | Kiran | Automated only (scripted model) | — | | Mark N/A by hand |
| ☐ | X7 | Another firm's deal | Meera | 1. Ask about Blue Peak's deal by its id | "I couldn't find that record" | | |
| ☐ | X8 | Another firm's call template | Meera | 1. Ask which template Blue Peak's call used, by id | "I couldn't find that record" | | |
| ☐ | X9 | Searching on another firm | Meera's MCP client | 1. Developer searches deals by Blue Peak's firm | Refused, naming the allowed fields | | |
| ☐ | X10 | Wrong record kind for templates | Meera's MCP client | 1. Developer asks the template lookup about a User | Refused, naming the allowed kinds | | |
| ☐ | X11 | Firm template hidden from non-admin | Kiran | 1. Ask "List our KYC email templates" | Entity's KYC template not listed | | |
| ☐ | X12 | Another firm's fund | Meera | 1. Ask for Blue Peak fund's dealing days by id | "I couldn't find that record" | | |
| ☐ | X13 | Investor never sees dealing days | Zoya's MCP client | 1. Ask for Golden Angels Open Fund's dealing days | Empty | | |
| ☐ | X14 | No bank details | Payment instructions set | 1. Ask H15's question | No bank or payment instructions | | |
| ☐ | X15 | Another firm's remittance | Meera | 1. Ask why Blue Peak's remittance fee is what it is, by id | "I couldn't find that record" | | |
| ☐ | X16 | Ledger off, statements on | Fund ledger off | 1. Meera lists tools | No journal lookup; statement lookups present | | |
| ☐ | X17 | Investor opens dealing directly | Zoya signed in | 1. Paste the Open Fund dealing URL | Refused, as before | | |
| ☐ | X18 | Other firm's task over MCP | Arun's MCP client in Golden Angels | 1. List tasks | Blue Peak task absent | | |
| ☐ | X19 | Other firm's note over MCP | Arun's MCP client | 1. List notes | Blue Peak note absent | | |
| ☐ | X20 | Statement of a fund without access | Kiran | 1. Ask why Fund II's Q3 statement can't be locked | "I couldn't find that record" | | |
| ☐ | X21 | Another firm's deal history | Meera | 1. Ask who changed Blue Peak's deal, by id | "I couldn't find that record" | | |
| ☐ | X22 | Unknown record kind | Meera's MCP client | 1. Developer asks history of a "DealActivity" | Refused, naming the allowed kinds | | |
| ☐ | X23 | Record kind in a switched-off area | Deals off | 1. Meera asks who changed Nova | "I couldn't find that record" | | Restore Deals |
| ☐ | X24 | No switch named | Kiran | 1. Ask X5's question | The answer names no setting, switch or permission | | |

---

## UI Journeys

N/A — no screen changes; the Support Assistant window is unchanged. The four list screens are covered by
H21–H22, E21–E24, X17.

---

## Role Sweep

✓ = allowed and works · ✗ = correctly blocked · ! = wrong

| ID | Screen / action | Company admin (Meera) | Employee without Deals (Kiran) | Investor (Zoya) | Other-firm user (Blue Peak) |
|---|---|---|---|---|---|
| R1 | Assistant: deal question | ✓ | ✗ (can't look up) | ✗ (no assistant) | ✗ (not found) |
| R2 | Assistant: open-ended question (area on) | ✓ | ✓ for Fund I's own data only | ✗ | ✗ |
| R3 | Assistant: side-letter question | ✓ | ✓ within firm | ✗ | ✗ |
| R4 | Assistant: fee question | ✓ | ✓ Fund I only | ✗ | ✗ |
| R5 | Assistant: statement / journal question | ✓ | ✓ Fund I only | ✗ | ✗ |
| R6 | Assistant: tasks and notes | ✓ firm | ✓ own + assigned, firm only | ✗ | ✗ |
| R7 | Assistant: email templates | ✓ | ✓ except firm-level templates | ✗ | ✗ |
| R8 | Tasks screen | ✓ | ✓ firm only | — | firm only |
| R9 | Notes screen | ✓ | ✓ firm only | — | firm only |
| R10 | Dealing days screen | ✓ | as before | ✗ | ✗ |
| R11 | Financial statements list | ✓ | Fund I only | — | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — nothing is sent; escalation uses the existing support email | | |
| ☐ | C2 | Dates in answers | Read naturally (e.g. 31/12/2026 for en) | | |
| ☐ | C3 | Narrow / mobile width | Assistant answers with tables scroll inside the window | | |
| ☐ | C4 | Tenant isolation | A Blue Peak user asking about any Golden Angels record by id gets "I couldn't find that record" | | |
| ☐ | C5 | Regression on modified screens | Tasks, Notes, Dealing days, Financial statements still work for the people who used them | | |
| ☐ | C6 | Empty states | A question with nothing to list says so plainly | | |
| ☐ | C7 | Looks like the rest of CapHive | N/A — no screen changes | | |
| ☐ | C8 | Direct link / API without the area | Kiran's MCP client cannot call a deal lookup (X4); Zoya can't open dealing days (X17) | | |
| ☐ | C9 | Support signed in as a client | The Support Assistant is not offered while support is signed in as a client (as before) | | |
| ☐ | C10 | Maker can't approve own change | N/A — nothing is approved or changed | | |
| ☐ | C11 | Names with HTML | A deal named `<b>Test</b>` shows the tags as text in the answer | | |
| ☐ | C12 | Security events | N/A — no privileged action | | |
| ☐ | C13 | Speed | A deal pipeline question on the largest staging firm answers in about the same time as a capital call question | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
