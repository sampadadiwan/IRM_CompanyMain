# Post-deploy steps — fund-ledger-derived

The fund ledger ships dark: the entity permission `enable_fund_ledger` is off for every firm, so nothing changes until
CapHive support switches it on for a client. Design: `openspec/changes/fund-ledger-derived/design.md#post-deploy-steps`.

## production

### ledger-off-check — Confirm the fund ledger is off everywhere
```
bin/rails runner 'puts Entity.where_permissions("enable_fund_ledger").count'
```
Read only. Done when it prints 0 (the new permission bit starts off for every entity).

## staging_in

### demo-fund — Seed a demo fund for the walkthrough
```
bin/rails fund_ledger:seed_demo FUND_ID=<staging demo fund id>
bin/rails fund_ledger:seed_demo FUND_ID=<staging demo fund id> EXECUTE=1
```
First line is a dry run that lists what would be added; the second adds it (never runs in production). Done when the
fund's Financial Statements › Ledger tab shows "Ledger: On" with demo journals.

### qa-checklist — Run the QA checklist
Run `openspec/changes/fund-ledger-derived/qa-checklist.md` on the staging build and record the sign-off.

## production_in

### pilot-enable — Switch on the fund ledger for the pilot client
When product names the pilot client: Entity › Edit › Permissions › tick **Fund ledger** for that client only. Tell the
client's fund admin to start from Financial Statements › Ledger (user guide: Fund Ledger). Done when the pilot fund's
Ledger tab shows the setup checklist. Skip with a reason until the pilot client is named.
