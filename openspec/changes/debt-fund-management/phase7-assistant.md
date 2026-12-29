# Phase 7: loans in the MCP tools and the support assistant

> **Status:** design taken as recommended on 26/12/2026, while the user was away ("keep moving forward, make recommendations and log them"). For review when they are back.
> **Goal:** someone can ask "why does Kaveri owe ₹24.00 lakh?" and get the answer CapHive's own screens give, with a link.

## 1. Key concepts

| Term | Meaning |
|---|---|
| MCP tool | One question an AI client can ask CapHive. It reads as the signed-in user and never changes anything here |
| Lookup | The same MCP tool, used by the support assistant's chat |
| Ontology file | The YAML that describes a tool: its name, inputs and answers. Clients see exactly this |
| Area | The switch that shows or hides a group of tools. Loans get their own |
| Topic | What the assistant opens to find the right lookups, such as "loans" |
| Guide | A page the assistant reads before answering: which lookup fits which question, and what not to say |

## 2. The picture

```mermaid
flowchart LR
  A["AI client over MCP"] --> R["Tool list for this user"]
  B["Support assistant chat"] --> T["Loans topic and guide"] --> R
  R -->|"area loans is open"| L["Ten loan tools"]
  L --> P["Loan policy scope: staff only"]
  P --> S["The same services the screens use"]
  S --> O["Answer with currency, dates and a link"]
```

## 3. Decisions

| Problem | Decision | Why | Not chosen |
|---|---|---|---|
| How many tools | Ten, each answering one kind of question | Fewer choices make wrong ones rarer | One per table (nine lists), which leaves the arithmetic to the AI |
| Who works out a figure | The services behind the screens | The answer is always what the screen says | Letting the AI add up rows |
| How lists are filtered | Named inputs only: fund, borrower, status, dates | An unknown value is refused, naming the allowed ones | Free filters on loan columns, which would need new searchable attributes |
| Reading or doing | Reading only | A payment or an approval needs its popup, which explains what will happen | Recording receipts through chat |
| Which switch | The firm's debt funds switch and the user's Funds access | The same two that show the Loans tab | A new switch |
| Investors | No loan tools at all, and "not found" for a loan's number | Loans name borrowers who are late | A shortened version for investors |

## 4. The tools

| Tool | Answers | Source |
|---|---|---|
| `list_loans` | "Which loans are overdue, in default or on watch?" | Stored position of each loan |
| `get_loan` | "Tell me about the Kaveri loan": terms in words, draws, what is owed, next payment, holding, status, covenants, decisions | `LoanTermsDescriber`, stored position |
| `list_loan_payments` | "What is due in April?", "What is late, and by how long?" | Dues, as on the Dues screen |
| `explain_loan_payment` | "Why is this payment ₹21.84 lakh?": the interest, what changed part-way, what was received | The payment and its receipts |
| `list_loan_receipts` | "What did Nila pay, and what did it settle?" | Receipts, with reversed ones marked |
| `get_loan_income` | "How much did we earn, and why is it lower this month?" | `LoanIncomeStatement` |
| `list_loan_attention` | "What needs my attention?" | `LoanAttentionList`, the Overview's own list |
| `get_loan_period_close` | "Why can't I close the quarter?" | `LoanCloseBuilder`, or the saved close |
| `get_fund_borrowing` | "How much of our bank line is used?" | `FundBorrowingFigures` |
| `why_no_loan_action` | "Why can't I write this off, draw, or edit the purchase?" | The refusals the screens show |

**Tools that exist already**

| Tool | What is added |
|---|---|
| `list_portfolio_investments`, `list_portfolio_holdings` | A note that purchases and sales made by a loan are changed on the loan, and which tool to use |
| `list_portfolio_cashflows` | A note that loan interest appears here as well as in `list_loan_receipts`, so the two are never added |
| `list_fund_ratios` | A note that loan ratios carry the label "Loan ratio" and are for staff only |
| Record lookups (history, approvals, notes, tasks) | Accept a loan |

## 5. Worked examples

All on Alpha Credit Fund I on 31/03/2027.

**Happy path**

| ID | Question | Lookup | The answer has |
|---|---|---|---|
| H-MA | Which loans are overdue? | `list_loans`, overdue | Kaveri Logistics, ₹24.00 lakh, 45 days late |
| H-MB | Why does Kaveri owe ₹24.00 lakh? | `explain_loan_payment`, 14/02/2027 | ₹6.00 cr at 16% for the quarter; nothing received; 45 days late |
| H-MC | What did we earn from Kaveri this quarter? | `get_loan_income` | ₹23.88 lakh, by month |
| H-MD | What needs attention? | `list_loan_attention` | The Overview's rows, in its order |
| H-ME | Why can't I close the quarter? | `get_loan_period_close` | "Orion Textiles needs a value" |
| H-MF | How much of the bank line is used? | `get_fund_borrowing` | Limit, drawn, available, days borrowed |
| H-MG | Why can't I write off Kaveri? | `why_no_loan_action`, write off | "Only a loan in default can be written off. Mark it as Default first" |

**Edge case**

| ID | Case | What happens |
|---|---|---|
| E-MA | A dollar loan in a rupee fund | Amounts are in dollars, and the currency is stated beside each |
| E-MB | A payment changed by an early repayment | The parts are listed: from which day, and how much |
| E-MC | A fund without loans | "Alpha Growth Fund has no loans", not an empty list |
| E-MD | More rows than the limit | The rows shown and the true count |

**Error**

| ID | Case | What happens |
|---|---|---|
| X-MA | An investor asks | No loan tool is offered. Calling one by name is an unknown tool |
| X-MB | A loan of another firm | "Loan 41 not found or no access", the same as a number that doesn't exist |
| X-MC | The firm's debt funds switch is off | No loan tool is offered |
| X-MD | An unknown status or action | Refused, naming the allowed ones |

## 6. Security

| Risk | What stops it |
|---|---|
| Another firm's loan | Every tool starts from the loan policy's scope |
| An investor learning which borrower is late | The area and the scope both leave investors out, and the LP assistant reads no loan table |
| Text typed by a user steering the AI | Reasons and notes are returned as data, in named fields. The tools change nothing |
| Bank details | Never returned. A receipt gives its reference and amounts only |
| Reads without a trace | Each lookup is in the assistant's read log, as for every other tool |

## 7. Speed

| Tool | Rows at most | Queries |
|---|---|---|
| Each list | 50, or 100 when asked | The same for 1 loan and for 60 |
| `get_loan` | One loan | At most 20 |
| `get_loan_period_close` | One fund | The same as its screen |

## 8. Architecture patterns

| Pattern | Used how |
|---|---|
| Existing services only | A tool has no arithmetic of its own |
| Generated descriptions | From the ontology files, so what is offered and what is checked agree |
| One gate | `McpAreas` and the tool registry; no tool checks a switch itself |
| Shared shaping | One helper writes money, dates and links the same way in all ten |

## 9. As built: choices made beyond this design

| Choice | Why |
|---|---|
| Advisors working inside a fund's firm are left out, as investors are | The loan policy leaves them out on every loan screen. The lookups are not offered to them, whatever the firm's switches |
| A list gives `total_count`, `shown` and a note when it is cut, and totals per currency for every row that matches | The AI never has to add up rows, and dollars are never added to rupees |
| `list_loan_payments` leaves out loans nothing was lent on, and payments written off | The Dues screen does too |
| `explain_loan_payment` takes the loan and the due date | People say "the February payment", not its number. When no payment is due that day, it names the nearest dates |
| `get_loan_income` also takes a fund | "What did our loans earn?" is asked of a fund. It uses the loan report, in the fund's currency |
| `why_no_loan_action` also takes a purchase or sale | The question is asked from the investment's page. The answer is what that page says |
| `why_no_loan_action` checks a draw with the smallest amount possible, and a receipt with the smallest amount kept on account | It then shows only what the loan or the date refuses. Nothing is saved |
| A feeder fund's answer names its master fund | The feeder's own page says the same |
| `list_approvals` does not take a loan | It lists investor approval requests. Loans waiting for approval are in `list_loan_attention`, and its description now says so |
| The assistant's instructions mention loans only to someone who has the lookups | For a firm without loans, the assistant's instructions are unchanged |

## 10. Notifications

None. The tools only read, so no email or in-app message is sent.

## 11. FAQ

- **Can someone record a payment through the assistant?** No. It explains where to do it and links to the loan.
- **Will an answer differ from the screen?** No. Both call the same service.
- **Does Jarvis get these tools?** Not yet. Its list is chosen separately, and adding to it is a separate decision.
