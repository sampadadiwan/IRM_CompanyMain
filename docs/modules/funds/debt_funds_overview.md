# Debt funds: a short overview

**An equity fund buys part of a company. A debt fund lends money to it**, earns interest, and gets the money back at the end.

```mermaid
flowchart LR
  I["Investors"] -->|"capital"| F["Debt fund"]
  F -->|"loan"| B["Borrower"]
  B -->|"interest, then the loan back"| F
  F -->|"income and capital"| I
```

**Example used on this page:** a fund lends Nila Foods ₹10 crore for three years at 14% a year. Nila pays ₹35 lakh of interest every quarter, and the ₹10 crore at the end.

## 1. Key concepts

| Concept | Meaning | Example |
|---|---|---|
| **Principal** | The money lent | ₹10 crore |
| **Terms** | What was agreed | 14%, quarterly, three years |
| **Draw** | Money going to the borrower | ₹10 crore paid to Nila |
| **Due** | What the borrower must pay on a date | ₹35 lakh this quarter |
| **Receipt** | Money coming in from the borrower | ₹35 lakh received |
| **Accrued interest** | Interest earned but not yet due | Half a quarter: about ₹17.5 lakh |
| **Covenant** | A promise by the borrower, checked regularly | Keep debt below a limit |
| **Default** | The fund no longer expects the interest, so it counts as income only when received | Nila stops paying |
| **Value** | What the loan is worth today | Owes ₹10 crore, worth ₹4 crore |
| **Portfolio investment (PI)** | The same loan, as it appears in the fund's investments | Cost ₹10 crore |

## 2. The loan and the portfolio investment

Every loan with money lent on it has a matching holding in the fund's investments. **They are two views of the same money.**

| | The loan | The portfolio investment |
|---|---|---|
| Answers | What does Nila owe us, and when? | What did we pay, what is it worth, what did we earn? |
| Shows | Terms, payments due, days late, covenants | Cost, units, value, income, gain |
| Feeds | Daily follow-up with borrowers | Fund value, returns (IRR, MOIC) and reports |
| Who enters it | **You** | **CapHive**, from the loan |

**You always start with the loan. CapHive creates the PI, never the other way round.**

```mermaid
flowchart LR
  A["Add loan<br/>and approve"] -.->|"nothing yet"| N["No PI"]
  B["Record draw<br/>₹10 crore"] ==>|"creates"| P["Purchase<br/>₹10 crore"]
  C["Record receipt<br/>₹35 lakh interest"] ==>|"creates"| I["Income<br/>₹35 lakh"]
  D["Record receipt<br/>₹1 crore principal"] ==>|"creates"| S["Sale<br/>₹1 crore"]
```

After Nila repays ₹1 crore, both sides show ₹9 crore: the loan as money owed, the PI as cost.

| Rule | Why |
|---|---|
| Don't type a loan's purchases, sales or interest in the investments | The same money would be counted twice |
| Entries made by a loan are locked | Otherwise the loan and the PI could disagree. Fix the loan, and both change |
| Shares and other holdings are still booked as ordinary PIs | Nothing is owed on a date, so there is no loan |
| Debt already booked as an ordinary PI stays as it is | There is no button to turn it into a loan |

## 3. The screens under Loans

Open the fund, then **Portfolio ▾ → Loans**.

| Tab | The question it answers | Use it to |
|---|---|---|
| **Overview** | What needs me today? | See late loans, approvals waiting and payments coming up. **Add loan** is here |
| **Loan book** | What have we lent, and on what terms? | Find any loan: current, waiting for approval or closed |
| **Dues** | Who has to pay, and when? | Chase late borrowers and record money received, one by one or from a file |
| **Credit** | Which loans are in trouble? | Follow the watchlist and covenants |
| **Period close** | What did we earn, and is it final? | Close the month or quarter, download the loan report, distribute interest |
| **Borrowing** | What has the **fund itself** borrowed? | Track the fund's own bank credit line. It shows once a credit line is added |

**Inside one loan**

| Tab | What it shows | Nila Foods |
|---|---|---|
| **Payments** | Every payment: due, paid or late. Draws and receipts too | 12 quarterly payments, and ₹10 crore at the end |
| **Terms** | What was agreed, and earlier versions | 14%, quarterly |
| **Income** | Interest earned, received and still to come in, month by month | Earns about ₹35 lakh a quarter |
| **Credit** | Covenants, and decisions such as default or write-off | Nothing to report |
| **Activity** | Notes, tasks, documents and history | The signed agreement |

**Where each key concept lives**

```mermaid
flowchart LR
  subgraph Loan["Inside one loan"]
    T["Terms tab"]
    P["Payments tab"]
    I["Income tab"]
    C["Credit tab"]
  end
  subgraph Fund["Across all loans"]
    B["Loan book"]
    D["Dues"]
    W["Credit"]
    PC["Period close"]
  end
  PI["Fund's investments (PI)"]
  T -->|"terms, principal"| B
  P -->|"due, receipts"| D
  C -->|"covenants, default"| W
  I -->|"accrued interest"| PC
  P ==>|"draws and receipts"| PI
```

| Key concept | See it for one loan | See it for all loans | In the PI |
|---|---|---|---|
| **Principal** | Cards at the top: **Outstanding** | **Loan book** | Cost still held |
| **Terms** | **Terms** | **Loan book** | Not shown |
| **Draw** | **Payments** | **Loan book**, as **Left to lend** (what is not yet drawn) | Purchase |
| **Due** | **Payments** | **Dues** | Not shown |
| **Receipt** | **Payments** | **Dues → Paid**, once the payment is settled in full | Income for interest, sale for principal |
| **Accrued interest** | **Income** | **Overview** and **Period close** | Not shown. It joins the fund's value at period close |
| **Covenant** | **Credit** | **Credit → Covenants** | Not shown |
| **Default** | **Credit** | **Credit → Watchlist** | Not shown |
| **Value** | Cards at the top: **Value** | **Loan book** and **Period close** | Value |

"Not shown" is the reason a loan needs its own screens: a PI has nowhere to keep these.

## 4. What you do, and when

```mermaid
flowchart LR
  A["Add loan"] --> B["Approve"] --> C["Record draw"] --> D["Record receipt"] --> E["Loan repaid"]
  D -. "payments stop" .-> F["Default"] --> G["Restructure<br/>or Write off"]
```

| When | Action | What happens to the PI | Approval? |
|---|---|---|---|
| A loan is agreed | **Add loan** | Nothing yet | Yes |
| Money goes out | **Record draw** | A purchase is added | No |
| Interest comes in | **Record receipt** | Income is added | No |
| Principal comes back | **Record receipt** | A sale is added | No |
| The rate or dates change | **Change terms** | Nothing | Yes |
| The loan is worth less | **Change value** | Its value falls. Cost stays | Yes |
| The borrower stops paying | **Mark as Default** | Nothing | Yes |
| The deal is changed | **Restructure** | Depends on what is agreed. Forgiving part records a loss | Yes |
| The money is lost | **Write off** (after Default) | A sale for ₹0, so the cost becomes a loss | Yes |
| The month or quarter ends | **Period close** | Values typed for the close become its price | Yes |

## 5. Remember

- **Record everything on the loan.** The PI follows.
- **Approve first, lend second.**
- **Earned isn't received.** Interest can count as income before it reaches the bank.
- **CapHive works out the payments and who is late. People make the decisions.**

**More detail:** [Loan or ordinary investment?](loans_and_portfolio_investments.md) · [Managing Loans User Guide](../../user_guides/managing_loans_user_guide.md)
