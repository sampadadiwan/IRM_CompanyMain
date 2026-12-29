# Advisor LP Onboarding — Low-level design

Design: [design.md](design.md). The class names below are the ones in the code; each file's comments name the H/E/X rows.

```mermaid
flowchart LR
  A[Fund admin] -->|Onboarding Partners| G[(AccessRight: user_id + onboard bit)]
  P[Advisor] --> L[OnboardLpsController] --> S[OnboardLpPolicy::Scope]
  S --> OA[OnboardingAuthority.funds_for]
  G --> OA
  P --> W[InvestorOnboardingsController new/create] --> IP[InvestorOnboardingPolicy] --> OA
  P --> U[ImportUploadPolicy] --> OA
  W --> E[InvestorOnboard engine: delegated mode] -->|re-checks| OA
  U --> I[ImportInvestorOnboarding.save_row] -->|bind_to_upload_fund, per row| OA
```

| Piece | File | Does |
|---|---|---|
| Permission bit | `core/access_rights/models/access_right.rb` | `onboard` is the 5th, last bit |
| One rule | `funds/investor_onboardings/services/onboarding_authority.rb` | `funds_for`, `allowed?`, `staff_of?`, `advisor?` — live read, grant made by the fund's own firm |
| Grant screen | `onboarding_partners_controller.rb` + view | give, list, remove; events `onboard.granted/removed` |
| Entry | `onboard_lps_controller.rb`, `onboard_lp_policy.rb` | funds per company; sidebar via `onboard_lps_menu?` |
| Wizard | `investor_onboarding.rb`, `new.html.erb`, JS | `delegated_fund`, entity from the fund, commitment required, default advisor |
| Engine | `investor_onboard.rb` | authority re-checked; policies limited to the fund firm's records; no document generation |
| Sheet | `import_investor_onboarding.rb`, `import_upload_policy.rb` | bound to the upload's fund; Fund column optional; mismatch row fails |
| Events | `security_event_catalogue.rb` | `onboard.granted`, `onboard.removed`, `onboard.refused` |

**Query budget:** Onboard LPs is one `AccessRight` query plus one `Fund` query with entity preloaded, flat in the number of funds (scenario E12).
