# Post-deploy steps — advisor-lp-onboarding

An advisor from another firm can be given the Onboard permission on one fund and then onboard LPs into it (wizard or sheet). Nothing is
visible until a fund gives someone Onboard, so there is nothing to switch on. Design: `openspec/changes/advisor-lp-onboarding/design.md`.

## all

### tell-fund-admins — Tell fund admins about Onboarding Partners
Customer success tells the firms that use advisors to bring LPs: on a fund, Actions › **Onboarding Partners** › add the advisor's email › **Give Onboard**. Done when the first firm has given Onboard to an advisor and the advisor sees **Onboard LPs** in their menu.

## staging_in

### advisor-lp-onboarding-qa — Run the QA checklist
Run `openspec/changes/advisor-lp-onboarding/qa-checklist.md` on the staging build and record the sign-off.
