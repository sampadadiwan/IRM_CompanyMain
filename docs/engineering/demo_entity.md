# The demo fund manager: `irm:seed_demo_entity`

## The problem

The older `irm:generate*` tasks fill tables with unrelated random rows. Totals do not tie, ratios are blank, KPIs do not
belong to anything the fund owns, and none of the trouble a real fund meets is there. They are no use for a demo, and
they hide bugs that only show up when the numbers have to add up.

`irm:seed_demo_entity` builds **one** firm, Banyan Ridge Capital, by playing a fund's life forward in date order
through the app's own services.

```bash
bin/rails irm:seed_demo_entity                     # print the options, run nothing
bin/rails irm:seed_demo_entity EXECUTE=0           # dry run: print the plan and the planted issues
bin/rails irm:seed_demo_entity EXECUTE=1           # build it (several minutes)
bin/rails irm:seed_demo_entity ENTITY_NAME="Acme Capital" EXECUTE=1
bin/rails irm:seed_demo_entity CURR=USD ENTITY_NAME="Acme Capital US" EXECUTE=1
```

| Variable | Meaning |
|---|---|
| `EXECUTE=1` | Write. With `EXECUTE=0`, or with other options and no `EXECUTE`, it is a dry run. |
| `ENTITY_NAME` | Another name. An existing name is refused; delete that entity first. |
| `CURR` | Main currency of the firm and its funds: `INR` (default), `USD`, `SGD`, `AED` or `THB`. See below. |
| `GEMINI_API_KEY` | The firm's Gemini key. Default: `GOOGLE_GEMINI_API_KEY` from the Rails credentials. |
| `OPEN_FUND=0` | Skip the open-ended fund. |
| `DEBT_FUND=0` | Skip the debt fund. |
| `SPV=0` | Skip the US SPVs and their opportunities. A firm built with `SETUP` never has them: the right answers of Jarvis's tests are written without. |
| `PASSKEY_SUDO=1` | Also switch on the passkey check for approvals and deletes. |
| `ONLY=debt_fund` with `ENTITY_ID` | Add only the debt fund to a firm that is already there. See below. |
| `ONLY=advisors` with `ENTITY_ID` | Add only four investor advisors to a sandboxed demo firm that is already there. Safe to run twice. |
| `ONLY=cap_tables` with `ENTITY_ID` | Add only the cap tables of Kirana and CareFirst to a sandboxed demo firm made before it had any. The other companies keep none. Safe to run twice; refused if the companies have a cap table already. |
| `ONLY=spvs` with `ENTITY_ID` | Add only the US SPVs to a sandboxed demo firm that is already there, and switch the SPV feature on. Safe to run twice. See [SPVs](#spvs). |
| `FUND_NAME` | With `ONLY=debt_fund`: the fund's name. Default: the firm's name and "Credit Fund I". |

Log in as `meera@`, `arjun@` or `kabir@banyan-ridge-capital.test`, password `password`. Meera prepares, Arjun approves,
Kabir is an analyst.

It refuses to run in production and on the copy of production data (port 33066). It needs Redis, Elasticsearch and the
XIRR service on port 8000.

## Only a debt fund, in a firm already there: `ONLY=debt_fund`

```bash
bin/rails irm:seed_demo_entity ONLY=debt_fund ENTITY_ID=2108             # dry run: what it would use and add
bin/rails irm:seed_demo_entity ONLY=debt_fund ENTITY_ID=2108 EXECUTE=1
```

It plays the debt fund's story alone (see [The debt fund](#the-debt-fund)), in the firm's own currency, and a last check compares
the firm's other funds with how they were.

```mermaid
flowchart LR
  A["Firm already there"] --> B{"Anything in<br/>the way?"}
  B -- "yes" --> C["Stops, says why,<br/>creates nothing"]
  B -- "no" --> D["Loans and the loan<br/>agents switched on"]
  D --> E["Missing investors added"]
  E --> F["Debt fund, ten loans,<br/>papers, quarter closes"]
  F --> G["Checks: it ties, and the<br/>other funds are unchanged"]
```

| Shared by the whole firm | What the task does |
|---|---|
| People | Uses the firm's own: an approver, and a company administrator to prepare. Creates nobody |
| Investors | Uses those of an earlier seed; adds the missing ones with a verified KYC |
| Benchmark rates | Takes one nothing in the firm uses, as a rate sets the interest of every loan that follows it. **Example:** a firm with repo rates gets the floating loan on SOFR |
| Exchange rates | Uses the firm's own. Adds made-up ones only when it has none for the pair |
| Loan names | A name already lent under gets another ending: "14% Secured NCD - Series 2" |
| Messages | No email, WhatsApp or phone notice while it builds. In-app notices do appear |

It stops before creating anything when: there is no approver; funds, portfolios or KYCs are off; the fund's name is taken; an
investor of the same name is the firm's own; an integration is working (pause it, or old steps are posted there); every
benchmark is in use; or the firm's exchange rates start too late.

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

## The debt fund

**Banyan Ridge Capital Credit Fund I** is a closed-ended fund that lends money (Rs 100 Cr committed). **Why:** a loans screen with
only good loans shows nothing, so there is one of each trouble a lender meets. Open it at `/funds/<id>?tab=loans-tab`; the task
prints the link. The firm's *Debt funds* switch and the fund's *Loans* switch are both on.

| Borrower | Loan | What it shows |
|---|---|---|
| Nila Foods | Rs 18 Cr, 14% | A good loan: paid on time, upfront fee, interest cover covenant met |
| Kaveri Logistics | Rs 12 Cr, repo rate + 9% | A floating rate, principal repaid every quarter, latest payment half paid |
| Mira Hospitals | Rs 8 Cr, 12% + 3% PIK | Interest added to the loan |
| Straits Marine | USD 600,000, 11% | A loan in another currency |
| Tapti Packaging | Rs 10 Cr, Rs 6 Cr drawn, 15% | Two draws, broken debt covenant, Watch, newest result missing |
| Mandovi Hotels | Rs 8 Cr, 15% | Missed two payments; restructured, unpaid interest added to the loan |
| Orion Textiles | Rs 5 Cr, 16% | In default, penal interest, worth 60%, a part write-off waiting for approval |
| Vela Solar | Rs 4 Cr, 18% | Settled at 60%, the rest written off, a little recovered; closed |
| Sarayu Chemicals, Palar Ceramics | Not lent | Terms waiting for approval; a draft |

The fund also has two calls, three distributions of interest and repaid principal, and a Rs 10 Cr bank facility: one draw repaid, one open.

**What happens at a quarter end**

```mermaid
flowchart LR
  A[Loans valued] --> B["Loan period close<br/>Meera sends, Arjun approves"]
  B --> C[Prices saved on the holdings]
  B --> D[Interest receivable]
  R[Loan receipts] --> E[Interest received,<br/>entered on the fund]
  C --> F[Quarter close]
  E --> F
  F --> G[Fund ratios and loan ratios]
  D --> G
```

- **Interest received is entered on the fund once a quarter.** The quarter close can't read loans. The amount is added up from the
  loan receipts, and a final check compares the two.
- **Each loan step runs with the clock set to its own day.** Loan services compare dates with today. **Example:** without it, Vela's
  default of November 2025 would say the payment was over a year late instead of 97 days.
- **The loans have papers, so the loan agents have something to read.** They hang on the loans, never on the fund: a fund's
  documents can be opened to investors, and these name borrowers who are late.

| Paper | On | Give it to | What the agent should find |
|---|---|---|---|
| Loan Agreement | Every loan lent | Loan › Credit › **Read a document** | On Mira, two covenants that are not recorded yet |
| Compliance Certificate | Tapti Packaging | the same | 4.2x for the newest quarter, over the limit of 4 |
| Term Sheet | Palar Ceramics (the draft) | **Describe in words** (download it first) | The terms, a 1% fee and 2% on late amounts |
| Bank Statement | Kaveri Logistics | Dues › **Read bank statement** (download it first) | One receipt recorded already, Kaveri's balance, one of Orion's payments, and one that is not a loan |

The task attaches the papers but does not run the agents, as that calls the AI. Start **Loan Review** from the agent's page.

- **Not built for this fund:** a fund ledger, financial statements, compliance packs, and tax withheld by borrowers.

## SPVs

Three US deals at three stages, always in dollars. **Why:** an empty SPV list shows nothing, and Create SPV needs an opportunity that is
allocated and locked.

```bash
bin/rails irm:seed_demo_entity ONLY=spvs ENTITY_ID=2061             # dry run: what is there and what would be added
bin/rails irm:seed_demo_entity ONLY=spvs ENTITY_ID=2061 EXECUTE=1
```

| Deal | Stage | Members | Money |
|---|---|---|---|
| Lakefront Storage SPV | Made from a template | 3 | $750,000 called, all paid |
| Northstar Robotics | Opportunity converted into an SPV | 6 | $2.0 million called, $1.6 million paid; Cedar Grove paid half, Marcus Ellison nothing |
| Halyard Bio | Allocated and locked, **for you to convert** | 4 | $1.5 million allocated |

```mermaid
flowchart LR
  A["Investors ask<br/>for amounts"] --> B["App allocates<br/>the raise"]
  B --> C["Allocations locked"]
  C --> D["Create SPV<br/>(the app's conversion)"]
  D --> E["One commitment<br/>per allocation"]
  E --> F["Capital call<br/>and receipts"]
```

**Example.** Six investors ask Northstar for $2.6 million, and it raises $2 million. Harbor Point asks for $650,000, so the app gives it $500,000.
The conversion makes that a $500,000 commitment, and the call asks for $500,000. The final checks compare these.

**To try it:** open Halyard Bio, choose **Create SPV**. The preview warns that Juniper Row's KYC is not verified, and leaves out Tidewater
Angels, which was not accepted.

| Also made | Detail |
|---|---|
| Templates | Co-invest LLC (3(c)(1), 100 investors), qualified purchasers (3(c)(7), no cap), and an archived one |
| Word templates | Subscription agreement, call and distribution notice from `docs/gtm/us_spv_templates`. They are drafts no lawyer has checked, and say so |
| Tax numbers | Made up so that nobody can have them: no SSN starts with 000, no EIN with 00 |

**Parts that wait for their tables.** Run the same command again after the migrations; it adds what is missing.

| Part | Needs | What you see |
|---|---|---|
| Country and state | Onboarding and filing tables | On each member's KYC |
| Declaration wording | The same | A specimen statement, two boxes every investor must tick and one they may leave. Set on the templates in use and both SPVs, so one answer serves both. Left alone once anybody in the firm has answered, or where you have written your own words |
| Eligibility answers, ticked boxes, tax forms | The same, on every site | One answer to review, one W-8BEN run out, retirement money at 20% |
| First sale date, Form D, state notices | Onboarding and filing tables | Northstar: Form D filed, state notices late. Lakefront: due soon |

- **State rules** are shared by every firm in a database. If they are missing the task loads them, marked as not reviewed by a lawyer.
- **Nothing is asked of the SEC.** The SPVs have no SEC number (CIK), and the Form D number is all zeros.
- **A second run leaves your work alone.** An SPV you made, undid or called money on is not touched.
- **Not built:** a purchase of the company's shares, quarter closes and returns, signed documents.

## Compliance

Fund I and Fund II have the SEBI pack and an LPA pack of the firm's own limits. Nothing writes a result: the real nightly run tests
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

## Cap tables

Every portfolio company the equity funds bought has a cap table, from its founding to the latest round. Open it from the company's
page: **Actions › CapTable**. Borrowers of the debt fund have none: the fund lends to them and holds no shares.

| Part of the table | Where it comes from |
|---|---|
| The firm's own row | The funds' purchases and sales: shares, dates and prices |
| Total number of shares | The count the company's valuations are worked out on, after any split. Without one, the first purchase is taken as 10% |
| Founders, option pool, angels, co-investors | Made up. They hold the rest |
| Percentages, totals, charts | The app |

**Example: Kirana.** The founders and an angel round start it. Fund I joins at the Series A and follows on at the Series B, and Fund II buys
in the follow-on round. The firm's row is the two funds' shares added up, after the 1:5 split.

The app keeps a cap table in one of two ways, and a company uses only one of them:

```mermaid
flowchart LR
  A["Purchases and sales<br/>of one company"] --> B{"Has the firm sold<br/>any shares?"}
  B -- "no" --> C["Investment rows<br/>each round adds shares"]
  B -- "yes: Sahaay, SwiftRoute" --> D["Shareholding patterns<br/>each round restates everybody"]
  C --> E["Cap table screen"]
  D --> E
```

- **Why sold companies differ:** investment rows only add up, so a sale has no place there. **Example:** SwiftRoute was sold in full, so its
  last round, "Secondary Sale", shows the firm with 0 and the buyer with the shares.
- **Options count only in the fully diluted columns**, as nobody has used them yet.
- **The final checks** compare the firm's row with the funds' holdings, and each table's total with the company's share count.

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

## Document templates

Every fund has Word templates. **Why:** without a template, "Generate" on a fund, call or folio has nothing to work from.

| Template | Tag | Needs a verified KYC | Fund I, Fund II and the debt fund | Open-ended fund |
|---|---|---|---|---|
| Contribution Agreement | Commitment Template | Yes | Yes | Yes |
| Drawdown Notice | Call Template | No | Yes | Yes |
| ILPA Drawdown Notice | Call Template | Yes | Yes | Yes |
| PCAP Statement | Investor Statement Template | Yes | Yes | – |
| ILPA Statement | Investor Statement Template | No | Yes | – |
| Statement of Account | Investor Statement Template | Yes | – | Yes |

- **Why the open-ended fund differs:** it has no quarter close, so the PCAP and ILPA figures do not exist for it. Its statement
  is about units and NAV per unit, and is the app's own sample, `public/sample_uploads/Evergreen Statement Template.docx`.
- **No client names.** The five files came from CapHive's own demo fund. Names, addresses, mailboxes, a signature and the files'
  author properties were removed. The fund, firm, email and currency are merge fields. **Example:** the notice of "Acme Capital
  Fund I" says "Acme Capital Fund I" and "USD" when built with `CURR=USD`.
- **The agreement is written for an Indian AIF**, whatever `CURR` is.
- The seed only attaches the templates. It generates no documents.

### Where the statement figures come from

`StatementFormulas` adds "Reporting" formulas that run at each quarter close, after the accounting ones. Each makes one entry per
folio, and the engine adds the folios up for the fund. A field finds its entry by name:

```mermaid
flowchart LR
  A["Calls, payouts, sales,<br/>fees and invoices"] --> B["Quarter close<br/>(accounting formulas)"]
  B --> C["Statement formulas<br/>entry type Reporting"]
  A --> C
  C --> D["Quarterly Management Fees<br/>(folio entry)"]
  C --> E["Quarterly Management Fees<br/>(fund total)"]
  D --> F["reporting_quarterly_management_fees"]
  E --> G["reporting_fund_quarterly_management_fees"]
```

| Line | Comes from |
|---|---|
| Opening and closing balance | `Closing Capital` at the last quarter end, the last year end and now |
| Contributions | Amounts **called**, paid or not: `Closing Capital` counts them too |
| Distributions | Payouts completed; a bounced payout is left out |
| Management Fees | Fee plus GST |
| Setup Fees | Fund Set-up Costs |
| Other Expenses | Trustee Fees |
| Income from Temporary Investments | Interest on Fixed Deposits |
| Miscelleneous Income (the template's spelling) | Equalisation interest from the second close; on the debt fund, interest and fees from loans |
| Realised gain | The folio's share of sales less their cost |
| Unrealised gain | What is left to reach the closing balance |
| Carry, catch-up | `Estimated Carry`; catch-up is zero |

- **The rule:** opening + contributions − distributions − expenses + other income + gains = closing. **Example:** opening 100,
  called 20, paid out 5, expenses 3, income 1, gains 7 gives closing 120.
- **Why entry type `Reporting`:** the quarter close adds up every "Expense" and "Income" entry. A summary with one of those types
  would be counted twice. The ledger's mapping leaves `Reporting` out for the same reason.
- **Why unrealised gain is what is left:** a folio's share of the portfolio changes when someone tops up, joins late or sells. The
  final checks test the fund's total gain by another route: value over cost of what is held, plus the gain on what was sold.
- **Costs the firm never has** (e.g. Insurance) show zero, not a blank.
- **Year to date** follows the fund's own financial year: April for `CURR=INR`, January otherwise.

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
- **Loans:** a default, a settlement with a write-off, a restructure, a broken covenant, a part payment, and terms and a write-off
  waiting for approval.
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
checks), `demo_entity/ledger_book.rb` (ledger, statements), `demo_entity/credit_desk.rb` (the debt fund), `demo_entity/loan_papers.rb` (its documents), `demo_entity/debt_fund_only.rb` (`ONLY=debt_fund`), `demo_entity/advisor_desk.rb` (`ONLY=advisors`), `demo_entity/cap_tables.rb` (`ONLY=cap_tables`), `demo_entity/spv_desk.rb` (`ONLY=spvs`), `demo_entity/spv_compliance.rb` (its investor and filing papers), `demo_entity/compliance_desk.rb`,
`demo_entity/notification_desk.rb`, `demo_entity/template_desk.rb`, `demo_entity/statement_formulas.rb`, `demo_entity/scenario_desk.rb`, `demo_entity/deal_desk.rb`, `demo_entity/cap_table_desk.rb`, `demo_entity/portfolio_company.rb`. Test: `features/demo_data/demo_entity.feature`.
