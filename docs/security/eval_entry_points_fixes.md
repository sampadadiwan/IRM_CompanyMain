# Stored formulas that run as Ruby — review and fixes (brief for the coding agent)

- **Source:** review of every `eval` site in the app, 2026-12-06. Not part of the Support Assistant work.
- **Two questions were asked:**
  1. Can the text that gets evaluated be entered only by CapHive support?
  2. Is `safe_eval` used at every site, and is it up to date?
- **Answers:**
  1. **Almost.** Five of six entry points are support-only. One is not: a fund-side user can rewrite the Ruby of a call fee that support marked as a formula (EV1).
  2. **Used: yes, at every site. Up to date: no.** The word list was last extended in 2026-11, but 16 of 16 hostile strings tried in this review pass it (EV2). The allowlist sandbox that replaces it is switched off in every environment file in the repo.
- **You are fixing four findings (EV1–EV4).** Coded 2026-12-06 on branch `fix/eval-entry-points`; see each finding's **Decision** notes for what changed from the plan.

## Key terms

| Term | What it is | Where |
|---|---|---|
| Eval site | A line that runs a stored string as Ruby | 9 call sites, listed below |
| `safe_eval!` | A **denylist**: refuses a string containing any listed word (`system`, `eval`, `send`, …) | `ApplicationRecord.safe_eval!`, `SAFE_EVAL_REGEX` |
| `*_kosher?` | The same word list, checked when the record is saved | `CallFee`, `FormCustomField`, `FundFormula` |
| Formula sandbox | An **allowlist**: parses the string and refuses anything not listed for its profile | `FormulaSandbox`, `config/formula_sandbox.yml` |
| Sandbox mode | `FORMULA_SANDBOX` = `off` (default), `log`, or `enforce` | `FormulaSandbox.mode` |
| Support | A CapHive support user, or support signed in as a client (`User#support?`) | `user.rb:694` |

## How a stored formula runs today

```mermaid
flowchart LR
    A["Someone saves a formula"] --> P{"Policy: support only?"}
    P -- "yes (5 entry points)" --> K["Save check: word list"]
    P -. "EV1: call fee notes, any editor" .-> K
    K --> DB[("Stored text")]
    DB --> S["safe_eval!: word list again"]
    S --> M{"FORMULA_SANDBOX"}
    M -- "off (every env file today, EV2)" --> E["eval in the engine's binding"]
    M -- "log" --> L["allowlist check, log only"] --> E
    M -- "enforce" --> C["allowlist check, refuse"] --> E
```

## What was checked

### Eval sites — all pass through `safe_eval!`

| # | Site | Text evaluated | Guard |
|---|---|---|---|
| 1 | `allocation_base_operation.rb:85` (and `:113`) | `FundFormula#formula` | `FormulaSandbox.evaluate` |
| 2 | `fund_formula.rb:417`, `:424`, `:615` | `FundFormula#formula` | `FormulaSandbox.evaluate` |
| 3 | `check_context.rb:35` | run-check formulas | `FormulaSandbox.evaluate` |
| 4 | `generate_custom_fields.rb:29` | `FundFormula#formula` | `FormulaSandbox.evaluate` |
| 5 | `incremental_migration.rb:267` | `FundFormula#formula` | `FormulaSandbox.evaluate` |
| 6 | `generate_portfolio_numbers_for_fund.rb:109` | field map | raw `eval(safe_eval!(…))`; refused in `enforce` |
| 7 | `call_fee.rb:58` | `CallFee#notes` | `FormulaSandbox.evaluate` |
| 8 | `with_custom_field.rb:268` | `FormCustomField#meta_data` (Calculation) | `FormulaSandbox.evaluate` |
| 9 | `portfolio_investment.rb:321` | `EntitySetting#portflio_expense_account_entry_filter` | `FormulaSandbox.evaluate` |

- `FormulaSandbox.evaluate` calls `safe_eval!` first in every mode, so no site skips it.
- Not eval, no action needed: KPI computed formulas (`FormulaSandbox.numeric_fold`), investor notice criteria and report builder formulas (Dentaku).

### Who can enter each text

| Text | Entry point | Support only? | How |
|---|---|---|---|
| `FundFormula#formula`, `meta_data`, `rule_type` | Formula form / JSON | Yes | `FundFormulaPolicy#permitted_attributes` |
| `FundFormula` rows | Import upload | Yes | `ImportUploadPolicy::SUPPORT_ONLY_TYPES` (but see EV4) |
| `FundFormula` rows | Run-check suggestions | Yes | `FundFormulaOperationPolicy#add_suggestions?` |
| `FormCustomField#meta_data` (Calculation) | Custom field form, form type form, clone | Yes | `FormCustomFieldPolicy`, `FormTypesController` |
| `EntitySetting#portflio_expense_account_entry_filter` | Admin dashboard only | Yes | `Admin::ApplicationController#authenticate_admin` (super or support) |
| `CallFee#formula` flag | Capital call form | Yes | `NESTED_ATTRIBUTES_WITH_FORMULA` for support only |
| **`CallFee#notes` of a formula fee** | Capital call form / JSON | **No — EV1** | `notes` is in `NESTED_ATTRIBUTES` for everyone |

## Findings

| # | Severity | Finding | Main files |
|---|---|---|---|
| EV1 | High | A fund-side user can change the Ruby in a formula call fee | `capital_calls_controller.rb`, `call_fee.rb`, `_call_fee_fields.html.erb` |
| EV2 | High | The sandbox is off; the word list passes 16 of 16 hostile strings | `application_record.rb`, `.env.*` |
| EV3 | Medium | A formula's `meta_data` scope name is called with `.send`, any method | `allocate_master_fund_account_entries.rb:97` |
| EV4 | Low | Editing an import upload lets a non-support user change its type and file | `import_uploads_controller.rb:117` |

Do them in this order: EV1, EV3, EV4, EV2.

---

## EV1 — A fund-side user can change the Ruby in a formula call fee

**What is wrong**
- Support ticks **Formula** on a call fee; `notes` then holds Ruby that `CallFee#calculate_formula` evaluates for every remittance.
- Only support may send the `formula` flag. But `notes`, with the fee's `id`, is permitted for every user who may update the capital call (`CallFee::NESTED_ATTRIBUTES`).
- So the flag stays on and the Ruby changes. The save check and `safe_eval!` are only the word list (EV2).

**Worked example (before)**
- Setup: Golden Angels, Fund I, capital call 77. Support created fee 501 "Setup fee", Formula on, notes `capital_commitment.committed_amount_cents * 0.01`.
- Meera (fund manager, not support) opens the call's edit form. The Notes box is editable. She changes it to `User.find_by(email: "meera@golden.example").add_role(:super); 0` and saves.
- The save check passes: no listed word appears.
- The next time remittances are generated for the call, the text runs and Meera's account gains the super role. Fee amount: 0.
- The same works as a JSON `PATCH /capital_calls/77` with `call_fees_attributes: [{ id: 501, notes: "…" }]`.

**Fix**
1. **Rule (in the policy, not a controller guard):** only support may change `notes` of a call fee whose **stored** `formula` is true, and only support may delete such a fee.
   - Follow the existing pattern for Calculation custom fields: `FormCustomFieldPolicy` plus the refusal in `FormTypesController` (lines ~84–121), which also covers stored records named only by id.
   - Put the predicate on `CapitalCallPolicy` (or a small `CallFeePolicy` it delegates to), and have `capital_call_params` use it. A refused change must fail the save with a clear message ("Formula fees can only be changed by CapHive support"), not be dropped silently.
2. **Stored value is the reference.** Compare against `CallFee.where(id: …, capital_call_id: …).pluck(:id, :formula)`, never the submitted flag.
3. **Screen:** in `_call_fee_fields.html.erb`, for a non-support user and a formula fee, show Notes read-only with the hint "Formula — support only". Hide the remove button for that row.
4. **Other writers:** grep for anything else that writes `CallFee#notes` (importers, API controllers, services) and apply the same rule. Report what you find.
5. Do not change `CallFee`'s columns or validations.

**Same example (after)**
- Meera's form shows fee 501's Notes greyed out. Her JSON `PATCH` is refused with the message above; fee 501 is unchanged. Support can still edit it.

**Tests** (`features/security/call_fee_formula_support_only.feature`, through the real screen)
- EV1-X1 — Edge case: a fund manager cannot change the notes of a formula fee (screen is read-only).
- EV1-X2 — Edge case: a direct `PATCH` naming the fee's id is refused and nothing changes (put this one under `features/api/`).
- EV1-X3 — Edge case: a fund manager cannot delete a formula fee.
- EV1-H1 — Happy path: the same user can still edit the notes of a normal (non-formula) fee.
- EV1-H2 — Happy path: support can edit a formula fee.

---

## EV2 — The sandbox is off; the word list passes hostile strings

**What is wrong**
- `FORMULA_SANDBOX` appears in none of `.env`, `.env.staging.in`, `.env.staging.us`, `.env.production.in`, `.env.production.us`. The default is `off`, so only the word list runs. (The live boxes were not checked; this is what the repo says.)
- A word list cannot be complete. These 16 strings were run against `SAFE_EVAL_REGEX` in this review and **all pass**:

| Kind | String |
|---|---|
| Read a server file | `Rails.root.join("config", "master.key").read` |
| Read a server file | `raise Pathname.new("/etc/passwd").read` |
| Grant a role | `User.find_by(email: "x@y.com").add_role(:super)` |
| Remove a role | `User.find(1).remove_role(:company_admin)` |
| Read another firm | `Entity.find(2).capital_commitments.sum(:committed_amount_cents)` |
| Read password hashes | `User.where(id: 1).pluck(:encrypted_password).first.length` |
| Call out to the network | `Net::HTTP.get(URI("http://169.254.169.254/latest/meta-data/"))` |
| Write without a listed word | `User.find(1).toggle!(:two_factor_enabled)` |
| Write without a listed word | `User.find(1).write_attribute(:email, "a@b.c")` |
| Write without a listed word | `User.find(1).increment!(:sign_in_count)` |
| Write without a listed word | `CapitalCommitment.where(id: 5).touch_all` |
| Stop a worker | `sleep(100000)` |
| Stop a worker | `exit!` |
| Wipe shared state | `Rails.cache.clear` |
| Wipe shared state | `Sidekiq::Queue.new.clear` |
| Inspect the code | `Object.const_source_location("User")` |

- Who can reach this today: support (by design), and any fund-side editor through EV1.

**Fix — code (you)**
1. Add a stopgap batch to `SAFE_EVAL_REGEX`, in the same style as the "OWASP 2026-11 C1" block. Candidates:
   `pathname`, `rails\.root`, `\bnet::`, `\bhttp\b`, `\buri\b`, `add_role`, `remove_role`, `\btoggle`, `write_attribute`, `\bincrement`, `\bdecrement`, `touch_all`, `\bsleep\b`, `\bexit\b`, `\babort\b`, `rails\.cache`, `sidekiq`, `\bredis\b`, `encrypted_password`, `const_source_location`, `\bentity\.find\b`, `\buser\.`.
2. **Before adding each word, prove no stored formula uses it.** The 2026-11 change did this over 6,571 stored texts (see `docs/security/owasp_top10_review_2026_11.md`, row C1); use the same check (`lib/tasks/formula_sandbox.rake`, task `audit`, read-only without `EXECUTE=1`). Drop any word that a real formula uses and say so in your report.
   - The production copy is the `mysql-restored` container on port 33066. **Read only.** Do not migrate or change it; ask the user before running anything against it.
3. Do **not** add `raise` or `pluck` without checking: formulas raise `SkipRule`, and `pluck` may be in real use.
4. Update the comment above `SAFE_EVAL_REGEX` with the date, the words added and the number of texts checked.

**Fix — rollout (the user; do not do it)**
- The real fix is the allowlist: `formula_sandbox:audit` → `FORMULA_SANDBOX=log` through a month-end and a quarter-end → `enforce`. Steps are in `docs/operations/security_review_2026_10_flags.md` § 3 and `post_deploy_steps/owasp-top10-2026-11.md`.
- IN and US are separate environments; each gets its own setting.
- In your report, list this as still open.

**Tests** (`features/security/owasp_review_2026_11.feature`, beside the C1 scenarios)
- EV2-X1 — Edge case: each of the 16 strings above is refused on save and at evaluation (scenario outline; skip any whose word you had to drop, and note it).
- EV2-H1 — Happy path: a table of 5–10 real formula shapes still saves and evaluates.
- `features/security/formula_sandbox.feature` (29 scenarios) must stay green.

---

## EV3 — A formula's scope name is called with `.send`

**What is wrong**
- `allocate_master_fund_account_entries.rb:97` runs `master_fund_account_entries.send(fund_formula.meta_data_hash["scope"].strip)`.
- Any method name works, with no check. `meta_data` is support-only, so this needs a support account, but it is not covered by `safe_eval!` or the sandbox at all.

**Worked example (before)**
- A formula with `meta_data` `{"scope": "delete_all"}` deletes every account entry in the relation when the allocation runs.

**Fix**
1. Replace `.send` with a lookup in a frozen allow-list of the `AccountEntry` scopes formulas really use. Build the list from the stored `meta_data` values (same read-only source as EV2) plus `AccountEntry`'s zero-argument scopes; an unknown name raises a clear error naming the formula.
2. Use `public_send` on the allowed name.
3. Add a save-time validation on `FundFormula` that refuses an unknown scope name. This is a new validation on an existing model: **ask the user before adding it**; the run-time check in step 1 is the part that must ship.
   - **Decision (2026-12-06): approved by the user — add it.** Safe to add: no stored formula names a scope (0 of 6,673 in the production copy).
   - **Built:** `FundFormula#meta_data_scope_allowed`, checked only when `meta_data` changes (a stored row is never newly refused on an unrelated save); it reads the allocation step's own `ALLOWED_META_DATA_SCOPES`, so the two cannot drift. Test: EV3-X2.

**Same example (after)**
- The run stops with "FundFormula 12: scope delete_all is not allowed"; nothing is deleted.

**Tests** (`features/security/owasp_review_2026_11.feature`)
- EV3-X1 — Edge case: a scope name outside the list stops the run and changes nothing.
- EV3-H1 — Happy path: `for_portfolio_investments` (or whichever real scope the corpus shows) still works.

---

## EV4 — Editing an import upload can change its type and file

**What is wrong**
- `ImportUploadPolicy#create?` refuses a `FundFormula` upload from non-support (H7). `update?` does not apply that rule.
- `import_upload_params` permits `import_type`, `import_file`, `status` and `error_text` on update.
- Not exploitable today: the import job runs only after create. It becomes a way round H7 the day anything re-runs an edited upload.

**Fix**
1. On update, permit `name` only (check the edit form to confirm nothing else is used; report if something is).
2. ~~In `ImportUploadPolicy#update?`, also refuse when the stored or the new `import_type` is in `SUPPORT_ONLY_TYPES` and the user is not support.~~ **Dropped — decided by the user 2026-12-06.**

**Decision: step 2 dropped (2026-12-06)**

| | |
|---|---|
| **Problem** | Step 2 would refuse any edit by a non-support user of an upload whose type is FundFormula. |
| **Decision** | Leave `ImportUploadPolicy#update?` unchanged. Step 1 alone closes EV4. |
| **Why** | After step 1, an edit can only rename an upload: its type and file can no longer change, so no edit can produce a FundFormula upload or swap its file. Step 2 would add no security, only stop a firm renaming a formula upload support made for it — behaviour the policy keeps on purpose ("firms may still tidy up formula uploads support made for them") and H7-1 tests (`owasp_review_2026_11.feature`: an existing FundFormula upload "can still be edited under the usual import rule"). The user asked that nothing working breaks. |
| **Not chosen** | Adding step 2 and changing H7-1 to match: a working, tested behaviour lost for no gain. |

```mermaid
flowchart LR
    E["Firm user edits an upload"] --> P{"update? (unchanged)"}
    P -- "usual import rule" --> N["import_upload_update_params: name only"]
    N --> R["Renamed"]
    N -. "import_type, import_file, status, error_text dropped" .-> X["Type and file stay as created"]
```

- Worked example: Meera edits "Fund units import" (FundUnit) and sends `import_type: FundFormula` and a new file. The edit is accepted; the name is the only thing that can change; type stays FundUnit and the file is the original (EV4-X1).
- A FundFormula upload support made for the firm: the firm's users may still rename, delete it and delete its data, as before.

**Tests** (`features/api/import_upload_edit_api.feature` — the attack is a direct request, so bearer-token JSON under `features/api/`)
- EV4-X1 — Edge case: a fund manager cannot change an upload's type to FundFormula.
- EV4-H1 — Happy path: they can still rename their own upload.

---

## SB1 — New and edited formulas must pass the allowlist, in every mode

Added 2026-12-06, after the prod-copy audit. Turning `FORMULA_SANDBOX=enforce` on would refuse 111 stored fund formulas (101 enabled; True North, Advantedge, Fireside, Orios). Rewriting them is risky: a rewrite can pass the check and still give a different number (the True North master-fee lookup pinned to `@fund.id` gives 0 with no error). So the allowlist now applies to **new and edited** formulas only, whatever `FORMULA_SANDBOX` says. Nothing new escapes, and the old formulas keep saving and running exactly as before.

### Key terms

- **Allowlist:** `config/formula_sandbox.yml`. A formula may use only the names listed there. Anything else is refused, sensitive or not.
- **Violation:** one thing the text uses that the allowlist does not, e.g. `constant call CapitalRemittance.where (not pinned to fund_id)`.
- **Grandfathered:** a violation the stored text already had. An edit keeps it without being refused.
- **Copy:** the same rule type and exact text already stored in the same firm.

### The rule

```mermaid
flowchart TD
  S[Save a formula] --> C{Text or rule type changed,<br/>or a new record?}
  C -- no --> OK[Saves, as today]
  C -- yes --> V{Violations?}
  V -- none --> OK
  V -- some --> N{New record?}
  N -- no, an edit --> A{Any violation the<br/>stored text did not have?}
  A -- no --> OK
  A -- yes --> CP
  N -- yes --> CP{Same firm already stores<br/>this exact text?}
  CP -- yes --> OK
  CP -- no --> R[Refused: names what was added]
```

| Site | Model | Copy exception | Stored today that fail the allowlist (prod copy, 2026-12-06) |
|---|---|---|---|
| Fund formulas, run checks, GenerateCustomField | `FundFormula#formula` | Yes: same firm, rule type and exact text | 111 |
| Formula call fees | `CallFee#notes` | No | 0 of 2 |
| Calculation custom fields | `FormCustomField#meta_data` | No | 0 of 35 |
| Expense filter | `EntitySetting#portflio_expense_account_entry_filter` | No | none stored |

- **Code:** `FormulaSandbox.validate_new_or_edited`, called from each model's `*_sandboxed_when_new_or_edited`. In `enforce` mode it adds nothing, since `validate_attribute` already refuses every violation.
- **Run time is unchanged:** `FORMULA_SANDBOX` off / log / enforce still governs evaluation.
- **Copy formulas** had no screen and had stopped working. It was a GET request, and GET requests run with database writes blocked (`ActiveRecord::ReadOnlyError`). It now has:
  - **Button:** "Copy formulas" on the Fund Formulas screen, shown to CapHive support only (`FundPolicy#copy_formulas?` = `update? && support?`, matching `FundFormulaPolicy#create?`).
  - **Screen:** `copy_formulas_form`, which offers only the other funds of the same firm that have formulas. A confirm popup with summary cards comes before the POST.
  - **Request:** `POST copy_formulas`, which accepts only a fund the screen offers, and names every formula it did not copy instead of dropping it silently.
- **Allowlist addition:** `distribution_fees`, a distribution's own fees, so a True North master-fee formula can be rewritten as `earliest_dist.distribution_fees.where(…)`.

### Worked examples (checked read-only on the prod copy with `valid?`)

| ID | Case | Result |
|---|---|---|
| SB1-X1 | New formula `PortfolioInvestment.where(fund_id: 999).sum(:amount_cents)`, mode off | Refused: `constant call PortfolioInvestment.where (not pinned to fund_id)` |
| SB1-H1 | #3866 (True North, refused as stored) renamed, or a comment line added | Saves |
| SB1-X2 | #3866 with `CapitalRemittance.where(id: 1).count` added | Refused, naming only `CapitalRemittance.where` |
| SB1-X3 | A Cumulate formula (text never evaluated) switched to GenerateAccountEntry | Checked as new: refused if it has violations |
| SB1-H2 | #3866 copied into another fund of the same firm | Saves |
| SB1-X4 | #3866 copied into another firm's fund | The Copy formulas screen never offers another firm's fund. Saved any other way, it is refused: `CapitalDistribution.where`, `DistributionFee.where` |
| SB1-X7 | A company admin without the support role | No Copy formulas button; opening the screen's address is refused |
| SB1-X5 | Support changes a call fee formula to `….fdiv(100)`, mode off | Refused: `method fdiv` |
| SB1-X6 | New Calculation field `GC.stat.size`, mode off | Refused: `constant call GC.stat` |

- All 111 refused-as-stored formulas still save after a description edit (0 blocked).
- The 300 newest enabled formulas still save after a harmless text edit (0 blocked).
- All 151 formulas in sample and fixture spreadsheets pass.

Scenarios: `features/security/formula_sandbox_new_and_edited.feature`.

### FAQ

**Q: Will any allocation run change after deploy?**
No. Evaluation is untouched, and a stored formula is only checked when someone saves a change to its text or rule type.

**Q: Can a support user still fix a True North formula?**
Yes. Any change that adds no new kind of violation saves. Removing a violation always saves.

**Q: Why can't we just exempt the firms that already have violating formulas?**
That would let anything new through in those firms, the biggest ones. Judging each edit by what it adds keeps their old code and still blocks new code.

## Ground rules

- **Cucumber only**, every When-step through the real screen (bearer/JSON scenarios under `features/api/`). Each scenario carries its `# ID — Edge case: …` comment; the code path names the same ID.
- **Comment the steps inside method bodies.**
- **Access rules live in Pundit policies**, reusing existing patterns.
- **Ask before changing an existing model** (EV3 step 3 is the only such change here).
- **Do not run Cucumber until all edits are done**; then one `pcuc -n 4` run in the background with a random `TEST_ENV_NUMBER`.
- **Do not commit.** Leave the work in the tree on the current branch.
- The working tree already holds uncommitted Support Assistant changes from another task; do not touch or revert them.

## Done when

- [ ] EV1, EV3, EV4 coded; EV2 word-list batch added with the corpus count in the comment.
- [ ] Scenarios EV1-X1…EV4-H1 added and green; `formula_sandbox.feature`, `owasp_review_2026_11.feature`, `owasp_group_a_2026_11.feature` and the capital call features still green.
- [ ] `rubocop` and `brakeman` clean on touched files.
- [ ] `docs/security/owasp_top10_review_2026_11.md` row C1 updated with the new batch; a row added for EV1.
- [ ] `docs/user_guides` checked for the capital call fees section; add one line that formula fees are changed by CapHive support only.

## Report back with

- Files changed, per finding.
- Every other writer of `CallFee#notes` you found (EV1 step 4).
- Words you added, words you dropped because a real formula uses them, and the number of texts checked.
- The scope names in the EV3 allow-list and where each came from.
- The test run's result, and that the `FORMULA_SANDBOX` rollout is still open for the user.
