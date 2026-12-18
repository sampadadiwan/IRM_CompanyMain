# Post-deploy steps — kyc-address-titleize

KYC permanent and correspondence addresses are now written in title case when a KYC is saved
(`12 MG ROAD, ANDHERI EAST` becomes `12 Mg Road, Andheri East`). KYCs saved before keep their old text until the backfill is run.
Words that already have lower case, `C/O`, state codes such as `UP`, and words starting with a digit are left as they are.

Full steps and the script: `docs/operations/kyc_address_titleize_backfill.md`.

## production_in

### address-backfill-dry-run — After deploying, count what the backfill will change
Read-only. Run the script in `docs/operations/kyc_address_titleize_backfill.md` without `EXECUTE=1`. Done when it prints, per fund, how many KYCs it would change, with three before / after samples that read right.

### address-backfill-run — Title-case the addresses saved before this release
Run the same script with `EXECUTE=1`, then the dry run again. Done when every fund shows `would_change=0` and `failed=0`.

## staging_in

### address-staging-check — Save a KYC with a capitals address
Edit a staging KYC and save it with the address `12 MG ROAD, ANDHERI EAST`. Done when the KYC page shows `12 Mg Road, Andheri East`.

## production_us

### address-us-backfill — Same backfill for the US production
Run the dry run, and if it lists KYCs, run it with `EXECUTE=1`. Done when the second dry run shows `would_change=0`.
