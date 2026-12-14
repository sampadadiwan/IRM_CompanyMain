# Post-deploy steps — add-support-assistant-coverage

From this release every MCP lookup belongs to an area of CapHive (deals, open-ended funds, account entries…), and
both the Support Assistant and external AI clients (`/mcp`) are offered a lookup only while its area's switch is on
for the firm and the user. A firm that has records in an area whose switch is off loses those lookups at deploy.
Nothing else needs doing: no flags, migrations or data changes.
Design: `openspec/changes/add-support-assistant-coverage/design.md` (card ② Area switches, Post-deploy steps).

## production

### area-check — List firms that lose lookups because an area's switch is off
On one app box of the region, in the current release (read-only; it changes nothing):
```
RAILS_ENV=production bundle exec rake mcp:area_check
```
It lists each firm with MCP or the Support Assistant on that has records in an area whose firm switch is off
(account entries, units, workflows, open-ended funds, fund ledger, statements, side letters). Send the list to the
PM. Done when the PM has reviewed it and Customer Success has switched on any area a firm should have; skip with the
reason if the list is empty.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/add-support-assistant-coverage/qa-checklist.md` on the staging build and record the sign-off.
