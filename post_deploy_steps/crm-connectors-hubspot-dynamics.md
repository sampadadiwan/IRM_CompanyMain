# Post-deploy steps — crm-connectors-hubspot-dynamics

HubSpot and Dynamics 365 show "Not set up in this region" (with a simulated connection offered) until the region has
its own HubSpot app and Microsoft Entra app, and nothing is sent or fetched until a company admin connects. Design:
`openspec/changes/crm-connectors-hubspot-dynamics/design.md#post-deploy-steps`.

## production

### hubspot-app — Create the region's HubSpot public app (when HubSpot is offered here)
In the region's HubSpot developer account: Apps › Create app. Auth › Redirect URL
`https://<region host>/integrations/oauth/hubspot/callback`; scopes `oauth crm.objects.companies.read
crm.objects.contacts.read crm.objects.deals.read crm.objects.owners.read crm.objects.custom.read
crm.objects.custom.write crm.schemas.companies.read crm.schemas.deals.read crm.schemas.custom.read`. Put its Client ID
and Client secret in this region's credentials as `integrations.hubspot.client_id` and
`integrations.hubspot.client_secret` (never copy between regions). Done when Settings › Integrations shows HubSpot with
a Connect button for a firm with Integrations on. Skip with a reason until HubSpot is offered in this region.

### dynamics-entra-app — Register the region's Microsoft Entra app (when Dynamics 365 is offered here)
In the region's Microsoft Entra admin centre: App registrations › New registration, "Accounts in any organizational
directory (multitenant)", Web redirect URI `https://<region host>/integrations/oauth/dynamics/callback`. API
permissions: Dynamics CRM › `user_impersonation` (delegated). Certificates & secrets › New client secret (note its
expiry date in the ops calendar). Put the Application (client) ID and the secret in this region's credentials as
`integrations.dynamics.client_id` and `integrations.dynamics.client_secret`. Done when Settings › Integrations shows
Dynamics 365 with an Org URL field and Connect. Skip with a reason until Dynamics 365 is offered in this region.

### crm-setup-guides — Give CS the firm setup guides
Share `docs/modules/integrations/hubspot_setup.md` (the CapHive commitment object) and
`docs/modules/integrations/dynamics_setup.md` (the CapHive commitment table) with Customer Success. Done when CS confirm
they have them.

### showcase-prepare-again — Demo firms prepared before HubSpot and Dynamics 365
Firms used for demos that were prepared before this release show "Prepare again to add the newer systems" on
Integrations › Simulators › Scenarios. Click **Prepare again** in each to add the simulated HubSpot and Dynamics 365.
Done when the four new CRM scenarios are runnable in each demo firm, or skipped if there are none.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/crm-connectors-hubspot-dynamics/qa-checklist.md` on the staging build (simulated CRMs, or
staging apps) and record the sign-off.
