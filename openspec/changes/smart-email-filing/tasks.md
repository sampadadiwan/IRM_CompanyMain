# Tasks

> **Phase gate:** UI review with help text, N+1 check, then a green run. Code comments carry the H/E/X IDs.

## 1. Receive, match, Needs Filing

- [x] 1.1 Migration and schema files (LLD Schema Detail); verify the diff only adds the listed lines
- [x] 1.2 `EmailFiling`, `InboundEmail`, `InboundEmailRoute`, `FirmFilingName`; verify with X1–X5
- [x] 1.3 `FirmEmailMatch` and `InboundEmailReceive`; remove the two model callbacks; verify with H1–E9
- [x] 1.4 Policies: `IncomingEmailPolicy`, `file_mail?` on KYC, commitment and fund; verify with X6–X8
- [x] 1.5 `IncomingEmailMove`, email folders without inherited access; verify with H6, E11
- [x] 1.6 Firm address on Edit Entity, Needs Filing page, file/move popup, sidebar link, with tooltips and help text
- [x] 1.7 Update `incoming_email.feature`, `sendgrid_inbound.feature` and the commitment scenario to the approved rules
- [x] 1.8 Write `features/integrations/email_filing/receiving` and `needs_filing.feature` (H1–H6, E1–E14, X1–X8), each scenario with its `# ID — path` comment
- [x] 1.9 UI review against design.md *Screen standards* and *Help on every screen* (tooltips, help text, empty states)
- [x] 1.10 N+1 check of the feature under `PROSOPITE=1`
- [x] 1.11 Run the phase's features green before the next phase

## 2. Confirmations

- [x] 2.1 `IncomingEmailMailer` and views; verify with H7, H8
- [x] 2.2 `IncomingEmailConfirmationJob`; verify with E15–E17
- [x] 2.8 Write `features/integrations/email_filing/confirmations.feature` (H7, H8, E15–E17), each scenario with its `# ID — path` comment
- [x] 2.9 UI review against design.md *Screen standards* and *Help on every screen* (tooltips, help text, empty states)
- [x] 2.10 N+1 check of the feature under `PROSOPITE=1`
- [x] 2.11 Run the phase's features green before the next phase

## 3. Record addresses

- [x] 3.1 `RecordEmailAddress` and its routing; verify with E18–E21
- [x] 3.2 "Email to this record" in the breadcrumb "+" menu (and the phone "…" menu) on four record pages, opening the popup, with tooltips and help text; verify with H9, X9
- [x] 3.3 Emails tab on KYC, commitment and fund; verify with H9, E22
- [x] 3.8 Write `features/integrations/email_filing/record_addresses.feature` (H9, E18–E22, E27, X9), each scenario with its `# ID — path` comment
- [x] 3.9 UI review against design.md *Screen standards* and *Help on every screen* (tooltips, help text, empty states)
- [x] 3.10 N+1 check of the feature under `PROSOPITE=1`
- [x] 3.11 Run the phase's features green before the next phase

## 4. Save replies

- [x] 4.1 `save_replies` on the model, policy, form and review step, with help text; verify with E24
- [x] 4.2 The single `ApplicationMailer` addition; verify with H10, H11, E23, E25, E26
- [x] 4.8 Write `features/integrations/email_filing/save_replies.feature` (H10, H11, E23–E26), each scenario with its `# ID — path` comment
- [x] 4.9 UI review against design.md *Screen standards* and *Help on every screen* (tooltips, help text, empty states)
- [x] 4.10 N+1 check of the feature under `PROSOPITE=1`
- [x] 4.11 Run the phase's features green before the next phase

## 5. User guides

- [x] 5.1 `docs/user_guides/email_filing_user_guide.md` with FAQs, every label checked in the code
- [x] 5.2 Map it in `USER_GUIDE_MAPPING`; verify the page's guide icon opens it
- [x] 5.3 Update the Gmail, Outlook, custom notification, entity, KYC, commitment and stakeholder guides
- [x] 5.4 Run `UserGuideLint` on every changed guide; verify it prints only question counts
- [x] 5.5 Update `docs/modules/notifications/sendgrid_inbound_parse.md`

## 6. Whole-change checks

- [x] 6.1 Coverage: 56 IDs in business-rules.md equal the ID comments in features/
- [x] 6.2 Security checklist: 24 rows checked; Brakeman and bundler-audit clean for the change
- [x] 6.3 Write `post_deploy_steps/smart-email-filing.md`; run `bin/rails post_deploy:lint` and its feature
- [ ] 6.4 (QA, not the apply agent) Run qa-checklist.md on staging and record the sign-off
