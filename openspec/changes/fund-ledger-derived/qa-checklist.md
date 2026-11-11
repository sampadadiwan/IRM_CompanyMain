# Fund Ledger (derived) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)
> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md), so a failure
> maps straight to its automated scenario.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep (what each user role may do) · **C** = Cross-cutting check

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
| Environment | staging_in (52.66.163.132), a copy of the pilot client |
| Accounts | Meera (fund admin, update), Ravi (update + approver + Fund accounting tag), Kiran (update + approver, no tag), Priya (read-only), Sam (CapHive support) — all in **Golden Capital** |
| Second entity | Omar, admin of **Silver Partners** (fund Silver Fund I) |
| Seed data | Exactly as [business-rules.md › Shared setup](business-rules.md#shared-setup): Alpha AIF I accounts, mapping rules, Drawdown 3 (100 due 1 Apr 2026, 95 paid 15 Apr), PortCo A/B trades and valuations, Distribution 2 (gross 50, tax 2), fee entries 4.00 + 0.72, Audit Fees 2.00, Cash In Hand 30.23; Beta Fund (ledger off); Gamma AIF II (no accounts); Alpha AIF II (only "Professional fees") |
| Background work | Statements are built by **Financial Statements › Generate / Regenerate** (runs in the background; refresh after ~30 s). Nothing else needs a developer |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Support enables the ledger | Permission off | 1. Sam: Entity › Edit › Permissions 2. tick Fund ledger 3. Save 4. open Alpha › Financial Statements | Ledger pill shows "Ledger: Off"; Q4 FY26 figures unchanged | | |
| ☐ | H2 | Set a system account | Bank unassigned | 1. Ledger › System accounts › Bank › Set 2. pick HDFC Current A/c 0123 3. Save | System accounts "10 of 10"; only the row refreshes | | |
| ☐ | H3 | Settles against | — | 1. Mapping › Professional fees › Edit 2. Settles against = HDFC Current A/c 0123 3. Save | Row shows "Settles against: HDFC Current A/c 0123" | | |
| ☐ | H4 | Fee treatment | — | 1. Ledger › Edit settings 2. Drawdown fees = Collected for the manager 3. Save | Pill shows the choice | | |
| ☐ | H5 | Switch on | All setup ✓ | 1. Ledger › Switch on 2. confirm popup | "Ledger: On from 1 Apr 2026"; Ravi gets one email + one bell | | |
| ☐ | H6 | Resolve cash conflict | rule Cash In Hand → Bank active | 1. Switch on 2. conflict row › Use as bank statement balance 3. Switch on | conflict gone; ledger on | | |
| ☐ | H7 | Q1 FY27 Balance Sheet | Bank Charges 0.05 uploaded | 1. Generate Q1 FY27 2. open Balance Sheet | Bank 30.23 · Drawdown receivable 5.00 · Investments 515.00 · Liabilities 7.00 · Capital 543.23; Balance ✓; Cash check ✓ | | |
| ☐ | H8 | Expense paid from bank | — | open drill-down of Bank | contains Audit Fees −2.00 | | |
| ☐ | H9 | Expense owed then paid | journal #14 approved | view Balance Sheet | Management fee payable 0.00; P&L Management fee 4.72 | | |
| ☐ | H10 | Save payment journal | — | 1. Manual journals › New 2. Fee payable −4.72, Bank −4.72, 10/06/2026 3. Save draft | Draft saved; balance line ✓ | | |
| ☐ | H11 | Submit notifies | H10 | Submit for approval | Ravi: one email + one bell; Kiran: nothing | | |
| ☐ | H12 | Approve | H11 | Ravi › Approve | "Approved by Ravi"; Meera notified | | |
| ☐ | H13 | Opening balance | ledger off | 1. Enter opening balance dated 31/03/2026 with the six lines 2. Submit 3. Ravi approves | Setup row "Opening balance ✓ approved (Ravi)" | | |
| ☐ | H14 | Reverse | #14 approved | Ravi › Reverse › date 30/06/2026 | New draft Reversal with +4.72 / +4.72, linked to #14; #14 unchanged | | |
| ☐ | H15 | Attachments panel | journal saved | open it; add a PDF via Actions → New Document | listed; Priya can open it | | |
| ☐ | H16 | Call and collection | — | view Balance Sheet / drill-down | Drawdown receivable 5.00; Unit capital +100; Bank +95 | | |
| ☐ | H17 | Lock with reason | no bank charges; cash ⚠ | 1. Ravi › Lock 2. reason "Bank charges awaited from bank" 3. Lock | Locked; reason shown on the statement | | |
| ☐ | H18 | Bank drill-down | H7 | Priya clicks Bank 30.23 | 9 legs totalling 30.23; no edit buttons | | |
| ☐ | H19 | Tax summary | Realised gain tagged LTCG | open Income by tax type | LTCG 20.00 | | |
| ☐ | H20 | Template on empty fund | Gamma AIF II | Ledger › Start from template › Indian AIF | 22 accounts; every system account set | | |
| ☐ | H21 | Copy from fund | — | Alpha AIF II › Copy from fund › Alpha AIF I | accounts, system accounts, rules copied; no mapping rules or journals | | |
| ☐ | H22 | Create system account | gap Drawdown receivable | Create account | account under Assets; system account set | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | No permission | tenant without Fund ledger | open Financial Statements | no Ledger pill | | |
| ☐ | E2 | Permission off while on | Alpha on | Sam unticks; Regenerate Q1 | statements-only figures; re-tick → ledger figures return | | |
| ☐ | E3 | Go-live not FY start | — | pick 01/10/2026 | "Go-live must be the first day of a financial year (1 Apr)" | | |
| ☐ | E4 | January FY fund | Beta FY Jan | pick 01/01/2027 | accepted | | |
| ☐ | E5 | Locked set after go-live | Q1 FY27 locked | Switch on | "Unlock Q1 FY27 first" | | |
| ☐ | E6 | Locked set before go-live | Q4 FY26 locked | Switch on | allowed | | |
| ☐ | E7 | TDS system account not needed | no taxed distribution | Switch on | TDS payable not listed | | |
| ☐ | E8 | TDS system account needed | Distribution 2 has tax | Switch on | gap "TDS payable" with Create account / Use existing | | |
| ☐ | E9 | No holdings | fund without investments | Switch on without investment system accounts | allowed | | |
| ☐ | E10 | Conflict into liability | rule → Payables | Switch on | conflict with Exclude | | |
| ☐ | E11 | Conflict: uploaded gain | rule → Realised gain | Switch on | conflict listed | | |
| ☐ | E12 | Excluded rule | Portfolio Allocation excluded | Switch on | not a conflict | | |
| ☐ | E13 | Double click switch on | ledger on | click Switch on again (second tab) | no change; no second notification | | |
| ☐ | E14 | Switch off | Q1 locked, Q2 draft | Switch off | Q1 frozen; Q2 statements-only; setup kept | | |
| ☐ | E15 | Ledger-off fund | Beta Fund | Generate Q1 FY27 | same figures as before release; no Cash check row | | |
| ☐ | E16 | Before go-live | Alpha on | Regenerate Q4 FY26 | statements-only figures | | |
| ☐ | E17 | Flipped sign | flip sign on Professional fees; Audit Fees −2.00 | Generate | Professional fees 2.00; Bank −2.00 | | |
| ☐ | E18 | Income to bank | Interest 1.20 | Generate | Interest income 1.20; Bank +1.20 | | |
| ☐ | E19 | Entry before go-live | Audit Fees 3.00 on 15/03/2026 | Generate Q1 FY27 | not included | | |
| ☐ | E20 | Draft journal | draft dated 20/06 | Generate | no effect | | |
| ☐ | E21 | Submitted journal | submitted dated 20/06 | Generate | no effect | | |
| ☐ | E22 | Rounding | −4.72 and −4.719 | Save | accepted | | |
| ☐ | E23 | Exactly 0.01 | −4.72 and −4.71 | Save | "Lines don't balance: difference 0.01" | | |
| ☐ | E24 | Edit after submit | submitted #15 | Meera edits a line | back to Draft | | |
| ☐ | E25 | Second editor | Kiran edited Meera's draft | Kiran tries Approve | refused (Kiran prepared it) | | |
| ☐ | E26 | Reject | submitted #15 | Ravi rejects "Wrong bank account" | Draft with reason; Meera notified once | | |
| ☐ | E27 | Support as Meera | Sam signed in as Meera saves a journal | Meera tries Approve | refused | | |
| ☐ | E28 | Payment on go-live eve | — | payment dated 31/03/2026 | "Only the opening balance can be dated before go-live" | | |
| ☐ | E29 | Approve after unlock | Q1 unlocked | Ravi approves a 20/06 journal | allowed | | |
| ☐ | E30 | Template skips | Alpha AIF II has Professional fees | apply Indian AIF | "21 created, 1 skipped" | | |
| ☐ | E31 | Template twice | H20 done | apply again | "0 created, 22 skipped" | | |
| ☐ | E32 | System account kept | Bank = Cash at SVB | apply template | Bank still Cash at SVB | | |
| ☐ | E33 | Unknown template | — | ask a developer to request template "foo" | refused | | |
| ☐ | E34 | Name spacing | "professional  fees" exists | apply | skipped | | |
| ☐ | E35 | Payment after quarter | call 20 due 25/06, paid 03/07 | Generate Q1 | receivable includes 20; Bank unchanged | | |
| ☐ | E36 | Fees part of capital | call 100 incl. fee 4 | Generate | Unit capital +100 | | |
| ☐ | E37 | Fees for manager | same, "manager" | Generate | Unit capital +96; Fee payable +4 | | |
| ☐ | E38 | Distribution with TDS | — | Generate | Distributions −50; Bank −48; TDS payable 2 | | |
| ☐ | E39 | Reinvested | gross 10, reinvested 3 | Generate | Distributions −10; Bank −7; Unit capital +3 | | |
| ☐ | E40 | Drill-down paging | 450 entries | open drill-down | 200 per page; total correct | | |
| ☐ | E41 | YTD drill-down | — | click YTD Professional fees | legs from 01/04/2026 | | |
| ☐ | E42 | Untagged income | — | view summary | "Not tagged 1.20" | | |
| ☐ | E43 | Tax type on expense | — | edit Professional fees | no Tax type field | | |
| ☐ | E44 | Excel sheets | H7 | Download Excel | "Ledger" and "Income by tax type" sheets | | |
| ☐ | E45 | Purchase | — | Balance Sheet | Investments – cost 480.00 | | |
| ☐ | E46 | Exit | — | Balance Sheet / P&L | Realised gain 20.00; FV adj 35.00; Change in unrealised 5.00 | | |
| ☐ | E47 | Valuation only | others 380 → 395 | Generate | FV adj +15; Change in unrealised 15.00 | | |
| ☐ | E48 | Cash check skipped | no Cash In Hand | Generate | "Skipped — no bank statement balance on or before 30 Jun 2026" | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | System account wrong type | — | assign Bank → Professional fees | "Bank must be an asset account" | | |
| ☐ | X2 | Missing rule at switch-on | Directors' fees no rule | Switch on | refused; lists Directors' fees | | |
| ☐ | X3 | No opening balance | opening draft only | Switch on | "Approve the opening balance first" | | |
| ☐ | X4 | Conflict blocks | rule Cash In Hand → Bank | Switch on | "Cash In Hand is mapped to Bank, which the ledger now works out" | | |
| ☐ | X5 | Other fund's account | — | developer sends a system account update with a Silver Fund I account id | refused | | |
| ☐ | X6 | Settles against expense | — | Professional fees → Management fee | "Settles against must be an asset or liability account" | | |
| ☐ | X7 | Rule on asset | — | edit HDFC Current A/c | no Settles against field | | |
| ☐ | X8 | Spanning go-live | — | Generate 01/01/2026 – 30/06/2026 | "This period starts before the ledger's go-live (1 Apr 2026). Generate up to 31 Mar 2026, or from 1 Apr 2026." | | |
| ☐ | X9 | Change go-live while on | ledger on | edit settings | go-live disabled; "Switch the ledger off to change go-live" | | |
| ☐ | X10 | Preparer approves by URL | Meera prepared #14 | paste approve URL as Meera | "You prepared this journal, so someone else must approve it" | | |
| ☐ | X11 | Approve into locked | Q1 locked | Ravi approves 20/06 journal | "Q1 FY27 statements are locked. Unlock them first." | | |
| ☐ | X12 | Unbalanced | −4.72 / −4.42 | Save | "Lines don't balance: difference 0.30" | | |
| ☐ | X13 | Journal shape errors | — | one line · second opening · P&L line in opening · opening dated 30/03 | "A journal needs at least two lines" · "This fund already has an opening balance" · "An opening balance holds balance-sheet accounts only" · "The opening balance must be dated 31 Mar 2026" | | |
| ☐ | X14 | Big attachment | journal saved | attach a 12 MB PDF to the journal | "File can be up to 10 MB" | | |
| ☐ | X15 | Copy without access | Priya-level on source | Copy from fund | source not listed | | |
| ☐ | X16 | Copy other tenant | — | developer requests copy from Silver Fund I | refused | | |
| ☐ | X17 | Missing rule fails Balance | Directors' fees 0.80, no rule | Generate | Balance ✗ "Directors' fees: 0.80 has no 'settles against' rule" | | |
| ☐ | X18 | Cash difference | no bank charges | Generate; Lock with blank reason | ⚠ "difference 0.05 — less cash in the bank than CapHive expects"; blank reason refused "Give a reason (10–500 characters) for locking with a cash difference" | | |
| ☐ | X19 | Read-only changes system account | Priya | paste system account edit URL | refused; no buttons | | |
| ☐ | X20 | Status in request | Meera | developer sends status=approved | journal stays Draft | | |
| ☐ | X21 | Other firm | Omar | open Alpha ledger / journals / drill-down URLs | refused each | | |
| ☐ | X22 | Read-only journals | Priya | open journals; try New / Approve URLs | list visible; writes refused | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Financial Statements › Ledger ① | open the pill | lazy load; ⓘ intro tooltip | | |
| ☐ | J1.2 | Ledger status ② | read | "Ledger: On from 1 Apr 2026" or "Off" | | |
| ☐ | J1.3 | Setup rows ③ | click a row's button | modal; Save refreshes only that row | | |
| ☐ | J1.4 | System accounts ④ | Set | select lists only accounts of the right type | | |
| ☐ | J1.5 | Manual journals ⑤ | View journals | index with Draft · Waiting · Approved cards equal to grid counts | | |
| ☐ | J2.1 | Journal form | add/remove lines | balance line updates live; Save disabled while ✗ | | |
| ☐ | J2.2 | Journal show | Submit / Approve / Reject / Reverse | header card updates without reload | | |
| ☐ | J3.1 | Statement checks | view | Cash check row with Drill down | | |
| ☐ | J3.2 | Statement line | click | drill-down modal; total = line | | |
| ☐ | J3.3 | Lock popup | Lock with cash ⚠ | reason field required | | |
| ☐ | J4.1 | Account form | edit an expense | Settles against + Tax type (income/gain only) with tooltips | | |

---

## Role Sweep

✓ = allowed and works · ✗ = correctly blocked · ! = wrong

| ID | Screen / action | Meera (update) | Ravi (update + approver) | Priya (read-only) | Sam (support) | Omar (other entity) |
|---|---|---|---|---|---|---|
| R1 | Tick Fund ledger permission | ✗ | ✗ | ✗ | ✓ | ✗ |
| R2 | View Ledger pill | ✓ | ✓ | ✓ | ✓ (as client) | ✗ |
| R3 | Edit settings / system accounts / rules | ✓ | ✓ | ✗ | ✓ (as client) | ✗ |
| R4 | Switch on / off | ✓ | ✓ | ✗ | ✓ (as client) | ✗ |
| R5 | Create / edit / submit journal | ✓ | ✓ | ✗ | ✓ (as client, counts as preparer) | ✗ |
| R6 | Approve / reject journal (not preparer) | ✗ | ✓ | ✗ | ✗ unless the client user is an approver and not a preparer | ✗ |
| R7 | Reverse journal | ✗ | ✓ | ✗ | as R6 | ✗ |
| R8 | Drill-down | ✓ | ✓ | ✓ | ✓ (as client) | ✗ |
| R9 | Apply template / copy | ✓ | ✓ | ✗ | ✓ (as client) | ✗ |
| R10 | Lock with reason | ✓ | ✓ | ✗ | ✓ (as client) | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | Journal waiting / approved / rejected and ledger switched on/off reach the right people; dates like `Jul 10, 2026` | | |
| ☐ | C2 | Screen dates | locale format (e.g. `10/06/2026` for en) on journals, drill-down, pill | | |
| ☐ | C3 | Narrow width | Ledger pill, journal form, drill-down usable without horizontal scroll | | |
| ☐ | C4 | Tenant isolation | Omar can't reach any ledger page or data by URL | | |
| ☐ | C5 | Regression | Beta Fund statements, mapping, layout, lock, unlock warning, downloads behave as before | | |
| ☐ | C6 | Empty states | No journals → "No journals yet — start with the opening balance"; ledger off → "Ledger is off — set up below" | | |
| ☐ | C7 | Looks like CapHive | Each screen matches its reference in design.md *Screen standards* | | |
| ☐ | C8 | Direct link without the user role | Priya / Omar refused on every write URL | | |
| ☐ | C9 | Support signed in as a client | Sam (as Meera) can prepare but the journal then can't be approved by Meera | | |
| ☐ | C10 | Maker can't approve own | Meera can't approve her journal; Ravi can | | |
| ☐ | C11 | Names with HTML | account named `<b>Test</b>` shows as text in pill, journal, drill-down | | |
| ☐ | C12 | Security events | N/A — no catalogue event; check the audit history shows switch on/off and approvals | | |
| ☐ | C13 | No full reloads for small actions | system account/rule/journal actions update in place | | |
| ☐ | C14 | Explains itself | ⓘ on each page; tooltips on natural sign, settles against, cash check | | |
| ☐ | C15 | Speed | Generate on the largest staging fund with ledger on finishes within 2× of ledger off; drill-down opens < 2 s | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | Pass / Pass with defects / Fail | |
