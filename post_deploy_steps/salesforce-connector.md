# Post-deploy steps — salesforce-connector

Salesforce shows "Not set up in this region" until the region has its own Salesforce connected app, and
nothing is sent or fetched until a company admin connects. Design:
`openspec/changes/salesforce-connector/design.md#post-deploy-steps`.

## production

### salesforce-connected-app — Create the region's Salesforce connected app (when Salesforce is offered here)
In the region's Salesforce org: Setup › App Manager › New Connected App. Callback URL
`https://<region host>/integrations/oauth/salesforce/callback`; OAuth scopes "Manage user data via APIs (api)"
and "Perform requests at any time (refresh_token, offline_access)". Put its Consumer Key and Secret in this
region's credentials as `integrations.salesforce.client_id` and `integrations.salesforce.client_secret` (never
copy between regions). Done when Settings › Integrations shows Salesforce with a Connect button for a firm with
Integrations on. Skip with a reason until Salesforce is offered in this region.

### salesforce-setup-guide — Give CS the firm setup guide
Share `docs/modules/integrations/salesforce_setup.md` (the CapHive commitment object) with Customer Success.
Done when CS confirm they have it.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/salesforce-connector/qa-checklist.md` on the staging build (simulated Salesforce, or a
staging connected app) and record the sign-off.
