# Compliance: trust, daily use and on-screen help — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail. For a Fail, put the defect link in Notes.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging |
| Accounts | Meera (editor and owner), Rahul (approver), Arjun (one fund only), a viewer, an investor |
| Second firm | A user of another firm with Compliance on |
| Seed data | The [shared setup](business-rules.md#shared-setup): funds, investors and amounts exactly as listed |
| Background work | **Run now** on the fund runs the checks. For the 08:00 emails and review dates, ask a developer to run the morning job |

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | New name reopens | Kavya accepted | 1. Arun commits ₹0.60 cr; run on 26/12/2026 | Item Open, "New: Arun Mehta", fix by 25/01/2027 | | |
| ☐ | H2 | Same names stay accepted | Kavya accepted | 1. Run with no change | Stays Explained; no notice | | |
| ☐ | H3 | Review date reached | Review on 10/02/2027 | 1. Morning of 10/02/2027 | Open, "Review date reached", fix by 12/03/2027 | | |
| ☐ | H4 | Accepted leaves open counts | 1 open, 1 explained | 1. Open Home and Register | Open = 1; Explained tab = 1 | | |
| ☐ | H5 | All six kinds listed | One pending request of each kind | 1. Rahul opens Approvals | Six rows, oldest first | | |
| ☐ | H6 | Approve a limit change | 25% → 20% on Fund II | 1. Rahul reviews and approves | 20% applies from the next run | | |
| ☐ | H7 | Reject with a reason | Detach request | 1. Rahul rejects, "Audit in March" | Pack stays; Meera sees the reason | | |
| ☐ | H8 | Effect shown first | 25% → 20%, latest 24.07% | 1. Open the request | "This fund would breach: 24.07% > 20.00%" | | |
| ☐ | H9 | Notice opens the request | Request sent | 1. Rahul clicks the notice | The request opens | | |
| ☐ | H10 | Stopped check in the digest | Worked yesterday | 1. No USD rate today | "Stopped: Minimum investment — no USD rate" with a link | | |
| ☐ | H11 | Lines link and group by fund | Changes in two funds | 1. Digest sent | Two fund headings; each line opens its record | | |
| ☐ | H12 | Reopened in the digest | Arun is new | 1. Digest sent | "Reopened: Arun Mehta is new" | | |
| ☐ | H13 | Close to limit | Nila ₹65.00 cr ÷ ₹270.00 cr | 1. Open Fund II | Pass, "Close to limit", ₹2.50 cr left | | |
| ☐ | H14 | Over the limit | Acme ₹72.00 cr | 1. Open Fund I | Breach, "₹4.50 cr over" | | |
| ☐ | H15 | Names with fix links | Kavya and Arun below ₹1.00 cr | 1. Open the item | Two rows: short ₹0.50 cr and ₹0.40 cr; "Open commitment" | | |
| ☐ | H16 | New and accepted marked | Kavya accepted, Arun new | 1. Open the item | Kavya "Accepted", Arun "New", new first | | |
| ☐ | H17 | Approver's list | The five rows in the mock | 1. Rahul opens Home | Five rows in order, one button each | | |
| ☐ | H18 | Nothing to do | No open work | 1. Open Home | "Nothing needs you" and the next run | | |
| ☐ | H19 | Page guide everywhere | Every compliance page | 1. Click "How this page works" | Popup: purpose, what to do, example, words | | |
| ☐ | H20 | Tooltips everywhere | Every compliance page | 1. Check headers, cards and labels | Each has a tooltip | | |
| ☐ | H21 | Meanings popup | A list with results | 1. Click "What do these mean?" | Each result: meaning and what to do | | |
| ☐ | H22 | Before-you-click popup | Monitoring is on | 1. Turn monitoring off | Says what stops and what is kept; Cancel changes nothing | | |
| ☐ | H23 | What is open | 2 open, 1 explained | 1. `list_compliance_items`, state open | 2 items with fix-by date and link | | |
| ☐ | H24 | Who is failing | Kavya accepted, Arun new | 1. `get_compliance_item` | Both names, shortfall, which is new | | |
| ☐ | H25 | Close to a limit | Nila at 24.07% | 1. `list_compliance_limits`, close true | Fund II, "₹2.50 cr left" | | |
| ☐ | H26 | Duties and requests | 1 duty due, 3 requests | 1. `list_compliance_duties`, `list_compliance_requests` | Same rows as the screens | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Accepted name worse, not the worst | A ₹0.50 cr and C ₹0.40 cr accepted | 1. A falls to ₹0.45 cr | Reopens, "Worse: A" | | |
| ☐ | E2 | Accepted name better | Kavya accepted at ₹0.50 cr | 1. Rises to ₹0.70 cr | Stays Explained | | |
| ☐ | E3 | One of two names fixed | Kavya and Arun accepted | 1. Arun rises to ₹1.00 cr | Stays Explained with Kavya | | |
| ☐ | E4 | Name swapped | Kavya accepted | 1. Kavya fixed, Arun fails | Reopens, "New: Arun Mehta" | | |
| ☐ | E5 | Second company over a single limit | Acme accepted at 26.67% | 1. Nila reaches 26.00% in the same fund | Reopens, "New: Nila Foods" | | |
| ☐ | E6 | Passed fix-by while accepted | Fix by 05/12/2026, accepted | 1. Morning of 06/12/2026 | No overdue notice; not overdue | | |
| ☐ | E7 | Reopened item can escalate again | Escalated once, accepted, reopened | 1. Day after the new fix-by | Escalated once more | | |
| ☐ | E8 | Day before review | Review on 10/02/2027 | 1. Morning of 09/02/2027 | Stays Explained | | |
| ☐ | E9 | Review job runs twice | Reopened this morning | 1. Job runs again | One reopening, one notice | | |
| ☐ | E10 | Accepted before this change | No review date stored | 1. New name fails | Reopens; before that shows "No review date" | | |
| ☐ | E11 | More than 500 failing | 500 names listed of 510 accepted | 1. 511 fail | Reopens, "1 more than accepted" | | |
| ☐ | E12 | Can't check while accepted | Kavya accepted | 1. Run shows Could not check | Stays Explained; reported as stopped | | |
| ☐ | E13 | Record-time: later record passes | Investment 1 breached when made | 1. Investment 2 passes | Item stays open for investment 1 | | |
| ☐ | E14 | Record-time: later record fails | Investment 1 accepted | 1. Investment 2 breaches | Reopens, "New: investment 2" | | |
| ☐ | E15 | Record-time: failing record deleted | Investment 1 breached | 1. It is deleted; next run | Closes, "Record deleted" | | |
| ☐ | E16 | Calendar | One open, one explained item | 1. Open the fund calendar | Only the open item is a deadline | | |
| ☐ | E17 | Only approver | Rahul is the only approver and asked | 1. Opens his request | Can approve; warned it is labelled Self-approved | | |
| ☐ | E18 | Classification effect | Restricted → Venture Capital Scheme | 1. Open the request | Lists checks that start and stop | | |
| ☐ | E19 | Breach cleared while waiting | Explanation pending | 1. Run passes | Request withdrawn, "No longer needed" | | |
| ☐ | E20 | Pack detached while waiting | Limit change pending | 1. Detach is approved | Limit change withdrawn | | |
| ☐ | E21 | Requester's own view | Meera asked | 1. Meera opens Approvals | Her request shows "Waiting for Rahul"; no buttons | | |
| ☐ | E22 | Double click | Pending request | 1. Approve twice | Applied once; "Already decided" | | |
| ☐ | E23 | No result yet | Fund never run | 1. Open a limit request | "No result yet, so the effect isn't known" | | |
| ☐ | E24 | Still stopped next day | Told yesterday | 1. Digest sent | Not repeated; stays in Needs you | | |
| ☐ | E25 | Never worked | First run can't check | 1. Digest sent | Listed once as stopped | | |
| ☐ | E26 | Old notice in the queue | Lines are plain text | 1. Email sent | Sends; lines have no links | | |
| ☐ | E27 | Becomes close to limit | 22.00% yesterday | 1. 24.07% today | "Close to limit: ₹2.50 cr left", once | | |
| ☐ | E28 | Exactly 90% | 22.50% of 25% | 1. Open the fund | Close to limit | | |
| ☐ | E29 | Just under 90% | 22.49% | 1. Open the fund | Pass, not flagged | | |
| ☐ | E30 | Exactly at the limit | 25.00% | 1. Open the fund | Pass, close, ₹0.00 left | | |
| ☐ | E31 | Minimum limit exactly met | Sponsor ₹5.00 cr of ₹5.00 cr | 1. Open the fund | "₹0.00 cr above the minimum"; not flagged | | |
| ☐ | E32 | Count limit | 900 of 1,000 investors | 1. Open the fund | Close, "100 left" | | |
| ☐ | E33 | Stricter limit approved | Limit 24.50% | 1. 24.07% | Room is worked out on 24.50% | | |
| ☐ | E34 | Limit of zero | Pack limit 0 | 1. Figure 0 | Pass; not flagged | | |
| ☐ | E35 | Per-investor check | All 41 above the minimum | 1. Open the fund | Room shows "—" with a tooltip | | |
| ☐ | E36 | Limit in USD | Fund in INR | 1. Open the fund | Room in USD | | |
| ☐ | E37 | More than 20 | 35 fail | 1. Open the item | 20 rows and "Show all 35" | | |
| ☐ | E38 | Result stored before this change | No names stored | 1. Open an old result | Old layout, no error | | |
| ☐ | E39 | Investor renamed | Accepted under the old name | 1. Run | Not treated as new | | |
| ☐ | E40 | Missing signed document | IC note missing | 1. Open the item | "Upload document" on that investment | | |
| ☐ | E41 | Assigned to someone else | Arjun's item, not overdue | 1. Meera opens Home | Not listed | | |
| ☐ | E42 | Someone else's overdue item | Arjun's item, 22 days late | 1. Owner or approver opens Home | Listed, "with Arjun" | | |
| ☐ | E43 | More than eight rows | 12 things to do | 1. Open Home | Eight rows and "See all" for each kind | | |
| ☐ | E44 | Setup not finished | Step 3 of 8 | 1. Open Home | Getting started first, then Needs you | | |
| ☐ | E45 | Viewer only | Can view, not edit | 1. Open Home | Only items assigned to them | | |
| ☐ | E46 | Guide from a hub tab | Duties tab in the hub | 1. Open its guide | The Duties guide opens | | |
| ☐ | E47 | Guide on the fund page | Fund page, Compliance tab | 1. Open the guide | The Fund guide opens | | |
| ☐ | E48 | Viewer's guide | Can't edit | 1. Open the guide | Says who can make changes | | |
| ☐ | E49 | Phone width | 390 px screen | 1. Open a guide | Fits; tooltips open on tap | | |
| ☐ | E50 | Keyboard | No mouse | 1. Tab to a tooltip and a popup | Both open; focus returns on close | | |
| ☐ | E51 | Nothing monitored | Fund has no pack | 1. `list_compliance_limits` for it | "Not monitored", never "compliant" | | |
| ☐ | E52 | Old results | Last run 3 days ago | 1. Any limits lookup | Run date returned and marked out of date | | |
| ☐ | E53 | Ontology matches the models | All four files | 1. Drift check runs | Every field and value exists | | |
| ☐ | E54 | Names changed while reviewing | Review shows Kavya only | 1. A run adds Arun, then Approve | Not approved: "The names have changed. Look again" | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Review date missing or not after today | Item open | 1. Send with today's date | "Choose a review date after today" | | |
| ☐ | X2 | Review date too far | Item open | 1. Send with a date 13 months ahead | "Choose a date within 12 months" | | |
| ☐ | X3 | Reject without a reason | Pending request | 1. Reject, blank reason | "Say why you are rejecting this" | | |
| ☐ | X4 | Approve after the breach closed | Closed item, old page open | 1. Approve | Refused, "No longer needed"; item stays Closed | | |
| ☐ | X5 | Unknown classification | Fund II | 1. Direct request "Category 9" | "Choose a classification from this pack" | | |
| ☐ | X6 | Own request, others can approve | Meera is also an approver | 1. Approves her own | "Another approver must approve your request" | | |
| ☐ | X7 | Fund not visible | Arjun is an approver without Fund II | 1. Opens Approvals; direct request | Fund II request not listed; refused | | |
| ☐ | X8 | Other firm | Outside Capital's request | 1. Rahul opens it directly | Refused | | |
| ☐ | X9 | Editor is not an approver | Editor only | 1. Direct approve | Refused | | |
| ☐ | X10 | Recipient can't see a fund | Digest user sees Fund I only | 1. Digest sent | No Fund II lines | | |
| ☐ | X11 | Could not check | NAV missing | 1. Open the fund | No room; "NAV is missing" | | |
| ☐ | X12 | Record deleted since the run | Arun's commitment deleted | 1. Open the item | Name shown, "Deleted since this run", no link | | |
| ☐ | X13 | No access to loans | Failing name is a loan | 1. User without loan access opens the item | Name shown, no link | | |
| ☐ | X14 | Fund not visible | Work in Fund II | 1. Arjun opens Home | Nothing from Fund II | | |
| ☐ | X15 | Unknown page name | Direct request | 1. `/compliance/help/unknown` | Not found | | |
| ☐ | X16 | Investor asks for help | Investor role | 1. `/compliance/help/home` | Refused | | |
| ☐ | X17 | Unknown filter | — | 1. Filter by `severity_eq` | Refused with the valid names; never unfiltered rows | | |
| ☐ | X18 | No compliance access | User without Compliance | 1. List the tools; call one | Not offered; refused | | |
| ☐ | X19 | Investor or advisor | Acting as an investor | 1. Call one | Refused | | |
| ☐ | X20 | Fund not visible, or other firm | Arjun; Outside Capital | 1. Ask for Fund II, or its item id | No rows; not found | | |

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Compliance › Home | Open it as Rahul | Needs you is first; overdue items on top | | |
| ☐ | J1.2 | Home | Press the button on a row | It opens that record | | |
| ☐ | J2.1 | Register item | Explain, with a review date | Status is Pending approval | | |
| ☐ | J2.2 | Approvals | Open it as Rahul; press Review | The popup shows what will change | | |
| ☐ | J2.3 | Review popup | Press Approve | The row leaves; the count drops; no page reload | | |
| ☐ | J3.1 | Fund page › Compliance | Open it | Problems first; a Room left column | | |
| ☐ | J3.2 | Register item | Look at the failing names | New names first, each with a link to the record | | |
| ☐ | J4.1 | Any compliance page | Press How this page works | A popup: what it is for, what to do, an example, the words | | |
| ☐ | J4.2 | Setup | Turn monitoring off, then Cancel | It says what stops; nothing changes | | |

## Role Sweep

✓ allowed and works · ✗ correctly blocked · ! wrong

| ID | Screen / action | Approver | Editor | Viewer | Investor | Other firm |
|---|---|---|---|---|---|---|
| R1 | Open Approvals | ✓ | own requests | — | ✗ | ✗ |
| R2 | Approve a request | ✓ (not own) | ✗ | ✗ | ✗ | ✗ |
| R3 | See the register and a guide | ✓ | ✓ | ✓ | ✗ | ✗ |
| R4 | Send an explanation | ✓ if editor | ✓ | ✗ | ✗ | ✗ |
| R5 | Ask an assistant about compliance | ✓ | ✓ | ✓ | ✗ | own firm only |

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails | Right person; each line opens its record; dates like `Dec 27, 2026` | | |
| ☐ | C2 | Dates on screens | Follow the user's format | | |
| ☐ | C3 | Phone width | No sideways scroll; popups fit | | |
| ☐ | C4 | Other firm | Can't see or open anything, even by link | | |
| ☐ | C5 | Changed screens | Register, fund tab, home and fund calendar still do what they did | | |
| ☐ | C6 | Empty lists | Say what to do next | | |
| ☐ | C7 | Direct link without the role | Refused | | |
| ☐ | C8 | Own request | Can't be approved by its maker when others can | | |
| ☐ | C9 | Names with HTML | `<b>Test</b>` shows as text | | |
| ☐ | C10 | Looks like CapHive | Matches the register and capital calls lists | | |
| ☐ | C11 | No full reloads | Tabs, approvals and rejections update in place | | |
| ☐ | C12 | Speed | Home and Register open in under about 2 seconds | | |
| ☐ | C13 | Staging with Rust | The register, counts and calendar match production | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
