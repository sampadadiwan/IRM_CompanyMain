# US SPVs: what CapHive already covers for money and the investment

**As of:** 2026-12-29 · Code reading only (branch `spv_phase0`); nothing was run. Companion to [us_spv.md](../us_spv.md).

**Short answer:** an SPV is a `Fund` (`vehicle_type "spv"`, `market "us"`), so fund features apply to it. No code found hides them from an SPV. The real gaps are the SPV's own bank details, wiring money out to the company, and India-shaped bank matching.

## The picture

```mermaid
flowchart LR
  M[Members] -->|wire| B[SPV bank account<br/>NOT a record in CapHive]
  CC[Capital call<br/>covered] --> R[What each member owes<br/>covered]
  B -->|Plaid feed or statement file| X[Matching<br/>partly]
  X --> P[Payment on the remittance<br/>covered]
  R --> P
  B -->|send wire: missing| C[Target company]
  PI[Holding record<br/>covered] --> C
  P --> L[Ledger cash<br/>partly]
  PI --> L
  E[Fees and expenses<br/>partly] --> L
```

## Key terms

| Term | Meaning |
|---|---|
| Capital call | The request to members to send money. An SPV usually makes one, for 100% |
| Remittance | One member's share of a call |
| Matching (reconciliation) | Deciding which bank deposit pays which remittance |
| Plaid | A US service that reads a bank account's transactions |
| NACHA | The US file format for bank transfers (ACH) |
| Virtual account | A separate account number given to one member, so the payer is obvious |
| Portfolio investment | The record of what the SPV bought: company, instrument, quantity, cost, date |
| Cap table | The list of who owns a company, and how much |
| Ledger | The SPV's books (cash, investments, expenses) |

Sizes: **S** = days, **M** = one to two weeks, **L** = several weeks. They are rough estimates.

## 1. Bank account, wires and matching

| Capability | Status | Where | What is needed | Size |
|---|---|---|---|---|
| Call money from members | Covered | `funds/capital_calls`, `capital_remittances`. The demo SPV uses one 100% call (`lib/tasks/support/demo_entity/spv_desk.rb:269`) | Nothing. The GP creates the call; no code in `funds/spv` raises it at closing | S (optional: create at closing) |
| SPV bank account as a record | Missing | No bank columns on `funds`. Account numbers exist only per payout file format, per fee and per investor KYC | A verified account per SPV (bank, ABA routing, number, SWIFT), with approval of changes | M |
| Wire instructions on the call notice | Partly | Notice is merged from a Word template; text can be typed into it. No bank fields feed it (us_spv.md G19) | Merge from the verified record, plus a fraud warning | S after the record |
| Deposits read automatically | Partly | Plaid feed, USD funds only (`integrations/plaid/services/plaid_provider.rb:60`, `plaid_client.rb:36`), needs Integrations on (`plaid_provider.rb:55`) | Confirm live Plaid credentials (not checked). Each SPV connects its own account | S |
| Upload a bank statement | Partly | `capital_remittances/services/bank_deposit_narration_parser.rb:150-196`. US layout handled is JPMorgan Chase only (`:51-53`) | Readers for other US banks (column names differ, so rows may not be read) | M |
| Match deposits to calls | Covered, with US caveats | `remittance_reconciliation_agent.rb` (by account number, virtual account, then name; `:659-690`), `bank_feed_reconcile.rb:52` | The agent must be set up and enabled per firm (`capital_calls_controller.rb:490-494`), else no Reconciliation tab | S |
| Confirm, reassign, undo, auto-apply | Covered | `capital_calls/policies/capital_call_policy.rb:143-170`, `remittance_deposit_payment_applier.rb` | Nothing | - |
| Record or import a payment by hand | Covered | `import_capital_remittance_payment.rb:154-165` (folio number or virtual account) | Nothing | - |
| Virtual account per member | Partly | `capital_commitments.virtual_bank_account`, 20 characters (`db/schema.rb:1136`); typed in by hand | The bank issues them; CapHive only stores them | - |
| Pay money back to members | Covered | NACHA and bank template files (`funds/payout_files`), US server only (`payout_file_format.rb:105-106`), USD only (`:306`) | Nothing for plain payouts. Carry split is a separate gap (G21) | - |

## 2. The SPV's investment

| Capability | Status | Where | What is needed | Size |
|---|---|---|---|---|
| Record the purchase | Covered | `funds/portfolios/models/portfolio_investment.rb:104-106` (date, quantity, amount); currency per instrument (`:146-158`) | Company (as a portfolio company) and instrument are created first | - |
| Link the SPV's target company to the holding | Missing | Target is a text value on the SPV settings (`spv/services/spv_factory.rb:79-81`) | Create or pick the portfolio company from the SPV | S |
| Valuations, gain, sale at exit | Covered | `core/valuations`, `portfolio_computations`; a sale can link to a distribution (`portfolio_investment.rb:81`) | Nothing | - |
| Send the money to the company | Missing | Payout files cover distributions, not investment purchases (`payout_files/services/payout_sources.rb`) | Outgoing payment record with two-person approval and proof of wire | M |
| Cash position | Partly | Ledger derives Cash from collections, purchases, sales and distributions (`financial_statements/services/ledger/fund_ledger_leg_deriver.rb:150-189`) | Fund ledger switched on and set up per SPV. It is book cash, not the bank balance | M (include setup in the SPV template) |
| Management and setup fees | Partly | Rates copied to the SPV's unit class (`spv_factory.rb:86-89`); calls carry capital and other fees | Formulas or call fees set per SPV; no "2% for 5 years upfront" preset (G22) | M |
| Expenses | Partly | Account entries, fund formulas, ledger journals | Expense reserve (set aside, spent, left) | M |
| The SPV's own ownership list | Partly | Commitments and units per member | Dated member register report (G20) | S |
| The company's cap table | Covered, optional | `startups/investments` (`Investment`, `GenerateCapTable`), behind the investments permission | Not needed to run an SPV. It records the company's shareholders if the GP has them | - |
| Documents (purchase agreement, consent) | Covered | Fund documents and folders | Store them by hand | - |

## India and INR assumptions that would bite in the US

| Where | What happens | Fix | Size |
|---|---|---|---|
| `remittance_reconciliation_agent.rb:748` (message `:106`) | Default tolerance is a flat 500, meant as rupees. On a USD SPV it is $500 | Default by currency | S |
| `remittance_reconciliation_agent.rb:97` | Name matching ignores PVT LTD, LLP, HUF, TRUST but not LLC, INC, LP, so US entity names score lower | Add US suffixes | S |
| `bank_deposit_narration_parser.rb:180-182` | Text dates are read month first only when the file has an "As Of Date" column; otherwise day first, so another US bank's 06/02 becomes 6 February | Decide by the fund's market | S |
| `bank_deposit_narration_parser.rb:155-159` | Non-Chase US banks fall back to Indian RTGS/NEFT description shapes | US fallback reader | M |
| `financial_statements/services/ledger/fund_ledger_terms.rb:12` | Ledger wording follows the server's locale, not the SPV's market. Right on the US server only | Host US SPVs on the US server | - |
| `portfolios/services/fund_scenarios/fund_scenario_lever.rb:40` | Falls back to INR if a scenario has no fund | Negligible (`funds.currency` is required) | - |
| `payout_files/models/payout_file_format.rb:105-106` | NACHA needs `CURRENT_SITE=US` | Same as above | - |

**Not a problem:** Indian number grouping applies only to INR amounts (`core/base/helpers/currency_helper.rb`, `display`). SEBI instrument fields are not required values (`investment_instrument.rb:121-131` only checks a filled value).

## Suggested order

1. Tolerance, name suffixes, dates (S each). Wrong matches move money records.
2. SPV bank account record and wire instructions (M).
3. Outgoing investment payment with approval, and target company link (M).
4. Ledger, fee and expense setup inside the SPV template (M).

## Not verified

- No screen was opened and no test run; "covered" means the code path has no SPV or market condition that blocks it.
- Live Plaid credentials and real US bank statement exports.
- Investor bank verification in the US (`investor_kycs/jobs/verify_bank_job.rb` was only skimmed).
