# Xero · fund books — real connection: setup and testing

The `xero_ledger` connector keeps a **fund's** own books in step with the fund's Xero organisation. Each Xero account
moves in one direction only:

- **From Xero**: Xero is the record, and its figures come into CapHive.
- **To Xero**: CapHive is the record, and its figures are posted to Xero.

The connector runs in one of two modes. The mode is fixed when the connection is made.

| Mode | When | From Xero | To Xero |
|---|---|---|---|
| **Ledger** | The fund's ledger is on | One ledger journal per closed month (ref `XERO-<connection>-<YYYY-MM>`), waiting for a **second** admin's approval | The approved ledger movement, posted as one Xero manual journal per month |
| **Statements** | The ledger is off, but the fund has Financial Statements | Fund-level account entries under a mapping rule, dated the month end | Each rule's monthly total, posted as one Xero manual journal |

The manual journals have the narration `CapHive F<fund id> · <Mon YYYY> · <fund>`. Later changes post only the
difference, as `… · correction n`. CapHive never edits anything in Xero. The first pass looks back 12 months, and later
passes look at the last 3.

This connector uses the **same Xero app and credentials** as [xero.md](xero.md). Do that guide's Sections 2–3 first.
Deep detail: [../xero_ledger_sync.md](../xero_ledger_sync.md), `openspec/changes/xero-fund-ledger-sync/` and
`openspec/changes/xero-statements-funds/` (business-rules.md).

**You deliver**

- [ ] The `xero_ledger` redirect URI on the staging Xero app, and `integrations:live:readiness[xero_ledger]` with no `[MISSING]`.
- [ ] One ledger-mode connection and one statements-mode connection, each with figures moving both ways.
- [ ] The Reconcile tab and `exercise … reconcile` showing every account-month settled.
- [ ] The probe, exercise and report output, and the manual table filled in.
- [ ] Clean-up done.

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Xero · fund books:

- **Tunnel on development:** Yes. Xero sends the browser back after **Connect** on the fund's page.
- **Vendor app:** The same Xero app as the `xero` connector, with the fund-books redirect URI added. Development and staging use separate apps.
- On development, journals move only on **Sync now** or a manual sweep. Run Sidekiq.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Redirect URI: fund books | `https://yourname.ngrok-free.app/integrations/oauth/xero_ledger/callback` | `https://dev.altconnects.com/integrations/oauth/xero_ledger/callback` (and `.us`) |
| Also, on the same app, for portfolio company books | `https://yourname.ngrok-free.app/integrations/oauth/xero/callback` | `https://dev.altconnects.com/integrations/oauth/xero/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

| Item | Notes |
|---|---|
| The staging Xero app | From [xero.md](xero.md) §2, with `<BASE_URL>/integrations/oauth/xero_ledger/callback` registered. |
| **Two** Xero organisations | The Demo Company for the ledger fund, and a 30-day trial organisation for the statements fund. A Xero organisation can belong to only one fund of the firm ("That Xero organisation is already connected to …"). |
| Accounts in each Xero organisation | Add these in **Accounting › Chart of accounts › Add Account**: `899 CapHive clearing` (Current Liability), which balances each journal CapHive posts, and `300 Partners' capital` (Equity). Also have at least two expense accounts, for example 404 Audit fees and 412 Legal fees. The contract check posts to codes 300 and 899. |
| **Fund A** (ledger mode) | The firm has **Enable Fund Ledger** (Admin › Entities › Permissions). Switch the fund's ledger on: Financial Statements › **Ledger** › **Setup**. Set the **Ledger start date** on or before **Aug 1 2026**, because months before it are never synced. The ledger needs a liability account to clear against, for example "Xero clearing". |
| **Fund B** (statements mode) | Ledger **off**. Financial Statements is set up, with mapping rules such as "Non Deal Expense · Audit Fees → Professional fees". Add an optional balancing rule that sends to a liability, for example "Xero · Clearing → Xero clearing". |
| Two company admins | The admin who connects Xero prepares the inbound journals. A **different** admin must approve them. |
| Staging access, cost | As in [xero.md](xero.md) §1. Everything is free. |

### Set up the Xero side (free)

Use the login, Demo Company and trial organisation from [xero.md](xero.md) §1 › **Set up the Xero side**. If you're
testing both connectors, make a **third** trial organisation for the statements fund (Fund B): **My Xero** › **Add an
organisation**. A Xero organisation can belong to only one connection. Then add the two accounts in the table above
to each organisation. A Demo Company reset deletes those accounts, so add them again after one.

## 2. Register CapHive with Xero

Add `<BASE_URL>/integrations/oauth/xero_ledger/callback` to the same staging app (developer.xero.com › My Apps › the
app › Configuration). It sits beside the two `xero` URIs. There is no connect link for funds, so there is no
`/integrations/connect/xero_ledger/…` URI.

CapHive asks for one more scope at sign-in than `xero` does: `accounting.transactions`, which it needs to post manual
journals (`XeroLedgerProvider::SCOPES`).

## 3. Add credentials to CapHive

There are no new keys. The connector reads `integrations.xero.client_id` and `client_secret`. The only key of its own
is the optional sandbox block, which lives under `xero_ledger`:

```yaml
integrations:
  xero:
    client_id: "..."
    client_secret: "..."
  xero_ledger:
    sandbox:                                  # optional; contracts[xero_ledger] POSTS a real journal
      external_account_id: "<tenantId of a test organisation>"
      credentials: { access_token: "<a current token; 30 minutes>" }
```

Then, on the server:

```bash
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[xero_ledger]"
```

You should see `[ok] credentials integrations.xero.client_id` (note: **xero**, not xero_ledger), `[ok] connector
reports configured? = true` and `register this redirect URI …/integrations/oauth/xero_ledger/callback`.

## 4. Switch it on for the test firm

In **Admin › Entities** › the firm › **Edit**:

- Under **Permissions**, tick **Enable Integrations** and **Enable Fund Ledger**.
- Under **Enabled integrations**, tick **Xero Ledger**.
- Save.

Without **Xero Ledger**, the fund card says "Xero · fund books isn't enabled for your firm — ask to enable it."

## 5. Connect for real, then map accounts

**Fund A (ledger mode)**

1. Open the fund › **Actions** › **Account Entries** › **Financial Statements** › **Ledger** tab (**Overview**).
2. On the **Xero · fund books** card, click **Connect Xero**. Sign in and pick the Demo Company. You should see
   "Xero · fund books connected to Demo Company (…)".
3. The connection page opens. Click **Sync now** once. The accounts then appear on the **Mapping** tab.
4. Under **Clearing accounts**, choose **In CapHive (Fund A)** = Xero clearing and **In Xero** = 899 CapHive clearing.
   Click **Save**. You should see "Clearing accounts saved".
5. Map the accounts with each row's dropdown:
   - 404 Audit fees → **From Xero → Audit fees**
   - 412 Legal fees → **From Xero → Legal fees**
   - 300 Partners' capital → **To Xero → Partners' capital** (or whichever ledger account your calls post to)

   Leave the rest **Not mapped**.

**Fund B (statements mode)**

1. Open the fund › **Financial Statements** › **Statements** tab. The **Xero · fund books** card says the ledger is off,
   so Xero connects in **statements mode**.
2. Click **Connect Xero** and pick the trial organisation. The card shows the **Statements mode** badge.
3. Click **Sync now**. On the **Mapping** tab, set **Balancing rule in CapHive (optional)** and **In Xero** = 899, then
   click **Save**.
4. Map 404 → **From Xero → Non Deal Expense · Audit Fees**, and one rule **To Xero**.

## 6. Automated checks

On the server, in `/home/ubuntu/IRM/current`, with `RAILS_ENV=staging`:

```bash
bin/rails "integrations:live:connections[xero_ledger]"        # note both ids (A and B)
bin/rails "integrations:live:probe[<A>]"
```

A good probe shows `[ok] status connected`, `[ok] Xero · fund books switched on for …`, `[ok] sign-in renewed` and
`[ok] GET list CapHive's manual journals`.

```bash
bin/rails "integrations:live:exercise[<A>]"                   # dry run: would run sync, would run reconcile
EXECUTE=1 bin/rails "integrations:live:exercise[<A>,sync]"
# [ok]      sync: succeeded (Activity entry 1203; read 12, written 4, skipped 8, failed 0)
EXECUTE=1 bin/rails "integrations:live:exercise[<A>,reconcile]"
# [ok]      reconcile: 9 account-months compared, all settled
```

- `read` is the number of months: 12 on the first pass, then 3. Fewer means the ledger start date or the connection date
  limits it.
- `written` and `skipped` count months per direction.
- `failed` greater than 0 gives a `[warn]` line with the first month's reason (see Troubleshooting).
- Reconcile reads the **last 3** months only. A `[warn] reconcile: N of M account-months differ — Oct 2026 404 …:
  CapHive x vs Xero y` before the inbound journal is approved is expected (see XL-M3).

**Contracts (optional, and they write).** `integrations:live:contracts[xero_ledger]` **POSTs a real manual journal**
("Contract check", Oct 31 2026, codes 300 and 899) and an unbalanced one. Run it only against a throwaway trial
organisation, on your machine in development (see [xero.md](xero.md) §6.5). Then void the "Contract check" journal in
Xero. Expect "3/3 contracts match".

**Report**

```bash
SINCE=48 bin/rails "integrations:live:report[<A>]"
SINCE=48 bin/rails "integrations:live:report[<B>]"
```

Check these in each report:

- **Activity**: the Sync rows, with failed 0 or a failure you caused on purpose.
- **Linked records**: rows for the posted manual journals, and in statements mode for the account entries
  (`AccountEntry <YYYY-MM>`).
- **Mappings**: for example "Accounts: 3 mapped, 40 unmapped".

## 7. Manual tests

The examples assume today is Nov 25, 2026, so Oct 2026 is the last closed month. After each change, click **Sync now**
on the connection, then check **Activity**.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| XL-M1 | **From Xero, ledger.** In the Demo Company, post a bill dated Oct 12 2026 to 404 Audit fees (2,500). Sync now on A. | A journal "Xero · Oct 2026" with ref `XERO-<A>-2026-10` waits for approval. It has Audit fees 2,500 against Xero clearing, dated Oct 31. | Fund A › Ledger › **Journal vouchers** (Journal entries on US) |
| XL-M2 | As the admin who connected Xero, try to approve it | "You prepared this journal, so someone else must approve it" | Journal page |
| XL-M3 | Before approving, open **Reconcile** | The Oct 404 row is highlighted, with a difference of 2,500, and "1 difference. From Xero: approve the waiting journal…". | Reconcile tab |
| XL-M4 | Approve as the second admin. Open Reconcile again. | "Both sides agree for every mapped account in …" | Reconcile tab |
| XL-M5 | Edit the Xero bill to 3,000. Sync now. | The approved journal stays. A new journal "Xero · Oct 2026 · correction 1" (ref `…-C1`) with +500 waits for approval. | Journal vouchers |
| XL-M6 | Edit the bill again (3,200) before approving C1. Sync now. | The same C1 journal is updated to +700. No C2 is created. | Journal vouchers |
| XL-M7 | **To Xero, ledger.** In CapHive, approve a capital call or a manual journal in Oct that moves Partners' capital. Sync now. | Xero › **Accounting › Manual journals** has "CapHive F<id> · Oct 2026 · Fund A", with 300 against 899 (Description "CapHive ledger"). | Xero |
| XL-M8 | Change that CapHive figure: reverse it and post it again with a different amount. Sync now. | A second Xero journal "… · correction 1" with only the difference. The first journal is unchanged. | Xero › Manual journals |
| XL-M9 | Sync now again with no changes | Nothing new in Xero. The month is counted as skipped. | Activity; Xero |
| XL-M10 | **No echo.** Check Xero after approving XL-M1 | The `XERO-…` journal from Xero is never posted back to Xero. | Xero › Manual journals |
| XL-M11 | **New account.** Add 415 Bank fees (Expense) in Xero and post an Oct entry. Sync now. | 415 appears **Not mapped**, and nothing moves for it. | Mapping tab |
| XL-M12 | Map 404 **To Xero** on a ledger account that is already **From Xero** | "<account> already receives from Xero on this connection" (or "… already goes to Xero …") | Mapping tab |
| XL-M13 | Map the clearing account 899 to anything | "899 is the Xero clearing account; it can't be mapped" | Mapping tab |
| XL-M14 | In Xero, set a lock date of Sep 30 2026 (Financial settings › Lock dates). Change a Sep CapHive figure that maps To Xero. Sync now. | Activity: Failed, starting "Sep 2026: Xero refused it: …" (Xero's lock-date message). Other months still post. Remove the lock date afterwards. | Activity |
| XL-M15 | Clear the Xero clearing choice, then Sync now | Failed "Choose the Xero clearing account on the Mapping tab". Set it again. | Activity |
| XL-M16 | **From Xero, statements.** In the trial organisation, post an Oct bill to 404. Sync now on B. | Fund B › Fund Account Entries has an entry under "Non Deal Expense · Audit Fees", dated Oct 31, with notes "From Xero · Oct 2026 · 404 Audit fees (…)". With a balancing rule there is also one entry under it. | Fund B › Actions › Account Entries › **Fund Account Entries** |
| XL-M17 | Edit that bill and Sync now | The same entry is updated in place, not duplicated. | Fund Account Entries |
| XL-M18 | Upload or enter a fund-level entry yourself under the same rule in Oct. Sync now. | Failed: "… already has entries made in CapHive for this month, so Xero's figure would be counted twice. Remove them, or map the Xero account to another rule". Delete your entry afterwards. | Activity |
| XL-M19 | Lock Fund B's Oct statements. Change the Xero bill. Sync now. | Failed: "Fund B's statements for … are locked; unlock them to bring Xero's change in" | Activity |
| XL-M20 | **To Xero, statements.** Add Oct fund-level entries under the To Xero rule. Sync now. | A manual journal "CapHive F<B> · Oct 2026 · Fund B" with Description "CapHive statements" | Xero |
| XL-M21 | Reconcile on B | It opens with "**Statements mode** — …" and every row is settled. | Reconcile tab |
| XL-M22 | **Mode switch.** Switch Fund B's ledger on. Sync now. | Failed with "Fund B's ledger is on now, and this connection brings Xero in as account entries. Disconnect it and connect Xero again from the Ledger tab…". The same text shows on the Mapping and Reconcile tabs. Switch the ledger off again, or disconnect. | Activity; tabs |
| XL-M23 | Second fund on the same organisation: connect Fund B (or a Fund C) to the Demo Company | "That Xero organisation is already connected to Xero · Fund A" | Flash |
| XL-M24 | **Copy mapping.** On a second **ledger-mode** fund, use **Copy mapping from…** › Fund A's connection › **Copy** | "N accounts copied …". Ledger accounts are paired by name, and missing ones are listed under "Not copied". Statements-mode connections aren't offered as sources. | Mapping tab |
| XL-M25 | In Xero, go to **Settings › Connected apps** and disconnect the app. Sync now. | Failed "Xero · fund books refused CapHive's access". The status is **Needs reconnecting**, and each admin gets one email. **Reconnect** to the same organisation shows "Xero · fund books reconnected" and keeps the mode. | Connection page; mailbox |
| XL-M26 | **Pause** / **Resume**, and untick **Xero Ledger** in Admin › Entities | Same as XE-M22 and XE-M23 in [xero.md](xero.md). Untick: the health is "Not enabled" and **Sync now** isn't offered. | Connection page |

## 8. Clean up

1. Void every test manual journal in Xero (search the narration "CapHive F" and "Contract check"). Remove the lock date.
2. Delete or reverse the test journals in Fund A's ledger, and the test account entries in Fund B. Switch Fund B's
   ledger back off if you switched it on.
3. **Disconnect** both connections. Check that the app is gone from Xero's Connected apps.
4. Untick **Xero Ledger** if the firm is shared.

## 9. Sign-off

Write a report for each connection (`SINCE=<hours>`). Copy the reports off the server and fill in the **Manual review**
table with XL-M1…XL-M26. Attach them to the ticket with the probe, exercise and reconcile output.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| There is no Xero card on the Ledger tab | The ledger isn't active (that card shows only when it is), or the firm lacks Integrations | Switch the ledger on, or use the Statements tab card |
| Xero says the redirect_uri is invalid | `/integrations/oauth/xero_ledger/callback` isn't registered | §2 |
| `invalid_scope` at Xero consent | The app can't grant `accounting.transactions` (Xero's granular-scope change) | Check the app's scopes. A code change to `XeroLedgerProvider::SCOPES` may be needed. |
| "Choose the CapHive clearing account on the Mapping tab" / "Choose the Xero clearing account on the Mapping tab" | A clearing account isn't chosen | Mapping tab › Clearing accounts › Save |
| "No preparer: reconnect Xero as a company admin" | The user who connected it is gone | **Reconnect** as a current admin |
| "Oct 2026: Xero refused it: …" | Xero's own validation message: a lock date, an archived account, or a system account that can't take journals | Fix it in Xero. The month retries on the next sync. |
| "… is reported as a running total in CapHive, and Xero sends monthly movements; …" | The rule's entries are cumulative | Map the Xero account to a rule of monthly movements |
| "… has a rule of its own, so the statements wouldn't put … where it is mapped; map it to that rule" | An any-name rule clashes with an exact-name rule | Map the Xero account to the exact rule |
| "The balancing rule is no longer one of …'s rules: choose it again on the Mapping tab" | The rule was deleted or excluded | Choose it again |
| "…'s ledger is on now, and this connection brings Xero in as account entries…" | A statements connection on a fund whose ledger is now on | Disconnect, and connect again from the Ledger tab |
| Reconcile: "Nothing to reconcile yet: map accounts and wait for a month to close." | Nothing is mapped with a direction, or every month is before the ledger start date | Map accounts. Check the ledger start date. |
| Skipped "Xero API limit low (N% left)" | Under 10% of Xero's daily calls are left | Wait for the next day |
