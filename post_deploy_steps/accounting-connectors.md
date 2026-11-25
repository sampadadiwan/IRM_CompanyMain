# Post-deploy steps — accounting-connectors

QuickBooks Online, Zoho Books and Tally are offered per portfolio company (Misc › Connect …). QuickBooks Online and
Zoho Books show "Not set up in this region" (with a simulated connection offered) until the region has its own Intuit
app and Zoho client; Tally needs nothing to be set up. Nothing is fetched until a company is connected and its accounts
are mapped. Design: `openspec/changes/accounting-connectors/design.md#post-deploy-steps`.

## production

### restart-web-sidekiq — Restart web and Sidekiq (new pack folders)
This release adds the pack folders `app/packs/integrations/quickbooks`, `zoho_books` and `tally`. Confirm the deploy
restarted the web servers and Sidekiq (a running process doesn't autoload new pack folders). Done when Settings ›
Integrations lists QuickBooks Online, Zoho Books and Tally.

### quickbooks-app — Create the region's Intuit app (when QuickBooks Online is offered here)
In developer.intuit.com › Dashboard › Create an app › QuickBooks Online and Payments, scope
`com.intuit.quickbooks.accounting`. Under Keys & credentials (Production) add **both** redirect URIs:
`https://<region host>/integrations/oauth/quickbooks/callback` (an admin connecting) and
`https://<region host>/integrations/connect/quickbooks/callback` (a founder's connect link). Complete Intuit's
production questionnaire (app assessment) so production keys are issued. Put the Client ID and Client Secret in this
region's credentials as `integrations.quickbooks.client_id` and `integrations.quickbooks.client_secret`, and
`integrations.quickbooks.environment: production` (`sandbox` only on a staging region using Intuit's development keys).
Never copy keys between regions. Optional: `integrations.quickbooks.sandbox` (`credentials.access_token`,
`settings.api_host: sandbox-quickbooks.api.intuit.com`, `external_account_id: <sandbox realmId>`) enables the live
contract checks. Done when a portfolio company's Misc › Connect QuickBooks Online shows "Connect QuickBooks Online"
for a firm with Integrations on. Skip with a reason until QuickBooks is offered in this region.

### zoho-books-client — Register the region's Zoho client (when Zoho Books is offered here)
In api-console.zoho.in (India data centre) › Add Client › **Server-based Applications**. Homepage
`https://<region host>`; Authorized Redirect URIs **both** `https://<region host>/integrations/oauth/zoho_books/callback`
and `https://<region host>/integrations/connect/zoho_books/callback`. In the client's Settings turn on **Multi-DC**
(so companies in other Zoho data centres can sign in). CapHive asks for the scopes
`ZohoBooks.settings.READ,ZohoBooks.accountants.READ,ZohoBooks.reports.READ`. Put the Client ID and Client Secret in this
region's credentials as `integrations.zoho_books.client_id` and `integrations.zoho_books.client_secret`;
`integrations.zoho_books.accounts_host` only if the client is registered outside India (default `accounts.zoho.in`).
Then run the live contract checks once against a Zoho Books organisation (`integrations.zoho_books.sandbox`) to confirm
the report shapes (proposal A6). Done when Misc › Connect Zoho Books shows "Connect Zoho Books" and the live contract
checks pass. Skip with a reason until Zoho Books is offered in this region.

### tally-nothing — Tally needs no configuration
Tally has no sign-in and no app to register: companies are connected by name and their export is uploaded. Share
`docs/modules/integrations/tally_setup.md` with Customer Success (the export steps for a company's accountant). Done
when CS confirm they have it.

### books-setup-guides — Give CS the setup guides
Share `docs/modules/integrations/quickbooks_setup.md` and `docs/modules/integrations/zoho_books_setup.md` with Customer
Success. Done when CS confirm they have them.

### showcase-prepare-again — Demo firms prepared before the accounting connectors
Firms used for demos that were prepared before this release show "Prepare again to add the newer systems" on
Integrations › Simulators › Scenarios. Click **Prepare again** in each to add Showcase Retail (QuickBooks Online),
Showcase SaaS (Zoho Books) and Showcase Traders (Tally). Done when the three "Portco books → KPIs" scenarios are
runnable in each demo firm, or skipped if there are none.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/accounting-connectors/qa-checklist.md` on the staging build (simulated systems, or staging apps)
and record the sign-off.
