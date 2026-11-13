# Fund ledger demo fund — `fund_ledger:demo_fund`

Builds a **brand-new fund from scratch**, with the fund ledger switched on and financial statements generated, for demos
on development and staging. Every run creates a new fund. It never touches an existing one, and it refuses to run in
production.

- Code: `lib/tasks/support/fund_ledger_demo_fund.rb` (the builder), `lib/tasks/fund_ledger.rake` (the task)
- Tests: `features/funds/fund_ledger/demo_fund.feature` (D1–D4)
- Not the same as `fund_ledger:seed_demo`, which **fills an existing fund** and adds warnings on purpose

## Running it

```bash
# Staging (staging_in): from the current release
ssh ubuntu@52.66.163.132
cd /home/ubuntu/IRM/current

RAILS_ENV=staging bundle exec rails fund_ledger:demo_fund ENTITY_ID=<id>                          # dry run: prints the plan
RAILS_ENV=staging bundle exec rails fund_ledger:demo_fund ENTITY_ID=<id> EXECUTE=1                # clean INR fund
RAILS_ENV=staging bundle exec rails fund_ledger:demo_fund ENTITY_ID=<id> CURR=USD EXECUTE=1       # clean USD fund
RAILS_ENV=staging bundle exec rails fund_ledger:demo_fund ENTITY_ID=<id> WITH_ISSUES=1 EXECUTE=1  # + issues on the last quarter
```

| Variable | Default | What it does |
|---|---|---|
| `ENTITY_ID` | required | The fund firm that gets the new fund |
| `CURR` | `INR` | `INR`: April year, Indian AIF chart, TDS on distributions. `USD`: January year, VC/PE chart, no TDS |
| `WITH_ISSUES` | off | `1` adds problems to the last quarter (see below) |
| `USER_ID` | the entity's first active user | The maker: prepares the journals, generates the statements |
| `APPROVER_ID` | the entity's next active user | The checker: approves the journals, locks the statements |
| `FUND_NAME` | `Ledger Demo Fund <date time>` | The new fund's name |
| `EXECUTE` | off | Without `1`, nothing is written |

The task ends by printing the fund id and two links: `/fund_ledger_setting?fund_id=…` (the Ledger) and
`/financial_statements?fund_id=…` (the Statements).

## What it builds

```mermaid
flowchart LR
  A["① Fund + setup<br/>chart · system accounts<br/>offsets · rules · tie-outs"] --> B["② Before go-live<br/>Drawdown 1 (45%)<br/>2 portfolio buys"]
  B --> C["Opening balance<br/>approved on the<br/>go-live eve"]
  C --> D["③ Each finished quarter<br/>call · collections · trades<br/>valuations · distribution<br/>entries · journals"]
  D --> E["④ Switch on<br/>(FundLedgerSwitch)"]
  E --> F["⑤ Per quarter<br/>accounting run → tie-out entries<br/>→ Generate → Lock"]
  F --> G["Locked: every quarter but the last<br/>Draft (ready): the last"]
```

**Go-live** is the start of the financial year that holds *today − 3 months*, so there is always at least one finished
quarter. Statements are built for each finished quarter since go-live (up to four).

### Worked example: INR, run on 13 Nov 2026

Amounts are in **₹ lakh**. USD uses the same numbers in units of $100k.

- **Go-live:** 1 Apr 2026 (FY starts in April, and 13 Nov − 3 months = 13 Aug, which falls in FY 2026-27)
- **Quarters:** Q1 (Apr–Jun) and Q2 (Jul–Sep). Q3 isn't finished yet, so it's left out
- **LPs:** Banyan Family Office 500, Coastal Pension Trust 300, Meridian University Endowment 200 (1,000 committed in all)

| When | What | How the ledger sees it |
|---|---|---|
| Before go-live | Drawdown 1 (450, all paid); Northwind 400 sh for 360; Kestrel 50 sh for 40 | Not read. The opening balance stands in for it |
| 31 Mar 2026 | Opening balance (approved): Bank 50, Investments 400, FV adjustment 30 = Accrued expenses 5 + Contributions 450 + Accumulated P&L 25 | Valuations on that day (Northwind 0.925, Kestrel 1.20) give exactly the 30 of FV adjustment |
| Q1 | Drawdown 2 (100; Meridian pays 15 of its 20); opening accruals paid (5); buy Aurora 100 sh for 120; sell Kestrel for 60 (realised 20); Distribution 1 (50 gross, 2 TDS); fee 5 + GST 0.9, audit 1.5, bank 0.05, admin 0.6, interest 1.2, dividend 0.8 | Drawdown receivable shows 5 at 30 Jun |
| Q2 | Meridian's last 5 arrives; fee paid (5.9); TDS deposited (2); Drawdown 3 (80); buy Saffron 60 sh for 60; dividend 3 | Fee payable holds Q2's 5.9 at 30 Sep |

- **Q1:** generated, then **locked**
- **Q2:** generated and left as a **ready draft**
- **Checks on both:** Balance, NAV tie-out, Partners' capital tie-out, Roll-forward and Cash all pass. On Q2, Continuity (its openings against locked Q1) passes too. There are no warnings and nothing is unmapped

### How every check is made to pass

| Check | What makes it pass |
|---|---|
| Switch-on checks | The template sets every system account and offset account. The only mapping rules point at income and expense accounts, so there are no conflicts |
| Cash | The bank statement balance entry (`Cash In Hand / Bank statement balance`, excluded) is set to the ledger's own bank figure at each quarter end |
| NAV tie-out | `NAV / NAV Post Carry` (fund level, excluded) = partners' capital as the Balance check counts it |
| Partners' capital tie-out | `Capital Account / Closing Capital`, one per LP, split pro rata; the last LP takes the rounding |
| No entries | The starter chart is trimmed: accounts the demo never feeds (Stamp duty, Carry payable, TDS receivable…) are removed from the layout and deleted |
| Holdings at cost | Every holding still held is valued at every quarter end |
| Continuity | Quarters are generated in order, and each one is locked before the next is generated |

## `WITH_ISSUES=1`

These are added to the **last quarter only**. The earlier quarters stay clean and locked.

| Issue | Where it shows |
|---|---|
| Bank statement 5,000 below the ledger | Cash check warning on the draft. Locking it would ask for a reason |
| `Non Deal Expense / Director Fees` 0.08, no rule | Mapping tab › Unmapped. Lock stays disabled until it's mapped |
| Legal fees journal **waiting for approval** | Journals list, and the approver's queue |
| Valuation adjustment journal in **draft** | Journals list |
| Courier charges journal **rejected** (back to draft, with the reason) | Journals list |

## Side effects to know

- **No messages to LPs:** calls, remittances, payments and distributions are inserted directly, with their rollups filled. No notices, journeys or LP emails are sent.
- **Portfolio uses the app's own service:** buys and sales go through `PortfolioInvestmentCreate`, so holdings, FIFO cost of sold and valuations are real.
  - Each fund gets its own instrument per company (`<Company> Equity · <fund name>`), so its prices never mix with another fund's.
- **Usual notifications still go out:** switching on and locking send their normal in-app notifications to the firm's users.
- **One background job per lock:** each lock queues `FundLedgerLockSupportJob`, which files the "ledger support as locked" Excel. Sidekiq has to be running for it.
- **Search index skipped:** the demo rows aren't search-indexed (`Chewy.strategy(:bypass)`, as `financial_statements:demo` does).
