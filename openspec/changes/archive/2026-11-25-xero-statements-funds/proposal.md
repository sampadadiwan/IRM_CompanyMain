# Xero · fund books for statements-only funds: Proposal

> **Audience:** Business team, product, QA, support. Non-technical first.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> Extends [`xero-fund-ledger-sync`](../xero-fund-ledger-sync/proposal.md), which left "Statements-only funds" out of
> scope. Builds on [`fund-financial-statements`](../fund-financial-statements/) (account entries → mapping rules →
> statement accounts).

## Why

- The **Xero · fund books** connector works only for funds whose **derived ledger** is on. Most funds keep their
  financial statements **without** the ledger: their figures are fund-level **account entries** (uploaded, or made by
  allocation runs) that **mapping rules** send to statement accounts.
- Those funds' accountants keep fees and income in **Xero** too, and type the monthly totals into an account-entry
  upload by hand. CapHive's own figures (calls, distributions) are re-keyed into Xero the other way.
- The same "one direction per account" idea works for them, if the CapHive side is **account entries and mapping
  rules** instead of ledger journals and ledger accounts.

## What Changes

- **Connect without the ledger.** A fund with financial statements set up and its ledger **off** gets the
  "Xero · fund books" card on **Financial statements › Statements** (company admin). The connection is made in
  **statements mode**; a fund with the ledger on keeps connecting from the Ledger tab in **ledger mode**, exactly as
  today.
- **Map each Xero account to a mapping rule** (the rules on Financial statements › Mapping, e.g.
  "Non Deal Expense · Audit Fees → Professional fees") with a direction, **From Xero** or **To Xero**, or Ignore.
- **From Xero:** every night each closed month's movement of the From Xero accounts becomes **fund-level account
  entries** dated the month end — entry type and name of the rule (an "any name" rule takes the Xero account's
  name) — so the statements pick them up **through the existing rules**. An optional **balancing rule** (e.g.
  "Xero · Clearing → Xero clearing", a liability) gets one more entry so the balance sheet still balances.
- **Corrections replace, never add.** A month that changes in Xero updates exactly the entries the sync wrote for
  it (in place), adds or removes lines, and **never touches an entry someone made**.
- **Never twice:** a month where people already entered figures under the same rule is refused (reported, not
  written), so nothing is counted twice. A month inside **locked statements** is refused too when it would change.
- **To Xero:** every night each closed month's **total of every To Xero rule** (worked out by the statements' own
  calculator: running totals as the change in the month, flipped accounts in their natural sign) is posted to Xero
  as **one manual journal** against the Xero clearing account, then only the difference — as the ledger does.
- **Reconcile** shows each rule's figure on both sides; **Mapping**, **Reconcile**, the cards and the **About** page
  say which mode the fund is in.
- **Switching the ledger on later** stops a statements connection (it says why) until Xero is disconnected and
  connected again from the Ledger tab, which makes a ledger-mode connection mapped to ledger accounts.

### Key concepts

All examples follow **Alpha AIF I** (INR, ledger **off**, statements set up), whose accountant keeps its bills in Xero.

| Concept | What it is | Example |
|---|---|---|
| Mode | How the connection books Xero in CapHive; fixed at connect | Statements mode (ledger off) / Ledger mode (ledger on) |
| Mapping rule target | The rule a Xero account feeds or is fed from | 404 Audit fees → From Xero → "Non Deal Expense · Audit Fees" |
| Xero entry | A fund-level account entry written by the sync, linked to the connection and month | Non Deal Expense · Audit Fees, 31 Oct 2026, 50,000, notes "From Xero · Oct 2026 · 404 Audit fees (Xero · Alpha AIF I)" |
| Balancing rule | Optional rule that takes each month's other side | "Xero · Clearing" → Xero clearing (liability): 42,000 |
| Rule total | What a To Xero rule sends its statement account in the month | Capital · Contributions: 1,00,000 in Oct 2026 |

## What This Feature Does NOT Cover

- Folio-level (investor) entries: only fund-level entries are written or read.
- Transaction-level detail: monthly totals per account, as the ledger mode.
- Moving a connection from one mode to the other in place (disconnect and connect again).
- Removing statements-mode entries automatically when the ledger is switched on (they are the fund's history; see
  Behaviour Rules).
- Multi-currency: Xero's base currency must be the fund's currency (as today).

## Validation Rules

- A Xero account maps to one rule and one direction. Several Xero accounts may feed one rule From Xero (their
  amounts add up into one entry for an exact-name rule); a rule cannot be both From Xero and To Xero on a connection.
- Only the fund's own rules that send entries to a statement account can be targets (not Excluded rules, not another
  fund's rules). The balancing rule and the Xero clearing account cannot be mapped.

## Behavior Rules

- Entries are written at the month end, `cumulative = false`, through the AccountEntry model (all its validations);
  each is recorded as an `IntegrationRecordLink` of the connection and month, which is how a later sync finds them.
- A Xero entry edited or deleted by hand is put back on the next sync of that month (Xero is the record for From Xero
  accounts — correct the figure in Xero).
- The mode is set when the connection is made and kept on reconnect. With the ledger on, a statements connection
  syncs nothing and every sync fails with "…'s ledger is on now … connect Xero again from the Ledger tab".
  Entries it already wrote stay. Before connecting again in ledger mode, remove (or exclude) the Xero entries dated
  on or after the ledger go-live, or they count beside the ledger's journals.
- A ledger-mode connection behaves exactly as before; with its ledger switched off it syncs nothing (as before).

## Resolved Design Decisions

| Question | Decision |
|---|---|
| Mapping target for statements-only funds | A **mapping rule** (entry type + name → statement account). Rules are what these teams manage; a rule fixes both the entry key written and the account it lands on, so statements pick the entries up with no new configuration. A bare entry type + name was rejected: an entry with no rule is Unmapped and blocks Lock. A statement account was rejected: an account can have several rules (or any-name rules), so it doesn't say which entry to write. |
| Marker for Xero's entries | `IntegrationRecordLink` (connection, "AccountEntry YYYY-MM", entry key) — no new column on the very large `account_entries`; notes say "From Xero …" for people |
| Corrections | Update the linked entries in place; add/remove lines |
| Double counting | Refuse a month whose rule already has people's entries |
| Locked statements | Refuse a change into a locked period (as the ledger refuses journals) |
| Mode switch | Fixed per connection; statements connection stops when the ledger is on |

## Capabilities

### Modified Capabilities
- `integrations/xero-ledger`: statements mode (connect, mapping to rules, From Xero as account entries, To Xero from
  rule totals, reconcile, mode switch).

## Impact

- No migration. Account entries and links use existing tables and the existing model validations.
- Code: `xero_ledger` pack (two new services, reconcile, views), `IntegrationAccountMapping` (rule targets),
  the mapping controller (statements branch), `IntegrationConnectionPolicy#connect_fund_books?`, `IntegrationAbout`,
  Financial statements › Statements (card).
