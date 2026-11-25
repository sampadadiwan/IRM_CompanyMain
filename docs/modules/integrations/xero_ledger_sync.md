# Xero · fund books (both ways)

> For fund teams and support. Design: [`openspec/changes/xero-fund-ledger-sync`](../../../openspec/changes/xero-fund-ledger-sync/design.md).
> Statements-only funds (ledger off): [`openspec/changes/xero-statements-funds`](../../../openspec/changes/xero-statements-funds/design.md).
> Portfolio-company books → KPIs is a different connector (Misc › Connect Xero on a company's page).

**Two modes.** A fund whose ledger is on connects in **ledger mode** (journals both ways, below). A fund that keeps
financial statements **without** the ledger connects in **statements mode** (account entries and mapping rules, see
[Statements mode](#statements-mode-ledger-off)). The mode is fixed when the connection is made.

## Where to find it

| What | Where |
|---|---|
| Connect (ledger on) | Fund › Financial statements › Ledger (Overview) › **Xero · fund books** card › Connect Xero (or Try a simulated Xero) |
| Connect (ledger off) | Fund › Financial statements › **Statements** › **Xero · fund books** card (says "statements mode") |
| Xero's entries (statements mode) | Fund › Account entries, notes "From Xero · <Mon YYYY> · …", dated the month end |
| Map accounts, clearing accounts | The connection's **Mapping** tab |
| Journals from Xero | Fund › Ledger › Journals (refs `XERO-…`, waiting for approval) |
| What was posted to Xero | Xero › Manual journals (narration `CapHive F<fund id> · <Mon YYYY> · <fund>`); simulated: Open console › Manual journals |
| Both sides side by side | The connection's **Reconcile** tab |
| What each sync did | The connection's **Activity** tab |

## How it works

- **One direction per account.** Each Xero account is mapped to one of the fund's ledger accounts as **From Xero**
  (Xero is the record) or **To Xero** (CapHive is the record), or ignored. Unmapped accounts never move.
- **From Xero:** every night, each closed month's movement of the From Xero accounts becomes **one journal** dated
  the month end, balanced against the **CapHive clearing account**, waiting for approval. The admin who connected
  Xero is its preparer, so **someone else approves** it.
- **To Xero:** every night, each closed month's **approved** movement of the To Xero accounts (calls, collections,
  distributions, fees, approved journals) is posted to Xero as **one manual journal**, balanced against the
  **Xero clearing account**.
- **Corrections:** a change in Xero updates a journal still waiting, or adds `… correction n` with the difference
  once it was approved. A change in CapHive posts only the difference to Xero. Nothing in Xero is edited.
- **No echo:** journals that came from Xero are never sent back.
- **Months:** from the ledger's go-live; the first sync looks back 12 months, later syncs the last 3.

## FAQ

**Why doesn't a Xero account's figure appear in the ledger?**
It is Not mapped or Ignored, it is mapped To Xero, the month hasn't closed, or the month is before the ledger's
go-live. Map it From Xero on the Mapping tab; the next sync (or Sync now) brings the last closed months.

**Why can't I approve the Xero journal?**
You connected Xero, so you are its preparer; the ledger needs a second person to approve every journal.

**Why did the sync fail with "Xero refused it: The document date cannot be before the period lock date."?**
The month is locked in Xero (Settings › Advanced › Lock dates). That month is skipped; the others are posted.
Move the lock date or leave the month; the next sync tries again.

**Why can't I map an account both ways?**
One ledger account can have only one record keeper. Mapping it From Xero and To Xero would send every figure round
in a circle; choose which side keeps it.

**What happens when I change an approved journal in CapHive?**
Approved journals are fixed with a reversal; the next sync posts the difference to Xero as a correction journal.

**What does Reconcile show as a difference?**
From Xero: a journal still waiting for approval. To Xero: a month not posted yet (it posts on the next sync) or one
Xero refused (see Activity).

## Statements mode (ledger off)

- **Map to mapping rules.** Each Xero account maps to one of the fund's rules on Financial statements › Mapping
  (e.g. "Non Deal Expense · Audit Fees → Professional fees"), From Xero or To Xero. Excluded rules can't be targets.
- **From Xero:** each closed month's movement becomes a **fund-level account entry** dated the month end, under the
  rule's entry type and name (an "any name" rule takes the Xero account's name). The statements pick it up through
  the rule, like an uploaded entry. Several Xero accounts on one exact-name rule are added into one entry.
- **Balancing rule (optional):** one more entry a month under it (e.g. "Xero · Clearing → Xero clearing", a
  liability), so the balance sheet still balances when only the P&L side comes from Xero.
- **Corrections:** a changed month updates the same entries in place; an account set to Not mapped loses its entry.
  Only entries the sync wrote are changed — it keeps a link to each one.
- **To Xero:** each closed month's total of every To Xero rule, as the statements work it out (a running total as
  its change over the month, a flipped account in its natural sign), is posted as one manual journal, then only the
  difference.
- **Switching the ledger on later** stops the connection: every sync fails with "…'s ledger is on now…". Disconnect
  it and connect again from the Ledger tab (ledger mode, mapped to ledger accounts). The entries it wrote stay;
  remove or exclude those dated on or after the ledger go-live first, or they count beside the ledger's journals.

### FAQ (statements mode)

**Why did the sync fail with "… already has entries made in CapHive for this month, so Xero's figure would be counted twice"?**
Someone uploaded (or an allocation run made) a fund-level entry under the same mapping rule in that month. CapHive
won't add Xero's figure on top. Remove those entries if Xero is now the record, or map the Xero account to another
rule; the next sync (or Sync now) brings the month in.

**Why did the sync fail with "… statements for … are locked; unlock them to bring Xero's change in"?**
The month is inside locked statements and Xero's figure changed. Locked statements never change silently: unlock the
period, sync, regenerate and lock again — or leave it and book the difference in an open period.

**Why did the sync fail with "… is reported as a running total in CapHive"?**
That entry type and name is uploaded as a running total (cumulative), and the statements read only the running
total for it — Xero's monthly movements would be ignored. Map the Xero account to a rule whose entries are monthly
movements (or a new rule).

**What happens if I edit or delete an entry that came from Xero?**
Xero is the record for From Xero accounts, so the next sync of that month puts the entry back to Xero's figure.
Correct the figure in Xero instead.

**Why does the sync say "… has a rule of its own"?**
The Xero account is mapped to an "any name" rule, but another rule of the same entry type names exactly that Xero
account's name — the statements would send the entry to that rule's account instead. Map the Xero account to that
rule directly.

**Why can't I copy the mapping from another fund's connection?**
Only connections in the same mode are offered: a ledger connection's targets are ledger accounts, a statements
connection's are mapping rules, and they don't pair.

**I switched the ledger on. What happens to the Xero connection?**
It stops and says so on the Mapping tab and the Ledger card. Reconnecting keeps statements mode; disconnect and
connect again from the Ledger tab to sync ledger journals.
