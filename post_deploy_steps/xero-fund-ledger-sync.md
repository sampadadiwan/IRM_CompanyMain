# Post-deploy steps — xero-fund-ledger-sync

The fund-books connector uses the region's existing Xero app with one more redirect URI and the
`accounting.transactions` scope. Until a fund connects, nothing is read or posted.
Design: `openspec/changes/xero-fund-ledger-sync/design.md`.

## production

### xero-ledger-redirect — Add the fund-books redirect URI to the region's Xero app
In developer.xero.com › My Apps › the region's app, add `https://<region host>/integrations/oauth/xero_ledger/callback`
beside the two existing ones. Done when a ledger fund's "Connect Xero" reaches Xero's consent page without a
redirect_uri error, or skipped with the reason (Xero not offered in this region).

### showcase-prepare-again — Demo firms
Production demo firms keep "Prepare again" unchanged; the "Fund books both ways" scenario needs Showcase Fund I's
ledger switched on by hand (Financial statements › Ledger › Setup). Done when switched on in each demo firm that
shows the scenario, or skipped.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/xero-fund-ledger-sync/qa-checklist.md` on the staging build and record the sign-off.
