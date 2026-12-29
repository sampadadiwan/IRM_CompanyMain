# Post-deploy steps — kyc-registry-last-updated

Every CKYC and KRA record now keeps when the registry last updated it and when the registry created it. Both dates
show on the KYC Data page, and the last-updated date also shows in the KYC Excel's last two columns, CKYC Last
Updated and KRA Last Updated. Records fetched before this release have no dates until the backfill is run.

Full steps and the script: `docs/operations/kyc_registry_dates_backfill.md`. Design: `openspec/changes/archive/2026-12-24-kyc-registry-last-updated/design.md`.

## production

### registry-dates-dry-run — After deploying, count what the backfill will fill
Read-only. Save the script from `docs/operations/kyc_registry_dates_backfill.md` as `/tmp/kyc_registry_dates_backfill.rb`, then:
```
bin/rails runner /tmp/kyc_registry_dates_backfill.rb
```
Done when it prints, for `ckyc` and `kra`, `seen` and `would_change`.

### registry-dates-run — Fill the records fetched before this release
```
EXECUTE=1 bin/rails runner /tmp/kyc_registry_dates_backfill.rb
```
Then the dry run again. Done when both sources show `would_change=0` and the run showed `failed=0`.

### registry-dates-spot-check — Check an older record shows its dates
Open the KRA Data page of a KYC looked up at KRA before this release. Done when Record created at KRA shows a date
and Record last updated at KRA shows a date or "Not available", and the fund's KYC Excel ends with the same KRA Last Updated date.
