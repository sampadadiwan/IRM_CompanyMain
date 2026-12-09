# Plaid · bank feed — real connection: setup and testing

The `plaid` connector reads a **US fund's own bank account** (the account investors wire capital to) through Plaid.
It is **read only**: Plaid never moves money, and CapHive never writes to the bank.

- Each read keeps the account's **incoming, posted, USD** transactions as the fund's *kept deposits*
  (`bank_feed_deposits`). Outgoing, pending, other-currency and other-account rows are skipped, with a count on the
  connection's Activity.
- After a read that brought something new or changed, every open capital call of the fund is matched by the firm's
  **Remittance Reconciliation agent**: the same scoring, tiers, auto-apply, report and email as an uploaded statement.
  A recorded payment's reference is `PLD-<32 hex>`, so re-runs never double a payment.
- Reads happen three ways: Plaid's webhook (`SYNC_UPDATES_AVAILABLE`), the scheduled pass every 6 hours, and **Sync
  now** on the connection page.

```mermaid
flowchart LR
  A[Plaid Link<br/>admin signs in to the bank] -->|public_token| B[CapHive<br/>exchange → access_token]
  P[Plaid webhook<br/>SYNC_UPDATES_AVAILABLE] -->|verified ES256 JWT| C
  S[Scheduled pass · 6 h<br/>or Sync now] --> C[PlaidFeedSync<br/>/transactions/sync]
  B --> C
  C -->|kept deposits| D[(bank_feed_deposits)]
  D --> E[BankFeedReconcile<br/>one run per open call]
  E --> F[Remittance Reconciliation agent<br/>Matched → payment PLD-…]
```

Deep detail: [../plaid_bank_feed.md](../plaid_bank_feed.md) and `openspec/changes/plaid-bank-feed/`
(business-rules.md, design.md › "Changed during the build").

**You deliver**

- [ ] Plaid keys in staging credentials, and `integrations:live:readiness[plaid]` with no `[MISSING]`.
- [ ] One sandbox connection on a USD fund, a read that kept deposits, and a match on an open call.
- [ ] A webhook that arrived and started a read (Activity shows trigger `webhook`).
- [ ] The probe, exercise and contracts output, and the manual table filled in.
- [ ] Clean-up done.

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Plaid:

- **Tunnel on development:** Yes, for the webhook only. Link itself runs in the browser (a Plaid pop-up) and needs no
  redirect URI. Without a tunnel everything works except webhook-started reads; use **Sync now** instead.
- **Vendor app:** One Plaid developer account. Its **Sandbox** keys are free and enough for every test here.
- **US only.** Only `production.us` (and staging's `.us` host) should hold Plaid keys. The fund must be **USD**.
- Reads and matches run in Sidekiq. Run it on development.

Register this with the vendor. `readiness` prints it from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Webhook | `https://yourname.ngrok-free.app/integrations/plaid/webhook` | `https://dev.altconnects.us/integrations/plaid/webhook` |

CapHive sends the webhook address with every Link token, so nothing has to be typed into Plaid's dashboard. Plaid's
dashboard **Allowed domains** list does need the site's host if your team has that list switched on.

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.us`.

## 1. What you need

| Item | Notes |
|---|---|
| A Plaid developer account | dashboard.plaid.com › Sign up. Free. **Team Settings › Keys** shows the `client_id` and the Sandbox `secret`. |
| A firm with Integrations on | Admin › Entities › the firm › Permissions › **Enable Integrations**. |
| The Remittance Reconciliation agent | The firm's agent enabled (Settings › Support Agents), with **Auto-apply Matched** set as you want to test. Without it there is no Reconciliation tab, and the feed keeps deposits but cannot match them. |
| **A USD fund** with an approved, open call | At least one remittance still due. Note an investor's due amount: you will wire that amount from Plaid's sandbox. |
| A company admin | Only company admins of the fund's firm can connect, reconnect or disconnect. |
| Cost | Nothing. Sandbox is free. Production needs Plaid's approval for the **Transactions** product. |

## 2. Register CapHive with Plaid

Nothing to register for Link. In the dashboard:

1. **Team Settings › API › Allowed redirect URIs**: leave empty (CapHive uses the pop-up flow, not OAuth redirects).
2. **Team Settings › API › Allowed domains** (if switched on): add the site's host.
3. **Products**: Transactions (Sandbox has it by default).

## 3. Add credentials to CapHive

```yaml
integrations:
  plaid:
    client_id: "..."
    secret: "..."            # the Sandbox secret for staging; the Production secret only on production.us
    environment: "sandbox"   # sandbox | production (default sandbox)
```

Then, on the server:

```bash
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[plaid]"
```

You should see `[ok] credentials integrations.plaid.client_id`, `[ok] … secret` and `[ok] connector reports
configured? = true`.

## 4. Switch it on for the test firm

In **Admin › Entities** › the firm › **Edit** › **Enabled integrations**, tick **Plaid** and save.

Without it, the fund's Reconciliation tab says "Plaid · bank feed isn't enabled for your firm — ask to enable it." A fund that
isn't USD says "Bank feeds need a USD fund on the US site…".

## 5. Connect for real

1. Sign in as the company admin. Open the USD fund's open call › **Reconciliation** tab.
2. In the **Bank feed** card, click **Connect bank account**. Plaid's pop-up opens.
3. Choose any sandbox bank (e.g. *First Platypus Bank*). Sign in with `user_good` / `pass_good`. Pick the checking
   account. Continue.
4. You are back on the tab: "Chase · ****0000 connected. Reading the last 90 days of deposits now." (the name is the
   bank's and the account's last four).
5. The card shows **Connected**, then "Last read …" and the deposit count since the call's window start (the call date
   less 7 days).

Sandbox banks hold canned transactions. To match a call, add your own: Plaid dashboard › **Sandbox** ›
**Create transaction** (or `/sandbox/transactions/create`) with a **negative** amount (money in) equal to an
investor's due, a description such as `FEDWIRE CREDIT … B/O: <investor name> ORG=/<their KYC account>`, and a date on
or after the window start. Then **Sync now**, or wait for the webhook.

## 6. Automated checks

On the server, in `/home/ubuntu/IRM/current`, with `RAILS_ENV=staging`:

```bash
bin/rails "integrations:live:connections[plaid]"             # note the id
bin/rails "integrations:live:probe[<id>]"
```

A good probe shows `[ok] status connected`, `[ok] Plaid · bank feed switched on for …` and the GET contracts
(`accounts_get`, `item_get`) passing.

```bash
bin/rails "integrations:live:contracts[plaid]"               # every contract in contracts.yml against Plaid's sandbox
bin/rails "integrations:live:exercise[<id>]"                 # dry run: would run sync
EXECUTE=1 bin/rails "integrations:live:exercise[<id>,sync]"
# [ok]      sync: succeeded (Activity entry 1203; read 14, written 3, skipped 11, failed 0)
```

The skipped count is broken down on the Activity entry ("Skipped: 9 outgoing, 2 pending").

## 7. Manual tests

| # | Do | Expect |
|---|---|---|
| PL-M1 | Connect (§5) | Card Connected; Activity shows a read with trigger `manual` or `connect` |
| PL-M2 | Create a sandbox deposit for an investor's exact due with their KYC account in `ORG=`; Sync now | Row **Matched**; with auto-apply on, **Payment recorded**; payment reference `PLD-…` |
| PL-M3 | Same, but name only (no account) | Row **Likely match**; no payment until **Confirm** |
| PL-M4 | Run Reconciliation › **Use the bank feed** | New results; "Source: Bank feed · … (deposits since …)"; no file asked for |
| PL-M5 | Run Reconciliation › **Upload a statement** with the same wire (its own bank reference) | Row **Needs review** "may already be recorded from the bank feed (payment #…)"; still one payment |
| PL-M6 | Sandbox: `/sandbox/item/fire_webhook` with `SYNC_UPDATES_AVAILABLE` | Activity shows a read with trigger `webhook` within a minute |
| PL-M7 | Sandbox: `/sandbox/item/reset_login` | Next read: card **Needs reconnecting**; admins emailed; **Reconnect** opens Plaid in update mode; after it, "reconnected. Reading what was missed now." |
| PL-M8 | Pause the connection; fire the webhook | No read; Plaid gets 200 `not_syncing` |
| PL-M9 | Untick **Plaid** for the firm; wait for the scheduled pass | No read; card "switched off for your firm"; kept deposits stay |
| PL-M10 | **Disconnect** | Plaid's Item removed (`/item/get` now fails); kept deposits and recorded payments stay |

## 8. Clean up

1. Undo the test payments on the call (Reconciliation tab › **Undo**), or delete the test call.
2. **Disconnect** the connection. That removes the Item at Plaid.
3. Untick **Plaid** if the firm is shared.

## 9. Sign-off

Write a report for the connection (`SINCE=<hours>`). Copy it off the server and fill in the **Manual review** table
with PL-M1…PL-M10. Attach it to the ticket with the probe, contracts and exercise output.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| No **Bank feed** card on the Reconciliation tab | No Reconciliation tab: the firm's Remittance Reconciliation agent isn't enabled, or the user can't run it | Enable the agent (§1) |
| "Bank feeds need a USD fund on the US site…" | The fund's currency isn't USD | Use a USD fund |
| "Plaid couldn't finish connecting. Try again." | The token exchange failed (wrong keys, wrong `environment`, or Plaid refused) | `readiness[plaid]`; check `environment` matches the secret |
| "… is already connected to <fund>" | That bank login is already some fund's feed | Disconnect it there first |
| "Bank connections can't be made while CapHive support is signed in as you" | Support impersonation | Sign in as the admin |
| Card **Needs reconnecting** | The bank asked the user to sign in again (`ITEM_LOGIN_REQUIRED`) | **Reconnect** |
| "Reconnect before <date> to keep the bank feed running" | The bank's consent ends within 7 days | **Reconnect** (update mode renews it) |
| Activity: "Set up the Remittance Reconciliation agent to match deposits" | The agent was switched off after connecting | Enable it; the next read matches |
| Webhook reads never start | No tunnel / wrong `BASE_URL`, or the host is blocked | Check `BASE_URL`; Sync now still works |
| A deposit is "withdrawn" and admins got an email | Plaid removed a transaction already recorded as a payment | Review the payment named in the email; undo it if the bank reversed it |
