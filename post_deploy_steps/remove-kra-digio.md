# Post-deploy steps — remove-kra-digio

KRA lookups no longer go through Digio. After the deploy, a fund with KRA switched on gets KRA lookups only if its KRA
connection is usable: Connected, Live, with a Server IP. Every other fund sees "KRA isn't set up for this fund yet".
KRA records fetched before stay as they are. PAN and bank verification still use Digio, so keep its keys.

Full steps: `docs/operations/kra_direct_setup.md`. Design: `openspec/changes/archive/2026-12-24-remove-kra-digio/design.md`.

## production_in

### kra-funds-connected — Before deploying, check that no fund loses KRA
Read-only. In a production console:
```ruby
Entity.find_each.select { |e| e.permissions.enable_kra? }.map { |e| c = e.kra_connection; [e.id, e.name, c&.status, c&.environment, c&.server_ip.present?, c&.usable? || false] }
```
The last value in each row says whether the fund keeps KRA. For a fund showing `false`, connect it in Admin › KRA
connections (a Connected fund with no Server IP also shows `false`), or tell the fund first.

Done when every row ends in `true`, or the funds that don't have been told.

### kra-lookup-works — After deploying, run one lookup
Run one KRA lookup for a connected fund, for someone who has agreed to it. Done when the KRA record comes back.

## staging_in

### kra-staging-note — KRA on staging needs a KRA connection
There is no Digio route to fall back to. A UAT login also needs `KRA_ALLOW_UAT=1`. Done when read.

## production_us

### us-none — Nothing to do
KRA is for India only.
