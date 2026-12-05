# Post-deploy steps — remove-capital-commitment-optimistic-lock

Commitments stop failing with "Attempted to touch a stale object: CapitalCommitment"
(openspec/changes/remove-capital-commitment-optimistic-lock/). Code only: no migration, flag or rake task.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/remove-capital-commitment-optimistic-lock/qa-checklist.md` on staging IN (and on staging US
when it gets this release) and record the sign-off in it.

## production

### stale-object-count — One week after release, count stale-object errors
One week after this release reached this region, on each of its production boxes:
```
grep -c "stale object: CapitalCommitment" log/production.log
```
Expected 0 (baseline: about 12 failures from 1 Jul to 4 Dec 2026). Record the counts on the change; any hit means a
path still raises and needs a look before the change is archived.
