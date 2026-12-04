# Post-deploy steps — kra-lookup-phase-1

KRA lookups now send the date of birth day-first and call Digio's `download_pan` endpoint (`get_pan_details` is
discontinued). Staging's KRA now uses live Digio, so staging proves the live call before production.
Each live KRA lookup is a paid Digio call — use one team member's own PAN, with consent, and don't repeat it.
Design: `openspec/changes/kra-lookup-phase-1/design.md` (Post-deploy steps). KRA is India-only: nothing for production_us.

## staging_in

### digio-kra-account — Get KRA set up on our live Digio account
Live Digio answered `CREDENTIALS_NOT_CONFIGURED` ("Credentials not configured for this Id") on 2 Dec 2026, Digio
refs `EX261202150326435YMC` and `EX261202150407528VGU`. Ask Digio to configure KRA (`download_pan`) for our live
client id, and which KRA agency (NDML, CDSL or CAMS) it goes through. Done when Digio confirms both.

### kra-service-provider — Set the KRA service provider on every entity with KRA on
The deploy's migration adds the setting. List the entities with KRA on and their provider (read-only):
`Entity.find_each.select { |e| e.permissions.enable_kra? }.map { |e| [e.id, e.name, e.entity_setting&.kra_service_provider] }`
For each one without a provider, set it in Admin › Entity settings › KRA service provider to the agency Digio
confirmed. Until then its KRA lookups say the provider isn't set and make no call. Done when every entity in the
list has a provider.

### staging-live-digio — Point staging's KRA at live Digio
Staging's KRA lookups use live Digio when the live account's keys are present; without them they fall back
to Digio's sandbox, which has no real records. Check the staging server has `DIGIO_BASE_URL_PROD=https://api.digio.in`
in its env file and `DIGIO_CLIENT_ID_PROD` / `DIGIO_SECRET_PROD` in its credentials, then restart the app. Every
staging KRA lookup is now a paid call against real records: use only consenting team members' PANs.
Done when all three are present and the app has restarted.

### kra-smoke — One live KRA lookup
New KYC for a test investor, PAN of a consenting team member and their real date of birth (a day after the 12th is
best). Expect "KRA record found", addresses ending with state name, country name and " - <pincode>", and the field
review with Current KYC and KRA columns. The log shows `KRA fetch: POST https://api.digio.in/v3/client/kyc/kra/download_pan`.
Done when that is seen.

### qa-checklist — Run the QA checklist
Run `openspec/changes/kra-lookup-phase-1/qa-checklist.md` (rows marked *dev build* need a developer) and record
the sign-off. Done when the sign-off table is filled.

## production_in

### kra-service-provider-prod — Set the KRA service provider on every entity with KRA on
Same as staging's kra-service-provider, on production. Done when every entity with KRA on has a provider.

### kra-smoke-prod — One live KRA lookup
Repeat the staging smoke test once with a consenting team member's PAN. Done when "KRA record found" and a complete
address are shown.
