# Fund 319 (True North): restoring account entries overwritten by allocation run 3544

**Status (1 Dec 2026):** rehearsed end to end on a local copy of prod; the result matches the backup exactly. The import change is in PR #1978. Prod steps wait for that deploy and are run by the team from the scripts in `script/fund319_restore/`.

**Hard rule:** the developer working on this makes no writes to real prod. Prod checks use a `--sandbox` console.

| | |
|---|---|
| Entity | 6349 |
| Fund | 319 (True North) |
| Requested by | user 484 (business team) |
| Correct run | 3540, started 19 Nov 2026 14:28 IST |
| Wrong run | 3544, started 19 Nov 2026 16:25 IST; it overwrote the fund's account entries |
| Restore point | 19 Nov 2026 16:00 IST |

## What happened

An allocation run starts by **hard-deleting** the fund's account entries that match all of these, whoever created them:

- the reporting date is within the run's start and end dates
- the formula is one of the run's formulas, picked by its `rule_for` and `tag_list`
- `deleted_at` is null

It then writes new entries tagged with its own `allocation_run_id`.

Run 3544 was set to 1 Jul – 30 Sep 2026 with no `rule_for` or tags, so it used all 316 enabled formulas except checks and financial statement lines. It wiped every formula entry in the quarter, **72,936 rows from six earlier runs**, and wrote back 13,926 of its own:

| Run | Reporting dates | Entries |
|---|---|---|
| 3332 | July | 12,486 |
| 3377 | August | 12,756 |
| 3405 | 3 Sep | 11,964 |
| 3406 | 10 Sep | 11,964 |
| 3407 | 21 Sep | 11,964 |
| 3540 | 30 Sep | 11,802 |

- **The 403 manual entries (no formula) weren't touched.**
- **No statements or fund ratios were generated from the wrong numbers:** both were off on run 3544.
- **Nothing else changed fund 319 between the backup and run 3544,** so restoring the backup undoes only 3544. The pre-check confirms this on prod.

## Timeline, 19 Nov 2026

| IST | UTC | Event |
|---|---|---|
| 04:30 | 18 Nov 23:00 | Nightly full backup `2026-11-18_230001-full` |
| 14:04 | 08:34 | Run 3539: statements only, 1 Jul – 30 Sep |
| 14:28 | 08:58 | **Run 3540: allocations**, 22–30 Sep |
| 14:34 | 09:04 | Run 3541: statements only, 22–30 Sep |
| 15:12 | 09:42 | Run 3542: statements only, 22–30 Sep |
| 16:00 | 10:30 | Incremental backup `2026-11-19_103001-incr`, **the restore point** |
| 16:25 | 10:55 | **Run 3544: the wrong run** |

## How the fix works

- **Source:** a copy of prod restored locally from `2026-11-18_230001-full` + `2026-11-19_103001-incr` (XtraBackup on S3, `docs.caphive.com.production-backup-xtra`). Backup names are in UTC. A point-in-time restore needs the latest full before that time and the latest incremental at or before it.
- **Restore sheet:** the 72,936 entries downloaded from the copy as an account entries xlsx (14 MB, 31 columns).
  - It carries each entry's original `Id`, `Fund Formula Id`, `Allocation Run Id`, `Explanation` and `Tracking Amount`.
  - Amounts are written as exact text: 44,631 rows have amounts below one cent, which Excel's floats would change.
  - The download change that produced it was local only and isn't shipped.
  - The sheet holds client financial data. It isn't in git and has to reach the team through a secure channel.
- **Import (PR #1978):** the account entries import accepts those columns when present and otherwise works as before.
  - A row fails if its `Id` already exists, or if its formula or run belongs to another fund.
  - A row with an allocation run comes back marked `generated`, as allocation entries are.
  - Re-uploading the same sheet is safe: rows already loaded fail on "already exists".
  - Account entry uploads no longer show a browser preview. On a sheet this size it froze the machine.
- **Delete before upload:** run 3544's 13,926 entries are removed with `delete_all`, the way the allocation engine itself removes entries at the start of a run.

## Local rehearsal (1 Dec 2026)

Run on the restored copy (Docker MySQL on port 33066), with the copy first brought to prod's current state by running an allocation like 3544's.

- **The result matches the backup exactly:**
  - every run count in the table above;
  - the totals below;
  - 71,508 rows with an explanation, 48,246 with a parent, 304 formulas.
- **Sidekiq was killed for lack of memory partway through a single 72,936-row upload.**
  - It got through 53,865 rows. The upload's status stayed blank.
  - The remaining 19,071 rows went up as a second upload, which completed.
  - **For prod, split the sheet into about 5 sheets of roughly 15,000 rows.**
- **`generated` came back false on every row.** The import now sets it (PR #1978); locally it was fixed by hand.
- **The UI "Delete" on account entries is a soft delete.** The rehearsal used it, but on prod use script 2, which hard-deletes like the engine does.

Expected totals once the restore is in, for comparing on prod:

| Column | Total (cents) |
|---|---|
| `amount_cents` | 2,605,258,252,839,975.55500242 |
| `folio_amount_cents` | 1,312,353,874,467,000.63644188 |
| `tracking_amount_cents` | 22,760,214,198,961.69 |

## Prod steps (team)

1. **Deploy PR #1978.**
2. **Pre-check,** in a `--sandbox` console: `script/fund319_restore/1_precheck.rb`. Every line must say OK.
   - Sections 1–9 passed on prod on 1 Dec ~14:50 IST. Section 10 (nothing changed since the backup) was added after that.
   - Run the whole script again right before step 3.
3. **Delete run 3544's entries:** `script/fund319_restore/2_delete_run3544.rb`.
   - Part 1 is read-only.
   - Part 2 deletes 13,926 rows in one transaction and rolls back on any unexpected count.
4. **Upload the restore sheets** through Fund 319 → Account Entries → Upload, one at a time, waiting for each to complete with 0 failed rows.
5. **Compare**, read-only:
   ```ruby
   s = AccountEntry.where(entity_id: 6349, fund_id: 319, reporting_date: Date.new(2026, 7, 1)..Date.new(2026, 9, 30), deleted_at: nil)
                   .where.not(allocation_run_id: nil)
   pp s.group(:allocation_run_id).count, s.where(generated: true).count,
      s.sum(:amount_cents), s.sum(:folio_amount_cents), s.sum(:tracking_amount_cents)
   ```
   Expect the run counts in the first table, 72,936 generated, and the totals above.
6. **Put back the original upload on 1,134 entries:** `script/fund319_restore/3_fix_import_upload_ids.rb`, with `RESTORE_UPLOAD_IDS` set to the step 4 uploads.
   - These rows first came from uploads 6117 (180), 6229 (540) and 6336 (414).
   - The other 71,802 keep the restore upload's id. Originally they had none.

## Open items

- **Business to confirm** that the 71,802 rows may keep the restore upload's id. That leaves them traceable to the restore instead of blank.
- **Pre-existing allocation bug (separate ticket):** a share of an uploaded entry copies the parent's full tracking amount instead of its share. For example, entry 32398177 has `amount_cents` 266.10 and `tracking_amount_cents` 110,493.98, which is its parent's. The restore brings these values back as they were; it neither causes nor fixes them.
- **Clean up the local copy when done:** `docker rm -f mysql-restored && sudo rm -rf ~/work/xtrabackup_restore`.

## Notes

- The local copy is the **whole prod database**, including every client's investor KYC and bank details, on an unencrypted laptop disk. Don't run Sidekiq or app jobs against it longer than needed, and delete it when done.
- `tmp/db_restore_docker.sh` holds plaintext credentials for the backup bucket. Keep it out of git and rotate those keys.
