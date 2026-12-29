# Post-deploy steps — us-spv-investor-onboarding

US site only: eligibility declarations, W-9 / W-8 forms, the encrypted US tax ID and the e-signature gate for US SPVs.
India has nothing to do. Design: `openspec/changes/us-spv-investor-onboarding/design.md`.

## production_us

### move-us-tax-ids — Move SSNs and EINs out of PAN
```
bin/rails us_tax_ids:move
EXECUTE=1 bin/rails us_tax_ids:move
```
Run it straight after the migration: the US screens read the new tax ID, so until then existing KYCs show none.
The first run changes nothing and lists what it would move, by KYC id. KYCs it leaves alone (a different tax ID already
there, or an Indian PAN) are for a person to check. Done when the first command says it would move 0.

### pan-verification-off — Keep PAN verification off
In the settings of every US firm, confirm PAN verification is off. Done when it is off for all.

### existing-spv-members — Get existing US SPV members ready
Documents of a US SPV cannot be sent to sign until each member has an accepted declaration. For every US SPV already
in use, open Members eligibility, and ask the firm to collect declarations, country and state. Done when no member is
Blocked for want of a declaration.

### standard-declaration-wording — Have counsel confirm the standard declaration wording
Firms that set no wording of their own show CapHive's, which has no statement. Ask US counsel to confirm it, and tell each
firm it can write its own under SPV templates, Declaration. Done when counsel's answer is on file.

### idfy-company-type — Screen companies as companies
Once IDfy has confirmed the value for a company, set the credential `IDFY_AML_COMPANY_ENTITY_TYPE` in
`config/credentials/production.us.yml.enc` and restart the app and Sidekiq. Until then a company in a US SPV reads
"Needs review" and the firm records the result by hand. Done when a new company report shows the value sent.
