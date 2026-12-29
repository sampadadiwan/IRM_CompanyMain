# Post-deploy steps — smart-email-filing

Emails are filed on records by themselves only where the SendGrid webhook is verified. Until then every email waits in
Needs Filing and "Email to this record" is greyed out, so the code is safe to deploy first.

## production

### check-enforcement — Switch on webhook verification (India only for now)
Follow section 1 of `docs/operations/security_review_2026_10_flags.md`, which sets `SENDGRID_INBOUND_ENFORCE=1`. The US site
waits until it has its own inbound domain (R4 there). Done when a stakeholder's **+** menu offers **Email to this record**.

### set-firm-address — Set each firm's address
A company admin opens the company's edit page and fills in **Email address for filing**. Done when the page shows the full address.

### check-one-email — Forward one email
Forward an email from a known contact to that address. Done when it is on the stakeholder's **Emails** tab and the sender gets a "Filed:" email.

### publish-guides — Refresh the guide FAQs
```
bin/rails guide_faqs:import_markdown REFRESH=1
bin/rails guide_search:reindex
```
Done when the Email Filing guide opens from the Needs Filing page.

## staging_in

### check-staging — Run the QA checklist
Set `SENDGRID_INBOUND_ENFORCE=1` and work through `openspec/changes/smart-email-filing/qa-checklist.md`.
