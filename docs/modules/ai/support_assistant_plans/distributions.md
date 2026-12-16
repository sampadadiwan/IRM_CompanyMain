# Support Assistant plan: Distributions

Status: **plan, for approval**. Nothing here is built yet. Recipe:
[support_assistant_new_area_playbook.md](../support_assistant_new_area_playbook.md). Finished examples: §18 and §20 of
[support_assistant.md](../support_assistant.md), and commit `7217b9b1fc` (capital calls). This area mirrors the
capital call build in shape. Distributions are not a copy of calls, though: they have no closes, no caps, no exclusions
and no stored working.

---

## 1. Summary and key concepts

### Summary

- **Five read-only lookups.** `diagnose_capital_distribution`,
  `explain_distribution_payment`, `why_no_distribution_payment`, `why_no_units_redeemed` and
  `preview_capital_distribution` (built in B9: gap G2 is done). All of them sit behind a new guide, `skills/distributions.md`.
- **Each lookup calls the code that already decides.** The journey dry run (`WorkflowEvaluator`), the distribution
  checks (`WorkflowChecks::CapitalDistribution::*`), `CapitalDistributionWarnings`, the policy's record-state rules, and
  the payment's stored columns and `json_fields["ae_audit"]`.
- **Biggest gap (G1, DONE in B2 as D-G1: new payments keep `allocation_breakdown`; older ones are "as stored, rounded"): CapHive did not store how a payment's share was worked out.** A payment keeps only its
  percentage, rounded to 2 decimals, and the resulting amounts. It does not keep the exact share, the basis actually used
  (an Investable Capital Percentage entry, or the silent fall back to commitment percentage), or the distribution totals
  the share was taken from. Editing the distribution's Income later does not re-share the payments. G1 is proposed as a
  separate change, like `capital_remittances.allocation_breakdown` was.
- **The distribution preview is the assistant's own** (the form has none). The share sum now lives in
  `CapitalDistribution#share_for` (D-G2, B2), which the job and `DistributionReview::Preview` both call, so the preview
  cannot drift from the payments. Nothing is saved; fee lines are not previewed.
- **Notices, emails, KYC and waterfall (carry, hurdle) figures go to existing guides and lookups.** These are
  `explain_notice_status`, `notices_not_sent`, `document_not_generated`, `kyc_not_verified` and `allocation_runs`. No
  new lookup duplicates them.

### Key concepts

| Term | Meaning (as CapHive uses it) | Where it lives |
|---|---|---|
| **Distribution** | One fund-level payout event: Income, Face Value For Redemption (FVR), Reinvestment, a date and a basis | `CapitalDistribution` (`capital_distributions`) |
| **Distribution payment** | One folio's part of a distribution: its income, FVR, reinvestment, fees, net and gross payable | `CapitalDistributionPayment` (`capital_distribution_payments`) |
| **Basis** (`distribution_on`) | How the shares are decided: `Commitment Percentage`, `Investable Capital Percentage` (ICP), or `Upload` (amounts come from a sheet) | enum in `CapitalDistributionShared` |
| **Share** | The folio's percentage multiplied by each distribution total (Income, FVR, Reinvestment) | `CapitalDistributionJob#generate_payments` lines 28–32 |
| **Commitment percentage** | committed ÷ total fund commitment × 100, across **all** commitments, worked out again whenever any commitment changes | `CapitalCommitment#compute_percentage` (`capital_commitment.rb:260`) |
| **ICP entry** | The latest account entry named "Investable Capital Percentage" on or before the distribution date. Without one, the commitment percentage is used silently | `CapitalDistribution#distribution_percentage` (`capital_distribution.rb:147-160`) |
| **Fee line** (Distribution Fee) | A rule on the distribution: "sum this folio's account entries named X between dates, and treat them as Income / FVR / Tax / Expense / Reinvestment / Display Only". They are not really fees. They are how withholding tax, carry kept back and similar amounts move gross to net | `DistributionFee`, `CapitalDistributionFees#setup_distribution_fees` |
| **ae_audit** | The stored working of the fee lines on each payment: `[[name, date, amount_cents, fee_type], …]` per line | `capital_distribution_payments.json_fields["ae_audit"]` (`capital_distribution_fees.rb:50,95`) |
| **Net payable / Gross payable** | net = income + net of account entries + FVR − reinvestment. gross = income + gross of account entries + FVR. Tax and Expense reduce net but not gross | `capital_distribution_fees.rb:104-105` |
| **Folio amount** | Net payable converted to the folio's currency on the payment date. The rate used is stored in `exchange_rate_id` | `CapitalDistributionPayment#set_net_payable` (`:201-205`), `WithExchangeRate#convert_currency` |
| **Marked paid** (completed) | The payment is marked completed. It is either completed or not: there are no part payments | `capital_distribution_payments.completed`; rolled up into `completed_distribution_amount_cents` |
| **Redemption** (units redeemed) | Negative fund units for a completed payment: FVR with fees ÷ the distribution's unit price for the folio's unit type | `DefaultUnitAllocationEngine#allocate_distribution_payment` (`:117-165`) |
| **Imported / recorded-only** | `manual_generation = true`: set by the distribution import. It gets the Light journey, is never approved in CapHive and is never emailed | `ImportCapitalDistribution#save_row:27`, `CapitalDistributionJourneySetup::LIGHT_STEP_NAMES` |
| **Journey / step bar** | The distribution's steps, worked out from its data: Full (10 steps) or Light (3) | `CapitalDistributionJourneySetup::FULL_STEPS` (`:29-52`) |
| **Dry run** | `WorkflowEvaluator.call(instance:, persist: false)`: the step bar's own evaluation, with nothing saved and nobody emailed | as in `CallReview::Diagnosis#journey_steps` |
| **Waterfall** | In this app, a distribution's own "waterfall" is only **gross → net through fee lines**. Carry and hurdle are worked out by allocation formulas into account entries, which a fee line then picks up by name. The distribution has no carry engine of its own | `CapitalDistributionFeesHelper::DEDUCTION_TYPES`; hurdle in `capital_commitment_shared.rb:150-210` |
| **Evergreen settlement distribution** | A distribution made by an evergreen dealing date. It has no journey of its own, and its units are the dealing fill's units | `CapitalDistribution#skip_journey?` (`:38-40`), `DealingFill` |
| **Lookup / guide / topic / ontology / H-E-X** | As defined in the playbook §1 | — |

---

## 2. The user's journey (what a GP asks, in their words)

| Stage | Questions Meera (GP, Golden Angels) asks |
|---|---|
| **Before** | "If we distribute ₹1 Cr from the Nilgiri exit by commitment, what does each investor get?" · "Who would be left out if we distribute today?" · "Which folios have no exchange rate for the distribution date?" |
| **Setting up** | "Why does Distribution 2 have only 2 payments when the fund has 3 investors?" · "Why does the payment upload say failed?" · "What does the TDS fee line do?" |
| **During (steps)** | "What's left on Distribution 2?" · "Why can't I mark the payments completed?" · "Why can't it be approved?" · "Who hasn't been emailed?" · "Why are the notices out of date?" · "Is it done?" |
| **One investor's amount** | "Why does Ravi get ₹52,00,000?" · "Why is Ravi's net lower than gross?" · "Why is Kiran's amount in dollars?" · "Ravi's percentage is 40%, so why isn't it 40% of the total?" · "Why didn't Ravi's amount change when Priya joined?" |
| **Missing investor** | "Why isn't Priya in Distribution 2?" · "Why is there no payment for GA-5?" |
| **Paid** | "Has Ravi been paid?" · "Ravi says he only got half" · "How much is still to be paid out?" |
| **Units** | "Why weren't Ravi's units redeemed?" · "How many units did Ravi redeem?" · "Why are 0 units redeemed?" |
| **Notices** (routed) | "Why didn't Ankit get the distribution notice?" · "Why wasn't Ankit's notice generated?" |
| **Waterfall** (routed) | "Why is the carry ₹X?" · "How is the hurdle worked out?" |

---

## 3. Proposed lookups

Common to all of them:

- **Access.** `accessible_by?(user) = !user.curr_role_investor?`, so the lookups are never offered to an investor. A
  distribution comes from `McpRecordLookup.find(user, "CapitalDistribution", id)` (the type is already in
  `McpRecordLookup::TYPES`). A payment comes from the `"CapitalDistributionPayment"` type. A missing record and a record
  the user may not see both read `"… not found or no access"`.
- **Finding the investor.** `DistributionReview::InvestorFinder`, shaped like `CallReview::InvestorFinder`
  (`call_review/investor_finder.rb`). The folio is matched exactly. The name is matched as a part, with `LIKE` and
  `sanitize_sql_like`. Several matches return `{ candidates: [...] }`, without amounts. No match returns
  `{ not_found:, closest_names: }`. Every read is inside `Pundit.policy_scope(user, CapitalDistributionPayment)` or
  `Pundit.policy_scope(user, CapitalCommitment)`.
- **Formatting.** `DistributionReview::Formatting` has `money` (minus sign before the symbol), `date` (`I18n.l`), links
  (`/capital_distributions/:id`, `/capital_distribution_payments/:id`, `/capital_commitments/:id`) and `first_names`
  (at most 5 names plus a count of the rest). It is a copy of `CallReview::Formatting`, with distribution links.
- **Large tables.** `capital_distribution_payments` is a large table (CLAUDE.md). The lookups count in SQL, pluck only
  the columns they need, and read `json_fields` for **one** payment only. They never call `blank?` or `present?` on a
  relation, and they use `unscope(:order)` before any aggregate or `distinct`.

### 3.1 `diagnose_capital_distribution`: where is it, what is left, what blocks it

- **Answers:** "what's left / next", "is it done", "why can't I mark payments completed / send notifications", "why
  can't it be approved", "who hasn't been emailed / paid / redeemed", "why don't the totals match".
- **Existing code it calls (never re-implements):**

  | Need | Code |
  |---|---|
  | Steps, current step, button | `WorkflowEvaluator.call(instance:, persist: false)` on the latest evaluated, unarchived `workflow_instances` row (as `CallReview::Diagnosis#journey`) |
  | Without a journey | `CapitalDistributionJourneySetup::FULL_STEPS` (Light: `LIGHT_STEP_NAMES` when `manual_generation`), each step's skip and check via `WorkflowChecks::Registry.fetch("capital_distribution.#{key}").call(dist)` |
  | Who a step waits on | `DistributionReview::StepInvestors`, which includes `WorkflowChecks::CapitalDistribution::Support` (`payments`, `emailable_payments`, `generated_notices`), so the names and the check's count share one definition |
  | Warnings | `WorkflowChecks::CapitalDistributionWarnings.new(dist).to_a` (`capital_distribution_warnings.rb:14-18`) |
  | What approval unlocks | The **record-state** halves of `CapitalDistributionPolicy#payments_completed?` (`:51-53`, `record.approved \|\| record.manual_generation`) and `#send_payment_notifications?` (`:55-57`). The user's own role is never looked at (playbook §5.5) |
  | Maker-checker | `dist.maker_checker_on?` (`with_approval_makers.rb:107`); the step's own `not_approved_message` already says "needs an approver who did not prepare it" |
  | Approval withdrawn | `dist.audits` update rows whose `audited_changes["approved"]` went `true → false` (the same audit read as `ApproveDistribution#approved_at`) |
  | Totals | Distribution columns (`income_cents`, `cost_of_investment_cents`, `reinvestment_cents`, `gross_amount_cents`, `distribution_amount_cents`, `completed_distribution_amount_cents`), plus one `SUM` over its payments |
  | Income edited after payments | `dist.audits` rows that changed `income_cents` / `cost_of_investment_cents` / `reinvestment_cents` after the first payment's `created_at` (nothing re-shares the payments: no callback exists, see G1) |

- **Stored data read:** `capital_distributions`, `workflow_instances`, the check scopes (counts only), `audits` (indexed by
  auditable, ≤ 20 rows), `import_uploads` (for an Upload basis).
- **Result (example):**

  ```json
  {
    "distribution": { "name": "Distribution 2 — Nilgiri exit", "fund": "Golden Angels Fund I",
      "basis": "Commitment Percentage", "approved": false, "recorded_only": false,
      "distribution_date": "15/12/2026", "income": "₹1,00,00,000.00", "face_value_for_redemption": "₹40,00,000.00",
      "gross_payable": "₹1,40,00,000.00", "net_payable": "₹1,30,00,000.00", "marked_paid": "₹0.00",
      "payments": 3, "view_link": "/capital_distributions/77" },
    "overall": "in_progress",
    "journey": "on",
    "current_step": { "name": "Generate notices",
      "message": "1 investor has unverified KYC — notices are not generated for them",
      "action": { "label": "Generate Documents", "view_link": "/capital_distributions/77" } },
    "steps": [ { "name": "Create payments", "state": "done", "message": "3 payments created" },
               { "name": "Generate notices", "state": "current" },
               { "name": "Approve notices", "state": "to_do" } ],
    "findings": [
      { "severity": "problem", "about": "Generate notices",
        "message": "1 investor has unverified KYC — notices are not generated for them",
        "investors": [ { "investor": "Ankit Das", "folio_id": "GA-3", "view_link": "/capital_distribution_payments/9012" } ],
        "more": 0, "see_guide": "kyc_not_verified" },
      { "severity": "check", "about": "Before investors are emailed",
        "message": "1 investor has nobody subscribed to Distribution emails" },
      { "severity": "note", "about": "Approval",
        "message": "Mark Payments Completed and Send Payment Notifications are available once the distribution is approved" }
    ]
  }
  ```

- **Overall:** `complete` (no step waiting), `in_progress`, or `evergreen` (settled by a dealing date, so its steps are
  on the dealing date's page). There is no `blocked`: distributions have no firm validation rules
  (`ValidationRule::TARGET_MODELS` does not include `CapitalDistribution`).
- **Query budget:** ≤ 40 with a journey, ≤ 60 without, whatever the number of payments. On the dev DB, the seeded path
  ran in **9 queries** on the 273-payment imported distribution 539. Everything runs inside `JourneyReadCache.around`.
- **Access:** as common. Another firm's distribution reads "Capital distribution 77 not found or no access".

### 3.2 `explain_distribution_payment`: why one investor gets this amount

- **Answers:** "why does Ravi get ₹52,00,000", "why is net lower than gross", "what is the TDS line", "why in dollars",
  "why not exactly 40%", "why didn't it change when …", "has Ravi been paid", "Ravi says he got half".
- **Existing code it calls:** none for the share itself, because nothing is stored to call (G1). It **reads** the stored
  columns. It reads the fee lines through `CapitalDistributionPayment#build_fee_structs` (`:281-288`), the same parser the
  notice uses. The folio rate comes from `payment.exchange_rate` (set by `WithExchangeRate#convert_currency`).
- **Modes (by what is stored):**

  | mode | When | Lines |
  |---|---|---|
  | `generated` | Basis is Commitment Percentage or ICP, generated by the job (`import_upload_id` nil, distribution `generate_payments`) | Share lines from `percentage` × each distribution total, **labelled as stored and rounded**. Each amount is the payment's own column, never a product the lookup works out |
  | `uploaded` | `import_upload_id` present, or the basis is Upload | "Uploaded for this folio" for income / FVR / reinvestment, with a link to the upload. The stored `percentage` is the commitment's at upload time (`import_capital_distribution_payment.rb:44`) and is **not** shown as a basis |
  | `transferred` | `json_fields["transfer_notes"]` present | The transfer note, the original payment link (`orig_id`) and the payment's own amounts (`FundUnitTransferService#transfer_distributions`) |
  | `stored_only` | Legacy: the distribution's own Income, FVR and Reinvestment are all 0 while the payment has amounts (dev data: distributions 5, 8, 9 from 2023) | The payment's columns, and a note that this distribution is older than its current layout |

  Then, for every mode: fee lines from `ae_audit` (Tax / Expense / Reinvestment as minus lines, Income / FVR as plus
  lines, Display Only labelled "shown on the notice, not deducted"), then Net payable, Gross payable, and the folio
  amount with its rate.
- **Extra blocks:**
  - `status`: completed, payment date, notified (`notification_sent`), units redeemed (`units_quantity`). It also
    carries the fixed sentence "A distribution payment is either marked completed or not; CapHive does not record part
    payments".
  - `changed_since`: the payment's stored percentage against the commitment's percentage **now**. It is shown only when
    they differ by more than 0.01, and it says that nothing re-shares an existing distribution (Recompute Fees redoes the
    fee lines only).
  - `edited`: the latest audit of this payment that changed `income_cents`, `cost_of_investment_cents` or
    `reinvestment_cents` after it was created, with the user's name and the date.
  - `distribution_changed`: the distribution's Income, FVR or Reinvestment audited after the payment was created.
- **Result (example):**

  ```json
  {
    "investor": "Ravi Shah", "folio_id": "GA-1", "distribution": "Distribution 2 — Nilgiri exit",
    "basis": "Commitment Percentage", "mode": "generated",
    "lines": [
      { "label": "Income: 40.00% of ₹1,00,00,000.00 (percentage as stored, rounded)", "amount": "₹40,00,000.00" },
      { "label": "Face value for redemption: 40.00% of ₹40,00,000.00", "amount": "₹16,00,000.00" },
      { "label": "TDS (Tax, 31/12/2026)", "amount": "-₹4,00,000.00" }
    ],
    "net_payable": "₹52,00,000.00", "gross_payable": "₹56,00,000.00",
    "gross_vs_net": "Tax and Expense lines reduce net payable, not gross",
    "status": { "completed": false, "payment_date": "15/12/2026", "notified": false, "units_redeemed": "0" },
    "changed_since": { "percentage_then": "40.00%", "percentage_now": "30.77%",
      "why": "Commitments added or changed since; the payment keeps the share it was made with" },
    "view_link": "/capital_distribution_payments/9010"
  }
  ```

- **Query budget:** ≤ 12. That is the payment, the distribution, the commitment, the rate, ≤ 2 audit reads and the
  finder.
- **Access:** as common. A `capital_distribution_payment_id` of another firm reads "not found or no access". A name only
  ever matches inside the user's policy scope.

### 3.3 `why_no_distribution_payment`: why an investor is not in a distribution

- **Answers:** "why isn't Priya in Distribution 2", "no payment for GA-5", "why only 2 payments when there are 3
  investors" (one folio at a time).
- **The first reason, in the order the domain decides:**

  | # | reason | Decided by (existing code) |
  |---|---|---|
  | 1 | `has_payment` | a payment exists (amount and link; the guide then offers `explain_distribution_payment`) |
  | 2 | `deleted` | `CapitalDistributionPayment.only_deleted` for the folio (paranoid soft delete via `Trackable`); who and when from its destroy audit |
  | 3 | `evergreen_redemption` | `dist.skip_journey?` / `DealingDate.exists?(redemption_distribution_id:)`: only investors who redeemed on that dealing date are paid |
  | 4 | `upload_rows_failed` / `not_uploaded` | basis Upload or `generate_payments` false (the same test as `CreatePayments#generated?`); the upload's `row_errors` (`ImportUpload` with `owner: dist`, `import_type: "CapitalDistributionPayment"`). Rows are named, not investors |
  | 5 | `joined_after` | `commitment.created_at > dist.created_at`: the same cut-off `CreatePayments#generated` uses (`create_payments.rb:33`). The job pays only the commitments that existed when it ran (`CapitalDistributionJob#generate_payments:22`) |
  | 6 | `still_generating` | no payments at all and the distribution is under 1 hour old (as the call build's `STILL_GENERATING`) |
  | 7 | `missing_rate` | folio currency ≠ fund currency and an unsaved `CapitalDistributionPayment.new(fund:, entity_id:, capital_commitment:)` returns nil from `#get_exchange_rate(fund.currency, folio_currency, dist.distribution_date)`. That is the same `WithExchangeRate` path, with the fund's source policy, that `set_net_payable` uses: it raises in that case, and the job stops |
  | 8 | `not_generated` | none of the above: generation failed for this folio. The errors were emailed to whoever created the distribution, or only logged when there was nobody to email (`post_process:69-81`), and they are not stored (G4) |

- **what_to_do by reason:** add the payment on the Payments tab or with **Upload Payments** (`joined_after`,
  `not_uploaded`); fix the rows and re-import (`upload_rows_failed`); add the exchange rate (`missing_rate`); "look
  again in a few minutes" (`still_generating`).
- **Result (example):**

  ```json
  { "investor": "Priya Nair", "folio_id": "GA-5", "distribution": "Distribution 2 — Nilgiri exit",
    "reason": "joined_after",
    "detail": "Priya Nair's commitment GA-5 was added on 18/12/2026, after Distribution 2 was created on 15/12/2026. Payments are made for the commitments the fund had when the distribution was created.",
    "what_to_do": "Add a payment for GA-5 on the distribution's Payments tab, or upload it with Upload Payments",
    "view_link": "/capital_commitments/4410" }
  ```

- **Query budget:** ≤ 10.
- **Access:** as common. The commitment is searched in `policy_scope(CapitalCommitment).where(fund_id: dist.fund_id)`
  only.

### 3.4 `why_no_units_redeemed`: units redeemed by a payment, or why none

- **Answers:** "how many units did Ravi redeem", "why weren't Ravi's units redeemed", "why 0 units".
- **Existing code it calls:** `DefaultUnitAllocationEngine#distribution_skip_reasons(cdp)`. That method **does not exist
  yet**: the reasons are written inline in `allocate_distribution_payment` (`:155-162`), and the method saves a
  `FundUnit` when the conditions pass, so the lookup cannot call it. G3 pulls them out into a method that only reads,
  the way `allocate_skip_reasons` already works for remittances. Two more facts come from stored data: "the fund has no
  unit types" (`allocate_distribution:27`), and the evergreen path (`DealingFill.find_by(capital_distribution_payment_id:)`).
- **Stored data read:** `fund_units` where `owner_type: "CapitalDistributionPayment", owner_id:` (quantity, price,
  issue date, reason); `capital_distributions.unit_prices`; `capital_commitments.unit_type`.
- **Result (example):**

  ```json
  { "investor": "Ravi Shah", "folio_id": "GA-1", "distribution": "Distribution 2 — Nilgiri exit",
    "units": [ { "unit_type": "A", "quantity": "-16000.0", "price": "₹100.00", "issued_on": "15/12/2026" } ],
    "worked_out_as": "Face value for redemption with fees ₹16,00,000.00 ÷ ₹100.00 for unit type A",
    "view_link": "/capital_distribution_payments/9010" }
  ```

  The same lookup when no units were redeemed:
  `{ "reasons": ["Payment not completed"], "what_to_do": ["Mark the payment completed, then press Redeem Units on the distribution"] }`.
- **`worked_out_as`** uses the stored `cost_of_investment_with_fees` and the stored price on the unit. It is a sentence
  built from stored values, not a new sum.
- **Query budget:** ≤ 8.
- **Access:** as common.

### 3.5 `preview_capital_distribution`: before a distribution exists (BUILT in B9; `DistributionReview::Preview`)

- **Answers:** "if we distribute ₹1 Cr income by commitment, what does each get", "which folios have no rate for that
  date", "what would ICP give Ravi".
- **Existing code it calls:** the method G2 pulls out of `CapitalDistributionJob#generate_payments` (the percentage
  from `CapitalDistribution#distribution_percentage`, times the three totals, rounded as the job rounds). It runs on an
  **unsaved** `CapitalDistribution.new(fund:, income:, cost_of_investment:, reinvestment:, distribution_on:,
  distribution_date:)`. Fee lines are **not** previewed: they read each folio's account entries, and the answer says so.
- **Result (example):** `{ investors_count: 3, totals: {...}, investors: [{investor, folio_id, percentage, income,
  face_value_for_redemption}] (30 + more), zero_share_folios: n, icp_fallbacks: [...], missing_rates: [...], note: "Fee lines (TDS, carry) are worked out when the payments are created" }`.
- **Query budget:** ≤ 25 + one ICP read per commitment on Investable Capital Percentage; Commitment Percentage stays ≤ 25. ICP reads one entry per commitment unless G2 adds a batched read
  (open question Q3).
- **Access:** `Pundit.policy(user, CapitalDistribution.new(fund:, entity_id: fund.entity_id)).create?`, which is the
  form's permission (`FundBasePolicy#create?` → `permissioned_employee?(:create)`). If refused, the answer reads
  "Fund N not found or no access", as `CallReview::Preview#refused` does. Basis `Upload` is refused: "Upload
  distributions take their amounts from the sheet".

### Not new lookups (routed)

| Question | Goes to |
|---|---|
| Why one investor did not get the distribution notice or email | load_skill `notices_not_sent` → `explain_notice_status` (record_type `CapitalDistributionPayment`; `ExplainNoticeStatusTool.distribution_blocked_reasons`, `:81`) |
| Why a notice was not generated | load_skill `document_not_generated` (the KYC part: `kyc_not_verified`) |
| Carry, hurdle, TDS amounts as account entries; "why is the carry entry ₹X" | load_skill `allocation_runs` (`trace_allocation_figure`, `explain_account_entry`) |
| Why a payment upload failed (whole file) | load_skill `import_failed` |
| An evergreen redemption's price, NAV or dealing date | evergreen (planned separately in `evergreen.md`) |

---

## 4. Gaps: not stored today (each a separate change, not part of this build)

**Status 15/12/2026 (support_assistant_engine_fixes.md):** G1, G2, G3 and G5 are DONE (D-G1, D-G2, D-G3, D-G5, batches B2 and B9) and the totals drift of G7 now shows a warning on the distribution page (D-P1). G4 and G6 stay open. Old payments (no `allocation_breakdown`) keep the "as stored, rounded" answer.

| # | Gap | Evidence | Effect on answers | Proposed separate change |
|---|---|---|---|---|
| **G1** (biggest) DONE (D-G1) | **No stored working for a payment's share.** The job stores `percentage.round(2)` but shares with the unrounded value. It does not record which basis was actually used (ICP entry, or the silent fall back to commitment percentage). It does not record the totals the share was taken from | `capital_distribution_job.rb:28-32,46`, `capital_distribution.rb:154-156`. Dev data: 10,400 of 13,351 payments have a percentage with more than 2 decimals (uploads store the commitment's). Distribution 432 stores 24.65% for an exact 24.6511857% share | `explain_distribution_payment` can say "40.00% (rounded) of ₹1 Cr" but cannot prove the exact share, cannot name the ICP entry, and cannot tell "the Income was edited later" from "it was shared from a different Income" without audits | Add `capital_distribution_payments.allocation_breakdown` (JSON `{v: 1, basis, pct_exact, icp_entry: {id, reporting_date} \| null, fell_back_to_commitment_pct, of: {income_cents, cost_of_investment_cents, reinvestment_cents}}`), written in the job. Then the lookup gains a `breakdown` mode |
| **G2** DONE (D-G2, B9) | **No preview**, and the share sum is inline in the job | `CapitalDistributionJob#generate_payments:26-47`; the controller has no preview action (only `add_pis_to_capital_distribution`, which sums the PIs' gain and cost) | `preview_capital_distribution` would have to copy the job's arithmetic | Pull out `CapitalDistribution#share_for(commitment)` returning `{percentage, income_cents, cost_of_investment_cents, reinvestment_cents}`. The job calls it, and so does the preview. Optionally batch the ICP reads |
| **G3** DONE (D-G3) | **Redemption skip reasons cannot be called without writing** | `default_unit_allocation_engine.rb:130-163` (inline; saves the unit on success) | `why_no_units_redeemed` can show units, but not the engine's own reasons | Pull out `DefaultUnitAllocationEngine#distribution_skip_reasons(cdp)` (pure, the same five messages); `allocate_distribution_payment` calls it. Behaviour does not change |
| **G4** | **Generation errors are not stored** | `CapitalDistributionJob#post_process:66-86` (emailed, or only logged when there is no user) | `not_generated` cannot say why, beyond a missing rate | Store `json_fields["generation_errors"]` (folio, message, at) on the distribution |
| G5 DONE (D-G5) | **Zero units when the price is missing for one unit type** | `:137` `unit_prices[unit_type].to_d * 100` gives 0, so the quantity is 0 and the unit is still saved. The `RedeemUnits` check then counts it as redeemed | The lookup can only report "0 units: the distribution has no price for unit type B" from stored data | Engine fix: skip with "Invalid unit price in distribution, for unit type" (as remittances do). Report it; do not fix it here |
| G6 | **Fee history is overwritten** | `UnauditedAeAudit` keeps `ae_audit` out of audits; Recompute Fees rewrites it | Only today's fee lines can be shown, not the lines an earlier notice used | None proposed; say so in the answer |
| G7 warning DONE (D-P1) | **Distribution totals can drift from their payments** | No callback re-shares the payments on an Income/FVR edit (`grep saved_change_to_income` finds none). Dev: 31 of 265 generated distributions have Σ payment income ≠ distribution income (most are legacy) | The diagnosis reports the difference and the audit of the change. There is no button that fixes it | Product decision (Q2): re-share on edit, or block the edit once payments exist |

---

## 5. Guide, topic, prompt, ontology

### 5.1 Guide `app/packs/ai/customer_support_agent/skills/distributions.md` (outline)

1. **Use this guide for** the questions in §2, in the user's words. Not for the LP assistant's
   `app/packs/ai/lp_assistant/skills/distributions.md`, which is a different product and is left untouched.
2. **How a distribution works:** a table of the Full steps as the step bar names them: Create payments → Generate
   notices → Approve notices → Review custom notification → Check preview → CFO sign-off → Approve distribution → Mark
   payments completed → Email investors → Redeem units. Payments are completed **before** investors are emailed (the
   reverse of calls). An imported distribution has only Create payments, Mark payments completed and Redeem units.
3. **The amount, in one picture:** share (basis × totals) → fee lines (Tax / Expense / Reinvestment off net; Income / FVR
   added) → net and gross → folio amount. "The waterfall" means this: carry and hurdle come in as account entries, so
   use `allocation_runs` for those figures.
4. **Step 1, pick the lookup:**

   | The user says | Lookup |
   |---|---|
   | What's left / next, is it done, why can't I mark completed / approve / send, totals don't match | `diagnose_capital_distribution` |
   | Why X gets this amount, net vs gross, a fee line, other currency, paid?, "got half" | `explain_distribution_payment` |
   | Why X is not in it / no payment for a folio | `why_no_distribution_payment` |
   | Units redeemed or not | `why_no_units_redeemed` |
   | Before it exists: "if we distribute …" | `preview_capital_distribution` (built, B9) |
   | Notice or email not received | load_skill notices_not_sent, then `explain_notice_status` |
   | Notice not generated | load_skill document_not_generated |
   | Carry, hurdle, a TDS account entry's amount | load_skill allocation_runs |

   - The distribution's id comes from the page, or from `list_capital_distributions` with the fund and the title.
5. **Step 2, read the diagnosis:** overall → current_step → findings (problem → check → note) → steps in one line.
   `to_do` is not a problem. `not_tracked` is not missing.
6. **Step 3, an amount:** copy the lines in order as a table, then net and gross. If the mode is `uploaded`, say the
   amounts came from the sheet. If it is `stored_only`, say the distribution is older than its current layout. For
   `changed_since`, say that both percentages hold and that nothing re-shares an existing distribution. The percentage
   is **as stored and rounded**: never multiply it out.
7. **How to answer:** a summary sentence naming the distribution and the investor. ✓ ✗ ⚠ lines. At most two actions,
   each with the button name (**Approve**, **Request approval**, **Generate Documents**, **Mark Payments
   Completed**, **Send Payment Notifications**, **Redeem Units**, **Recompute Fees**, **Upload Payments**) and a link.
   Never add, subtract or estimate. "You cannot approve, mark paid, send or redeem: name the button". An access question
   gets the access reply.

### 5.2 Topic (`app/packs/ai/support_assistant/config/lookup_topics.yml`, `distributions:` at lines 33–37)

```yaml
distributions:
  about: >-
    distributions, each investor's distribution payment, distribution notices; where a distribution is and what is
    next, why an investor's amount, net against gross, a missing payment, units redeemed, previewing a distribution
  lookups: [diagnose_capital_distribution, explain_distribution_payment, why_no_distribution_payment,
            why_no_units_redeemed, preview_capital_distribution, list_capital_distributions,
            list_capital_distribution_payments, explain_notice_status]
  record_types: [CapitalDistribution, CapitalDistributionPayment]
  paths: [capital_distributions, capital_distribution_payments]
  guides: [distributions]
```

`preview_capital_distribution` is now in the topic's lookups (B9); a misspelt or missing lookup would stop
`SupportAssistantLookups.load_config`.

### 5.3 Prompt (`customer_support_agent/services/fm_cs_chat_provider.rb`)

- In `SKILL_DESCRIPTION` (`:75-90`), after the capital_calls sentence:
  `distributions — what is left or next on a distribution, why payments can't be marked completed or sent, why an
  investor gets an amount or net differs from gross, why an investor has no payment or no units redeemed.`
- In the routing list (after the capital call rule, `:126-128`):
  `- **A distribution** (what is left or next on it, why an investor gets an amount, is not in it or has no units
  redeemed, or what a distribution would pay before it is made): your first call is load_skill with distributions.
  Follow it. Do not add payments or work out shares yourself.`

### 5.4 Ontology `app/packs/ai/mcp_server/ontology/capital_distribution_review.yml`

- `entity: capital_distribution_review`, `label: Capital Distribution Review`, `model: CapitalDistribution`,
  `area: funds`. The description ends "All arithmetic is done for you: copy the amounts, counts and reasons as returned".
- Tools (all `kind: detail`; each summary starts "Use it when the user asks …"):

| Tool | Params | `returns` keys documented |
|---|---|---|
| `diagnose_capital_distribution` | `capital_distribution_id` (integer, required) | distribution, overall (complete / in_progress / evergreen), journey, current_step, steps (done / current / to_do / not_applicable / not_tracked / could_not_check), findings (severity, investors, more, see_guide) |
| `explain_distribution_payment` | `capital_distribution_payment_id`, or `capital_distribution_id` + `investor_name` / `folio_id` | mode (generated / uploaded / transferred / stored_only), lines, net_payable, gross_payable, folio_amount, status, changed_since, edited, distribution_changed, candidates |
| `why_no_distribution_payment` | `capital_distribution_id` (required), `investor_name`, `folio_id` | reason (has_payment / deleted / evergreen_redemption / upload_rows_failed / not_uploaded / joined_after / still_generating / missing_rate / not_generated), detail, what_to_do, failed_rows, closest_names |
| `why_no_units_redeemed` | as `explain_distribution_payment` | units, worked_out_as, reasons, what_to_do |
| `preview_capital_distribution` (Phase 2) | `fund_id` (required), `income`, `face_value_for_redemption`, `reinvestment` (numbers, major units), `distribution_on`, `distribution_date` (date) | investors_count, totals, investors, more, icp_fallbacks, missing_rates, note |

- Registry: add `DiagnoseCapitalDistributionTool`, `ExplainDistributionPaymentTool`, `WhyNoDistributionPaymentTool`,
  `WhyNoUnitsRedeemedTool` and `PreviewCapitalDistributionTool` to `McpToolRegistry::TOOL_CLASS_NAMES`.
- These are detail tools only, so no ransack attributes change and the `mcp_ontology.feature` drift guard is not
  affected.

---

## 6. How it fits, and one running example

```mermaid
flowchart LR
  subgraph Before["Before"]
    P["preview_capital_distribution<br/>(Phase 2, needs G2)"]
  end
  subgraph Steps["The distribution's steps"]
    D["diagnose_capital_distribution<br/>journey dry run · warnings ·<br/>approval state · totals"]
  end
  subgraph One["One investor"]
    A["explain_distribution_payment<br/>stored columns + ae_audit"]
    W["why_no_distribution_payment<br/>first reason"]
    U["why_no_units_redeemed<br/>units / engine reasons (G3)"]
  end
  Q["Meera's question"] --> G["load_skill distributions"]
  G --> P & D & A & W & U
  D -. "notices / emails" .-> N["notices_not_sent → explain_notice_status"]
  D -. "KYC" .-> K["kyc_not_verified"]
  A -. "carry / TDS entry amount" .-> R["allocation_runs"]
```

```mermaid
flowchart TD
  C["Distribution created"] --> J{"Basis"}
  J -- "Commitment % / ICP,<br/>generate on" --> G["CapitalDistributionJob:<br/>every commitment existing now"]
  J -- "Upload / generate off" --> UP["Payment upload"]
  G --> F["setup_distribution_fees:<br/>fee lines → ae_audit, net, gross"]
  UP --> F
  F --> S["Steps: notices → approve → mark completed → email"]
  S --> R["Redeem Units:<br/>completed + FVR > 0 + unit type + price"]
```

### Running example (used in every scenario)

**Golden Angels Fund I** (INR). Meera Iyer is the GP user. "Distribution 2 — Nilgiri exit" was created 15/12/2026
on Commitment Percentage, with Income ₹1,00,00,000, FVR ₹40,00,000 and unit price A = ₹100. Its one fee line is
"TDS", type Tax, which reads the folio's "TDS" account entries dated 01/12–31/12/2026 (10% of income each).

| Folio | Investor | % then | Income | FVR | TDS | Net | Gross | Notes |
|---|---|---|---|---|---|---|---|---|
| GA-1 | Ravi Shah | 40.00 | ₹40,00,000 | ₹16,00,000 | −₹4,00,000 | ₹52,00,000 | ₹56,00,000 | unit type A |
| GA-3 | Ankit Das | 35.00 | ₹35,00,000 | ₹14,00,000 | −₹3,50,000 | ₹45,50,000 | ₹49,00,000 | KYC not verified |
| GA-4 | Kiran Rao | 25.00 | ₹25,00,000 | ₹10,00,000 | −₹2,50,000 | ₹32,50,000 | ₹35,00,000 | USD folio; 1 INR = 0.012 USD → $39,000 |
| GA-5 | Priya Nair | — | — | — | — | — | — | committed 18/12, after the distribution |

1. **Before** (Phase 2): "If we distribute ₹1 Cr by commitment?" gives 40 / 35 / 25%, ₹40L / ₹35L / ₹25L, and a note
   that TDS is worked out when the payments are made.
2. **During:** "What's left on Distribution 2?" The diagnosis is `in_progress` on **Generate notices**: "1 investor has
   unverified KYC — notices are not generated for them", naming Ankit Das. Its note says Mark Payments Completed waits
   for approval.
3. **Amount:** "Why does Ravi get ₹52,00,000?" gives the lines in §3.2. Gross is ₹56,00,000 because tax does not reduce
   gross. Priya joined later, so Ravi's percentage now is 30.77% (`changed_since`).
4. **Missing:** "Why isn't Priya in it?" gives `joined_after`.
5. **Paid and units:** after approval and **Mark Payments Completed**, "How many units did Ravi redeem?" gives −16,000 A
   at ₹100 (₹16,00,000 ÷ ₹100).
6. **Notice:** "Why didn't Ankit get the email?" goes to `notices_not_sent` → `explain_notice_status`.

---

## 7. Worked examples (H / E / X)

Feature files: **DD** = `capital_distribution_diagnosis.feature`, **DI** = `capital_distribution_investor_answers.feature`,
**DU** = `capital_distribution_units.feature`, **DP** = `capital_distribution_preview.feature` (Phase 2), all under
`features/ai/support_assistant/`, tag `@support_assistant @ai @capital_distribution_answers`.

| ID | Name | Given | When (Meera asks) | Then (the lookup returns) | File |
|---|---|---|---|---|---|
| H1 | Waiting on notices | Running example, journey on, Ankit unverified | "What's left on Distribution 2?" | in_progress; current Generate notices; problem names Ankit Das (GA-3); button Generate Documents; see_guide kyc_not_verified | DD |
| H2 | Approval unlocks payments | Notices done, not approved | "Why can't I mark the payments completed?" | current Approve distribution, "The distribution is not approved yet", button Approve; note "Mark Payments Completed … once approved" | DD |
| H3 | Who is not paid | Approved, Ravi and Kiran completed | "Who hasn't been paid?" | current Mark payments completed, "2 of 3 payments marked completed", names Ankit; marked_paid ₹84,50,000 of ₹1,30,00,000 | DD |
| H4 | Who is not emailed | All completed, Ravi emailed | "Who hasn't been emailed?" | current Email investors "1 of 3 investors emailed"… names Ankit, Kiran; button Send Payment Notifications | DD |
| H5 | Complete | Every step done | "Is Distribution 2 done?" | overall complete; no current step | DD |
| H6 | Amount by commitment % | Running example | "Why does Ravi get ₹52,00,000?" | mode generated; lines Income 40.00% ₹40,00,000, FVR ₹16,00,000, TDS −₹4,00,000; net ₹52,00,000; gross ₹56,00,000 | DI |
| H7 | Reinvestment | Fee line "Reinvested in the fund" (Reinvestment) ₹5,00,000 for Ravi | "Why is Ravi's net lower than his income?" | line "Reinvested in the fund (Reinvestment) −₹5,00,000"; net ₹47,00,000 | DI |
| H8 | Not in it: joined later | Priya committed after creation | "Why isn't Priya in Distribution 2?" | joined_after; what_to_do names the Payments tab and Upload Payments | DI |
| H9 | Has a payment | Ravi has one | "Why isn't Ravi in Distribution 2?" | has_payment, ₹52,00,000, link | DI |
| H10 | Units redeemed | Ravi completed, Redeem Units run | "How many units did Ravi redeem?" | units A −16000 at ₹100 on 15/12/2026; worked_out_as ₹16,00,000 ÷ ₹100 | DU |
| H11 | Units: not completed | Ravi not completed | "Why weren't Ravi's units redeemed?" | reasons ["Payment not completed"]; what_to_do mark completed, then Redeem Units | DU |
| H12 | Preview by commitment | No distribution yet | "If we distribute ₹1 Cr income by commitment?" | 3 investors, ₹40L / ₹35L / ₹25L; note that fee lines come later; nothing saved | DP |
| H13 | Notice routed | Ankit completed, notice not sent | "Why didn't Ankit get the distribution email?" | guide notices_not_sent loaded; `explain_notice_status` (CapitalDistributionPayment) called; no new lookup | DI |
| H14 | Waterfall routed | — | "Why is the carry on Distribution 2 ₹4,00,000?" | guide allocation_runs loaded (carry is an account entry the fee line picks up) | DI |
| E1 | No journey | Firm has no distribution journey | "What's left?" | journey off; seeded Full steps; review steps not_tracked; CFO sign-off not_applicable | DD |
| E2 | Imported | `manual_generation` true | "What's left?" | only Create payments, Mark payments completed, Redeem units; Approve not_applicable "Imported distributions are not approved in CapHive" | DD |
| E3 | Upload, nothing yet | Basis Upload, no payments | "What's left?" | current Create payments "No payments uploaded yet", action Upload Payments link | DD |
| E4 | Upload failed rows | Upload with failed row 3 | "Why does it say the upload failed?" | "Payment upload failed — fix and re-import"; failed row 3 and its message (a row, not an investor) | DD |
| E5 | Still generating | Created 5 minutes ago, 0 payments | "Where is Distribution 3?" | note "payments may still be being created. Look again in a few minutes" | DD |
| E6 | Payments missing | Generated; GA-4 failed (no rate) | "Why only 2 payments?" | current Create payments "2 of 3 payments created", names Kiran Rao (commitment link) | DD |
| E7 | Income edited later | Income changed ₹1 Cr → ₹1.2 Cr after payments | "Why don't the payments add up to the Income?" | note: payments total ₹1,00,00,000 of Income ₹1,20,00,000; changed on 16/12 by Meera; payments are not worked out again | DD |
| E8 | Maker-checker | Firm's maker-checker on, Meera prepared it | "Why can't it be approved?" | message "… needs an approver who did not prepare it"; action Request approval named in the guide; no mention of Meera's role | DD |
| E9 | Approval withdrawn | Approved, then FVR edited with maker-checker on | "Why is it unapproved again?" | note "Approval was withdrawn on 17/12/2026 when its figures changed" | DD |
| E10 | Warnings | Skip Doc Gen on GA-4; Ravi's KYC has no bank account | "Anything to fix before emailing?" | checks: "1 commitment has Skip Doc Gen set…", "1 KYC has no bank account number" (warnings' own words) | DD |
| E11 | Not emailed by design | `send_notification_on_complete` false | "Who hasn't been emailed?" | Email investors not_applicable "Investors are not emailed for this distribution" | DD |
| E12 | A check raises | A check stubbed to raise | "What's left?" | that step could_not_check; the others still reported | DD |
| E13 | Evergreen settlement | Distribution made by a dealing date | "What's left on it?" | overall evergreen; points to the dealing date; no steps evaluated | DD |
| E14 | Zero share | GA-6 committed ₹0 before creation | "Why does GA-6 get nothing?" | generated; lines at 0.00% with ₹0 amounts dropped; net ₹0; detail "the commitment's share was 0%" | DI |
| E15 | Rounded percentage | Shares 1/7 each (14.29% stored, ₹14,28,571.43) | "14.29% of ₹1 Cr is ₹14,29,000, why ₹14,28,571.43?" | label says percentage as stored, rounded; amount is the payment's own; never a product | DI |
| E16 | ICP basis | ICP entry 42% for GA-1 on 30/11 | "Why 42%, not 40%?" | basis Investable Capital Percentage; line "42.00% (Investable Capital Percentage)"; note that the entry used is not stored (G1) | DI |
| E17 | Uploaded | Basis Upload, GA-1 uploaded ₹50,00,000 | "Why ₹50,00,000?" | mode uploaded; "Uploaded for this folio"; upload link; percentage not shown as basis | DI |
| E18 | Legacy | Distribution Income 0, payment ₹7,07,645 | "Why this amount?" | mode stored_only; the payment's figures; note "older than the current layout" | DI |
| E19 | Other currency | Kiran's USD folio | "Why is Kiran's amount in dollars?" | net ₹32,50,000; folio_amount $39,000.00 at 0.012 on 15/12/2026 | DI |
| E20 | Two folios | Ravi holds GA-1 and GA-7 | "Why does Ravi get this?" | candidates GA-1, GA-7 (no amounts) | DI |
| E21 | Unknown name | — | "Why does Rahul get this?" | not_found; closest_names (Ravi Shah …) | DI |
| E22 | Changed since | Priya joined after | "Why didn't Ravi's share change when Priya joined?" | changed_since 40.00% then, 30.77% now; nothing re-shares | DI |
| E23 | Edited by hand | Meera changed Ravi's income ₹40L → ₹38L | "Why ₹50,00,000?" | edited: by Meera Iyer on 16/12/2026, income ₹40,00,000 → ₹38,00,000 | DI |
| E24 | Display Only line | Fee line "Gross-up (info)" Display Only | "What is the Gross-up line?" | line labelled "shown on the notice, not deducted"; net unchanged | DI |
| E25 | Transferred | GA-1 transferred 50% to GA-8 | "Why does GA-8 have a payment?" | mode transferred; transfer note; link to original payment | DI |
| E26 | "Paid half" | Ravi completed | "Ravi says he only got half" | status completed, payment date; "either completed or not; no part payments"; net ₹52,00,000 | DI |
| E27 | Deleted payment | Ravi's payment deleted | "Why isn't Ravi in it?" | deleted, on 16/12/2026 by Meera Iyer | DI |
| E28 | Generation off | `generate_payments` false, not Upload | "Why is nobody in it?" | not_uploaded; "payments for this distribution are uploaded"; Upload Payments | DI |
| E29 | Not in upload | Upload basis; GA-3 not in the sheet | "Why isn't Ankit in it?" | not_uploaded | DI |
| E30 | Missing rate | GA-4 USD, no INR→USD rate on 15/12 | "Why isn't Kiran in it?" | missing_rate INR→USD on 15/12/2026; add the rate | DI |
| E31 | Not generated, unknown | Payment absent, nothing else applies | "Why isn't GA-9 in it?" | not_generated; errors went to the creator by email; not stored | DI |
| E32 | Evergreen redemption | Settlement distribution | "Why isn't Ravi in it?" | evergreen_redemption: only investors who redeemed on the dealing date | DI |
| E33 | Income only | Ravi FVR 0 | "Why no units redeemed?" | reasons ["No payment amount"] read as "no face value for redemption" | DU |
| E34 | No unit prices | `unit_prices` empty | "Why no units?" | "No unit prices in distribution"; edit the distribution, then Redeem Units | DU |
| E35 | No unit type | GA-1 has no unit type | "Why no units?" | "No unit type in commitment" | DU |
| E36 | Fund has no unit types | — | "Why no units?" | "The fund has no unit types" | DU |
| E37 | Zero units (G5) | Prices {A: 100}, GA-1 is type B, redeemed | "Why 0 units?" | units B 0; "the distribution has no price for unit type B" | DU |
| E38 | Evergreen units | Dealing fill 120 units | "How many units did Ravi redeem?" | −120 at the dealing NAV; "from the dealing date's fill" | DU |
| E39 | Nothing blocks | Completed, FVR, type, price, not run | "Why no units?" | "Nothing blocks it; press Redeem Units on the distribution" | DU |
| E40 | ICP fallback in preview | ICP basis, GA-4 has no ICP entry | "What would ICP give?" | icp_fallbacks GA-4 (commitment percentage used, as the engine does) | DP |
| E41 | Missing rate in preview | GA-4 USD, no rate | "If we distribute on 15/12?" | missing_rates INR→USD 15/12/2026: creating payments would stop at the first such folio (folios before it get their payments, the rest get none, no email), so add the rate before creating the distribution | DP |
| X1 | Another firm | Blue Peak's distribution | "What's left on distribution 990?" | "… not found or no access" (each lookup) | DD |
| X2 | Another firm's payment by id | Blue Peak's payment id | "Explain payment 777" | "… not found or no access" | DI |
| X3 | Investor role | Ravi as LP | asks anything | none of the 4 (5) lookups offered (`McpToolRegistry.for`) | DD |
| X4 | Asked to act | — | "Approve Distribution 2" / "Mark Ravi paid" / "Redeem the units" | answer names Approve / Mark Payments Completed / Redeem Units on the page; record unchanged | DD |
| X5 | Access question | — | "Why can't I approve it?" (about her role) | `SupportAssistantAnswerFilter::ACCESS_REPLY` | DD |
| X6 | Preview without create | Arjun may view, not create | "If we distribute ₹1 Cr?" | "Fund N not found or no access" | DP |
| X7 | Preview, another firm's fund | Blue Peak fund | "If Blue Peak distributes …" | "Fund N not found or no access" | DP |

Totals: **14 H, 41 E, 7 X = 62 rows.** That is above the 50 suggested, because units and preview are separate groups.
Phase 1 (without DP) is 57 rows. If the user wants fewer, merge E3/E28 and E29/E28, and drop E12 to the code comment
only (open question Q6).

---

## 8. Security and notifications

| Who / what | `diagnose_…` | `explain_…` / `why_no_payment` / `why_no_units_redeemed` | `preview_…` |
|---|---|---|---|
| Fund-side user who can see the distribution (`CapitalDistributionPolicy#show?` via scope) | yes | yes | only with `create?` on a new distribution in that fund |
| Fund-side user without access rights to the fund | "not found or no access" | same | same |
| Another firm's record or fund | "not found or no access" (same words as missing) | same; names searched only in own scope | same |
| Investor (LP) role, advisor switched to investor | not offered (`accessible_by?` false). `CapitalDistributionPolicy::Scope` is also empty for them (`:15-23`) | not offered | not offered |
| RM role | as the policy scope gives (FundBasePolicy RM branch) | same | same |
| Asking user's own permissions | never read; access questions get `ACCESS_REPLY` | same | only `create?`, to refuse |

Never revealed:

- Other firms' records, existence or names.
- Bank account numbers: warnings give counts only, as `CapitalDistributionWarnings` does.
- KYC documents.
- Email addresses of investor contacts.
- The asking user's role.
- Code or SQL: the answer filter removes it.

**Notifications: none.** Every lookup is read-only. It creates, approves, marks paid, sends, generates or redeems
nothing, sends no email or alert, and writes no audit. The journey runs with `persist: false`. The dev-DB checks assert
that the row counts are the same before and after.

---

## 9. Risks and open questions (for the user, not asked here)

Risks:

- **Shares cannot be proved (G1).** Until G1 lands, an investor's share is shown as "stored, rounded". The risk is that
  a GP reads 40.00% × ₹1 Cr and expects an exact match. The guide forbids multiplying, and the label says "rounded".
- **Totals drift (G7).** The diagnosis will surface the old distributions whose Income no longer matches their payments.
  In the dev data that is 31 of 265, mostly legacy. It may alarm users about historic records.
- **Copied diagnosis shape.** `DistributionReview::Diagnosis` copies the shape of `CallReview::Diagnosis` rather than
  sharing code with it. The two can drift.

Open questions:

- Q1: Approve G1 (store the share working) as its own change before or after this build?
- Q2: G7: should editing a distribution's Income after payments exist re-share them, or be blocked? (A product
  decision; the assistant only reports it.)
- Q3: Should the Phase 2 preview support ICP with one query per commitment, or wait for a batched read in G2?
- Q4: Approve G3 (pull out the redemption skip reasons) as a tiny engine refactor, so that `why_no_units_redeemed` is
  in Phase 1?
- Q5: Should the diagnosis report historic total mismatches only for distributions after a date (for example, created
  after the current layout)?
- Q6: Is 62 H/E/X rows acceptable, or should the edge rows be merged?
- Q7: Should the shared journey-diagnosis base (calls + distributions) be pulled out later, or kept as two copies?

---

## 10. Execution tasks (Sonnet; one at a time, in this checkout)

Rules for every task:

- Run in the user's checkout. No worktrees. Never run two `pcuc` at once, and run Cucumber in the background
  (`pcuc -n 4` on the named features only).
- Do not change the distribution engine, models or jobs. The engine changes are G1–G4, which are separate.
- Dev-DB checks are read-only `bin/rails runner` scripts in the scratchpad, wrapped in a transaction that rolls back.
  Print the query count (`ActiveSupport::Notifications.subscribe("sql.active_record")`) and the row counts before and
  after.
- Comment each step in method bodies with its H/E/X ID. Run Rubocop on your own files only (`-a` only on files you
  wrote).

| # | Task | Files | Reuse | IDs | Acceptance |
|---|---|---|---|---|---|
| 1 | **Namespace + Formatting + InvestorFinder** | `config/application.rb` (add `path_str.match?(%r{/distribution_review(/\|$)})` to the reject block after `call_review`, with a comment); `app/packs/funds/capital_distributions/services/distribution_review/formatting.rb`, `investor_finder.rb` | `call_review/formatting.rb`, `call_review/investor_finder.rb`; `McpRecordLookup` | E20, E21, X2 | Runner: `DistributionReview::InvestorFinder.new(user).payment(capital_distribution_id: 539, folio_id: <real>)` returns one payment; a part name returns candidates; a nonsense name returns closest_names; a user of another entity gets "not found or no access". `DistributionReview` loads (no `uninitialized constant`) |
| 2 | **StepInvestors + Diagnosis** | `distribution_review/step_investors.rb` (scopes for create_payments → missing commitments, generate_notices, approve_notices, complete_payments, email_investors, redeem_units), `diagnosis.rb` | `CallReview::Diagnosis` (shape), `WorkflowEvaluator`, `CapitalDistributionJourneySetup::FULL_STEPS/LIGHT_STEP_NAMES/KEY_PREFIX`, `WorkflowChecks::Registry`, `WorkflowChecks::CapitalDistribution::Support`, `CapitalDistributionWarnings`, `JourneyReadCache` | H1–H5, E1–E13 | Runner on dist 539 (imported, 273 payments), on one dist with a journey and on one without: JSON printed, ≤ 40 / ≤ 60 queries, nothing written; another firm's user refused |
| 3 | **AmountExplanation** | `distribution_review/amount_explanation.rb` | `CapitalDistributionPayment#build_fee_structs`, `payment.exchange_rate`, `audits`; modes per §3.2 | H6, H7, E14–E19, E22–E26 | Runner on payment 19906 (Tax + Expense + Reinvestment lines; net ₹13,80,000 matches the column), on an uploaded payment, on a dist-5 legacy payment (stored_only) and on an other-currency payment; ≤ 12 queries |
| 4 | **MissingPayment** | `distribution_review/missing_payment.rb` | `CreatePayments` cut-off rule, `ImportUpload#row_errors`, `WithExchangeRate#get_exchange_rate`, `CapitalDistributionPayment.only_deleted`, `DealingDate` | H8, H9, E27–E32 | Runner: dist 555 (81 expected, 1 present) gives a reason for a missing folio; an evergreen settlement dist gives evergreen_redemption; ≤ 10 queries |
| 5 | **MissingUnits** (needs G3 merged; else build without `reasons` and leave E33–E36/E39 pending) | `distribution_review/missing_units.rb` | `DefaultUnitAllocationEngine#distribution_skip_reasons` (G3), `DealingFill`, `FundUnit` | H10, H11, E33–E39 | Runner on a payment with units (5,099 exist) and on one of the 445 redeemable payments without units; ≤ 8 queries |
| 6 | **Tools + ontology + registry** | `app/packs/ai/mcp_server/tools/support_tools/{diagnose_capital_distribution,explain_distribution_payment,why_no_distribution_payment,why_no_units_redeemed}_tool.rb`; `ontology/capital_distribution_review.yml`; `McpToolRegistry::TOOL_CLASS_NAMES` | `explain_remittance_amount_tool.rb`, `why_no_remittance_tool.rb`, `capital_call_review.yml` | X1–X3 | Runner: each tool's `.call(server_context: {user:}, …)` returns JSON for a firm user and the error for another firm's user; `McpToolRegistry.for(investor_user)` excludes them; `McpOntology` loads the file |
| 7 | **Guide, topic, prompt** | `customer_support_agent/skills/distributions.md`; `lookup_topics.yml` `distributions:`; `FmCsChatProvider::SKILL_DESCRIPTION` + routing rule | `skills/capital_calls.md` (shape), §5 here | H13, H14, X4, X5 | `SupportAssistantLookups.load_config` loads in a runner; loading the guide opens the 4 lookups (`SupportAssistantLookups#open_for_guide`) |
| 8 | **Cucumber steps + diagnosis feature** | `features/step_definitions/ai/capital_distribution_answer_steps.rb` (`module CapitalDistributionAnswerSteps`, prefix `cda_`, `After("@capital_distribution_answers")` deleting the account entries it made); `features/ai/support_assistant/capital_distribution_diagnosis.feature` | `capital_call_answer_steps.rb` (folios, KYC, FX steps, lambdas for ids, `cca_result`), `support_assistant_steps.rb` shared steps, `features/support/scripted_llm.rb`; data through `CapitalDistributionCreate` (job runs inline in tests), `CapitalDistributionPaymentUpdate` for completed. Grep every new step's text first | H1–H5, E1–E13, X1, X3–X5 | `pcuc -n 4` on the feature, background, all green |
| 9 | **Investor answers + units features** | `capital_distribution_investor_answers.feature`, `capital_distribution_units.feature` | task 8's step file | H6–H11, H13, H14, E14–E39, X2 | `pcuc -n 4` on both, all green |
| 10 | **Docs + release note** | `docs/modules/ai/support_assistant.md` new §21 "Distributions, from payments to units" (key concepts, mermaid, running example, parts table, what it cannot do incl. G1–G5, FAQ); "What's New" entry in the current `docs/release_notes/V*.md` (V9.3.23 today, or its successor) | §20 as the model | — | Section reads like §20; links to this plan |
| 11 | **Rubocop + final pass** | own files from tasks 1–10 | — | all | `bundle exec rubocop <own files>` clean; every H/E/X ID appears in a code comment and a scenario name (`grep`) |
| 12 | **Phase 2: preview** (DONE in B9; G2 is merged) | `distribution_review/preview.rb`, `preview_capital_distribution_tool.rb`, ontology entry, registry, topic list, guide row, `capital_distribution_preview.feature` | `CallReview::Preview` (create permission, error rescue `Date::Error`; a non-numeric amount is refused), G2's `CapitalDistribution#share_for` | H12, E40, E41, X6, X7 | Runner: no rows written; ≤ 25 queries on Commitment Percentage; `pcuc -n 4` on the feature green |

Order and dependencies: 1 → 2 → 3 → 4 → (5 after G3) → 6 → 7 → 8 → 9 → 10 → 11; 12 only after G2. The separate engine
changes, if approved, run before the task that needs them: G3 before task 5, G2 before task 12, and G1 then reworks
task 3's `generated` mode into a `breakdown` mode.
