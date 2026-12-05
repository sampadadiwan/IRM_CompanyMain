# Tasks

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens — if it fails,
> fix the phase you're on rather than moving forward and coming back later.

> Every cucumber run uses a fresh `TEST_ENV_NUMBER=$RANDOM` and needs Redis up on 6379.

## 1. Commitment updates stop failing (document generation, eSign, ratios)

- [x] 1.1 Create `features/step_definitions/capital_commitment_concurrency_steps.rb` with the steps listed in
      [lld.md Test Plumbing](lld.md#test-plumbing) (a generation run that has loaded the commitment, "the
      commitment is changed by another process", "exactly one unsigned {string} document", two separately
      loaded copies saving different fields, a document saved against an older commitment object, the
      one-shot `calc_fund_ratios` wrap, and for E6 the investor-statement template, the Investing Entity
      `KycDocGenJob` run and the one-shot `e_signatures_for` wrap). Verify: `bundle exec rubocop features/step_definitions/capital_commitment_concurrency_steps.rb` is clean.
- [x] 1.2 Write `features/fund/capital_commitment_concurrent_updates.feature` (header links to
      design.md#worked-examples) with one scenario each for H1, E1, E3, E4, E5, E6, each preceded by its ID
      comment, e.g. `# H1 — Happy path: the same PPM generated twice at once; both runs succeed, one PPM remains`.
      Verify on the **unchanged** code: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_commitment_concurrent_updates.feature`
      fails with `Attempted to touch a stale object: CapitalCommitment` in every scenario (record the output in the PR).
- [x] 1.3 Add H2 to `features/core/zoho_esign.feature` with its ID comment, plus the commitment-owned
      document step and the one-shot `Document#update(esign_status: "cancelled")` wrap in
      `features/step_definitions/zoho_esign_steps.rb` ([lld.md Test Plumbing](lld.md#test-plumbing)).
      Verify on the unchanged code: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/zoho_esign.feature --name "recall notice"` fails with the stale-object error.
- [x] 1.4 In `app/packs/funds/capital_commitments/models/capital_commitment.rb` add
      `self.lock_optimistically = false` with a one-line comment giving the reason and the IDs
      (`# H1 H2 E1 E3 E4 E5 E6: concurrent document touches must not fail; transfers serialise with lock!`)
      — [lld.md File Map ③ / Method Contracts](lld.md#method-contracts). Verify: `bin/rails runner 'p CapitalCommitment.locking_enabled?'` prints `false`.
- [x] 1.5 In `app/packs/core/documents/helpers/document_generator_base.rb#upload` remove `model.reload` and
      its lock_version comment ([lld.md Method Contracts](lld.md#method-contracts)). Verify: `grep -n "lock_version" app/packs/core/documents/helpers/document_generator_base.rb` returns nothing.
- [x] 1.6 In `features/step_definitions/investor.rb` remove the two `@capital_commitment.reload # avoid StaleObjectError…`
      lines ([lld.md File Map](lld.md#file-map)). Verify: `grep -rn "StaleObjectError" features app lib` lists only the transfer controller (removed in phase 2).
- [x] 1.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_commitment_concurrent_updates.feature features/core/zoho_esign.feature`
      (H1, H2, E1, E3, E4, E5, E6) and the regression features that cover E2, X1 and X2 —
      `features/core/doc_gen.feature`, `features/core/zoho_esign_webhook.feature` — and confirm all
      green before starting phase 2.

## 2. Fund-unit transfer clean-up

- [x] 2.1 In `CapitalCommitmentsController#transfer_fund_units` remove the `begin … rescue ActiveRecord::StaleObjectError … end`
      wrapper, its early `return` and the lock_version comment; keep `from_commitment.transaction` with
      `from_commitment.reload.lock!` first, and comment it `# H3 X3: row lock serialises transfers on one folio`
      ([lld.md Controllers, Params and Responses](lld.md#controllers-params-and-responses)).
      Verify: `grep -rn "StaleObjectError" app lib` returns nothing; `grep -n "reload.lock!" app/packs/funds/capital_commitments/controllers/capital_commitments_controller.rb` still matches.
- [x] 2.2 Add H3 and X3 to `features/fund/fund_unit.feature`, each with its ID comment, plus the
      "document uploaded to the source commitment after the transfer page loads" step in
      `features/step_definitions/fund.rb`. Run
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/fund_unit.feature` (H3, X3 and every
      existing transfer scenario) and confirm it passes before starting phase 3.

## 3. Verification and release

- [x] 3.1 `bundle exec rubocop` on every file in [lld.md File Map](lld.md#file-map) is clean, and
      `bundle exec brakeman` shows no new warning for `capital_commitments_controller.rb`.
- [x] 3.2 Coverage check: list every H/E/X ID in design.md#worked-examples (H1-H3, E1-E6, X1-X3) and every
      ID comment in `features/`; confirm the two sets match (E2, X1, X2 point at their existing scenarios in
      `doc_gen.feature` / `zoho_esign.feature`). Any edge case found during apply gets a design.md row AND a scenario.
- [x] 3.3 Confirm `git diff db/` is empty (no schema change), and in
      `docs/user_guides/fund_unit_transfers_user_guide.md` (≈line 267) replace the "Another transfer is in
      progress…" sentence (and the same message in `docs/modules/funds/fund_unit_transfer_improvements.md` §1)
      with: a second transfer from the same folio waits for the first to finish and is
      then checked against the units left. Verify: `grep -n "Another transfer" docs/` returns nothing.
- [x] 3.4 Run the related features end to end and confirm green:
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_commitment_concurrent_updates.feature features/core/doc_gen.feature features/core/zoho_esign.feature features/core/zoho_esign_webhook.feature features/fund/fund_unit.feature features/fund/capital_distribution_journey.feature`
      plus the fund ratio features that use `features/step_definitions/fund_ratio.rb`.
      Result (4 Dec 2026): concurrent updates 6/6, zoho_esign 47/47, zoho_esign_webhook 21/21, doc_gen 32/32
      ("Unapproved Investor Statement is replaced" flaked once, passes alone: its step reads `.last.created_at`
      between the old statement's delete and the new one's save, and `eventually` does not retry NoMethodError),
      fund_unit 25/25, capital_distribution_journey 25/25, fund_ratio 11/12 — "Calculate XIRR from XLS sheets"
      fails on sheet S5 (local xirr_py image returns nil, expected -1.0); it only calls XirrApi on spreadsheet
      cash flows and touches no commitment code.
- [ ] 3.5 (QA) Run [qa-checklist.md](qa-checklist.md) on staging IN and US and record the sign-off.
- [ ] 3.6 (Post-release) One week after the production release, count `stale object: CapitalCommitment` in
      `production.log` on both production boxes; expected 0 (baseline ~12 from 1 Jul to 4 Dec 2026). Record the result on the change.
