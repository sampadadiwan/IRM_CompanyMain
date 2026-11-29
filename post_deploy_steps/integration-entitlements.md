# Post-deploy steps — integration-entitlements

Each integration is now switched on per firm (`entities.enabled_integrations`). Migration
`20261127100000_add_enabled_integrations_to_entities` gives every firm that already has `enable_integrations` all
integrations, so nothing changes for them on deploy. Design: `openspec/changes/archive/2026-11-25-integration-entitlements/design.md`.

## production

### entitlements-per-contract — Switch off integrations a firm has not contracted for
List the firms with Integrations on and the integrations each now has:
```
bin/rails runner 'Entity.where_permissions("enable_integrations").find_each { |e| puts "#{e.id} #{e.name}: #{e.enabled_integrations.to_a.join(", ")}" }'
```
Read only. Every listed firm should show all integrations (the migration's backfill). In the entity's admin page,
untick any integration the firm's contract does not include. Done when each listed firm has only its contracted
integrations, or skipped with the reason (no firm here has Integrations on).

## staging_in

### qa-checklist — Staging QA
Switch one integration off for a demo firm in the entity admin page; its catalogue card shows it off and "Ask to
enable" sends the request to support. Switch it back on. Done when checked.
