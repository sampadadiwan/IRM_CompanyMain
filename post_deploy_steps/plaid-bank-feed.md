# Post-deploy steps — plaid-bank-feed

The Plaid bank feed is US only and off until two things happen: the US site holds Plaid production keys, and CapHive
switches **Plaid** on for a firm. Until then the catalogue shows it as not set up, and no fund can connect. The
`bank_feed_deposits` table comes with the deploy's own migration. Design: `openspec/changes/plaid-bank-feed/design.md`
(Post-deploy steps, PBF1–PBF5); real-connection guide: `docs/modules/integrations/live_testing/plaid.md`.

## production_us

### plaid-credentials — Add Plaid production keys (PBF1)
After Plaid approves the account for the **Transactions** product in Production, add to
`config/credentials/production.us.yml.enc`:
```
integrations:
  plaid:
    client_id: "<from dashboard.plaid.com › Team Settings › Keys>"
    secret: "<the Production secret>"
    environment: "production"
```
Deploy, then on the server: `RAILS_ENV=production bin/rails "integrations:live:readiness[plaid]"`. Done when it shows
no `[MISSING]`, or skipped with the reason (Plaid approval pending).

### plaid-dashboard-domain — Allow the US host in Plaid's dashboard (PBF2)
In dashboard.plaid.com › Team Settings › API, add the US app's host to **Allowed domains** if that list is on. Leave
**Allowed redirect URIs** empty (CapHive uses Plaid's pop-up, not OAuth redirects). The webhook address
(`https://<US host>/integrations/plaid/webhook`) is sent with every Link token, so nothing else is registered. Done
when a sandbox `/sandbox/item/fire_webhook` against a staging connection reaches the app, or skipped with the reason.

### plaid-pilot-firms — Switch Plaid on for pilot firms (PBF4)
For each pilot firm agreed with CS: Admin › Entities › the firm › Edit › **Enabled integrations** › tick **Plaid**.
The firm also needs **Enable Integrations** and its Remittance Reconciliation agent enabled. Done when a company
admin of each pilot firm sees **Connect bank account** on a USD fund's call › Reconciliation tab, or skipped
(no pilot firm yet).

### plaid-guide-faqs — Refresh the user guide FAQs
The Remittance Reconciliation and Integrations guides gained bank feed FAQs. On the server:
```
bin/rails guide_faqs:import_markdown REFRESH=1
bin/rails guide_search:reindex
```
Done when the FAQ Manager lists "Where do I connect the fund's bank account (bank feed, Plaid)?", or skipped with the
reason.

## production_in

### plaid-not-in-india — Leave Plaid off (PBF5)
Nothing to add: Plaid does not cover India, so no Plaid keys go into `production.in` credentials and no firm is
switched on. Done when `RAILS_ENV=production bin/rails "integrations:live:readiness[plaid]"` reports it not configured.

### plaid-guide-faqs-in — Refresh the user guide FAQs
The guides are shared, so refresh them here too:
```
bin/rails guide_faqs:import_markdown REFRESH=1
bin/rails guide_search:reindex
```
Done when the FAQ Manager lists the bank feed questions, or skipped with the reason.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/plaid-bank-feed/qa-checklist.md` on the staging build (simulated bank, or Plaid Sandbox keys in
staging credentials, see `docs/modules/integrations/live_testing/plaid.md`) and record the sign-off.
