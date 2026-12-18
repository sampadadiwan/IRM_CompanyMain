# Spec Delta

## Purpose

Holds every investor message an AI agent drafts in an outbox until a GP approves it on screen with a strong confirmation bound to the exact drafts, then sends it through the app's existing reminder emails.

## ADDED Requirements

### Requirement: Agents only draft investor messages
The system SHALL let an AI agent create investor messages only as drafts in the outbox. No agent SHALL send an investor message directly. A draft SHALL be one existing reminder kind (capital call reminder for a capital remittance, KYC reminder for an investor KYC) for one record, addressed by the system to the investor contacts the existing reminder would reach. The agent SHALL NOT choose recipients, subject or body.

#### Scenario: Capital call reminders drafted
- **WHEN** Jarvis asks to draft reminders for Call 4, whose 7 remittances have money outstanding and the user may send reminders for all of them
- **THEN** 7 pending drafts are created in one batch, each with the investor, the outstanding amount, due date and the contacts subscribed to Capital Call notices, and no email is sent

#### Scenario: Only remittances that need a reminder
- **WHEN** Call 4 has 9 remittances of which 2 are paid in full
- **THEN** only the 7 with money outstanding get drafts

#### Scenario: Notice never sent
- **WHEN** a remittance's first call notice has not been sent
- **THEN** no draft is created for it and the answer says the call notice has not been sent yet

#### Scenario: Reminder blocked today
- **WHEN** the existing Send Reminder for a remittance is blocked (call not approved, notices switched off, notice pending approval, no subscribed contacts, attachment too large)
- **THEN** no draft is created for it and the reason is named

#### Scenario: KYC reminders drafted
- **WHEN** Jarvis asks to draft KYC reminders for 3 KYCs that are neither submitted nor verified and whose investors have approved users
- **THEN** 3 KYC reminder drafts are created

#### Scenario: One open draft per record and kind
- **WHEN** a pending or held capital call reminder already exists for a remittance
- **THEN** no second draft is created and the answer names the investor

#### Scenario: Records the user may not send for
- **WHEN** the user lacks permission to send reminders for 2 of the 7 remittances
- **THEN** only 5 drafts are created and the 2 are reported as not permitted

#### Scenario: Batch size
- **WHEN** a draft request would create more than 50 drafts
- **THEN** nothing is drafted and the answer asks for a smaller group

#### Scenario: Agent code cannot send directly
- **WHEN** code under the AI packs calls an investor reminder sender directly
- **THEN** the code check fails the build

### Requirement: Notes are plain and carry no figures or contact details
The system SHALL allow an optional note of at most 600 characters on a draft, shown above the firm's template text in the email. A note SHALL be plain text and SHALL NOT contain links, email addresses, phone numbers, bank account, IFSC, IBAN or SWIFT patterns, runs of 9 or more digits, or amounts (currency symbols or codes, lakh, crore, million, billion, or numbers of 1,000 or more).

#### Scenario: Note accepted
- **WHEN** the note is "We'd be grateful if you could arrange this week."
- **THEN** it is stored and shown in the preview above the template text

#### Scenario: Note with an amount
- **WHEN** the note contains "₹62 lakh"
- **THEN** the draft is refused with "Notes cannot contain links, contact details, bank details or amounts."

#### Scenario: Note with a link or account number
- **WHEN** the note contains "https://pay.example.com" or "50100234567890"
- **THEN** the note is refused with the same message

#### Scenario: Note too long
- **WHEN** the note has 601 characters
- **THEN** it is refused with "Note is too long (maximum is 600 characters)"

#### Scenario: Markup is text
- **WHEN** the note contains "<b>urgent</b>"
- **THEN** the email and the preview show the tags as text

### Requirement: Outbox screen
The system SHALL offer an Outbox screen to GP users of a firm with the outbox switched on, listing drafts in Pending, Held, Sent and Other tabs with counts, filters by fund, kind, batch and requester, and an investor search. A user SHALL see only drafts whose record they can see. Each draft SHALL have a page with its facts, contacts, channels, note, a preview of the real email and its history.

#### Scenario: List
- **WHEN** Meera opens the Outbox with 6 pending and 1 held draft
- **THEN** the cards read Pending 6 and Held 1 and the Pending tab lists 6 rows with outstanding amounts and expiry dates

#### Scenario: Preview
- **WHEN** Meera previews Arora Holdings' draft
- **THEN** the firm's reminder email for the first contact is shown with the note above the template text and no email is sent

#### Scenario: Visibility follows the record
- **WHEN** Kiran cannot see Demo Fund II
- **THEN** none of the Call 4 drafts are listed for Kiran and a direct link to one is refused

#### Scenario: Switched off
- **WHEN** the firm does not have the outbox switched on
- **THEN** the menu item is hidden and a direct request is refused with "The outbox is not available for your firm."

### Requirement: Edit, hold, release and discard
The system SHALL let a user who may send the draft's reminder edit its note, hold it, release a held draft back to pending, and discard it. Every change SHALL be recorded with who and when. A discarded draft SHALL never be sent.

#### Scenario: Edit note
- **WHEN** Meera edits a draft's note
- **THEN** the note shows "Edited by Meera Iyer" and the change is in the draft's history

#### Scenario: Hold and release
- **WHEN** Meera holds Bluepeak's draft and later releases it
- **THEN** it moves to Held and back to Pending

#### Scenario: Discard
- **WHEN** Arjun discards a draft and confirms
- **THEN** it moves to Other as Discarded and can no longer be selected

#### Scenario: Bulk hold and discard
- **WHEN** Meera ticks 3 pending drafts and chooses Hold
- **THEN** all 3 move to Held

### Requirement: Approval is a server-held proposal confirmed by the user
The system SHALL send drafts only through an approval: a server-held proposal naming the drafts to send, hold and discard, each with the content fingerprint the user was shown, which the same user confirms within 5 minutes with a passkey or, when they have no passkey, their existing two-factor code. A proposal SHALL change nothing until confirmed. A proposal SHALL hold at most 50 drafts.

#### Scenario: Approve selected on screen
- **WHEN** Meera ticks 5 pending drafts, clicks Approve selected and confirms with her passkey
- **THEN** the 5 reminders are sent and the screen reads "5 reminders sent"

#### Scenario: Proposal alone does nothing
- **WHEN** a proposal is created and never confirmed
- **THEN** no draft changes status and nothing is sent, and after 5 minutes confirming it answers "This approval expired. Review the drafts again."

#### Scenario: Cancelled confirmation
- **WHEN** Meera cancels the passkey prompt
- **THEN** nothing is sent and the screen reads "Approval cancelled. Nothing was sent."

#### Scenario: Code fallback
- **WHEN** Meera has no passkey and two-factor by WhatsApp, and enters the code sent to her
- **THEN** the approval is confirmed

#### Scenario: Wrong codes
- **WHEN** a wrong code is entered three times for one approval
- **THEN** the approval is refused, nothing is sent, and the misses count towards the user's two-factor lock

#### Scenario: No confirmation method
- **WHEN** the user has neither a passkey nor two-factor
- **THEN** the Approve button is disabled with "Add a passkey or switch on two-factor in My profile to approve outbox messages."

#### Scenario: Someone else's proposal
- **WHEN** a user tries to confirm a proposal created by another user
- **THEN** it is refused as not found

#### Scenario: Confirmation made for a different proposal
- **WHEN** a passkey response signed for one proposal is submitted to confirm another
- **THEN** it is refused and nothing is sent

#### Scenario: Confirmed twice
- **WHEN** the same confirmation is submitted twice
- **THEN** the second is refused and nothing is sent twice

### Requirement: Who may approve
The system SHALL allow a user to approve a draft only when the user, acting as themselves, holds the same permission the record's existing Send Reminder action requires. The user who asked an agent to draft MAY approve. A support user signed in as a client SHALL NOT edit, hold, discard or approve.

#### Scenario: Read-only user
- **WHEN** Kiran, who can see Call 4 but not send reminders, opens the approval for a draft
- **THEN** Approve is disabled with "You can't send reminders for this remittance." and a direct confirm request is refused

#### Scenario: Requester approves
- **WHEN** Meera asked Jarvis to draft and approves the drafts herself
- **THEN** the approval is accepted

#### Scenario: Signed in as a client
- **WHEN** a support user signed in as Meera tries to approve
- **THEN** it is refused with "Outbox messages can't be approved while signed in as another user."

### Requirement: What was shown is what is sent
The system SHALL fingerprint each draft (kind, record, contacts and addresses, template version, quoted figures, note) and recompute it with eligibility at confirmation and just before sending. A changed draft SHALL NOT be sent and SHALL return to Pending with refreshed figures; an ineligible draft SHALL be withdrawn; the other approved drafts SHALL be sent.

#### Scenario: Figure changed after review
- **WHEN** Arora Holdings pays ₹30,00,000.00 after Meera reviewed and before she confirms
- **THEN** 4 reminders are sent and Arora's draft returns to Pending showing ₹32,00,000.00 with "changed after you reviewed it"

#### Scenario: Paid in full after review
- **WHEN** Nair Family Trust pays in full before confirmation
- **THEN** its draft is withdrawn as paid and not sent, and the rest are sent

#### Scenario: Note edited by someone else
- **WHEN** Arjun edits a draft's note after Meera's proposal was created
- **THEN** that draft is not sent by Meera's approval

#### Scenario: Template changed
- **WHEN** the firm's reminder template is saved after the proposal was created
- **THEN** the affected drafts are not sent and return to Pending

#### Scenario: Contacts changed
- **WHEN** a contact is added to the investor's Capital Call subscribers after review
- **THEN** that draft is not sent and returns to Pending

### Requirement: Sending reuses the existing reminders exactly once
The system SHALL send an approved draft by calling the existing reminder for its record, so recipients, template, attachments, WhatsApp and app push follow the firm's current reminder settings, and the note is added to the email only. Each draft SHALL be sent at most once: a send that may have happened but was not confirmed SHALL be marked failed for review and SHALL NOT be retried automatically. Failed sends SHALL alert the approver in the app.

#### Scenario: Email with note
- **WHEN** an approved capital call reminder with a note is sent
- **THEN** each subscribed contact receives the firm's reminder email with the note above the template text and the remittance is marked as notified

#### Scenario: WhatsApp follows the firm's settings
- **WHEN** the firm's reminder template has WhatsApp text and a contact has WhatsApp enabled
- **THEN** that contact also receives the firm's WhatsApp reminder, without the note

#### Scenario: Job retried after sending
- **WHEN** the send job for a sent draft runs again
- **THEN** nothing is sent again

#### Scenario: Interrupted send
- **WHEN** the send job stops after starting to send and before recording the result, and runs again
- **THEN** the draft is marked "Failed — may have been sent" and nothing is sent again

#### Scenario: Sender error
- **WHEN** queuing the reminder raises an error
- **THEN** the draft is marked failed and the approver gets a bell alert naming the investor

### Requirement: Stale drafts expire and unneeded drafts are withdrawn
The system SHALL expire pending and held drafts 72 hours after drafting, and SHALL withdraw a pending or held draft when its record no longer needs the reminder, checking at least hourly and at every confirmation. Expired and withdrawn drafts SHALL never be sent.

#### Scenario: Expiry
- **WHEN** a draft made at 09:00 on Dec 18, 2026 is undecided at 09:00 on Dec 21, 2026
- **THEN** it shows as Expired and cannot be selected

#### Scenario: Withdrawn by the hourly check
- **WHEN** Nair Family Trust pays in full and the hourly check runs
- **THEN** its draft shows "Withdrawn · Paid in full"

#### Scenario: KYC submitted
- **WHEN** an investor submits the KYC after a KYC reminder was drafted
- **THEN** the draft is withdrawn as submitted

### Requirement: Outbox is switched and limited per firm
The system SHALL keep the outbox off for every firm until a CapHive super admin switches it on. The system SHALL limit drafts and sends per firm per calendar day (defaults 200 each, settable by CapHive super admins between 1 and 1,000), counting sends at confirmation, and SHALL refuse an approval that would pass the send limit.

#### Scenario: Draft limit
- **WHEN** the firm has made 200 drafts today and Jarvis asks for one more
- **THEN** nothing is drafted and the answer reads "Your firm has reached today's limit of 200 drafts."

#### Scenario: Send limit
- **WHEN** 197 sends were approved today and a user confirms an approval of 5
- **THEN** nothing is sent and the screen reads "Your firm can send 3 more outbox messages today. Select 3 or fewer."

#### Scenario: Limits set by super admins only
- **WHEN** a company admin submits a value for the outbox limits
- **THEN** it is ignored

### Requirement: Every outbox action is recorded
The system SHALL record who drafted (agent and requesting user, with the Jarvis session and turn when drafted by voice), every note edit, hold, release and discard, every approval with its user, confirmation method, passkey used, drafts sent, held, discarded and skipped with reasons, and every send outcome. Approval records SHALL never be changed after confirmation.

#### Scenario: History on the draft page
- **WHEN** Meera opens a sent draft
- **THEN** the history shows drafted by Jarvis for Meera Iyer, approved by Meera Iyer with passkey "MacBook Touch ID", and sent, with times

#### Scenario: Skipped drafts recorded
- **WHEN** an approval skipped Arora Holdings because its figures changed
- **THEN** the approval record names Arora Holdings and the reason
