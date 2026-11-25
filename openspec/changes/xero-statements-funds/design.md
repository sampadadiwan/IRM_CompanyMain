# Xero · fund books for statements-only funds: Design

> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> Base design: [`xero-fund-ledger-sync/design.md`](../xero-fund-ledger-sync/design.md) (D1–D13 there still hold for
> ledger mode, unchanged).

## 1. The idea

```mermaid
flowchart LR
    X["Xero organisation"] -- "P&L + balance sheet (monthly)" --> IN["① Inbound month<br/>From Xero accounts"]
    IN --> AE["Fund-level account entries<br/>(rule's entry type + name, month end)<br/>linked to connection + month"]
    AE --> R["Mapping rules"] --> S["Financial statements"]
    AE2["Account entries made by people<br/>(uploads, allocation runs)"] --> R
    R --> OUT["② Outbound month<br/>To Xero rules' totals<br/>(FinancialStatementCalculator)"]
    OUT -- "ManualJournal (POSTED), deltas" --> X
    M["③ Mapping tab<br/>account → rule + direction"] --> IN & OUT
    IN & OUT --> REC["④ Reconcile tab"]
```

## 2. Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | **Mode** in the connection's settings: `"books" => "statements"` when the fund's ledger is not active at connect; absent = ledger (every existing connection). `XeroLedgerProvider#grant_for` sets it for a **new** connection only: a reconnect of the fund's live connection to the same organisation adds nothing, so `reconnect!`'s settings merge keeps the mode | Ledger behaviour untouched; mode can't flip under existing mappings |
| D2 | Connect from **Financial statements › Statements** (`xero_ledger/_statements_card`) when the ledger is off; `connect_fund_books?` = company admin, integrations on, not support, own fund, **ledger active or `FinancialStatementSetting` exists** | Statements set up = the settings row (what shows the tabs) |
| D3 | Target = **`FinancialStatementMappingRule`** of the owner fund, not Excluded, with an account (`set_rule!`; the controller calls `set_books_target!`, which picks rule or ledger account by mode). Validation `statement_rule_rules`: direction; a rule never both ways; balancing rule and Xero clearing code never mapped | See proposal "Resolved Design Decisions" |
| D4 | Entry key: exact-name rule → `[rule.entry_type, rule.name]` (several Xero accounts add up); any-name rule → `[rule.entry_type, Xero account name]` (one per account). Refused when another exact rule of the type claims that name (the calculator would route it elsewhere — X9) | Statements route the entry to the mapped account by construction |
| D5 | Inbound month = `XeroLedgerInbound#monthly_figures` (P&L month amount; balance-sheet movement). Natural-sign cents; stored `× −1` when the statement account `flip_sign`s. Optional **balancing rule** (`clearing_rule_id`): one entry of −imbalance (asset/expense debit, the rest credit; `FundLedgerLegs::DEBIT_TYPES`), name "Xero clearing" for an any-name rule | Statements read Xero's figure; the balance check can still pass |
| D6 | Idempotency: each entry has an `IntegrationRecordLink` (local AccountEntry, external_type `AccountEntry YYYY-MM`, external_id the key as JSON, origin `external`). A month: wanted vs linked → unchanged / update in place / create + link / soft-delete + unlink, in one transaction. Only linked ids are ever changed | No column on `account_entries` (huge, partitioned); never touches people's entries |
| D7 | Guards per month (that month fails, the rest continue): (a) **double count** — a fund-level entry not linked to this connection exists that month under a mapped rule (exact: type + name; any-name: type minus exact names) → refused, nothing written; (b) **locked statements** — a locked `FinancialStatement` ending on or after the month end and something would change → refused (as `FundLedgerJournalAction` refuses journals); (c) **running total** — an entry key that people report as a running total (`cumulative`) → refused, since the calculator reads only the running-total rows of such a pair (X13) | Correct statements; history kept |
| D8 | Outbound month = `FinancialStatementCalculator` over the month (saved mapping, statements only): for each To Xero rule, Σ `pairs[pair]["period"]` over the pairs `assignments` gives it, × flip → natural; Xero sign by account type. Posting, read-back by narration (`CapHive F<fund> · `), corrections and refusals are `XeroLedgerOutbound`'s (subclass); link local = the fund's `FinancialStatementSetting`. No echo: a rule is never both ways and Xero's entries are only written under From Xero rules (D4) | Same figures as the statements; grouped SQL only |
| D9 | Months: last closed months, 12 on the first pass then 3, never more than 12 months before the connection was made (no go-live) | Same window as ledger mode |
| D10 | **Ledger switched on later:** `books_mismatch?` → the pass raises `Rejected` ("…'s ledger is on now… connect Xero again from the Ledger tab"), `months_for` is empty, Mapping / Reconcile / Ledger card warn. Written entries stay. A ledger connection with the ledger later off: unchanged (nothing syncs) and the Statements card says "Ledger mode" | Enforced, visible, reversible |
| D11 | Copy mapping only between connections of the **same mode**; rules paired by entry type + name (case-insensitive), the balancing rule likewise | Ledger accounts and rules don't pair |
| D12 | Reconcile (statements): per month and mapped rule — From Xero: Xero's movement of its accounts vs the linked entries (natural sign); To Xero: rule total vs posted. `XeroLedgerReconcile#call` dispatches by mode | Trust |
| D13 | About text and all four screens name the mode | Asked for |

## 3. Reference

### Large-table hygiene (`account_entries`)

| Where | How |
|---|---|
| Find the sync's entries | ids from `integration_record_links` (a handful per month), then `AccountEntry.where(id:, fund_id:, capital_commitment_id: nil)` |
| Double-count guard | `exists?` per rule over fund + entry type (+ name) + the month (index `idx_fund_id_and_entry_type_and_reporting_date`) |
| Rule totals | `FinancialStatementCalculator` grouped sums; no rows loaded |
| Reconcile | `pluck(:id, :amount_cents)` of the linked ids |
| Writes | `AccountEntry.create!` / `update!` / `destroy!` (soft) per entry — never raw SQL |

### Security

| Item | How | Test |
|---|---|---|
| Who connects / maps | `connect_fund_books?`, `update?` (company admin, integrations on, not support for a real grant) | H1, X6 |
| Isolation | rule must belong to the owner fund, not Excluded; balancing rule likewise | X3, X4, X5 |
| People's entries | only linked ids are changed; double-count guard | E6, X7 |

### Files

| Box | File |
|---|---|
| mode | `xero_ledger_provider.rb` (`statements_books?`, `books_mismatch?`, `books_setting`, `statements_months`) |
| ① | `xero_statements_inbound.rb` |
| ② | `xero_statements_outbound.rb`, `xero_ledger_outbound.rb` (`line_description`, `link_local` hooks) |
| ③ | `integration_account_mapping.rb` (`set_rule!`, `set_books_target!`, `statement_rule_rules`, copy), `integration_account_mappings_controller.rb`, `_statements_mapping.html.erb` |
| ④ | `xero_statements_reconcile.rb`, `_reconcile.html.erb` |
| connect | `integration_connection_policy.rb`, `xero_ledger/_statements_card.html.erb`, `financial_statements/index.html.erb`, `_fund_card.html.erb` |
