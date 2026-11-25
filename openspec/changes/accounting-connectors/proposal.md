# Accounting Connectors: QuickBooks Online, Zoho Books and Tally — Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md) · [QA checklist](qa-checklist.md)
> Builds on [`xero-connector`](../xero-connector/proposal.md) (a portfolio company's books into KPIs, connect links,
> the Mapping tab) and [`integration-simulated-systems`](../integration-simulated-systems/proposal.md) (every connector
> usable with no real account).

---

## Why

- Today only portfolio companies on **Xero** can feed their monthly books into CapHive KPIs. Many of our clients'
  companies keep their books elsewhere: US and global start-ups on **QuickBooks Online**, Indian start-ups on
  **Zoho Books**, and most established Indian SMEs on **Tally** (TallyPrime). Their founders fill in a reporting form
  each month, and the fund team re-types figures that already exist in the books.
- Xero proved the job: connect the company, map its accounts to KPIs once, and the last closed months arrive as
  unapproved KPIs through the existing KPI import. This change gives the same job to three more systems, and moves the
  Xero-only pieces it needed into shared code instead of copying them.

## What Changes

- **QuickBooks Online.** Connected per portfolio company, by the founder through a connect link or by an admin who can
  sign in to it. Intuit's sign-in names the company; CapHive checks it can read that company before saving anything. A
  daily fetch reads the chart of accounts and the Profit and Loss and Balance Sheet by month for the last three closed
  months.
- **Zoho Books.** Connected the same way, in whichever Zoho data centre the company uses (India first; US, EU and
  others work too). After sign-in the founder or admin chooses which organisation, as with Xero. A daily fetch reads
  the chart of accounts and each month's profit and loss and balance sheet.
- **Tally.** TallyPrime has no internet API, so there is no sign-in: the admin connects a company by typing its name in
  Tally, or sends the founder a link that opens an **upload page**. The books arrive as Tally's own XML export
  (Masters + Day Book), uploaded on the connection page or the link page. Each upload becomes KPIs like a fetch does.
- **The same screens for all four.** Portfolio company page › Misc › *Connect Xero / QuickBooks Online / Zoho Books /
  Tally*; the connection's **Mapping** tab with **Suggest** by each system's own account types (Tally: its groups);
  **Add standard KPIs**; the KPI import named "<System> · <Company> · Aug–Oct 2026"; approved figures never changed, a
  correction waits beside them as unapproved.
- **Simulated systems.** Each connector ships a simulator: QuickBooks' and Zoho's APIs with their own URLs, answers and
  errors, and a simulated Tally that produces a **sample export** exactly as TallyPrime writes it.
- **Showcase.** Three new scenarios: *Portco books → KPIs (QuickBooks Online)*, *(Zoho Books)* and *(Tally export)*.
- **Setup guides** for each system in `docs/modules/integrations/` (the Tally one is written for a Tally user).

### Decisions (made while the product owner was away; recorded so they can be revisited)

| # | Decision | Why | Alternative not taken |
|---|---|---|---|
| A1 | **QuickBooks' company (realmId) comes from Intuit's callback** and goes through Xero's organisation step as a single choice | Reuses "already connected to another company" and "reconnect must be the same company" unchanged | A separate QuickBooks-only connect path: a second copy of those rules |
| A2 | The realmId is accepted only as digits and **checked with a CompanyInfo call** with the new token before anything is saved | The callback's query can be edited; a token that can't read the realm is refused (security S1, S2) | Trusting the callback |
| A3 | QuickBooks API **minor version 75**; the host (production or sandbox) is set per region in `integrations.quickbooks.environment` | Intuit requires a minor version; sandbox companies live on a separate host | A host chosen per connection |
| A4 | **Zoho: India first.** The region's Zoho client is registered at `accounts.zoho.in` (override `integrations.zoho_books.accounts_host`) with multi-DC on | Most of our Zoho companies are Indian; multi-DC lets a US/EU founder sign in at their own data centre | One client per data centre |
| A5 | Zoho's **accounts server (from the callback) and API domain (from the token answer)** are accepted only from Zoho's own list of hosts | The accounts server receives CapHive's client secret and the API domain receives the token (security S5, S6) | Using whatever Zoho's answer names |
| A6 | Zoho's **report endpoints** (`reports/profitandloss`, `reports/balancesheet`) are not in Zoho's published API reference; their shapes follow the Books web app's report JSON and must be confirmed by the live contract run before the first real client (`zoho_books/simulator/contracts.yml`, Z-A4) | It is the only way to get per-month totals by account | Rebuilding totals from journals: far more calls |
| A7 | Zoho and QuickBooks have **no daily-allowance guard** (Xero's E16); a 429 is retried | Neither publishes a remaining-calls header the way Xero does | Copying Xero's guard: nothing to measure |
| A8 | **Tally: connect by naming the company; upload Tally's export** (Masters + Day Book, XML (Data Interchange)) | TallyPrime only serves data on the company's own computer (port 9000), never on the internet | An on-premises bridge agent: a later change (TallyClient is written so it could reuse it) |
| A9 | The read export is **kept on the upload's Activity entry** (its payload), not on the connection | No migration; the connection is audited and the export would bloat the audit log | A new table, or the connection's settings |
| A10 | **Sync now re-applies the latest upload**; Tally is never fetched on a schedule | After a mapping change the admin needs the figures again without asking the founder | A daily pass that only says "nothing new" |
| A11 | The founder's Tally link opens an **upload page and works once**, like every connect link | Same security model as Xero's links; later months are uploaded by the admin, or a new link is sent | A reusable upload link: a standing credential |
| A12 | Tally **cash is the ledger's opening balance plus every voucher up to the month end**, so the Day Book must start where the books begin | Tally's masters carry the opening balance at the books' start, not per month | Asking for a monthly trial balance: Tally's display export carries no dates |
| A13 | Tally: **closed months only, at most the latest 12** in one upload | The current month is never read (as Xero); a year's Day Book gives a year of KPIs | Only three months, like the API connectors: a waste of a full export |
| A14 | Tally is **not** a "connected by form" connector in code (`connect_by_form?` drives the webhook's address, secret and rotate screens); it says `uploads_exports?` instead | Reusing the flag would show webhook screens on a Tally connection | — |

### Key concepts

All examples follow **Alpha Capital** and its portfolio company **Rhea Tech** (books in "Rhea Tech Pvt Ltd"), on
Nov 20, 2026: the last three closed months are Aug, Sep and Oct 2026.

| Concept | What it is | Example |
|---|---|---|
| Company books | The accounting system a portfolio company keeps its books in | Rhea Tech on QuickBooks Online, realm 9130349584835216 |
| Account | One line of the chart of accounts (Tally: a ledger) | QuickBooks "4000 Sales" (Income); Tally "Sales" (Sales Accounts) |
| Mapping | Which KPI each account feeds; several accounts add up | Sales + Other income → Revenue |
| Tally export | The XML files TallyPrime writes with Alt+E | `Master.xml` (groups and ledgers) and `DayBook.xml` (vouchers) |
| Simulated books | CapHive's in-process copy of the system for one connection | "QuickBooks · Rhea Tech (simulated)" |

## How It Works

```mermaid
sequenceDiagram
    participant A as Admin / founder
    participant C as CapHive
    participant B as QuickBooks / Zoho (API) or Tally (export)
    A->>C: Connect (sign-in, or name the Tally company)
    C->>B: chart of accounts + P&L and balance sheet by month (API) — or read the uploaded export (Tally)
    C-->>A: Mapping tab: accounts, Suggest by type, Confirm
    C->>C: totals per mapped KPI → one KPI sheet → existing KPI import (unapproved)
    A->>C: Approve; later corrections wait beside the approved value
```

## Impact

- **Firms:** three more accounting systems feed company KPIs. No change for Xero connections (its screens, words,
  import names and messages are word-for-word the same).
- **Support:** three setup guides (`quickbooks_setup.md`, `zoho_books_setup.md`, `tally_setup.md`); the Tally one is
  for the company's accountant.
- **Ops:** per region, an Intuit app and a Zoho client (post-deploy steps). Tally needs nothing. Until then the
  simulated QuickBooks and Zoho work.
- **Demos:** firms already prepared get "Prepare again to add the newer systems".

## Non-goals

- Writing anything back to the books; fund ledgers in QuickBooks/Zoho/Tally (Xero only, `xero-fund-ledger-sync`).
- An on-premises Tally bridge; Tally ERP 9 exports other than XML (Data Interchange).
- QuickBooks Desktop; Zoho Books' cash-basis reports; class/location/department splits.
