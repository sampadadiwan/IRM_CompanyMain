# {Fund name}: a walkthrough

{Environment} · figures of {date} · read as {person}, who sees what is described here · for {reader}

> This names borrowers who are late. It is for the fund's own staff, not for investors.

## In one minute

<!-- 3 to 5 lines: what the fund does, how much it lent and to how many, what is going well, what is not. -->

| | |
|---|---|
| Lent and not yet repaid | {per currency} |
| Overdue | {per currency} |
| Loans | {n}: {how many in each state} |
| Needs someone today | {n} things |

## How the pieces fit

<!-- Keep as it is. Swap the borrower and amounts for the healthy loan of this fund. -->

```flow
Terms approved
Payments worked out
Money lent
Borrower pays
Quarter closed
Fund's value and ratios
late: Watch, default, restructure or write-off
```

| Word | Meaning | Here |
|---|---|---|
<!-- Only the words this walkthrough uses: principal, due, accrued interest, PIK, covenant, default, value, period close. -->

## The tour

<!-- Same four parts at every stop. "What you see" is this fund's own figures; "Why" is from the user guide. -->

### 1. Overview: what needs me today?

**Open:** {base}/funds/{id}?tab=loans-tab

**What you see**

| Item | Loan | Since | Amount | What to do |
|---|---|---|---|---|
<!-- `attention`, in its own order, each loan linked with its view_link -->

**Why it is there:** {most urgent first: defaults, late payments, broken covenants, approvals, missing results. An item goes
away when its cause does, not when someone ticks it.}

**Try this:** {hover the (i) on one card; choose Credit or Approvals above the list}

### 2. Loan book: what did we lend, and on what terms?

**Open:** {base}/funds/{id}/loans

<!-- One row per loan: borrower (link), terms in short, outstanding, state. Say what Current, Waiting for approval and Closed hold. -->

### 3. Dues: who has to pay, and when?

**Open:** {base}/funds/{id}/loan_dues

<!-- What is late and by how long, then the next three payments. Take one payment and show how its amount is worked out. -->

### 4. The loans worth opening

<!-- 3 to 6 loans, the healthy one first. For each: -->

#### {Borrower}: {its story in five words}

**Open:** {base}/loans/{id} · {the tab to look at: ?tab=payments-tab, terms-tab, income-tab or credit-tab}

| What you see | Why |
|---|---|
| {figure or badge} | {the reason, from this loan's terms and decisions} |

**What happens next:** {next due date and amount, the approval it waits for, or what the borrower must do}

### 5. Credit: which loans are in trouble?

**Open:** {base}/funds/{id}/loan_credit

<!-- Suggestions against decisions: CapHive suggests, a person decides. Name one of each if this fund has them. -->

### 6. Period close: what did we earn, and is it final?

**Open:** {base}/funds/{id}/loan_period_closes

<!-- The period in progress and what stops it, step by step. Then the last closed period: who sent it and who closed it.
     Why close at all: dates are locked, and interest receivable joins the fund's value. -->

### 7. Borrowing: what does the fund itself owe?

**Open:** {base}/funds/{id}/fund_facilities

<!-- Limit, drawn, available, repay by. Say that this is the fund's own debt, not a loan it made. -->

### 8. Ratios: how is the whole book doing?

**Open:** {base}/funds/{id}?tab=fund-ratios-tab

| Ratio | Here | The question it answers | What moves it |
|---|---|---|---|
<!-- 4 to 6 loan ratios this fund's stories explain, plus XIRR or TVPI. Tie each to a loan above. -->

## Questions people ask

<!-- 4 to 6, each answered with this fund's own figures. Good ones:
     Why is this loan worth less than is owed? Why does it owe more than we lent? Why isn't the interest counted?
     Why can't I close the quarter? Why did CapHive suggest this, and what if I disagree? -->

## Not shown here

<!-- Loans left out (linked), parts that failed, anything the signed-in person can't see. -->
