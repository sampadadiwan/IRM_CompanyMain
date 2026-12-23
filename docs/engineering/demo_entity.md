# The demo fund manager: `irm:seed_demo_entity`

## The problem

The older `irm:generate*` tasks fill tables with unrelated random rows. Totals do not tie, ratios are blank, KPIs do not
belong to anything the fund owns, and none of the trouble a real fund meets is there. They are no use for a demo, and
they hide bugs that only show up when the numbers have to add up.

`irm:seed_demo_entity` builds **one** firm, Banyan Ridge Capital, by playing a fund's life forward in date order
through the app's own services.

```bash
bin/rails irm:seed_demo_entity                     # dry run: print the plan and the planted issues
bin/rails irm:seed_demo_entity EXECUTE=1           # build it (several minutes)
bin/rails irm:seed_demo_entity ENTITY_NAME="Acme Capital" EXECUTE=1
bin/rails irm:seed_demo_entity CURR=USD ENTITY_NAME="Acme Capital US" EXECUTE=1
```

| Variable | Meaning |
|---|---|
| `EXECUTE=1` | Write. Without it nothing is created. |
| `ENTITY_NAME` | Another name. An existing name is refused; delete that entity first. |
| `CURR` | Main currency of the firm and its funds: `INR` (default), `USD`, `SGD`, `AED` or `THB`. See below. |
| `GEMINI_API_KEY` | The firm's Gemini key. Default: `GOOGLE_GEMINI_API_KEY` from the Rails credentials. |
| `OPEN_FUND=0` | Skip the open-ended fund. |
| `PASSKEY_SUDO=1` | Also switch on the passkey check for approvals and deletes. |

Log in as `meera@`, `arjun@` or `kabir@banyan-ridge-capital.test`, password `password`. Meera prepares, Arjun approves,
Kabir is an analyst.

It refuses to run in production and on the copy of production data (port 33066). It needs Redis, Elasticsearch and the
XIRR service on port 8000.

## Another currency: `CURR=USD`

**Why it changes more than the currency code.** The story is written in crores of rupees. The same numbers in dollars would
be a fund a hundred times too big for the companies it owns. So each currency has its own size for one "crore" of the story,
worth roughly the same money, and the ratios and planted problems come out alike.

**Example.** Bharat Pension Trust commits 60. With `INR` that is Rs 60 Cr. With `USD` it is $8.4 million (60 x 140,000), and the
investor is called Lakeshore Pension Trust.

| | `INR` | Any other currency |
|---|---|---|
| Amounts shown in | Crores | Millions |
| One folio and one company in another currency | USD | SGD for a USD firm, otherwise USD |
| Management fee | Plus 18% GST | No GST |
| Financial year | April to March | Calendar year |
| Ledger chart | Indian AIF | VC / PE (US GAAP) |
| Compliance | SEBI pack and LPA pack | LPA pack only |
| Company valuations | March and September | June and December |
| Names, cities, tax numbers | Indian | American |

The flag is `CURR`, not `CURRENCY`: that one is the app's own setting, the list of currencies it offers. To add a currency,
add a row to `Market::CURRENCIES` in `lib/tasks/support/demo_entity/market.rb`.

The rest of this page describes the INR firm.

## What is typed in and what the app works out

| Typed in (what happened) | Worked out by the app |
|---|---|
| Commitments, calls, receipts | Remittances, statuses, catch-up for the second close, units |
| Purchases, sales, per-share prices | FMV, cost of what was sold, gains |
| Invoices, interest received | Each folio's share, management fee, GST, carry, cash, net current assets |
| | XIRR, MOIC, DPI, RVPI, TVPI for the fund and every folio |

**Example.** On 30 September 2026 the script has recorded a Kirana share price. It never writes "FMV". The quarter close
issues units, runs the allocation with the fund's own formulas (`FundBook::FORMULAS`), and then runs `FundRatiosJob`.
The ratio code reads one `Portfolio FMV`, `Cash In Hand`, `Net Current Assets` and `Estimated Carry` entry per folio, so
the formulas add each company's FMV up into one entry first.

A quarter's expenses are paid in the next quarter. So they are net current assets (a payable) now and reduce cash later.

## Ledger and financial statements

Each closed-ended fund keeps the fund ledger and quarterly statements. **Why:** they reach the same figures by a second route,
so the statements prove the quarter close instead of repeating it.

- The quarter close works out each investor's `Closing Capital` from holdings, cash and unpaid bills.
- The ledger works out partners' capital from calls, receipts, purchases, sales, prices, payouts and journals.
- The statements' own checks compare the two, and compare the ledger's bank with the bank statement.

**Example: the April to June 2025 quarter of Fund I.**

1. On 31 March 2025 the audited balance sheet is entered as the opening balance. The profit in it is worked out, not used to
   force a fit, so the journal only saves if the fund's records balance. The app's switch-on checks then pass.
2. On 10 and 15 April two journals pay the last quarter's fee and invoices. Meera prepares them, Arjun approves them.
3. On 30 June the quarter closes, the bank's balance is entered, and the statements are generated and locked.

Every quarter but the newest is locked. Fund I's newest is a draft with a bank difference of Rs 12,500, an entry nobody
mapped, and journals that are waiting, unfinished and sent back. Fund II's newest is clean and ready to lock: use it to
show locking. The open-ended fund has no ledger.

A fund-level total made by a formula is always stored as a *running total*, even when it holds one quarter's amount. The
ledger would read that wrongly for the management fee, so a separate formula, `Management Fee and GST to Date`, feeds it.

## Compliance

Both funds have the SEBI pack and an LPA pack of the firm's own limits. Nothing writes a result: the real nightly run tests
the rules on four dates.

**Example.** The LPA allows 13% of investable funds in one company. The follow-on took Kirana to 14.54%, so the run opens a
register item. Kabir has sent an explanation, which waits for Arjun's approval.

| Finding | Where it comes from |
|---|---|
| Single-company limit broken | The Kirana follow-on |
| IC notes: one late, one unsigned, one missing | SkillSprout, the bridge note, the Kirana follow-on |
| Invested more than the committee approved | Tandoor |
| Expense cap: passes for Fund I, "could not check" for Fund II | Fund I's costs are read from its statements; Fund II's were never entered |
| Filings | Fund I's are done, the investors' report late; Fund II's are overdue |

The SEBI pack is shared by every firm in a database. If it is missing, the task loads it, marked **"DEMO ONLY — not counsel
reviewed"**. No AI is called: the facts in the IC notes are entered as if by hand.

## What-if scenarios

Fund I has three scenarios in Scenario Studio (`/fund_scenarios?fund_id=<Fund I>`). **Why:** an empty screen shows nothing,
and these three use all five assumption types. Each starts from the actuals at the last quarter close. Only the assumptions
are typed in; the app computes the results, the sensitivity grid and the published ratios.

| Scenario | Assumptions | Shows | State |
|---|---|---|---|
| Exit Aster Labs at 3x cost and pay out | Exit 100% in six months, then distribute 90% after 30 days | DPI up, sensitivity grid | Published |
| Stress: Urban Loom written off, Tandoor marked down | Write-off, revalue by -25% | TVPI down | Draft |
| Kirana follow-on paid by a capital call | Follow-on, marked up 30% | A capital call added to the flows | Draft |

**Example.** Open the first one, then **Compare** it with the stress case to see the good and bad case side by side.

The published ratios are labelled with the scenario's name, so the fund's reported figures do not change. Investors never
see scenarios.

## Deals

Two deals, with every part of the deal investor panel filled in. **Why:** a deal investor with only a status and an amount
leaves most of the panel empty.

| Deal | State | Investors |
|---|---|---|
| Project Monsoon | Open, started 60 days ago | Five, at different stages |
| Meridian Robotics co-investment | Closed on the day Fund II bought the company | Two, every step complete |

**The five investors of Project Monsoon**

| Investor | Step it is on | What it shows |
|---|---|---|
| Bharat Pension Trust | Due Diligence | The lead investor, on plan |
| Silverline Fund of Funds | Management Meeting | A task due in two days |
| Ganga Endowment Fund | NDA Signed | Silent for 24 days, NDA task 20 days late, flagged stagnant |
| Iyer Family Office | Transaction Documents | Close to closing |
| Vridhi Insurance | Term Sheet | Declined: "Valuation too high", with a comment |

The script completes steps. The app does the rest:

```mermaid
flowchart LR
  A[Script completes a step] --> B[App moves the investor to the next step]
  B --> C[App creates that step's tasks]
  B --> D[App moves the board card]
  C --> E[Next Task on the deal grid]
```

**Example.** Bharat has finished four steps, so it is on Due Diligence. The app created "Open the data room" and "Answer the
diligence questions" at that point. The first is due in six days and is shown as Next Task.

- **Last interaction** comes from the notes and finished tasks. The app stamps today on every edit, so the script asks it to
  work the date out again at the end.
- **The timeline shows the day you ran the task**, because the audit trail records when a change was really made.

## Custom notifications

The firm has its own wording for every email the company and its funds can send. **Why:** without templates each email has
CapHive's standard text, and nobody can see which level wins.

| Level | Templates |
|---|---|
| Company | KYC (with a "First" and a "Final" reminder), documents, investment opportunities |
| Each closed-ended fund | Call notice, reminder, payment received, distribution, and two ad-hoc emails |
| Open-ended fund | All 13 dealing emails, and the two ad-hoc emails |
| One call or distribution | Calls 4, 5 and 6 and Distribution 3 of Fund I |

**Example: three call notices in Fund I.**

1. Call 6 has its own notice, so investors get the text about the new platform deal.
2. Call 5 has its own notice too, but it is a draft and switched off. The app uses the fund's notice.
3. Call 4 has only its own *reminder*. Its notice comes from the fund, its reminder is the firmer one.

The side letter email in Fund I must have the side letter attached. Only two investors have one, so the app skips the others
and tells the sender.

- **No template has a WhatsApp text.** The sandbox setting redirects emails only, so a WhatsApp message would go to a real
  phone number if someone adds one.
- **The open-ended fund's investor emails that have an on/off switch are still off** (`EvergreenDemoFund` sets them so). Switch
  them on in the fund's settings to use their templates.

## Checks at the end

The task compares the app's figures with the raw records by another route: cash against the bank position, folio FMVs
against the portfolio, collected against verified receipts, units against receipts and payouts, shares against 100%, and
that Jarvis and the Support Assistant are really offered. It also builds sample emails with the app's own mailers and looks for
placeholders left unfilled. **It ends with an error if any check fails**, so nobody presents
numbers that do not tie.

## AI and modules

Every module, integration and agent flag is on. Jarvis and the Support Assistant both appear, and the default model, the
Jarvis deep-answer model and every agent are `gemini-3.8-flash`. The key is copied to the firm's settings because Jarvis reads
only the firm's own key.

Three flags stay off:

- `enable_ckyc`: the app refuses it without a tested live CKYC connection.
- `enable_passkey_sudo`: a user without a passkey could not approve or delete anything. `PASSKEY_SUDO=1` switches it on.
- `enable_unused`: a retired flag.

## No real emails or messages

- **While it builds:** mail is off, and the delayed jobs that send notifications are dropped.
- **Email afterwards:** the firm is put in sandbox mode before anyone is added to it, so mail goes to `ops@<firm>.test`. Every
  address is `example.com` or `.test`, where no mailbox exists.
- **WhatsApp afterwards:** off for every investor access and every user, and nobody has a phone number. **Why all three:** the
  sandbox does not cover WhatsApp, and the app switches WhatsApp on for each investor user it creates.

The task ends with an error if any of this is not true. It holds until someone edits the firm: do not type a real address or
phone number into it.

## Planted issues

The task prints the full list. In short:

- **Calls:** a defaulter, a part payer, an overpayer, an unverified receipt, a notice never sent, an excused investor, a
  second-close catch-up, a top-up, a dollar folio, and a call and a distribution waiting for approval.
- **Transfers and payouts:** half a folio sold to another investor, and a bounced payout.
- **KYC:** expired, possible AML match, half-filled, never sent.
- **Portfolio:** a write-off, a down round, a stale price, full and part exits, a follow-on, a converted bridge note, a 1:5
  split, a dollar holding, and one company held by two funds.
- **KPIs:** budgets missed (red and amber), a missing report, a company that stopped reporting, unapproved figures, a
  restated figure, and a company with no revenue.
- **Deals:** an investor gone silent with an overdue task, and one that declined on price.
- **Side letters:** a fee discount awaiting review, an MFN right, a recurring report, an overdue item.

## Good to know

- **Order matters.** The story runs by date because a conversion also changes the original holding's cost for earlier dates.
  Re-running an old quarter's allocation afterwards gives different cost figures for CareFirst.
- **Why the bridge note is bought and converted in one quarter.** Converting it removes its cost for earlier dates too. If a
  quarter holding the note were already locked, the next quarter would fail the continuity check (here by Rs 3 Cr).
- **Do not generate units again for a call made before the transfer.** The buyer's copied remittances have no units of their own,
  so the units job issues them a second time.
- **A failed run leaves a part-built entity.** The error names it. Delete it and run again.

Code: `lib/tasks/support/demo_entity.rb` (the firm and the story), `demo_entity/market.rb` (currency and what follows from it), `demo_entity/fund_book.rb` (fund operations, formulas,
checks), `demo_entity/ledger_book.rb` (ledger, statements), `demo_entity/compliance_desk.rb`,
`demo_entity/notification_desk.rb`, `demo_entity/scenario_desk.rb`, `demo_entity/deal_desk.rb`, `demo_entity/portfolio_company.rb`. Test: `features/demo_data/demo_entity.feature`.
