# Fund Ledger: Staging Check for Ops

Ten short tests on staging. You don't need to know accounting: each step says what to click and what you should see.

**What the ledger does:** it records both sides of every transaction. When a fund pays a ₹50,000 bill, the expense goes up by ₹50,000 and the bank goes down by ₹50,000. The two sides always match.

**Where the ledger gets its figures, and which test covers it:**

```mermaid
flowchart LR
  R["Fixed rules<br/>(test 2)"] --> C["Calls and distributions<br/>(tests 3, 4)"] --> L["The ledger"]
  M["Mapping rules"] --> A["Account entries<br/>(test 5)"] --> L
  J["Manual journal entries<br/>(test 6)"] --> L
  L --> S["Statements<br/>(tests 7, 8)"]
```

## Before you start

| What | Details |
|---|---|
| Site | Staging: <https://dev.altconnects.com>. Never do this on the live site |
| Fund | **Ledger Showcase Fund**, in the firm **Demo Fund** |
| Person A: prepares | **FM21 User** (finance@caphive.com) |
| Person B: approves | **FM7 User1** (fm1@demofund.com) |
| Passwords | Ask the CapHive team |
| Browser | Sign in as A in a normal window and as B in a private window |
| Dates | Written in words here, because the screens follow your browser's language. 15 Oct 2026 shows as 10/15/2026 in US English, and as 15/10/2026 in UK or Indian English. Type dates the way your screen shows them |
| Amounts | Commas may sit differently: 1,00,30,000 and 10,030,000 are the same number |

| Word | Meaning |
|---|---|
| **Account entry** | One expense or income amount given to CapHive, such as a bill. It has only one side |
| **Mapping rule** | Says which account an account entry goes to. Your firm sets these up |
| **Fixed rule** | How CapHive records its own events, such as calls and distributions. The same for every fund |
| **Adjustment** | A fund's own change to a fixed rule: it moves part of an amount to another account |
| **Journal entry (JE)** | A transaction typed in by hand, for something CapHive has no record of |
| **Debit / Credit** | The two sides of a transaction. They must be equal |
| **Locked period** | A period whose figures are frozen |

Write **Pass** or **Fail** in the last column. Do the tests in order, and **don't stop before test 9**, which puts the fund back as it was.

## Test 1: Note the starting figure

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Open [Close the period](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) | Six steps for **1 Oct 2026 – 31 Oct 2026**. If another period shows, pick this one under **Periods** | |
| 2 | A | Look at step 3, Bank reconciliation. **Write down the amount "to explain"** | About ₹28,50,000. This is normal: October's bank statement has not been uploaded | |

## Test 2: The rules

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Click **Accounts**, then **How CapHive records events** | One card per kind of event (call, collection, distribution, purchase, sale), each marked **Fixed** | |
| 2 | A | Find the capital call card | An adjustment moving **Default Interest** to **Interest income** | |
| 3 | A | Find the distribution card | An adjustment moving **Carry Paid in distribution** to **Carry payable** | |
| 4 | A | Click **Mapping rules**, then **Placed** | Audit Fees goes to Professional fees. Management Fee goes to Management fee (incl. GST) | |

## Test 3: A capital call

You check a call that is already there.

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Open the call [Drawdown 2](https://dev.altconnects.com/capital_calls/1347) | Call Amount 1,00,00,000 and Other Fees 30,000 | |
| 2 | A | Open [its transactions](https://dev.altconnects.com/fund_ledger_transactions?fund_id=382&from=2026-04-01&to=2026-07-31&search=Drawdown+2) | The call, dated 15 Apr 2026, and three collections | |
| 3 | A | Check the call's card against the table below | Every amount matches | |
| 4 | A | Add up the three collections: 60,06,000 + 30,00,000 + 10,24,000 | 1,00,30,000: everything the investors owed has been paid | |

| Drawdown 2 | Debit | Credit |
|---|---:|---:|
| Drawdown receivable | 1,00,30,000 | |
| Unit capital contributed | | 1,00,00,000 |
| Other fees collected | | 10,000 |
| Interest income (the adjustment from test 2) | | 20,000 |

## Test 4: A distribution

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Open [Distribution 1](https://dev.altconnects.com/capital_distributions/482) | Gross 50,00,000 and Net 42,00,000 | |
| 2 | A | Open [its transactions](https://dev.altconnects.com/fund_ledger_transactions?fund_id=382&from=2026-06-01&to=2026-06-30&search=Distribution+1) and check them against the table below | Every amount matches | |

| Distribution 1 | Debit | Credit |
|---|---:|---:|
| Distributions to unitholders (gross) | 50,00,000 | |
| HDFC Current A/c 0123 (what was paid out) | | 42,00,000 |
| TDS payable (tax held back) | | 2,00,000 |
| Carry payable (the adjustment from test 2) | | 1,00,000 |
| Unit capital contributed (reinvested) | | 5,00,000 |

## Test 5: An account entry and its mapping rule

You add a bill that no rule knows about, then tell CapHive where it goes.

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Open [Account entries](https://dev.altconnects.com/account_entries?fund_id=382) and click **New Account Entry** | A blank form | |
| 2 | A | Fill in: reporting date **15 Oct 2026**, entry type **Expense**, name **Ops test bill**, amount **50000**. Save | The entry is saved | |
| 3 | A | Open [Mapping rules, For review](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules&tab=review&period_start=2026-10-01&period_end=2026-10-31) | **Ops test bill** is listed: CapHive doesn't know where it goes yet | |
| 4 | A | Click **Map** on that row. Under **Goes to** choose **Professional fees**, then click **Save rule** | The row has left **For review** and the rule is under **Placed** | |
| 5 | A | Open [October's transactions](https://dev.altconnects.com/fund_ledger_transactions?fund_id=382&from=2026-10-01&to=2026-10-31) and find **Ops test bill** | Professional fees debit 50,000, HDFC credit 50,000. You typed one side and the ledger added the other | |

## Test 6: A manual journal entry

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Open [Journal entries](https://dev.altconnects.com/fund_ledger_journals?fund_id=382) and click **New journal entry** | A list headed **What happened?** | |
| 2 | A | Click **Paid the manager** | Two accounts are filled in: Management fee payable and HDFC Current A/c 0123 | |
| 3 | A | Set the date to **15 Oct 2026** and the description to **Ops test payment** | | |
| 4 | A | Type **100000** as the debit on Management fee payable, and **90000** as the credit on HDFC. If the credit filled itself, overwrite it | A red line saying the two sides don't balance. The save buttons are disabled | |
| 5 | A | Change 90000 to **100000** | A green line starting "Balanced" | |
| 6 | A | Click **Save and send for approval**. **Write down the JE number** | **Waiting for approval**. The **Approve** button is disabled, because you can't approve your own entry | |
| 7 | B | Open the JE, click **Reject**, type a reason, confirm | It is back in **Draft** | |
| 8 | A | Refresh the JE. Click **Edit**, then **Save and send for approval** | B's reason was shown at the top. Now it is **Waiting for approval** again | |
| 9 | B | Refresh the JE, click **Approve**, confirm | **Approved**, and there is no **Edit** button | |

## Test 7: The statements pick it all up

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Open [Close the period](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) for October. On step 4, click **Generate again** and confirm | | |
| 2 | A | Wait a minute and refresh. Look at step 3 | The amount "to explain" is **₹1,50,000 more** than in test 1: your 50,000 bill plus your 1,00,000 payment | |

If nothing has changed after 5 minutes, mark it as Fail and tell the team. Skip test 8, but still do test 9.

## Test 8: Read the statements

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Open the [October statements](https://dev.altconnects.com/financial_statements/11) and click **Balance Sheet** | The fund's assets, liabilities and capital at 31 Oct 2026 | |
| 2 | A | Look at the last line, **Assets = Liabilities + Partners' capital** | A green ✓. This is the main thing the ledger is for | |
| 3 | A | Click the figure beside **HDFC Current A/c 0123** in the column for 31 Oct 2026 | A list of every transaction behind that figure, including your 50,000 bill and your 1,00,000 payment | |
| 4 | A | Compare the last balance in the list with the figure you clicked | They are the same | |
| 5 | A | Close the list. Go to [Close the period](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) for October and look at step 5, Checks agree | Step 5 is ticked. Reminders and warnings are fine; a check marked as apart is a Fail | |

## Test 9: Put everything back

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Open your JE and click **Reverse**. Check the date is **15 Oct 2026**, then click **Create reversal** | A new draft with the debit and credit swapped. An approved entry is never deleted, only reversed | |
| 2 | A | Click **Submit for approval** and confirm | **Waiting for approval** | |
| 3 | B | Open the new JE, click **Approve**, confirm | **Approved** | |
| 4 | A | **Accounts → Mapping rules → Placed**: click **Delete** on the **Ops test bill** rule only | The rule is gone | |
| 5 | A | [Account entries](https://dev.altconnects.com/account_entries?fund_id=382): open **Ops test bill** and click **Delete** | The entry is gone | |
| 6 | A | **Close the period**, step 4: **Generate again**. Wait a minute and refresh | Step 3 shows the **same amount as in test 1** | |

If A has no **Reverse** or **Delete** button, stop and tell the team: A's login is missing a permission.

## Test 10: A locked period is protected

April to June 2026 is locked, so nothing new may change it.

| # | Who | Do this | You should see | Pass? |
|---|---|---|---|---|
| 1 | A | Create the same journal entry as in test 6, but dated **15 Jun 2026**, and send it for approval | **Waiting for approval** | |
| 2 | B | Open it, click **Approve**, confirm | Refused, with a message that the April to June statements are locked | |
| 3 | A | Clean up: open it, click **Edit**, then **Save draft**, then **Delete** | The entry is gone | |

## Please leave alone

- **Other people's journal entries, account entries and mapping rules.** They are demo data.
- **Lock**, **Unlock**, **Setup** and **Adjust**. They are not part of this check.
- **New calls or distributions.** Don't create any here: tests 3 and 4 use the ones already there.

## If a step fails

Send the team the test and step number, whether you were A or B, what you saw, and a screenshot.

To learn more about this fund, see [The Ledger Showcase Fund](../../../operations/fund_ledger_showcase_fund.md).
