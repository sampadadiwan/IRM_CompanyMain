# Post-deploy steps — template-kyc-verification-toggle

None — the migration adds `documents.require_kyc_verified` with a default of true, so every existing template stays
"Generate only when KYC is verified" and generation behaves as before until someone unticks a template. No flag, rake
task or data fix. QA runs `openspec/changes/archive/2026-11-28-template-kyc-verification-toggle/qa-checklist.md` on staging as part of
the change's sign-off.
