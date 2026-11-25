# Xero Fund Ledger Sync: Design

> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

## 1. The idea

```mermaid
flowchart LR
    X["Xero organisation"] -- "P&L + balance sheet (monthly)" --> IN["① Inbound month<br/>From Xero accounts"]
    IN --> J["Ledger journal per month<br/>(submitted, two-person approval)"]
    L["Fund ledger<br/>(derived + approved journals)"] --> OUT["② Outbound month<br/>To Xero accounts"]
    OUT -- "ManualJournal (POSTED), deltas" --> X
    M["③ Mapping tab<br/>account → ledger account + direction"] --> IN
    M --> OUT
    IN & OUT --> R["④ Reconcile tab"]
```

## 2. Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | Connector `xero_ledger` (label "Xero · fund books"), owner **Fund**, capability `pull` (and it posts in its pass), `chooses_organisation?`, `maps_accounts?`; reuses XeroClient, IntegrationOauthSession, XeroReportParser and the Xero app | Keeps the portfolio-company connector untouched; one connection per fund |
| D2 | Scopes: Xero's plus `accounting.transactions`; redirect `/integrations/oauth/xero_ledger/callback` | Posting manual journals |
| D3 | Connect from Fund › Ledger settings (company admin, integrations on, ledger on for the fund, not while support is signed in); `IntegrationOauthController#owner_for` accepts a Fund for owner_types Fund | Same sign-in flow as Xero |
| D4 | `integration_account_mappings.direction` (`in`/`out`, null when not mapped); target `FinancialStatementAccount` of the owner fund; clearing accounts in the connection's settings (`clearing_account_id`, `xero_clearing_code`) | One table for every account mapping |
| D5 | Inbound month = for each `in` account: P&L month amount (revenue/expense types) or the balance-sheet movement (closing − previous closing) for balance types. Natural sign: income and expense amounts as Xero reports them; asset/liability movements as the change in balance. Balancing line on the clearing account | Monthly totals; a balanced journal by construction |
| D6 | Inbound journal: `FundLedgerJournalAction.save` + `submit(notify: false)`, kind adjustment, ref `XERO-<conn>-<YYYY-MM>`, preparer = the connecting admin. Existing draft/submitted → lines replaced; approved and different → correction journal `…-C<n>` with the differences; equal → nothing | Every ledger rule applies; history kept |
| D7 | Outbound month = sum of natural amounts per `out` account from the fund's ledger day book for the month, **excluding** rows from journals whose ref starts `XERO-`; debit/credit from the account type; balancing line on the Xero clearing code | No echo |
| D8 | Outbound idempotency: `IntegrationRecordLink` per posted journal (local: the fund's ledger setting, external type "ManualJournal <YYYY-MM> #n"), the posted amounts in `fingerprint`-checked JSON on the connection's simulated/real link (external id = ManualJournalID); a later pass posts only the difference as a new journal "CapHive · <Mon YYYY> · correction n" | Never edits Xero; safe retries |
| D9 | Months: from max(ledger go-live month, connection's "from" month) to the last closed month; first pass up to 12 months back, then the last 3 each night | Catches late corrections |
| D10 | Xero answers: 401/403 Refused; 429/5xx Transient; 400 ValidationException → that month Failed with Xero's message (e.g. period locked), others continue | One bad month never blocks the rest |
| D11 | Simulator `xero_ledger`: Xero's records + `ManualJournal` (Narration, Date, Status, JournalLines json) and Organisation `PeriodLockDate`; POST/GET `/api.xro/2.0/ManualJournals`; posted journals change the simulated MonthlyAmount of their accounts so reports reflect them | Demo both ways with no Xero |
| D12 | Reconcile tab: per month and mapped account: CapHive amount, Xero amount, difference | Trust |
| D13 | Showcase `fund_books_both_ways`: ledger on for Showcase Fund I (demo seeder), simulated `xero_ledger`, standard mapping, one pass, both journals checked | Show it end to end |

## 3. Reference

### Security

| Item | How | Test |
|---|---|---|
| Who connects / maps | company admin of the fund's firm, integrations on, not support for a real grant | X1, X2 |
| Isolation | connection scope; mapping targets only the owner fund's accounts | X3 |
| Approval | inbound journals need a second person | H3 |
| Secrets | tokens encrypted (existing) | — |

### Files

| Box | File |
|---|---|
| ①② | `xero_ledger/services/xero_ledger_provider.rb`, `xero_ledger_inbound.rb`, `xero_ledger_outbound.rb` |
| ③ | `IntegrationAccountMapping` (direction, ledger targets), `integration_account_mappings` controller/view branch |
| ④ | `xero_ledger/services/xero_ledger_reconcile.rb`, tab view |
| sim | `xero_ledger/simulator/{schema.yml,seed.yml,xero_ledger_mock_api.rb}` |
| showcase | `showcase_fund_books_both_ways.rb` |
