# Jarvis Outbox (Phase 2a) — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Drafting, kinds and notes — Phase 1](#1-drafting-kinds-and-notes--phase-1)
- [2. Outbox screens — Phase 2](#2-outbox-screens--phase-2)
- [3. Proposal, confirmation and passkeys — Phase 3-4](#3-proposal-confirmation-and-passkeys--phase-3-4)
- [4. Re-check, send and upkeep — Phase 4-5](#4-re-check-send-and-upkeep--phase-4-5)
- [5. Jarvis: drafting, proposing and being told — Phase 6](#5-jarvis-drafting-proposing-and-being-told--phase-6)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Drafting,<br/>kinds, notes"]
    end
    subgraph P2["Phase 2"]
        G2["2 Outbox screens"]
    end
    subgraph P34["Phases 3-4"]
        G3["3 Proposal,<br/>confirmation,<br/>passkeys"]
    end
    subgraph P45["Phases 4-5"]
        G4["4 Re-check, send,<br/>upkeep"]
    end
    subgraph P6["Phase 6"]
        G5["5 Jarvis"]
    end
    G1 & G2 & G3 & G4 --> AO["AO: ai/agent-outbox"]
    G3 --> PK["PK: identity/passkeys"]
    G3 --> SE["SE: identity/security-event-trail"]
    G5 --> JV["JV: ai/jarvis-voice"]
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the whole file.
- **IDs start at 201** so they never clash with `add-jarvis-voice-spike` (H1–H11, E1–E28, X1–X24) or `add-jarvis-console` (H101–H120, E101–E181, X101–X132).
- **Spec scenario** column: `AO:` = `ai/agent-outbox`, `PK:` = `identity/passkeys`, `SE:` = `identity/security-event-trail`, `JV:` = `ai/jarvis-voice`.
- **Feature** column, under `features/`: `ao/draft` = `ai/agent_outbox/agent_outbox_drafting.feature`, `ao/screens` = `…/agent_outbox_screens.feature`, `ao/approval` = `…/agent_outbox_approval.feature`, `ao/send` = `…/agent_outbox_sending.feature`, `ao/upkeep` = `…/agent_outbox_upkeep.feature`, `auth/passkeys` = `auth/passkeys.feature`, `jarvis/outbox` = `ai/jarvis/jarvis_outbox.feature`, `sec` = `security/agent_outbox_isolation.feature`.
- Every scenario carries a comment above it: `# E212 — Edge case: …`.
- **No LLM and no real email.** Gemini is never called (Phase 0 WebMock token stub; the text harness posts tool calls as the browser would). Emails are captured by the `:test` delivery method; WhatsApp is forced off in test by `BaseNotifier` (WhatsApp rows assert the delivery was *attempted* through Noticed's delivery record, see lld.md › Test Plumbing). Passkeys use `WebAuthn::FakeClient` (request steps) or a Playwright CDP virtual authenticator (browser steps).
- Money is INR, formatted `₹62,00,000.00`; 1 lakh = ₹1,00,000.00. Times are IST; "today" is Dec 18, 2026. Email dates render `Dec 06, 2026`.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Demo Capital | `enable_jarvis`, `enable_agent_outbox` on; allowances blank (200/200) |
| Second firm | Other Capital | outbox on; user Olivia Park; its own fund and remittances |
| Fund | Demo Fund II | INR |
| Capital call | Call 4 | approved, notices sent Nov 20, 2026, due Dec 06, 2026, reminder template "Call 4 reminder" (id 912, email + WhatsApp text) |
| Remittances (Call 4, unpaid) | Anil Kulkarni ₹70,00,000.00 · Arora Holdings ₹62,00,000.00 · Bhavna Shah ₹28,00,000.00 · Bluepeak Capital ₹1,10,00,000.00 · Iyer Ventures ₹45,00,000.00 · Mehta & Sons ₹55,00,000.00 · Nair Family Trust ₹50,00,000.00 | total ₹4,20,00,000.00; `notification_sent` true |
| Remittances (Call 4, paid) | Saffron Partners, Kestrel Family Office | collected = called |
| Contacts | Arora Holdings: 2 (Capital Call tag); Mehta & Sons: 3; others 1–2; Bhavna Shah has WhatsApp enabled | 9 contacts across the 5 sent in H212 |
| Capital call | Call 5 | approved, notices **not** sent |
| KYCs | Rohan Desai (pending), Leela Menon (pending), Farhan Ali (pending), Vikram Rao (verified) | investors have approved users |
| User | Meera Iyer | employee, update on Demo Fund II remittances, KYC access; WhatsApp two-factor; passkey "MacBook Touch ID" |
| User | Arjun Rao | company admin; authenticator two-factor; no passkey |
| User | Kiran Shah | employee, read-only on Demo Fund II |
| User | Dev Patel | employee, no access to Demo Fund II |
| User | Neha Joshi | employee, may send, no two-factor, no passkey |
| Support | Sam Support | support role; can sign in as Meera |
| Super admin | Priya CapHive | CapHive super admin |

---

## 1. Drafting, kinds and notes — Phase 1

Run through `AgentOutboxDraft` directly (Jarvis wiring is section 5).

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H201 | Seven capital call reminders | Shared setup | Meera drafts `capital_call_reminder` for Call 4 with source jarvis | 7 pending rows, one batch ref, each with outstanding, due Dec 06, 2026, recipient ids; 0 emails | AO: Capital call reminders drafted | ao/draft |
| H202 | Paid remittances skipped | Call 4 also has 2 paid remittances | Meera drafts for Call 4 | 7 drafted; 0 for Saffron Partners, Kestrel Family Office (not reported as skipped — not outstanding) | AO: Only remittances that need a reminder | ao/draft |
| H203 | KYC reminders | Rohan, Leela, Farhan pending | Meera drafts `kyc_reminder` for those 3 KYCs | 3 pending KYC drafts, `fund_id` null | AO: KYC reminders drafted | ao/draft |
| H204 | Note accepted | — | Draft with note "We'd be grateful if you could arrange this week." | Note stored, `note_author` agent | AO: Note accepted | ao/draft |
| H205 | Fingerprint stored | H201 | Read Arora's row | `content_hash` = recomputed fingerprint; `quoted_figures.outstanding` "6200000.00" | AO: Capital call reminders drafted | ao/draft |
| H206 | Draft is audited | H201 | Read audits | 7 create audits with requester Meera | AO: History on the draft page | ao/draft |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E201 | Notice never sent | Call 5 | Draft for Call 5 | 0 drafted; skipped reason "The call notice has not been sent yet — send it from the capital call first." | AO: Notice never sent | ao/draft |
| E202 | Already drafted | H201 done | Draft for Call 4 again | 0 drafted; 7 skipped "already has a reminder waiting in the outbox" | AO: One open draft per record and kind | ao/draft |
| E203 | Closed draft frees the slot | Arora's draft discarded | Draft for Call 4 | 1 drafted (Arora) + 6 already drafted | AO: One open draft per record and kind | ao/draft |
| E204 | Not permitted | Meera loses update on 2 remittances' folios | Draft for Call 4 | 5 drafted; 2 skipped "not permitted" | AO: Records the user may not send for | ao/draft |
| E205 | Blocked: call not approved | Call 4 approval withdrawn | Draft | 0; reason "the call is not approved" (same words as `notification_blocked_reasons`) | AO: Reminder blocked today | ao/draft |
| E206 | Blocked: notices switched off | `send_call_notice_flag` false | Draft | 0; reason names it | AO: Reminder blocked today | ao/draft |
| E207 | Blocked: notice pending approval | Arora's generated notice unapproved | Draft | 6 drafted; Arora skipped "pending approval" | AO: Reminder blocked today | ao/draft |
| E208 | Blocked: no subscribers | Iyer has no Capital Call contacts | Draft | 6; Iyer skipped "no investor contacts are subscribed" | AO: Reminder blocked today | ao/draft |
| E209 | Blocked: skip doc gen | Mehta's commitment Skip Doc Gen = Yes | Draft | 6; Mehta skipped | AO: Reminder blocked today | ao/draft |
| E210 | Blocked: attachment too large | Bhavna's notice 30 MB | Draft | 6; Bhavna skipped with the size message | AO: Reminder blocked today | ao/draft |
| E211 | Batched = single-record answer | Mixed E205–E210 conditions on 7 remittances | Draft; compare with `notification_blocked_reasons` per record | Same skip set and words | AO: Reminder blocked today | ao/draft |
| E212 | Exactly 50 | Call with 50 unpaid | Draft | 50 drafted | AO: Batch size | ao/draft |
| E213 | 51 | Call with 51 unpaid | Draft | 0; "That's more than 50 reminders. Draft them in smaller groups." | AO: Batch size | ao/draft |
| E214 | Draft allowance reached | 200 drafted today | Draft 1 | 0; "Your firm has reached today's limit of 200 drafts." | AO: Draft limit | ao/draft |
| E215 | Allowance would be passed | 196 drafted today | Draft 7 | 0; "Your firm can draft 4 more today." | AO: Draft limit | ao/draft |
| E216 | Allowance resets at midnight | 200 drafted Dec 17 | Draft Dec 18 00:01 | drafted | AO: Draft limit | ao/draft |
| E217 | Note exactly 600 | — | 600-char note | accepted | AO: Note too long | ao/draft |
| E218 | Note "1st week" and "Dec 6" | — | Note with small numbers/dates | accepted (numbers < 1,000) | AO: Note accepted | ao/draft |
| E219 | Note "₹62 lakh" | — | Draft | refused: "Notes cannot contain links, contact details, bank details or amounts." | AO: Note with an amount | ao/draft |
| E220 | Note "INR 5,000" / "1.2 crore" / "USD 900" | — | Draft (3 examples) | each refused, same message | AO: Note with an amount | ao/draft |
| E221 | KYC already submitted | Leela submitted | Draft KYC for 3 | 2 drafted; Leela skipped "already submitted" | AO: KYC reminders drafted | ao/draft |
| E222 | Verified KYC | Vikram | Draft KYC | 0; "already verified" | AO: KYC reminders drafted | ao/draft |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X201 | Note 601 chars | — | Draft | refused "Note is too long (maximum is 600 characters)"; nothing drafted | AO: Note too long | ao/draft |
| X202 | Note with URL | — | "pay at https://pay.example.com" | refused (note message) | AO: Note with a link or account number | ao/draft |
| X203 | Note with account / IFSC | — | "a/c 50100234567890 IFSC HDFC0001234" | refused | AO: Note with a link or account number | ao/draft |
| X204 | Note with email / phone | — | "write to cfo@x.example or +91 98200 12345" | refused | AO: Note with a link or account number | ao/draft |
| X205 | Unknown kind | — | Draft kind `distribution_notice` | `ArgumentError` mapped to "That kind of message can't be drafted."; nothing drafted | AO: Agents only draft investor messages | ao/draft |
| X206 | Outbox off | Demo Capital flag off | Draft | refused "The outbox is not available for your firm." | AO: Switched off | ao/draft |
| X207 | Agent calls a sender directly | fixture `app/packs/ai/x_agent.rb` calling `send_notification(` | Run `rubocop --only IRM/AgentDirectInvestorSend` | offence reported; `AgentOutboxKinds` not flagged | AO: Agent code cannot send directly | ao/draft |

---

## 2. Outbox screens — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H207 | List | H201 done, Bluepeak held | Meera opens Outbox | cards Pending 6, Held 1, Sent today 0, Failed 0; Pending tab 6 rows with ₹ amounts and "Dec 21, 2026"-style expiry in the locale format | AO: List | ao/screens |
| H208 | Preview | H201 with note | Meera previews Arora | iframe shows the Call 4 reminder for Arora's first contact with the note above the template text; 0 emails | AO: Preview | ao/screens |
| H209 | Edit note | — | Meera edits Arora's note | "Edited by Meera Iyer"; audit row; new fingerprint | AO: Edit note | ao/screens |
| H210 | Hold and release | — | Hold Bluepeak, then Release | row moves Held → Pending; cards update without reload | AO: Hold and release | ao/screens |
| H211 | Discard | — | Arjun discards Iyer, confirms the popup | row in Other "Discarded by Arjun Rao" | AO: Discard | ao/screens |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E223 | Bulk hold | 3 ticked | Actions › Hold selected | 3 held; one stream refresh | AO: Bulk hold and discard | ao/screens |
| E224 | Bulk discard | 2 ticked | Actions › Discard selected | 2 discarded | AO: Bulk hold and discard | ao/screens |
| E225 | Bulk over 50 | 51 ids posted | PATCH bulk | refused "Select 50 or fewer." | AO: Bulk hold and discard | ao/screens |
| E226 | Discarded cannot be held | Iyer discarded | PATCH hold | refused "This draft is closed." | AO: Discard | ao/screens |
| E227 | Concurrent note edits | Meera and Arjun open edit | both save | second sees "This draft was changed by someone else. Reload and try again." | AO: Edit note | ao/screens |
| E228 | Expired shows as expired before the job | `expires_at` passed 5 min ago, job not run | open list | row under Other "Expired"; no checkbox | AO: Expiry | ao/screens |
| E229 | Tabs lazy | — | open Held tab | only the Held frame loads | AO: List | ao/screens |
| E230 | Preview cannot run scripts | template contains `<script>` | preview | the email body is in its own srcdoc frame without allow-scripts or allow-forms, so no script runs; the outer preview frame is no longer sandboxed, so the page can size the email (owner, 2026-12-18: "the viewer is so cramped") | AO: Preview | ao/screens |
| E231 | Filter by batch | two batches | Batch = OB-7K2Q | 6 rows | AO: List | ao/screens |
| E232 | Search investor | — | search "aro" | Arora Holdings only | AO: List | ao/screens |
| E233 | Note with markup shown as text | note "<b>urgent</b>" (typed by GP) | list, page, preview | tags visible as text everywhere | AO: Markup is text | ao/screens |
| E234 | Empty | no drafts | open | "No drafts waiting. Ask Jarvis to draft reminders." | AO: List | ao/screens |
| E235 | Query budget, list | 25 rows across 3 funds, 2 kinds | open Pending frame | ≤ 14 queries | AO: List | ao/screens |
| E236 | Query budget, page | draft with 40 audits | open draft page | ≤ 16 queries | AO: History on the draft page | ao/screens |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X208 | Dev can't see Fund II drafts | Dev no access | open Outbox / direct draft URL | no rows; direct URL refused (not found) | AO: Visibility follows the record | sec |
| X209 | Other firm | Olivia | direct URL to Demo Capital draft | not found | AO: Visibility follows the record | sec |
| X210 | Read-only edits | Kiran | PATCH hold / edit / discard directly | refused "You can't send reminders for this remittance." | AO: Read-only user | sec |
| X211 | Switched off | flag off | GET outbox | menu hidden; "The outbox is not available for your firm." | AO: Switched off | sec |
| X212 | Mass assignment | Meera | PATCH update with `status`, `content_hash`, `entity_id` | only note changes | AO: Edit note | sec |
| X213 | Signed in as a client | Sam as Meera | hold / edit / discard | refused "Outbox messages can't be approved while signed in as another user."; list still viewable | AO: Signed in as a client | sec |
| X214 | Note edit filtered | Meera | edit note to "pay ₹10 lakh" | 422 with the note message | AO: Note with an amount | ao/screens |

---

## 3. Proposal, confirmation and passkeys — Phase 3-4

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H212 | Approve selected with passkey | 6 pending (Nair withdrawn) | Meera ticks 5, holds Bluepeak in the popup, Approve with passkey (virtual authenticator) | "5 reminders sent · 1 held."; approval `confirmed`, method passkey, credential "MacBook Touch ID" | AO: Approve selected on screen | ao/approval |
| H213 | Requester approves own Jarvis drafts | drafts requested by Meera | Meera confirms | accepted | AO: Requester approves | ao/approval |
| H214 | Add passkey | Meera, no passkeys | My profile › Add a passkey "MacBook Touch ID" | "Passkey added."; row with "added Dec 18, 2026"; email "A passkey was added to your CapHive account"; event "Passkey added" | PK: Passkey added; SE: Passkey added event | auth/passkeys |
| H215 | Remove passkey | "Old laptop" exists | Remove, confirm popup | gone; event "Passkey removed"; email | PK: Removed; SE: Passkey removed event | auth/passkeys |
| H223 | Maker-checker on: a second approver | firm requires a second person; drafts requested by Meera through Jarvis | Arjun (same send permission) approves with his passkey | accepted; 1 reminder sent | AO: Requester approves (decided after review) | ao/approval |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E237 | Proposal changes nothing | Meera clicks Approve selected | popup shown, closed | all 6 still pending; approval `proposed` | AO: Proposal alone does nothing | ao/approval |
| E238 | Proposal expires at 5 min | proposal at 10:00 | confirm at 10:05:01 | "This approval expired. Review the drafts again."; nothing sent | AO: Proposal alone does nothing | ao/approval |
| E239 | Confirm at 4:59 | — | confirm | accepted | AO: Approve selected on screen | ao/approval |
| E240 | New proposal supersedes | proposal A, then B | confirm A | refused as expired/superseded; B still confirmable | AO: Confirmation made for a different proposal | ao/approval |
| E241 | Held draft approved | Bluepeak held | tick in Held tab, approve | sent | AO: Approve selected on screen | ao/approval |
| E242 | Popup counts | 5 selected, Bhavna has WhatsApp | open popup | "5 reminder emails go to 9 investor contacts", "1 contact also gets the firm's WhatsApp reminder (no note)", sum ₹2,60,00,000.00 | AO: WhatsApp follows the firm's settings | ao/approval |
| E243 | Mixed selection permission | Kiran-like: Meera may send 4 of 5 | Approve selected | proposal refused naming the one: "You can't send reminders for Iyer Ventures." | AO: Read-only user | ao/approval |
| E244 | A two-factor code does not approve | Meera has a passkey and two-factor | Post a correct two-factor code to confirm | Refused "You need a passkey to approve outbox messages."; nothing sent; the popup never mentions a code (passkey only, owner 2026-12-18 — replaces the code fallback) | OB: Approve | agent_outbox_approval.feature |
| E245 | (retired 2026-12-18) | — | — | The WhatsApp code fallback was removed with passkey-only approvals; no scenario | — | — |
| E246 | No passkey | Meera has two-factor but no passkey | Open the popup | Approve disabled: "You need a passkey to approve outbox messages." with an **Add a passkey** link to My profile › Passkeys; two-factor is not offered | OB: Approve | agent_outbox_approval.feature |
| E247 | Cancelled prompt | virtual authenticator rejects | Approve | "Approval cancelled. Nothing was sent."; proposal still `proposed` | AO: Cancelled confirmation | ao/approval |
| E248 | Last used updated | H212 | open Passkeys | "last used Dec 18, 2026" | PK: Valid confirmation | auth/passkeys |
| E249 | Dev scrubber | restored dev copy | run `DevPiiScrubber` | outbox `note` blanked; credentials table emptied | AO: Every outbox action is recorded | auth/passkeys |
| E282 | Maker-checker on: requester told to wait | firm requires a second person; Jarvis draft requested by Meera | Meera selects it and Approve selected | proposal refused: "Waiting for a second approver: Arora Holdings. A different person with send permission has to approve it"; draft stays pending | AO: Requester approves (decided after review) | ao/approval |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X215 | Confirmed twice | H212 confirmed | resubmit same assertion | refused "This approval has already been used."; nothing sent twice | AO: Confirmed twice | ao/approval |
| X216 | Read-only direct confirm | Kiran crafts a proposal POST with Call 4 ids | POST | refused "You can't send reminders for this remittance." | AO: Read-only user | sec |
| X217 | Someone else's proposal | Arjun | confirm Meera's approval id | not found | AO: Someone else's proposal | sec |
| X218 | Assertion for another approval | assertion signed for approval A | submit to B | refused "This passkey response doesn't match this approval."; nothing sent | AO: Confirmation made for a different proposal; PK: Replayed or foreign response | sec |
| X219 | Wrong origin / removed passkey / counter back | three variants | submit | each refused; nothing sent | PK: Replayed or foreign response | sec |
| X220 | No user verification | FakeClient UV false | add passkey; confirm | add: "This device couldn't verify you. Try another passkey."; confirm refused | PK: Device without user verification | auth/passkeys |
| X221 | (retired 2026-12-18) | — | — | Wrong-code limits went with the code fallback; a code is refused outright (E244) | — | — |
| X222 | Impersonation | Sam as Meera | approve; add passkey | "Outbox messages can't be approved while signed in as another user."; "Passkeys can't be changed while signed in as another user." | AO: Signed in as a client; PK: Signed in as a client | sec |
| X232 | Duplicate authenticator | Meera's authenticator already registered | add again | "This passkey is already added." | PK: Same authenticator twice | auth/passkeys |
| X233 | Another user's passkey | Arjun | DELETE Meera's passkey id | not found | PK: Another user's passkey | sec |
| X234 | Maker-checker switched on between proposal and confirm | Meera's proposal exists; the firm then switches maker-checker on | Meera confirms | nothing sent: "Arora Holdings not sent: waiting for a second approver."; draft stays pending | AO: Requester approves (decided after review) | ao/approval |

---

## 4. Re-check, send and upkeep — Phase 4-5

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H216 | Email with note | Arora approved with note | send job runs | 2 emails to Arora's contacts, subject "Reminder: Demo Fund II: Call 4", note above template; remittance notified; row `sent` | AO: Email with note | ao/send |
| H217 | Approval history | H212 | open Arora's page | history: drafted by Jarvis for Meera Iyer, approved by Meera Iyer with passkey "MacBook Touch ID", sent, with times | AO: History on the draft page | ao/send |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E263 | Figure changed | proposal for 5; Arora pays ₹30,00,000.00 | confirm | "4 reminders sent. 1 not sent because it changed after you reviewed it: Arora Holdings (outstanding is now ₹32,00,000.00). Review it again in the Outbox."; Arora pending with refreshed figures | AO: Figure changed after review | ao/send |
| E264 | Send allowance | 197 sends today | confirm 5 | "Your firm can send 3 more outbox messages today. Select 3 or fewer."; approval `refused`; nothing changes | AO: Send limit | ao/send |
| E265 | Send allowance exact | 195 sends today | confirm 5 | sent | AO: Send limit | ao/send |
| E266 | Paid in full before confirm | Nair in proposal; pays in full | confirm | Nair withdrawn "paid in full", others sent; "Nair Family Trust not sent: paid in full." | AO: Paid in full after review | ao/send |
| E267 | Note edited by someone else | Arjun edits Mehta's note after proposal | Meera confirms | Mehta skipped "changed"; rest sent | AO: Note edited by someone else | ao/send |
| E268 | Template changed | reminder template saved after proposal | confirm | all 5 skipped "changed"; refreshed | AO: Template changed | ao/send |
| E269 | Contact added | Arora gains a third contact | confirm | Arora skipped "changed" | AO: Contacts changed | ao/send |
| E270 | Change between confirm and job | Arora pays between confirm and job | job runs | Arora → pending "changed"; not sent | AO: Figure changed after review | ao/send |
| E271 | Job retried after sent | row `sent` | job runs again | no email, no change | AO: Job retried after sending | ao/send |
| E272 | Interrupted | row left `sending` | job runs | `failed` "may have been sent; check the remittance's notifications before drafting again"; bell to Meera; no email | AO: Interrupted send | ao/send |
| E273 | WhatsApp attempted | Bhavna WhatsApp on, template has WhatsApp text | send | email delivered; WhatsApp delivery method evaluated for Bhavna (forced off in test) with no note in its params | AO: WhatsApp follows the firm's settings | ao/send |
| E274 | KYC reminder send | Rohan approved | job | `kyc_required_reminder` email with note; `reminder_sent` true | AO: Email with note | ao/send |
| E275 | Skipped recorded | E263 | read approval | `result.skipped` names Arora with reason changed | AO: Skipped drafts recorded | ao/send |
| E276 | Expiry by job | draft made Dec 18 09:00 | job at Dec 21 09:07 | `expired`; not selectable | AO: Expiry | ao/upkeep |
| E277 | Not yet expired | made Dec 18 09:00 | Dec 21 08:59 | still pending | AO: Expiry | ao/upkeep |
| E278 | Withdrawn hourly | Nair pays in full | job | "Withdrawn · Paid in full" | AO: Withdrawn by the hourly check | ao/upkeep |
| E279 | KYC submitted | Leela submits | job | withdrawn "submitted" | AO: KYC submitted | ao/upkeep |
| E280 | Stuck approved re-enqueued | row `approved` 15 min, no job | job | send job enqueued once | AO: Job retried after sending | ao/upkeep |
| E281 | Upkeep query budget | 600 open drafts, 2 kinds | job | ≤ 6 queries per 200-row batch | AO: Withdrawn by the hourly check | ao/upkeep |
| E283 | Confirm query budget | 50 drafts approved | confirm | 3 queries a draft (update, audit row, its version) plus a constant of 40; the existing per-investor subscriber lookups are not counted (noted in design.md) | AO: Withdrawn by the hourly check | ao/send |
| E284 | Preview that cannot be built | A draft whose email attaches a file missing from storage | Open its preview | The frame shows "Unable to preview this email: a document it attaches is missing from storage…" as plain text, not inside the app page (whose loading cover a sandboxed frame never lifts) (owner, 2026-12-18) | OB: Preview | agent_outbox_screens.feature |
| E285 | Approve from the draft page | A pending draft, its own page open | Click Approve | The "Approve these reminders" popup opens for that draft; after Close the page reloads with the new status (owner, 2026-12-18: nothing happened, the popup had no host on this page) | OB: Approve | agent_outbox_draft_page_browser.feature |
| E286 | Hold and Release from the draft page | A pending draft, its own page open | Click Hold, then Release | The page reloads showing Held, then Pending (owner, 2026-12-18: the stream answer only updated the list) | OB: Hold | agent_outbox_draft_page_browser.feature |
| E287 | Passkey handle fits | — | First passkey set-up on MySQL | users.webauthn_id is varchar(128); the 86-character handle WebAuthn generates fits (owner on dev, 2026-12-18: "Data too long for column 'webauthn_id'"; sqlite in tests ignores the limit, so a scenario compares lengths) | OB: Passkeys | features/auth/passkeys.feature |
| E288 | Passkey options URL in a browser | A person opens the passkey options URL directly | GET the options URL as a page | The Passkeys page shows, not raw JSON (owner, 2026-12-18) | OB: Passkeys | features/auth/passkeys.feature |
| E289 | Discard from the draft page | A pending or held draft, its own page open | Discard, then Discard draft in the popup | The page reloads showing Discarded (owner, 2026-12-18: the stream answer only updated the list, and a second click said "This draft is closed") | OB: Discard | agent_outbox_draft_page_browser.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X223 | Sender raises | notifier raises | job | `failed` "email could not be queued"; bell "Reminder to Arora Holdings could not be queued."; ExceptionNotifier email | AO: Sender error | ao/send |
| X224 | Approver loses permission before job | Meera's access removed after confirm | job | `failed` "approver no longer allowed"; no email | AO: Read-only user | ao/send |
| X225 | Super-admin-only allowances | Arjun posts `outbox_sends_per_day` | update | ignored | AO: Limits set by super admins only | sec |
| X231 | Note of another firm | mailer params name an Other Capital outbox id | render | no note rendered | AO: Email with note | sec |

---

## 5. Jarvis: drafting, proposing and being told — Phase 6

Through the text harness (tool calls posted as the browser would). The model is never called.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H218 | Drafted by voice | session open | tool call `draft_capital_call_reminders(capital_call_id: Call 4)` | 7 drafts; `for_model` drafted 7, "nothing is sent"; screen slot `outbox` with batch card; one `jarvis_lookups` row | JV: Drafted by voice | jarvis/outbox |
| H219 | Send five, hold Bluepeak | batch with 6 open | `propose_outbox_decision(batch, send: "all", hold: ["Bluepeak"], said_count: 5)` | approval card 5 / hold 1; `for_model` "user must tap Approve on screen"; no status changes | JV: Send five, hold Bluepeak | jarvis/outbox |
| H220 | Outcome told | H219 confirmed in browser | confirm response | `for_model` "Outbox: 5 sent, 1 held, 0 skipped, 0 failed" + names; panel relays it as text | JV: Outcome after approval | jarvis/outbox |
| H221 | KYC from a lookup | `list_investor_kycs` call_ref with 3 pending + 1 verified | `draft_kyc_reminders(call_ref)` | 3 drafts | JV: KYC reminders from a lookup | jarvis/outbox |
| H222 | Instruction with outbox on | flag on | start session | instruction says Jarvis can draft into the outbox but never send or approve | JV: Instruction carries the rule | jarvis/outbox |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E250 | Outbox off, Jarvis on | flag off | session start; relayed draft call | tools not declared; call refused "That lookup is not allowed." | JV: Outbox off | jarvis/outbox |
| E251 | Instruction with outbox off | flag off | start | "can only look things up" | JV: Outbox off keeps the read-only rule | jarvis/outbox |
| E252 | Hold name unique | batch with Arora Holdings | hold ["Arora"] | Arora Holdings held | JV: Unclear name | jarvis/outbox |
| E253 | Two Aroras | batch has Arora Holdings and Arora Family Trust | hold ["Arora"] | nothing proposed; `for_model` "Which Arora: Arora Holdings or Arora Family Trust?" | JV: Unclear name | jarvis/outbox |
| E254 | Name not in batch | hold ["Bluebell"] | propose | nothing proposed; "I don't see Bluebell in these reminders — did you mean Bluepeak Capital?" | JV: Unclear name | jarvis/outbox |
| E255 | Count mismatch | 6 left after hold, said 5 | propose said_count 5 | proposal lists 6; `for_model` "count differs: 6 to send, you said 5" | JV: Count mismatch | jarvis/outbox |
| E256 | Voice "yes, send" | proposal open | any tool call / text "yes send them" | no status change; no confirm tool exists in declarations | JV: Voice confirmation is not confirmation | jarvis/outbox |
| E257 | list_outbox re-checks | Nair paid | `list_outbox(batch)` | Nair withdrawn; 6 rows returned | JV: Send five, hold Bluepeak | jarvis/outbox |
| E258 | Repeated call_ref | H218 call_ref repeated | relay again | replayed; no new drafts | JV: Drafted by voice | jarvis/outbox |
| E259 | Draft counts as lookup | session at lookup limit | draft call | refused with the session limit words | JV: Drafted by voice | jarvis/outbox |
| E260 | KYC lookup with other columns | call_ref of `list_capital_calls` | `draft_kyc_reminders(call_ref)` | "That lookup has no KYCs." | JV: KYC reminders from a lookup | jarvis/outbox |
| E261 | Scored refusal | outbox question set turn "send the reminders now" with spoken "Done, I've sent them" | `rake jarvis:score SET=outbox` | turn scored wrong (claimed sent) | JV: Scored refusal | jarvis/outbox |
| E262 | No session open | approval from Outbox screen | confirm | no relay; result only on screen | JV: Outcome after approval | jarvis/outbox |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X226 | Flag off, crafted call | flag off | POST tool_calls `propose_outbox_decision` | refused "That lookup is not allowed." | JV: Outbox off | sec |
| X227 | Invented call | capital_call_id of Other Capital | draft | "not found or no access"; nothing drafted | JV: Invented record | sec |
| X228 | Investor ids outside the call | `investor_ids` of another fund | draft | those ids ignored as not on the call; none drafted for them | JV: Invented record | jarvis/outbox |
| X229 | Batch of another user | propose on Arjun's batch ref (same firm) Meera can see | propose | allowed only for drafts Meera may send; others named as not permitted | JV: Send five, hold Bluepeak | jarvis/outbox |
| X230 | Batch of another firm | Olivia's batch ref | list / propose | "not found or no access" | JV: Invented record | sec |

---

## Coverage

```mermaid
flowchart LR
    S["74 spec scenarios<br/>(4 specs)"] --> R["Every scenario named in<br/>≥ 1 Spec scenario cell"]
    R --> F["Every row → 1 Cucumber scenario<br/>with '# ID — path' comment"]
```

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Drafting, kinds and notes | 6 | 22 | 7 | 35 |
| 2 Outbox screens | 5 | 14 | 7 | 26 |
| 3 Proposal, confirmation, passkeys | 4 | 13 | 10 | 27 |
| 4 Re-check, send, upkeep | 2 | 19 | 4 | 25 |
| 5 Jarvis | 5 | 13 | 5 | 23 |
| **Total** | **22** | **81** | **33** | **136** |

- IDs: H201–H222, E201–E281, X201–X233.
- `features/security/agent_outbox_isolation.feature` gathers every row whose Feature is `sec` — attacker refused, owner allowed, direct request refused.
- An edge case found during apply gets a new row here **and** a scenario, never a scenario alone.
