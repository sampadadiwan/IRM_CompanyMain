# Tasks

> **Before 1.1:** answers to [Q1–Q6](design.md#risks-and-open-questions), approval of the [existing-code changes](design.md#changes-to-existing-code-needs-approval) and of [mocks.html](mocks.html).
> Code and scenarios carry the H/E/X IDs; steps inside methods are commented. Tests run once per phase, in background.

## 1. Bank details and company

- [ ] 1.1 Migration: `spv_bank_accounts`, `spv_wires`, `spv_settings.portfolio_company_id` (lld Schema Detail); verify only these change in the schema files
- [ ] 1.2 `SpvMoneyAccess`, `SpvBankAccount`, policy; log filter and dev scrubber (design ① ②); verify the stored number is unreadable
- [ ] 1.3 Bank & Wires tab with account cards and popups; company link and SPV details card (design ③ ⑦); verify each state against the mocks
- [ ] 1.4 `spv_bank` on call notices (design ①); verify an ordinary fund's notice is unchanged
- [ ] 1.5 Notices for bank details
- [ ] 1.6 Write phase 1 of `features/funds/spv/spv_bank_and_wires.feature` (H1–H3, H8, E1, E5, E6, E9, X1–X3, X12) and `features/security/spv_bank_and_wires.feature` (X13, X14)
- [ ] 1.7 UI review against design Screen standards
- [ ] 1.8 N+1 check with `PROSOPITE=1`
- [ ] 1.9 Both features green

## 2. Wire and purchase

- [ ] 2.1 `SpvWire`, `SpvWirePrepare`, policy, wire page, prepare / approve / cancel (design ④); verify two people are needed with the firm's setting off
- [ ] 2.2 Show bank details with its security event (design ④)
- [ ] 2.3 `SpvWireEvidence`, sent / received / sent back (design ⑤)
- [ ] 2.4 Purchase link and difference (design ⑥); verify no portfolio file changed
- [ ] 2.5 `SpvMoneySummary` cards and next step; wire notices; undo refusal
- [ ] 2.6 Extend both features (H4–H7, E2–E4, E7, E8, E10–E12, X4–X11; tab ≤ 15 queries with 50 wires)
- [ ] 2.7 UI review
- [ ] 2.8 N+1 check
- [ ] 2.9 Both features, plus the SPV conversion and call notice features this touches (grep first), green

## 3. Whole-change checks

- [ ] 3.1 Coverage: IDs in business-rules.md equal the ID comments in the features
- [ ] 3.2 Security checklist: all 24 rows as written; Brakeman and bundler-audit clean
- [ ] 3.3 User guide with FAQ: phone check, two-person approval at the bank, what "Left" means
- [ ] 3.4 Write `post_deploy_steps/us-spv-bank-and-wires.md`; run `bin/rails post_deploy:lint`
- [ ] 3.5 Give the user numbered manual test steps on localhost:3001
- [ ] 3.6 (QA) Run qa-checklist.md on staging and record sign-off
