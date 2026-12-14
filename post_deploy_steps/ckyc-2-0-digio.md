# Post-deploy steps — ckyc-2-0-digio

CKYC 2.0 through CapHive-hosted Digio services: lookups without a mobile number, consent fallbacks,
registration with the CKYC registry, possible duplicates and updates. Design:
`openspec/changes/ckyc-2-0-digio/design.md` (Post-deploy steps). Runbook:
`docs/operations/ckyc_host_runbook.md`.

CKYC 1.0 lookups stop working with this release: until a fund's hosted service is connected, its
users see "CKYC is not available for this fund right now". Old CKYC 1.0 results stay readable.

## staging_in

### ckyc-host — CKYC host
IRM-Infra branch `ckyc-2-0-digio` merged; on the staging India stack `pulumi config set manage_ckyc_host true`,
`pulumi config set ckyc_host_ami <ami>`, `pulumi preview`, `pulumi up`.
Done when the host answers SSH from an app server and `ckyc_host_public_ip` is noted.

### ckyc-allowed-hosts — Let the app call the host
Set `CKYC_ALLOWED_HOSTS=<ckyc_host_private_ip>` and, on staging only, `CKYC_ALLOW_UAT=1` (staging talks to Digio's
UAT service; production ignores it) in the app's environment, and restart app and Sidekiq.
Done when a connection with that address saves without "not an allowed CKYC host".

### ckyc-districts — CERSAI district master
```
bin/rails ckyc:import_districts            # dry run: 20,449 rows, 831 districts
EXECUTE=1 bin/rails ckyc:import_districts
```
Done when the dry run's counts match and `CkycDistrict.count` is 20,449.

### ckyc-link-identities — Link existing KYCs to their CKYC identity
```
bin/rails ckyc:link_identities            # dry run: how many KYCs would be linked
EXECUTE=1 bin/rails ckyc:link_identities
```
KYCs saved before this release have no CKYC identity, so the KYC list's CKYC column and "CKYC: Not
registered" filter can't see them (Register links one on demand). KYCs whose PAN field holds a foreign tax id
are skipped. Done when the run prints "Linked N KYCs" with the dry run's N.

### ckyc-schedule — Status polling
Nothing to run: Sidekiq registers `CkycStatusPollJob` (every 5 minutes), `CkycCertificateExpiryJob` (daily 03:00
IST) and `CkycDecisionExpiryJob` (daily 03:15 IST) at boot in India regions. Done when all three are listed in
the Sidekiq cron page.

### ckyc-uat-fund — One fund end to end in UAT
Needs Digio's UAT credentials, **re-issued by Digio** (the first set was shared insecurely and must not be used).
Follow `docs/operations/ckyc_staging_test_plan.md` (setup, test scripts, sign-off). In short:
Provision a test fund with `provision_fund.sh <code> uat <port>` and Digio's UAT credentials (runbook § 2),
add the connection, Test, enable CKYC, then: look up a PAN known to CKYC UAT (OTP), register a test KYC
and follow it to Registered or Rejected. Done when both work; record anything Digio's real answers do
differently from design assumptions A36, A37, A39, A44, A46 and A52. Each fund does this UAT round on
staging before its Live round on production (A54).

## production_in

### ckyc-host-prod — CKYC host
As staging_in's `ckyc-host`, on the production India stack. Done when the host answers SSH from an app server
and `ckyc_host_public_ip` is noted.

### ckyc-allowed-hosts-prod — Let the app call the host
As staging_in's `ckyc-allowed-hosts`: set `CKYC_ALLOWED_HOSTS=<ckyc_host_private_ip>` (do **not** set
`CKYC_ALLOW_UAT` here) and restart app and Sidekiq. Done when a connection with that address saves without "not
an allowed CKYC host".

### ckyc-districts-prod — CERSAI district master
```
bin/rails ckyc:import_districts            # dry run: 20,449 rows, 831 districts
EXECUTE=1 bin/rails ckyc:import_districts
```
Done when the dry run's counts match and `CkycDistrict.count` is 20,449.

### ckyc-link-identities-prod — Link existing KYCs to their CKYC identity
```
bin/rails ckyc:link_identities            # dry run: how many KYCs would be linked
EXECUTE=1 bin/rails ckyc:link_identities
```
Done when the run prints "Linked N KYCs" with the dry run's N.

### ckyc-schedule-prod — Status polling
Nothing to run: check the Sidekiq cron page lists `CkycStatusPollJob`, `CkycCertificateExpiryJob` and
`CkycDecisionExpiryJob`.

### ckyc-per-fund — Each fund that uses CKYC
Per fund (runbook § 2): SSM values, `provision_fund.sh <code> live <port>`, Digio's setup script,
certificates uploaded by the fund and approved by CERSAI, the Elastic IP whitelisted, the connection
added and tested Live, then **Enable CKYC** switched on, and the fund's verifying officers entered in
Admin › Entity settings (one per line: Name | Designation | Emp code | CKYC id).
Production only takes the fund's **Live** credentials: a UAT connection there passes Test connection but can't be
used (A54). Done when the fund's connection shows Live · Connected and one lookup works.

### ckyc-cs-note — Tell CKYC funds what changes
Customer Success tells funds that used CKYC 1.0 that lookups now need no mobile number, that their
team can register investors with CKYC from the KYC page, and that CKYC is paused for them until their
service is connected. Done when the note is sent.

## production_us

None — CKYC is India only.
