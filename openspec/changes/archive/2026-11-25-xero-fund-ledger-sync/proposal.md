# Xero Fund Ledger Sync (fund books, both ways): Proposal

> **Audience:** Business team, product, QA, support. Non-technical first.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> Replaces **part A** of [`xero-pull-sync`](../xero-pull-sync/proposal.md) (the fund's own books), re-based on the
> [`integration-connections`](../integration-connections/proposal.md) foundation and the optional fund ledger of
> [`fund-ledger-derived`](../fund-ledger-derived/proposal.md). Part B (portfolio-company books → KPIs) shipped in
> [`xero-connector`](../xero-connector/proposal.md).

## Why

- A fund's accountant usually keeps the fund's **expenses and income in Xero** (audit, legal, admin fees, bank
  interest). Today they are typed into CapHive a second time.
- CapHive now keeps an **optional double-entry ledger** per fund: it already knows calls, collections,
  distributions and fees, and works out their other side. The accountant re-keys those into Xero by hand.
- Each side has data the other needs. Syncing *the same* accounts both ways would make every edit a conflict, so
  the sync goes **one way per account**, chosen by the fund team.

## What Changes

- **Connect a fund to its Xero organisation** (Fund › Ledger settings › Xero, company admin). Uses CapHive's Xero
  app with permission to read reports and to **post manual journals**.
- **Map each Xero account once** on the connection's Mapping tab: to one of the fund's ledger accounts, with a
  direction — **From Xero** (Xero is the record; CapHive receives) or **To Xero** (CapHive is the record; Xero
  receives) — or **Ignore**. Unmapped accounts never move.
- **From Xero:** every night CapHive reads the last closed months and makes **one ledger journal per month**
  holding the mapped accounts' movements, balanced against a **clearing account** the fund chooses. It waits for
  approval like any journal (two-person rule). A correction in Xero later updates a journal still waiting, or
  adds a **correcting journal** for an approved one.
- **To Xero:** every night CapHive posts **one manual journal per closed month** to Xero with the movements of the
  "To Xero" accounts (calls, collections, distributions, fees, approved manual journals), balanced against a Xero
  clearing account. A later change in CapHive posts only the **difference**. Nothing is ever edited or deleted
  in Xero; a month Xero has locked is reported, not forced.
- **No echo:** what came from Xero is never sent back, and what was sent is never read back as new.
- **Reconciliation:** the connection's Reconcile tab shows, per month and account, what each side holds and any
  difference.
- **Simulated Xero** for demos and QA: the same organisation, plus manual journals and a lock date.
- **Showcase:** "Fund books both ways".

### Key concepts

All examples follow **Alpha Fund I** (INR, ledger on from 1 Apr 2026), whose accountant keeps its bills in Xero.

| Concept | What it is | Example |
|---|---|---|
| Direction | Which side is the record for one account | "Audit fees" From Xero; "Capital contributions" To Xero |
| Clearing account (CapHive) | Where an inbound journal's other side goes | "Xero clearing" (a liability the fund adds) |
| Clearing account (Xero) | Where an outbound journal's other side goes in Xero | Xero account 899 "CapHive clearing" |
| Monthly journal | One journal per month per direction | "Xero · Oct 2026" (ref XERO-41-2026-10) |
| Correction | The difference after the month changed | "Xero · Oct 2026 · correction 1" |

## What This Feature Does NOT Cover

- **Statements-only funds** (ledger off): they keep uploading account entries. Bringing Xero into account
  entries without the ledger is a follow-up (it needs the allocation-run review of the old part A).
- Transaction-level detail (one Xero line per bill): v1 moves **monthly totals per account**.
- Multi-currency: the Xero organisation's base currency must be the fund's currency (checked at connect).
- Contacts, invoices, bank reconciliation in Xero.

## Validation Rules

- An account can be mapped to one ledger account and one direction; a ledger account can be fed **From Xero** by
  several Xero accounts but cannot also be **To Xero** on the same connection.
- The CapHive clearing account cannot be mapped; the Xero clearing account cannot be mapped From Xero.
- Months before the fund's ledger go-live, or after the last closed month, are never synced.

## Behavior Rules

- Inbound journals are prepared by the admin who connected Xero, so a **different** person approves (D7 of the
  ledger). They are kind **Adjustment**, dated the month end, ref `XERO-<connection>-<YYYY-MM>`.
- Outbound journals are posted only from **approved** CapHive figures and only for closed months.
- A failed month (Xero locked it, an account was archived) fails only that month; the others go on.

## Resolved Design Decisions

| Question | Decision |
|---|---|
| Separate connection from a portfolio company's Xero? | Yes: connector `xero_ledger`, owned by a Fund; the same Xero app |
| Granularity | Monthly totals per account |
| Conflicts | Avoided by one direction per account |
| Corrections inbound | Update while waiting; correcting journal once approved |
| Corrections outbound | Post the difference; never edit Xero |

## Capabilities

### New Capabilities
- `integrations/xero-ledger`: a fund's Xero organisation, monthly journals both ways by account direction,
  reconciliation, simulated Xero with manual journals.

### Modified Capabilities
- `integrations/showcase`: "Fund books both ways".

## Impact

- One column on `integration_account_mappings` (`direction`); journals and links use existing tables.
- A third redirect URI on the region's Xero app, and the `accounting.transactions` scope (post-deploy).
