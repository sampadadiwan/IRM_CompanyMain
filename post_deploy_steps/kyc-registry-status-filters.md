# Post-deploy steps — kyc-registry-status-filters

KYCs now carry four read-only fields, CKYC Status, CKYC Number, KRA Status and KRA Number, filled after every CKYC or KRA
lookup, so the KYC list can be filtered and saved as a report. The New KYC menu gets CKYC and KRA shortcuts. KYCs looked
up before this release have no values until the backfill is run.

Full steps and the script: `docs/operations/kyc_registry_status_backfill.md`. Design: `openspec/changes/archive/2026-12-24-kyc-registry-status-filters/design.md`.

## production_in

### backfill-dry-run — After deploying, count what the backfill will fill
Read-only. Run the script in `docs/operations/kyc_registry_status_backfill.md` without `EXECUTE=1`. Done when it prints, per fund, how many KYCs it would fill.

### backfill-run — Fill the KYCs looked up before this release
Run the same script with `EXECUTE=1`, then the dry run again. Done when every fund shows `would_change=0` and `failed=0`.

### registry-filter-spot-check — Check the filter and a shortcut
In the KYC list of one fund, filter KRA Status contains Validated, then open New KYC › KRA › Success. Done when a KYC looked up earlier is listed by both.

## staging_in

### registry-filter-staging — Look up one KYC and filter on it
Run a KRA lookup on a staging KYC, then open New KYC › KRA › Success. Done when the KYC is listed.

## production_us

### registry-filter-us-spot-check — Check the filter and a shortcut
The backfill only matters where KYCs were looked up. Run the dry run; if it lists KYCs, run it with `EXECUTE=1`. Then in the KYC list filter CKYC Status is blank. Done when the dry run shows nothing to fill, or the second dry run shows `would_change=0`.
