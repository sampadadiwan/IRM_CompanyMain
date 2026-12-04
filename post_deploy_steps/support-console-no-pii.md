# Post-deploy steps — support-console-no-pii

"Hide personal data from the AI" in the Support Console. Until the support machine has picked up the release (about 5 minutes after the
deploy), questions in new conversations show as unavailable.

If the machine check below fails, publish again from a checkout that contains this release (the deploy's own publish runs on the
deployer's computer and never fails the deploy):
```
RAILS_ENV=development REV=<deployed sha> EXECUTE=1 bundle exec rake "support_console:publish_code[production.in]"   # or production.us
```

## production_in

### machine-check-in — Check the support machine hides personal data
```
bundle exec rake "support_console:machine_check[production.in]"
```
Done when it shows "✓ Personal-fields list" and "✓ No unlisted personal-looking columns".

## production_us

### machine-check-us — Check the support machine hides personal data
```
bundle exec rake "support_console:machine_check[production.us]"
```
Done when it shows "✓ Personal-fields list" and "✓ No unlisted personal-looking columns".

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/support-console-no-pii/qa-checklist.md` and record the sign-off.
