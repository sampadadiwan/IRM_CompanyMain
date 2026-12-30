# Post-deploy steps — us-spv-vehicle-and-conversion

SPVs, SPV templates and "IO to SPV". Everything is behind the `enable_spv` entity flag, off by default; the
migrations only add columns and tables, so there is nothing to backfill.

## all

### enable-spv-on-request — Switch SPVs on only for firms that asked
In `/admin/entities`, open the firm and tick `enable_spv`. Do this only for a firm that has asked for SPVs.
Nothing changes for any other firm.

## staging_in

### qa-checklist — Run the SPV QA checklist
Run `openspec/changes/us-spv-vehicle-and-conversion/qa-checklist.md` and record the sign-off.
