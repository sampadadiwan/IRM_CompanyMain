# Advisor LP Onboarding — Tasks

> Design: [design.md](design.md) · Proposal: [proposal.md](proposal.md) · Spec: [specs/](specs/)
> Every code comment names the H/E/X id it implements; every scenario in
> `features/funds/commitments/advisor_onboarding.feature` carries its ids in its name.

## Phase 1 — The permission and the one rule
- [x] 1.1 Append `onboard` to `AccessRight.permissions` (last, so existing bits keep their meaning) — D1
- [x] 1.2 `OnboardingAuthority` (`funds_for`, `allowed?`, `staff_of?`, `advisor?`): live read, grant made by the fund's own company, no snapshots — D5
- [x] 1.3 Onboard is not offered on the generic Access forms (`_permission_toggles`)

## Phase 2 — Giving and removing Onboard
- [x] 2.1 `OnboardingPartnersController` + view + route + fund Actions-menu link — D2
- [x] 2.2 Only an active advisor outside the fund's company; one message for "no user" and "not an advisor"
- [x] 2.3 Removal takes the bit off; an empty row is deleted

## Phase 3 — The advisor's entry
- [x] 3.1 `OnboardLpsController`, `OnboardLpPolicy` (+ Scope), view, route
- [x] 3.2 Sidebar item, cache key includes visibility, locale strings (en, ja)

## Phase 4 — The wizard
- [x] 4.1 `InvestorOnboardingPolicy`; controller authorizes the form object; helper endpoints use the fund company; no Tax ID / advisor lookups for advisors — D4
- [x] 4.2 `InvestorOnboarding`: `delegated_fund`, `delegated?`, entity from the fund, authority + commitment-required validation, default advisor, own firm accepted — D4, D7, D8
- [x] 4.3 View: fund fixed, commitment locked on, advisor step pre-filled with a warning; JS sends the fund id to the live checks

## Phase 5 — The engine and the sheet
- [x] 5.1 `InvestorOnboard` delegated mode (authority re-checked, staff policies replaced only for records in the fund's company, no document generation) — D6
- [x] 5.2 `ImportUploadPolicy`: onboarding type only, owner a fund the user holds Onboard on — D9
- [x] 5.3 Sheet bound to its fund (`bind_to_upload_fund`), Fund column optional, other fund refused, blank advisor means the uploader — D10
- [x] 5.4 Upload-page note ("this sheet is for X; Fund column optional")

## Phase 6 — Tests (Cucumber, real screens in Playwright)
- [x] 6.1 `features/funds/commitments/advisor_onboarding.feature`: H1 H2 H3 H4 H5 E2 E3 E4 E5 E13 X3 X5 X8
- [x] 6.2 Security scenarios (in the same feature): X1 non-editor gives Onboard, X1b email that is not an advisor, X2 another company's fund, X4 forged company id
- [x] 6.3 E8 colleague, E9 no advisor, E11 duplicate name, E12 query budget
- [ ] 6.4 Phase gate: UI review against the mock, `PROSOPITE=1` N+1 check on the new pages, green run

## Phase 7 — Wrap-up
- [x] 7.1 `lld.md` and `qa-checklist.md`
- [x] 7.2 Security-event catalogue entries (`onboard_granted`, `onboard_removed`, `onboard_refused`) — design security item 20
- [x] 7.3 `post_deploy_steps/advisor-lp-onboarding.md`
- [x] 7.4 Brakeman clean; no gem changes so bundler-audit has nothing new
