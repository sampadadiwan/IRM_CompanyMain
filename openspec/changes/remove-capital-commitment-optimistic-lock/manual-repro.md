# Manual reproduction: stale-object error on a commitment

Companion to [report.md](report.md). The 4 Dec 2026 failure was reproduced by hand in the running app
(browser, Sidekiq, local MySQL), first with the fix switched off and then with it on.

## Result (5 Dec 2026, local)

| Run | Fix | Commitment changed during generation | Outcome |
|---|---|---|---|
| Before | Off (optimistic locking on, as on `77df0e0293`) | Yes | Generation failed: `Attempted to touch a stale object: CapitalCommitment`. No document was saved |
| After | On (this branch) | Yes | Generation succeeded. The commitment has both the user's change and the generated document |

## Why a temporary patch was needed

In production, the commitment has to change during a window of a few seconds, between the job loading the
commitment and the generated document being saved. That is too short to hit by hand.

The patch below pauses at that point, just before `generated_document.save!` in
`DocumentGeneratorBase#upload`, which is where production failed. It also adds a switch that turns the fix
off. Both are read from environment variables, and the patch is **never committed**.

```diff
# app/packs/funds/capital_commitments/models/capital_commitment.rb
   self.lock_optimistically = false
+  self.lock_optimistically = true if ENV["CCU_FIX_OFF"].present? # TEMP: do not commit

# app/packs/core/documents/helpers/document_generator_base.rb  (#upload)
     generated_document.as_of = as_of

+    if ENV["CCU_SLEEP"].present? # TEMP: do not commit
+      Rails.logger.warn "[CCU] #{model.class}##{model.id} loaded; sleeping #{ENV['CCU_SLEEP']}s - change the commitment now"
+      sleep ENV["CCU_SLEEP"].to_i
+    end
     generated_document.save!
```

## Steps

1. **Before.** Start the web server and Sidekiq with `CCU_FIX_OFF=1 CCU_SLEEP=30`. Set both variables on
   both processes: the browser edit has to bump `lock_version` for the clash to happen.
2. On a commitment, start a generation, for example Generate Investor Statement with For set to "Investing Entity".
3. When Sidekiq logs `[CCU] … sleeping 30s`, upload a document to that commitment, or edit and save it.
4. Expected: an error email or toast with the stale-object message, and no generated document.
5. **After.** Restart both processes with only `CCU_SLEEP=30` and repeat steps 2–3. Expected: the generation succeeds.
6. Revert the patch:
   `git checkout -- app/packs/funds/capital_commitments/models/capital_commitment.rb app/packs/core/documents/helpers/document_generator_base.rb`

## Other checks

- **Scripted run on local MySQL.** The same sequence as the 4 Dec Investing Entity statement,
  with a touch from a second process placed where production failed:
  - On `77df0e0293`: `Attempted to touch a stale object: CapitalCommitment`.
  - On this branch: the statement was saved to the commitment, with no errors.
- **Cucumber.** See [report.md — Verification](report.md#verification).
