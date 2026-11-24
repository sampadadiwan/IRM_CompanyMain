# Xero · fund books (both ways)

> For fund teams and support. Design: [`openspec/changes/xero-fund-ledger-sync`](../../../openspec/changes/xero-fund-ledger-sync/design.md).
> Portfolio-company books → KPIs is a different connector (Misc › Connect Xero on a company's page).

## Where to find it

| What | Where |
|---|---|
| Connect | Fund › Financial statements › Ledger (Overview) › **Xero · fund books** card › Connect Xero (or Try a simulated Xero) |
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
