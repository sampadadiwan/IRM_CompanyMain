# Compliance: trust, daily use and on-screen help — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · Specs (written after this design is approved)

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Accepted breaches — Phase 1](#1-accepted-breaches--phase-1)
- [2. Approvals — Phase 1](#2-approvals--phase-1)
- [3. Notices and digest — Phase 1](#3-notices-and-digest--phase-1)
- [4. Room left — Phase 2](#4-room-left--phase-2)
- [5. Failing names and fix links — Phase 2](#5-failing-names-and-fix-links--phase-2)
- [6. Needs you — Phase 2](#6-needs-you--phase-2)
- [7. On-screen help — Phase 3](#7-on-screen-help--phase-3)
- [8. Assistant lookups and ontology — Phase 4](#8-assistant-lookups-and-ontology--phase-4)
- [Coverage](#coverage)

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1 — trust"]
        G1["1 Accepted breaches"]
        G2["2 Approvals"]
        G3["3 Notices"]
    end
    subgraph P2["Phase 2 — daily use"]
        G4["4 Room left"]
        G5["5 Failing names"]
        G6["6 Needs you"]
    end
    subgraph P3["Phase 3 — help"]
        G7["7 On-screen help"]
    end
    subgraph P4["Phase 4 — assistants"]
        G8["8 Lookups"]
    end
    G8 --> AL["assistant-lookups"]
    G1 --> CM["compliance-monitoring"]
    G3 --> CM
    G4 --> CM
    G5 --> CM
    G6 --> CM
    G2 --> AP["approvals"]
    G7 --> SH["on-screen-help"]
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error case. IDs belong to this file; code comments give its path.
- **Spec** column: CM = compliance-monitoring, AP = approvals, SH = on-screen-help, FP = fund-pack-setup, AL = assistant-lookups.
- **Feature** column: file under `features/funds/compliance/`, `features/security/` or `features/ai/mcp_server/`.
- Percentages are compared as displayed, to 2 decimals. Dates are the firm's local dates.

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Horizon Capital | Compliance on, Asia/Kolkata |
| Other firm | Outside Capital | Compliance on; its own fund and request |
| Editor and owner | Meera | Compliance owner |
| Approver | Rahul | Company admin |
| Employee | Arjun | Can see Growth Fund I only |
| Fund | Horizon Growth Fund I | SEBI Category II; corpus ₹300.00 cr, expenses ₹30.00 cr, investable ₹270.00 cr; Acme Foods ₹72.00 cr |
| Fund | Horizon Growth Fund II | SEBI Category II; corpus ₹290.00 cr, expenses ₹20.00 cr, investable ₹270.00 cr; Nila Foods ₹65.00 cr |
| Fund | GIFT Opportunities Fund | IFSCA Restricted Scheme; INR, limits in USD |
| Investors in Fund I | Kavya Rao ₹0.50 cr; Arun Mehta ₹0.60 cr | Minimum ₹1.00 cr |
| Accepted item | Minimum investment, Fund I | Kavya accepted 12/11/2026, review on 10/02/2027 |

## 1. Accepted breaches — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | New name reopens | Kavya accepted | Arun commits ₹0.60 cr; run on 26/12/2026 | Item Open, "New: Arun Mehta", fix by 25/01/2027 | CM: New name reopens | accepted_breaches |
| H2 | Same names stay accepted | Kavya accepted | Run with no change | Stays Explained; no notice | CM: Unchanged stays accepted | accepted_breaches |
| H3 | Review date reached | Review on 10/02/2027 | Morning of 10/02/2027 | Open, "Review date reached", fix by 12/03/2027 | CM: Review date reopens | accepted_breaches |
| H4 | Accepted leaves open counts | 2 open, 1 explained | Open Home and Register | Open = 2; Explained tab = 1 | CM: Accepted is not open | accepted_breaches |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Accepted name worse, not the worst | A ₹0.50 cr and C ₹0.40 cr accepted | A falls to ₹0.45 cr | Reopens, "Worse: A" | CM: Accepted name worse | accepted_breaches |
| E2 | Accepted name better | Kavya accepted at ₹0.50 cr | Rises to ₹0.70 cr | Stays Explained | CM: Unchanged stays accepted | accepted_breaches |
| E3 | One of two names fixed | Kavya and Arun accepted | Arun rises to ₹1.00 cr | Stays Explained with Kavya | CM: Unchanged stays accepted | accepted_breaches |
| E4 | Name swapped | Kavya accepted | Kavya fixed, Arun fails | Reopens, "New: Arun Mehta" | CM: New name reopens | accepted_breaches |
| E5 | Second company over a single limit | Acme accepted at 26.67% | Nila reaches 26.00% in the same fund | Reopens, "New: Nila Foods" | CM: New name reopens | accepted_breaches |
| E6 | Passed fix-by while accepted | Fix by 05/12/2026, accepted | Morning of 06/12/2026 | No overdue notice; not overdue | CM: Accepted is not overdue | accepted_breaches |
| E7 | Reopened item can escalate again | Escalated once, accepted, reopened | Day after the new fix-by | Escalated once more | CM: Reopen restarts the clock | accepted_breaches |
| E8 | Day before review | Review on 10/02/2027 | Morning of 09/02/2027 | Stays Explained | CM: Review date reopens | accepted_breaches |
| E9 | Review job runs twice | Reopened this morning | Job runs again | One reopening, one notice | CM: Review date reopens | accepted_breaches |
| E10 | Accepted before this change | No review date stored | New name fails | Reopens; before that shows "No review date" | CM: Older acceptances | accepted_breaches |
| E11 | More than 500 failing | 500 names listed of 510 accepted | 511 fail | Reopens, "1 more than accepted" | CM: Very long lists | accepted_breaches |
| E12 | Can't check while accepted | Kavya accepted | Run shows Could not check | Stays Explained; reported as stopped | CM: Could not check keeps the item | accepted_breaches |
| E13 | Record-time: later record passes | Investment 1 breached when made | Investment 2 passes | Item stays open for investment 1 | CM: Record-time breach stands | accepted_breaches |
| E14 | Record-time: later record fails | Investment 1 accepted | Investment 2 breaches | Reopens, "New: investment 2" | CM: Record-time breach stands | accepted_breaches |
| E15 | Record-time: failing record deleted | Investment 1 breached | It is deleted; next run | Closes, "Record deleted" | CM: Record-time breach stands | accepted_breaches |
| E16 | Calendar | Two open, one explained item | Open the fund calendar | Only the open items are deadlines | CM: Accepted is not open | accepted_breaches |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Review date missing or not after today | Item open | Send with today's date | "Choose a review date after today" | CM: Review date rules | accepted_breaches |
| X2 | Review date too far | Item open | Send with a date 13 months ahead | "Choose a date within 12 months" | CM: Review date rules | accepted_breaches |

## 2. Approvals — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H5 | All six kinds listed | One pending request of each kind | Rahul opens Approvals | Six rows, oldest first | AP: Every kind is listed | approvals |
| H6 | Approve a limit change | 25% → 20% on Fund II | Rahul reviews and approves | 20% applies from the next run | AP: Approve from the list | approvals |
| H7 | Reject with a reason | Detach request | Rahul rejects, "Audit in March" | Pack stays; Meera sees the reason | AP: Reject needs a reason | approvals |
| H8 | Effect shown first | 25% → 20%, latest 24.07% | Open the request | "This fund would breach: 24.07% > 20.00%" | AP: Effect before deciding | approvals |
| H9 | Notice opens the request | Request sent | Rahul clicks the notice | The request opens | AP: Notice opens the request | approvals |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E17 | Only approver | Rahul is the only approver and asked | Opens his request | Can approve; warned it is labelled Self-approved | AP: Own request | approvals |
| E18 | Classification effect | Restricted → Venture Capital Scheme | Open the request | Lists checks that start and stop | AP: Effect before deciding | approvals |
| E19 | Breach cleared while waiting | Explanation pending | Run passes | Request withdrawn, "No longer needed" | AP: Request no longer needed | approvals |
| E20 | Pack detached while waiting | Limit change pending | Detach is approved | Limit change withdrawn | AP: Request no longer needed | approvals |
| E21 | Requester's own view | Meera asked | Meera opens Approvals | Her request shows "Waiting for Rahul"; no buttons | AP: Own request | approvals |
| E22 | Double click | Pending request | Approve twice | Applied once; "Already decided" | AP: Decided once | approvals |
| E54 | Names changed while reviewing | Review shows Kavya only | A run adds Arun, then Approve | Not approved: "The names have changed. Look again" | AP: Approve what you saw | approvals |
| E23 | No result yet | Fund never run | Open a limit request | "No result yet, so the effect isn't known" | AP: Effect before deciding | approvals |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X3 | Reject without a reason | Pending request | Reject, blank reason | "Say why you are rejecting this" | AP: Reject needs a reason | approvals |
| X4 | Approve after the breach closed | Closed item, old page open | Approve | Refused, "No longer needed"; item stays Closed | AP: Request no longer needed | approvals |
| X5 | Unknown classification | Fund II | Direct request "Category 9" | "Choose a classification from this pack" | FP: Classification from the list | approvals |
| X6 | Own request, others can approve | Meera is also an approver | Approves her own | "Another approver must approve your request" | AP: Own request | approvals |
| X7 | Fund not visible | Vikram is an approver without GIFT Opportunities | Opens Approvals; direct request | Its request not listed; refused | AP: Fund access applies | security/compliance_tenant_isolation |
| X8 | Other firm | Outside Capital's request | Rahul opens it directly | Refused | AP: Fund access applies | security/compliance_tenant_isolation |
| X9 | Editor is not an approver | Editor only | Direct approve | Refused | AP: Fund access applies | security/compliance_tenant_isolation |

## 3. Notices and digest — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H10 | Stopped check in the digest | Worked yesterday | No USD rate today | "Stopped: Minimum investment — no USD rate" with a link | CM: Stopped checks in the digest | notifications_digest |
| H11 | Lines link and group by fund | Changes in two funds | Digest sent | Two fund headings; each line opens its record | CM: Digest lines link | notifications_digest |
| H12 | Reopened in the digest | Arun is new | Digest sent | "Reopened: Arun Mehta is new" | CM: Reopened in the digest | notifications_digest |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E24 | Still stopped next day | Told yesterday | Digest sent | Not repeated; stays in Needs you | CM: Stopped checks in the digest | notifications_digest |
| E25 | Never worked | First run can't check | Digest sent | Listed once as stopped | CM: Stopped checks in the digest | notifications_digest |
| E26 | Old notice in the queue | Lines are plain text | Email sent | Sends; lines have no links | CM: Digest lines link | notifications_digest |
| E27 | Becomes close to limit | 22.00% yesterday | 24.07% today | "Close to limit: ₹2.50 cr left", once | CM: Close to limit in the digest | notifications_digest |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X10 | Recipient can't see a fund | Digest user sees Fund I only | Digest sent | No Fund II lines | CM: Digest respects fund access | notifications_digest |

## 4. Room left — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H13 | Close to limit | Nila ₹65.00 cr ÷ ₹270.00 cr | Open Fund II | Pass, "Close to limit", ₹2.50 cr left | CM: Close to limit | room_left |
| H14 | Over the limit | Acme ₹72.00 cr | Open Fund I | Breach, "₹4.50 cr over" | CM: Room is shown | room_left |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E28 | Exactly 90% | 22.50% of 25% | Open the fund | Close to limit | CM: Close to limit | room_left |
| E29 | Just under 90% | 22.49% | Open the fund | Pass, not flagged | CM: Close to limit | room_left |
| E30 | Exactly at the limit | 25.00% | Open the fund | Pass, close, ₹0.00 left | CM: Close to limit | room_left |
| E31 | Minimum limit exactly met | Sponsor ₹5.00 cr of ₹5.00 cr | Open the fund | "₹0.00 cr above the minimum"; not flagged | CM: Minimums are not flagged | room_left |
| E32 | Count limit | 900 of 1,000 investors | Open the fund | Close, "100 left" | CM: Close to limit | room_left |
| E33 | Stricter limit approved | Limit 24.00%, Acme ₹60.00 cr (22.22%) | Run | ₹4.80 cr left, worked out on 24.00%; close | CM: Room uses the fund's limit | room_left |
| E34 | Limit of zero | Pack limit 0 | Figure 0 | Pass; not flagged | CM: Close to limit | room_left |
| E35 | Per-investor check | All 41 above the minimum | Open the fund | Room shows "—" with a tooltip | CM: Checks without room | room_left |
| E36 | Limit in USD | Fund in INR, a fixed limit of USD 5,000,000 | Open the fund | Room in USD: "USD 7,048,193 above the minimum" | CM: Room is shown | room_left |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X11 | Could not check | NAV missing | Open the fund | No room; "NAV is missing" | CM: Checks without room | room_left |

## 5. Failing names and fix links — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H15 | Names with fix links | Kavya and Arun below ₹1.00 cr | Open the item | Two rows: short ₹0.50 cr and ₹0.40 cr; "Open commitment" | CM: Failing names link to the fix | failing_names |
| H16 | New and accepted marked | Kavya accepted, Arun new | Open the item | Kavya "Accepted", Arun "New", new first | CM: Failing names link to the fix | failing_names |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E37 | More than 20 | 35 fail | Open the item | 20 rows and "Show all 35" | CM: Very long lists | failing_names |
| E38 | Result stored before this change | No names stored | Open an old result | Old layout, no error | CM: Older results | failing_names |
| E39 | Investor renamed | Accepted under the old name | Run | Not treated as new | CM: New name reopens | failing_names |
| E40 | Missing signed document | IC note missing | Open the item | "Upload document" on that investment | CM: Failing names link to the fix | failing_names |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X12 | Record deleted since the run | Arun's commitment deleted | Open the item | Name shown, "Deleted since this run", no link | CM: Older results | failing_names |
| X13 | No access to loans | Failing name is a loan | User without loan access opens the item | Name shown, no link | CM: Links respect access | security/compliance_tenant_isolation |

## 6. Needs you — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H17 | Approver's list | Every kind of row in the mock | Rahul opens Home | Overdue, reopened, requests, stopped, facts, in that order; one button each | CM: Needs you lists my work | needs_you |
| H18 | Nothing to do | No open work | Open Home | "Nothing needs you" and the next run | CM: Needs you when empty | needs_you |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E41 | Assigned to someone else | Arjun's item, not overdue | Meera opens Home | Not listed | CM: Needs you lists my work | needs_you |
| E42 | Someone else's overdue item | Arjun's item, 22 days late | Owner or approver opens Home | Listed, "with Arjun" | CM: Needs you lists my work | needs_you |
| E43 | More than eight rows | 13 things to do | Open Home | Eight rows and "See all" for each kind | CM: Needs you stays short | needs_you |
| E44 | Setup not finished | Step 3 of 8 | Open Home | Getting started first, then Needs you | CM: Needs you and setup | needs_you |
| E45 | Viewer only | Can view, not edit | Open Home | Only items assigned to them | CM: Needs you lists my work | needs_you |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X14 | Fund not visible | Work in GIFT Opportunities, which Vikram can’t see | Vikram opens Home | Nothing from GIFT Opportunities | CM: Needs you respects access | security/compliance_tenant_isolation |

## 7. On-screen help — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H19 | Page guide everywhere (removed 2026-12-28: Key concepts replaces the page guides) | Every compliance page | Click "How this page works" | Popup: purpose, what to do, example, words | SH: Every page has a guide | on_screen_help |
| H20 | Tooltips everywhere | Every compliance page | Check headers, cards and labels | Each has a tooltip | SH: Every column is explained | on_screen_help |
| H21 | Meanings popup | A list with results | Click "What do these mean?" | Each result: meaning and what to do | SH: Results are explained | on_screen_help |
| H22 | Before-you-click popup | Monitoring is on | Turn monitoring off | Says what stops and what is kept; Cancel changes nothing | SH: Actions say what happens | on_screen_help |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E46 | Guide from a hub tab (removed 2026-12-28: Key concepts replaces the page guides) | Duties tab in the hub | Open its guide | The Duties guide opens | SH: Every page has a guide | on_screen_help |
| E47 | Guide on the fund page (removed 2026-12-28: Key concepts replaces the page guides) | Fund page, Compliance tab | Open the guide | The Fund guide opens | SH: Every page has a guide | on_screen_help |
| E48 | Viewer's guide (removed 2026-12-28: Key concepts replaces the page guides) | Can't edit | Open the guide | Says who can make changes | SH: Guide fits the role | on_screen_help |
| E49 | Phone width | 390 px screen | Open a guide | Fits; tooltips open on tap | SH: Every page has a guide | on_screen_help |
| E50 | Keyboard | No mouse | Tab to a tooltip and a popup | Both open; focus returns on close | SH: Help works by keyboard | on_screen_help |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X15 | Unknown page name | Direct request | `/compliance/help/unknown` | Not found | SH: Every page has a guide | on_screen_help |
| X16 | Investor asks for help | Investor role | `/compliance/help/home` | Refused | SH: Help is for compliance users | security/compliance_tenant_isolation |

## 8. Assistant lookups and ontology — Phase 4

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H23 | What is open | 2 open, 1 explained | `list_compliance_items`, state open | 2 items with fix-by date and link | AL: Open and explained are separate | mcp_compliance_tools |
| H24 | Who is failing | Kavya accepted, Arun new | `get_compliance_item` | Both names, shortfall, which is new | AL: Failing names | mcp_compliance_tools |
| H25 | Close to a limit | Nila at 24.07% | `list_compliance_limits`, close true | Fund II, "₹2.50 cr left" | AL: Room left | mcp_compliance_tools |
| H26 | Duties and requests | 1 duty due, 3 requests | `list_compliance_duties`, `list_compliance_requests` | Same rows as the screens | AL: Same rows as the screens | mcp_compliance_tools |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E51 | Nothing monitored | Fund has no pack | `list_compliance_limits` for it | "Not monitored", never "compliant" | AL: Never says compliant | mcp_compliance_tools |
| E52 | Old results | Last run 3 days ago | Any limits lookup | Run date returned and marked out of date | AL: Results carry their date | mcp_compliance_tools |
| E53 | Ontology matches the models | All four files | Drift check runs | Every field and value exists | AL: Ontology matches the app | mcp_ontology |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X17 | Unknown filter | — | Filter by `severity_eq` | Refused with the valid names; never unfiltered rows | AL: Unknown filters are refused | mcp_compliance_tools |
| X18 | No compliance access | User without Compliance | List the tools; call one | Not offered; refused | AL: Same access as the screens | security/compliance_tenant_isolation |
| X19 | Investor or advisor | Acting as an investor | Call one | Refused | AL: Same access as the screens | security/compliance_tenant_isolation |
| X20 | Fund not visible, or other firm | Arjun; Outside Capital | Ask for Fund II, or its item id | No rows; not found | AL: Same access as the screens | security/compliance_tenant_isolation |

## Coverage

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Accepted breaches | 4 | 16 | 2 | 22 |
| 2 Approvals | 5 | 8 | 7 | 20 |
| 3 Notices and digest | 3 | 4 | 1 | 8 |
| 4 Room left | 2 | 9 | 1 | 12 |
| 5 Failing names | 2 | 4 | 2 | 8 |
| 6 Needs you | 2 | 5 | 1 | 8 |
| 7 On-screen help | 4 | 5 | 2 | 11 |
| 8 Assistant lookups | 4 | 3 | 4 | 11 |
| **Total** | **26** | **54** | **20** | **100** |
