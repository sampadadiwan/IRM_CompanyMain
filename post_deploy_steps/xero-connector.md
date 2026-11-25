# Post-deploy steps — xero-connector

Xero is offered per portfolio company (Misc › Connect Xero). Until the region has its own Xero app, only the
simulated Xero is available, and nothing is fetched until a company is connected and its accounts are mapped.
Design: `openspec/changes/xero-connector/design.md#post-deploy-steps`.

## production

### xero-app — Create the region's Xero app (when Xero is offered here)
In developer.xero.com › My Apps › New app (Web app). Add **both** redirect URIs:
`https://<region host>/integrations/oauth/xero/callback` (an admin connecting) and
`https://<region host>/integrations/connect/xero/callback` (a founder's connect link). Scopes are requested by
CapHive (`accounting.reports.read accounting.settings.read offline_access openid profile email`). Put its Client id
and Client secret in this region's credentials as `integrations.xero.client_id` and `integrations.xero.client_secret`
(never copy between regions). Done when a portfolio company's Misc › Connect Xero shows "Connect Xero" (not only the
simulated option) for a firm with Integrations on. Skip with a reason until Xero is offered in this region.

### xero-certification — Start Xero app certification
An uncertified Xero app can connect at most 25 organisations. Start Xero's certification for the region's app
before offering it widely. Done when certified, or skipped with the reason (fewer than 25 companies expected).

### showcase-prepare-again — Demo firms prepared before Xero
Firms used for demos that were prepared before this release show "Prepare again to add the newer systems" on
Integrations › Simulators › Scenarios. Click **Prepare again** in each to add Showcase Portco and its simulated Xero.
Done when the "Portco books → KPIs" scenario is runnable in each demo firm, or skipped if there are none.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/xero-connector/qa-checklist.md` on the staging build (simulated Xero, or a staging Xero app)
and record the sign-off.
