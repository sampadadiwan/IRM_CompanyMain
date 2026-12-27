# Phase 4 design change: loan ratios as definitions

> **Status:** approved by the user on 26/12/2026: option A, the mock, hiding loan ratios from LPs (P6), and the changes to existing code in section 6. Merged into the main documents (section 8) and built in phase 4.
> **Mock:** [mocks/ratios.html](mocks/ratios.html)
> **Affects:** card ⑤ Credit, task 4.4 (`DebtRatioCalcs`), and one sentence in D3.
> **Figures:** Alpha Credit Fund I at 31/03/2027, from the shared setup in [business-rules.md](business-rules.md).

## 1. What the fund manager sees

### In phase 4

| # | Where | What Meera sees | New because of this draft? |
|---|---|---|---|
| 1 | Loans › Overview | Six cards, including Running yield 13.6% and At risk 90+ 20% | No. Already planned |
| 2 | Fund › Ratios | Loan ratios beside IRR and TVPI, one row each per date | No. Already planned |
| 3 | **How it's worked out**, on a loan ratio | The definition, the figures in it, and the loans behind each figure | **Yes.** The plan promised parts and an explanation; this adds the loans and the definition's version |
| 4 | A ratio that can't be worked out | "Can't be calculated: no value for Kaveri Logistics" | **Yes** |

```
 Running yield, 31/03/2027                                                  13.6%
 What we really earn on today's value of the loans.

 Yearly interest on accruing loans ÷ fair value of all loans
        ₹2.36 cr                   ÷        ₹17.30 cr

 Loan               Yearly interest   Counted?                        Fair value
 Nila Foods         ₹1.40 cr          Yes                             ₹10.00 cr
 Kaveri Logistics   ₹0.96 cr          Yes, 45 days overdue            ₹5.70 cr
 Orion Textiles     ₹0.72 cr          No, in non-accrual              ₹1.60 cr
 Total counted      ₹2.36 cr                                          ₹17.30 cr

 CapHive standard definition, version 1
```

### In the later change (not in phase 4)

| # | Where | What Meera could do |
|---|---|---|
| 5 | Fund › Ratios › Definitions | Copy a standard ratio, change what it counts, and see the result before saving |
| 6 | Same | Add a ratio of her own, such as "At risk 60+ days" |
| 7 | Loan › Credit | Write a covenant as the loan agreement defines it |

```
 Running yield (copy)                                        Draft, needs approval
 Top      [Yearly interest ▾]   Loans: [Accruing ▾] [Not overdue ▾]
 Bottom   [Fair value ▾]        Loans: [All ▾]

 Result at 31/03/2027     Standard 13.6%      Yours 8.1%
 Why it differs           Kaveri's ₹0.96 cr is left out: 1.40 ÷ 17.30
```

### What does not change

- Every planned ratio keeps its value. This draft changes how ratios are stored in the code, not what they say.
- Meera **can't edit** a definition in phase 4.
- Equity ratios and existing ratio formulas aren't touched.
- LPs see nothing new, because loan ratios are hidden from them (P6).

## 2. The idea

```mermaid
flowchart LR
    A["Loans, dues,<br/>decisions, values"] --> B["Named figures<br/>code adds them up"]
    D["Definitions<br/>one file"] --> C["DebtRatioCalcs"]
    B --> C
    C --> R["FundRatio<br/>the value"]
    C --> W["FundRatioWorking<br/>the working"]
```

**Key concepts**

| Concept | What it is | Example |
|---|---|---|
| Named figure | One amount that code adds up from loans | `fair_value` = ₹17.30 cr |
| Loan filter | Which loans a figure counts, chosen from a fixed list | Accruing; 90+ days overdue |
| Definition | A ratio's name, top figure, bottom figure, filters, display and help text | Top `yearly_interest`, accruing loans; bottom `fair_value` |
| Standard definition | One that ships with CapHive | All the ratios in phase 4 |
| Working | The figures and loans behind one saved ratio | The table in section 1 |

## 3. Decisions

| # | Decision | Why |
|---|---|---|
| P1 | Ratios are definitions read by one calculator, not a method each | A firm-owned definition can be added later without rewriting the calculator |
| P2 | In phase 4 the definitions are a file in the code, not a table | Nobody can edit them yet, so there's no screen, approval or permission to build |
| P3 | A definition is a top and a bottom figure; no formula language in phase 4 | All 13 ratios are one figure divided by another. Dentaku comes in only when typed formulas do |
| P4 | Maths stays in code | Yield to maturity, accrual and average life aren't simple arithmetic on totals |
| P5 | Loan filters are chosen from a list, never typed | They can be checked, and explained in words |
| P6 | Loan ratios and their working are hidden from LPs | Today's rule would show them |

**P6. Hidden from LPs**

- **Problem:** when a fund has "Show Fund Ratios to LPs" on, `FundRatioPolicy` lets its LPs open every fund-level ratio. Loan ratios would appear, and the working would name late borrowers.
- **Decision:** investors never get loan ratios or their working, in lists, on the ratio page, in the API or through the assistant.
- **Why:** the proposal promises that LPs don't see loans or late payers.
- **Not chosen:** showing LPs the percentage without the working. A fund may want that later, as its own switch.
- **Where:** `FundRatioPolicy`, both its scope and `show?`.

**P1. One calculator reads definitions**

- **Problem:** firms disagree on what to count. Running yield is 13.6% on fair value, 11.8% on principal, and 8.1% if overdue loans are left out too.
- **Not chosen:** `RatioFormula`. It only adjusts existing ratios with account entries, and it can't read loans.
- **Not chosen:** fund formulas. They run as Ruby.

**P3. Which formula language, when one is needed?**

Covenants will need one, for example `(total_debt - cash) / (ebitda + one_off_costs)`. Versions checked on 26/12/2026:

| Option | Good | Not so good | Verdict |
|---|---|---|---|
| Top ÷ bottom, picked from lists | Nothing to parse; easy to explain and check | Can't express a covenant's own arithmetic | **Phase 4** |
| Dentaku 4.2.2 | Reads like Excel; exact decimals; released this month; already used by Report Builder | Needs a wrapper that keeps error reasons | **Later, for typed formulas** |
| CEL 0.6.3 (Google's expression language) | Strict types, built for untrusted rules | Reads like code; a second language in the app | Not chosen |
| Keisan 0.9.2 | Similar to Dentaku | Last released in March 2024; far less used | Not chosen |
| JSON Logic | Easy to store and check | Unreadable for staff without an editor on top | Not chosen |
| Ruby, as fund formulas use | Can do anything | Runs code from data | Not chosen |

**D3 still stands for loan terms.** Add one sentence to it: *"Ratios may be defined as data, because they only read figures and never create a payment."*

## 4. Named figures and standard definitions

| Ratio | Top | Bottom | Result |
|---|---|---|---|
| R1 Average coupon | Yearly interest, all loans: 3.08 | Principal: 20 | 15.4% |
| R2 Running yield | Yearly interest, accruing loans: 2.36 | Fair value: 17.3 | 13.6% |
| R4 PIK share | PIK interest: 0 | Interest income | 0% |
| R5 Collection efficiency | Received against the period's dues: 0.35 | Dues in the period: 0.77 | 45% |
| R6 At risk 30+ | Principal, 30+ days overdue: 10 | Principal: 20 | 50% |
| R7 At risk 90+ | Principal, 90+ days overdue: 4 | Principal: 20 | 20% |
| R8 Non-accrual share | Principal, in non-accrual: 4 | Principal: 20 | 20% |
| R9 Loss rate | Written off less recovered: 2.4 | Total lent: 25 | 9.6% |
| R10 Recovery rate | Recovered: 1.6 | Principal at default, settled loans: 4 | 40% |
| R12 Average life | Principal × years to repayment: 42 | Principal: 20 | 2.1 years |
| R13 Largest borrower | Largest borrower's principal: 10 | Principal: 20 | 50% |
| R14 Average spread | Principal × spread, floating loans | Principal, floating loans | n/a here |
| R15 Distribution yield | Income distributed in 12 months | Average paid-in capital | Fund level |

- Amounts are in ₹ cr. R9 and R10 assume Orion settles at ₹1.6 cr, as in the gap analysis.
- Before Orion settles, R9 is 0% and R10 is n/a, as in the mock. R10 counts settled loans only, so a fresh default doesn't read as 0% recovered.
- "Overdue" always means the oldest unpaid due date, as elsewhere in this change.

## 5. Rules

| Situation | Result |
|---|---|
| The bottom figure is zero | n/a, never 0% |
| A figure is missing, such as a loan with no value | "Can't be calculated", naming the loan. Never treated as zero |
| A definition names an unknown figure or filter | Refused when the tests run, before release |
| One ratio fails | The others are still saved, and the failure is logged |
| A standard definition changes in a release | Its version goes up; saved ratios keep the version they used |
| Overview card and saved ratio | Both use the same definition, so they can't disagree |

**For later, Dentaku 4.2.2 as tested:** decimals stay exact; dividing by zero, a missing figure, and `system('ls')` each raise an error. `ReportBuilderFormulaService` turns errors into blanks, so typed formulas would need a small wrapper that keeps the reason.

## 6. What gets built

| Part | New or changed | Job |
|---|---|---|
| `config/debt_ratios.yml` | New | The standard definitions |
| `DebtRatioDefinitions` | New | Loads the file and checks each name against the lists |
| `DebtRatioFigures` | New | Adds up the named figures for a fund and date, in grouped queries |
| `DebtRatioCalcs` | Planned already | Runs each definition; returns the value and working |
| `FundRatioWorking` | Existing, approved | A new kind of working, `definition`. No column change |
| `RatioReview::StoredWorking` | Existing, approved | Reads that kind, so the assistant can explain loan ratios |
| `fund_ratios/show` | Existing, approved | Adds How it's worked out, for loan ratios only |
| `FundRatioPolicy` | Existing, approved | Hides loan ratios from investors (P6) |
| `LoanOverviewFigures` | Built in phase 2 | Running yield and At risk 90+ switch to the definitions |

- **No new table and no migration.**
- **Queries:** the number must not grow with the number of ratios or loans. Target: at most 12 per fund.
- **Security:** no definition comes from a user in phase 4, and nothing is evaluated. Loan ratios are hidden from investors (P6).
- **Notifications:** none.

## 7. Worked examples to add

IDs are placeholders. They take the next free H and E numbers when this is merged, because phase 4 rows were renumbered on 26/12/2026.

| ID | Given | When | Then |
|---|---|---|---|
| H-a | Alpha Credit Fund I | Meera opens How it's worked out on Running yield | ₹2.36 cr ÷ ₹17.30 cr; Orion shown as not counted, in non-accrual |
| H-b | The same date | She compares the Overview card with the saved ratio | Both say 13.6% |
| E-a | Kaveri has no value | Ratios are generated | Running yield says "Can't be calculated: no value for Kaveri Logistics"; Average coupon is still 15.4% |
| E-b | No floating-rate loans | Ratios are generated | Average spread shows n/a |
| X-a | "Show Fund Ratios to LPs" is on | An LP opens the Ratios section, then Running yield's address | XIRR and TVPI are listed, loan ratios aren't; the address is refused |

Existing rows for the ratio values stay as they are: they prove the figures didn't move.

## 8. Edits if approved

| File | Edit |
|---|---|
| design.md | Card ⑤: replace the `DebtRatioCalcs` bullet; add this decision and the D3 sentence; add the two existing-code changes |
| lld.md | File map, method contracts, query budget |
| spec `debt-credit-monitoring` | Scenarios: working shown; figure missing; hidden from investors |
| business-rules.md, qa-checklist.md | The five rows above, and the totals |
| tasks.md | 4.4: build definitions, figures and calculator; verify against business-rules.md §5 |
| mocks | Done: `ratios.html`, and a row in `index.html` |

## 9. Options considered

| Option | Meera gets in phase 4 | Extra work |
|---|---|---|
| **A. Definitions in a file (chosen)** | Standard ratios, with full working | Small |
| B. Firms edit definitions in phase 4 | Also rows 5 and 6 of section 1 | A table, versions, approval, an editor, permissions and their tests |
| C. Leave the plan as it is | Standard ratios, parts and an explanation | None now; the calculator is rewritten if B is ever wanted |
