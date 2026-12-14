# Post-deploy steps — fix-audit-trail-client-scope

The Audit Trail now lists a client's changes by the client that owns the changed record (`audits.entity_id`), not by
who made the change (openspec/changes/fix-audit-trail-client-scope/). The deploy's migration only adds the column
(seconds); new changes are stamped from then on. The old rows get their owner from a one-off rake task run by hand
right after the deploy (backfill-run, ~14 min on the production IN copy). **Until it finishes, older changes are
missing from each client's Audit Trail list** (each record's own audit panel is unaffected), so run it straight
away. It is safe while the app runs, and idempotent: if it stops, run it again.

Run each command on an app box of the environment (`cd` to the current release). IN and US are independent: each
runs its own backfill.

## all

### backfill-run — Give the old audit rows their owner (run right after the deploy)
Run it in `screen`/`tmux` so a dropped SSH session doesn't stop it:
```
EXECUTE=1 RAILS_ENV=<env> bundle exec rake audits:backfill_entity_id
```
It prints, per audited type, `<Type>: N left` and how many rows each pass filled, then "Backfill done.". If it is
interrupted, run the same command again: it only touches rows that still have no owner.

### backfill-check — Check which audit rows still have no owner
```
RAILS_ENV=<env> bundle exec rake audits:backfill_entity_id
```
A dry run: it prints `<Type>: N left` for every audited type and writes nothing. Done when the only types with
rows left are `Kpi`, `AccountEntry`, `Holding`, `FundFormula`, `User`, `FaqEntry` and `GuideSearchSynonym`. On the
production IN copy (2026-12-05): Kpi 7,909, User 7,994 (advisors' old profile changes: they move between firms,
so their firm at the time is unknown), AccountEntry 5,681, Holding 500, FundFormula 2, FaqEntry 4,349. If
another type shows rows left, run backfill-run again; if that doesn't clear it, answer
`skip <the types and counts>` and raise it on the change.

## production

### check-support-admin — Support sees only mapped clients in Admin → Audits
Sign in as a support user mapped to exactly one client (with support switched on for that client) and open
Admin → Audits, newest first. Done when every row belongs to that client. Then open the id of an audit from another
client: the answer is "Access Denied".

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/archive/2026-12-05-fix-audit-trail-client-scope/qa-checklist.md` and record the sign-off in it.
