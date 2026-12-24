# Tasks

## 1. Reproduce

- [x] 1.1 Run the old backup script beside another run's files (X6, X7): files deleted both times (24 Dec 2026).

## 2. Fix

- [x] 2.1 Refuse the live stack in `aws:dr_drill` and `aws:setup_infra` (Fix 1)
- [x] 2.2 Lock before clean-up; restores take the lock (Fix 2)
- [x] 2.3 Keep backups off on any server marked as a drill copy (Fix 3)
- [x] 2.4 Count drill rows with a teardown cell (Fix 4)
- [x] 2.5 Add `aws:dr_drill_teardown` (Fix 5)
- [x] 2.6 Correct `dr_guide.md` §1 and §6; write the `dr-drill` skill
- [x] 2.8 Pause automatic updates on new servers during a run (Fix 6)
- [x] 2.9 Fail on old restored data; smoke tests; faster verify; power-off and sweep (Fixes 7-10)
- [x] 2.7 `features/ops/dr_drill_safety.feature` green

## 3. Regression and cleanup

- [x] 3.1 All `features/ops/dr_*.feature` green
- [x] 3.2 Rubocop clean on the changed files it covers
- [x] 3.3 `post_deploy_steps/fix-dr-drill-safety.md` written and linted
- [ ] 3.4 Staging drill: QA rows B1, H1, B2, X6, X10 (needs the owner's go-ahead)
