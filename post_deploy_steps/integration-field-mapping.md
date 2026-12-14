# Post-deploy steps — integration-field-mapping

Nothing changes for existing Salesforce connections until an admin saves a mapping on the Fields tab: the
defaults reproduce the fields sent and read before, so nothing is resent. Design:
`openspec/changes/integration-field-mapping/design.md`.

## production

### field-mapping-setup-guide — Give CS the updated setup guide
Share the new "Or use your own object and fields" section of `docs/modules/integrations/salesforce_setup.md`
with Customer Success. Done when CS confirm they have it.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/integration-field-mapping/qa-checklist.md` on the staging build (simulated Salesforce,
showcase prepared) and record the sign-off.
