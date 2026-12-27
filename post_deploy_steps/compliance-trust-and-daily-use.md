# Post-deploy steps — compliance-trust-and-daily-use

An accepted breach now reopens when a new name fails. To tell a new name from an accepted one, CapHive needs to know
which result each breach was accepted on. Breaches accepted before this release don't have that yet.
Design: `openspec/changes/compliance-trust-and-daily-use/design.md`.

## all

### accepted-results-dry-run — Accepted breaches: count those with no accepted result
```
RAILS_ENV=<env> bundle exec rake compliance:fill_accepted_results
```
Prints how many; nothing is saved. Done when the count is noted in the release ticket.

### accepted-results — Accepted breaches: store the accepted result
```
RAILS_ENV=<env> EXECUTE=1 bundle exec rake compliance:fill_accepted_results
```
Run it on the day of the deploy, before the next 02:00 compliance run. Until it has run, those breaches reopen only when
the figure gets worse. Done when running the first step again prints 0.

## staging_in

### lists-in-rust — Check the register list
Staging draws the register with irm-rs, which doesn't have this change yet (Explained tab, new counts, new columns).
Done when irm-rs has been matched, or the register has been checked on Rails instead.

### qa-checklist — Run the QA checklist
Run `openspec/changes/compliance-trust-and-daily-use/qa-checklist.md` on the staging build and record the sign-off.
