# Post-deploy steps — us-spv-filings

Filings appear only for firms with the SPV feature and a US SPV. Design: `openspec/changes/us-spv-filings/design.md`.

## all

### seed-rules — Load the default state rules
```
bin/rails spv_filings:seed_rules
EXECUTE=1 bin/rails spv_filings:seed_rules
```
The first run saves nothing and lists what it would add. Run it after the migration. Done when State rules
(`/us_state_filing_rules`) lists 54 rows, each marked "Pending legal review". A rule already there is never changed.

## production_us

### sec-contact — Tell the SEC who is asking
Add `sec_edgar.user_agent` to `config/credentials/production.us.yml.enc`, as company name and a role mailbox, for example
`CapHive ops@...`. The SEC refuses automated readers without one. Restart the app and Sidekiq. Done when "Check again" on a
filed Form D shows a comparison.

### legal-review — Lawyers check each default rule
Each default rule was researched and not reviewed by a lawyer. As each is checked, CapHive support presses
"Record legal review" on State rules. A wrong rule is corrected with "New default rule". Done when no default says "Pending legal review".

## staging_in

### sec-contact-staging — Tell the SEC who is asking (staging)
Same as `sec-contact`, in the staging credentials, so the check can be tried before production.

### qa-checklist — Run the QA checklist
Run `openspec/changes/us-spv-filings/qa-checklist.md` and record the sign-off.
