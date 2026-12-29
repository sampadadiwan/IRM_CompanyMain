# Notices not sent — call notice, payment confirmation, distribution notice

Use this guide for "why didn't X get the notice / the email", "the notice did not go out", "a notice bounced".

| Notice | Belongs to | Goes out when |
|---|---|---|
| Call Notice | one investor's remittance in one call | someone sends it, on the call (everyone) or on the remittance (one investor) |
| Payment Confirmation | one investor's remittance in one call | the paid remittance is verified; there is no send button |
| Distribution Notice | one investor's payment in one distribution | the payment is completed |

## Step 1 — find the one record

- Call Notice or Payment Confirmation: `list_capital_calls` for the call, then `list_capital_remittances` with
  query `capital_call_id_eq` and `investor_name_cont`.
- Distribution Notice: `list_capital_distributions`, then `list_capital_distribution_payments` with
  `investor_name_cont`; keep the row whose capital_distribution_id matches.
- If the page the user asked from is that record, start from it.
- More than one row for the investor (two folios): give the answer for each folio, or ask which one if there are many.
- "Who didn't get it?" about a whole call: `list_capital_remittances` with `capital_call_id_eq` and
  `notification_sent_eq` false. List those investors, then explain two or three of them with step 2.

## Step 2 — ask why

Call `explain_notice_status` with the record. Read the result in this order:

1. **not_sent_because** is there → it has not gone out. Give every reason listed. "Nothing is blocking it" means
   nobody has sent it yet.
2. **marked_sent_but_nobody_notified** is true → it is marked sent, but no one was emailed. Either the team marked
   it by hand (Bulk Actions on the remittances), or it was sent when no contact was subscribed.
   `list_record_history` on the record shows who changed it and when.
   When it says "too old to tell", CapHive no longer keeps notices from that time: say so, and never that nobody was
   told. When **sandbox** is there, say that emails go to the firm's own test address, not to the investor.
3. **recipients** → for each person: was the email sent, skipped (and why) or bounced?
   - Bounced, Permanent: the address is wrong or closed. Transient: the mail server refused it for now.
     `list_email_bounces` gives the server's reason.
   - Sent and not bounced: CapHive sent it. Say to whom and when, and suggest checking the spam folder and that
     this is the right contact.
4. **would_be_blocked_now** → mention it only if the user wants to send the notice again.

## Step 3 — what to do

| Reason | Next step |
|---|---|
| The call or distribution is not approved | Approve it, then send |
| It is set up to not send notifications | Edit the call or distribution and switch notices on |
| Skip Doc Gen is Yes on the commitment | Edit the commitment if this investor should get notices |
| The generated notice is pending approval | Approve the notice document, then send |
| No contact is subscribed | Give a Stakeholder User of the investor access, and the notification topic for calls or distributions. A CC address on the commitment does not count |
| The attachments are too large | Reduce or remove the large file, then send |
| The remittance is not verified | Verify it; the confirmation goes out then |
| The payment is not completed | Mark the payment completed; the notice goes out then |
| Nothing is blocking it | Open the remittance › Send Call Notification |
| Bounced or lost | Correct the contact's email first, then open the remittance › Send Call Reminder |

For any other menu path, use `search_user_guides` and give only what it returns.

## How to answer

- Lead with the reason, in one sentence that names the investor and the call or distribution.
- Then what to do, with the record as a link.
- Do not list reasons that the lookup did not return.
