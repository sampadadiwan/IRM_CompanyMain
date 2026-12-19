# Agent Outbox User Guide

The Outbox holds investor reminders that an AI agent drafted for you. Nothing in it is sent until a person approves it, and approving needs a passkey (fingerprint, face or device PIN), so a reminder never goes out on a mistake or a misheard instruction.

> **Where to find it:** Company menu (house icon, top right) → **Outbox** ("Reminders drafted by AI, waiting for you"). Passkeys are under **My profile** → **Passkeys**. The Outbox is shown only to GP staff (company admins and employees) of firms where CapHive support has switched on the Agent outbox. Approving needs the same permission as the **Send Reminder** button on the record.

## Contents

- [What it is](#what-it-is)
- [Example: Call 4 reminders](#example-call-4-reminders)
- [Drafting with Jarvis](#drafting-with-jarvis)
- [The Outbox screen](#the-outbox-screen)
- [Approving](#approving)
- [Bulk Actions](#bulk-actions)
- [Frequently Asked Questions](#frequently-asked-questions)
- [Related Guides](#related-guides)

## What it is

A **draft** is one reminder for one record: a capital call reminder for one investor's remittance, or a KYC reminder for one investor's KYC. The AI chooses *which* records need chasing and may add a short note (up to 600 characters). It never writes the email and never picks the addresses: the email is the same reminder the **Send Reminder** button sends, to the same contacts, so templates, WhatsApp and push behave exactly as they do today.

Drafts expire after 72 hours. You can ask Jarvis, the voice assistant, to make drafts for you (see [Drafting with Jarvis](#drafting-with-jarvis)); they appear on the Outbox screen for you to review exactly like any other draft.

## Example: Call 4 reminders

Meera Iyer is a GP at Demo Capital. Call 4 of Demo Fund II was due on Dec 06, 2026 and seven investors still owe ₹4,20,00,000.00 in total. An AI agent drafts seven reminders in one batch (for example `OB-7K2Q`). They appear on the **Pending** tab; no email has gone out.

Overnight Nair Family Office pays in full. The next time the Outbox is read, or at the hourly upkeep, its draft moves to **Other** as withdrawn ("paid in full"), so only six remain.

Meera opens Bluepeak Capital's draft, reads the real email in the preview, and chooses **Hold** because they promised to pay today. She ticks the other five and clicks **Approve selected**. A pop-up lists what happens immediately: five reminder emails go to nine contacts, Bluepeak stays held, and figures are re-checked just before sending. She clicks **Approve with passkey**, touches the fingerprint reader, and sees "5 reminders sent · 1 held."

Two hours later Bluepeak pays part. Meera ticks it and approves. Because the outstanding amount is now different from what she reviewed, nothing is sent: the draft goes back to **Pending** with today's figures and the pop-up says it was not sent because it changed after she reviewed it. She reads it again, approves again, and it is sent.

## Drafting with Jarvis

Jarvis can draft reminders, show you what is waiting, and line up an approval for you to tap. It can never send, approve or confirm anything: the only thing that sends is your passkey on the pop-up.

Example, on Call 4. Meera Iyer says to Jarvis: "Remind the investors who haven't paid Call 4." Jarvis drafts seven reminders and answers "I drafted seven reminders; they wait for your approval." A card in the Jarvis panel shows the batch (for example `OB-7K2Q`) with a link to the Outbox. Nothing has been emailed. Later Meera says: "Send all of them but hold Bluepeak." Jarvis does not send; it puts an **Approve** card on the panel saying six reminders will go and Bluepeak is held. Meera taps **Approve** on the card, the same pop-up as on the Outbox screen opens, and she confirms with her passkey. Jarvis is then told the outcome, and says that six reminders were "approved and queued" (they are called sent only once the Outbox shows **Sent**).

What Jarvis can do:

- **Draft capital call reminders** for the unpaid remittances of one call (up to 50), or for chosen investors on it. Investors who have paid, calls whose notice was never sent and anyone you may not send for are skipped, and Jarvis says why.
- **Draft KYC reminders** from a list of KYCs it has just looked up, for those not yet submitted or verified.
- **List what is in the Outbox** for a batch. It re-checks the drafts first, so one that was paid since is shown as withdrawn.
- **Propose a decision** for a batch ("send all but Bluepeak"). It matches names you said against the batch; if a name matches two investors or none, nothing is proposed and Jarvis asks you which one. If the count you said ("send five") differs from what the batch holds, the card shows the real count.

It does this only when your firm has the Outbox switched on. On a page for one call, fund or investor, Jarvis drafts only for that page's records.

## The Outbox screen

Four cards at the top count **Pending**, **Held**, **Sent today** and **Failed**; they always equal the lists below. Tabs: **Pending**, **Held**, **Sent** (approved, sending, sent, failed) and **Other** (discarded, withdrawn, expired). A **Filter** button narrows by fund, kind, batch, who requested it and investor name.

Each row has **Preview** (opens the draft page with the exact email, not sent) and a menu (the three dots) with **Edit note**, **Hold** or **Release**, and **Discard**. The draft page shows the figures, who it goes to, the note, who requested it, and a history.

## Approving

Tick drafts and click **Approve selected**, or click **Approve** on a draft's page. The pop-up changes nothing by itself. It is valid for 5 minutes. Confirm with **Approve with passkey**. A two-factor code is not accepted: approving takes a passkey. Just before sending, CapHive re-checks every draft; anything that changed is not sent.

## Bulk Actions

On the Outbox screen the buttons act on the rows you ticked (up to 50).

| Action (exact label) | What it does | Shown when |
|---|---|---|
| **Approve selected** | Opens the approval pop-up for the ticked drafts; nothing is sent until you confirm | Always in the header; you can only tick drafts you may send |
| **Actions → Hold selected** | Moves the ticked drafts to **Held** | Always in the header |
| **Actions → Discard selected** | Closes the ticked drafts (they cannot be reopened) | Always in the header |

## Frequently Asked Questions

### Navigation and getting there

**Where do I find the Outbox?**
Open the Company menu (house icon, top right) and choose **Outbox**. It opens on the **Pending** tab.

**Why don't I see Outbox in the Company menu?**
It is shown only to company admins and employees of firms where CapHive support has switched on the Agent outbox. Investors and relationship managers never see it. Ask your administrator to request it from CapHive support.

**Where do I add a passkey?**
Open **My profile** and click **Passkeys**, type a name such as "MacBook Touch ID", and click **Add a passkey**. Your device then asks for your fingerprint, face or PIN.

**Where are the bulk actions for the Outbox?**
The header of the Outbox screen has **Approve selected** and an **Actions** menu with **Hold selected** and **Discard selected**. Tick the rows first; the buttons act on the ticked rows.

**Why can't I tick some Outbox rows for bulk actions?**
Rows only have a checkbox when the draft is still open (Pending or Held) and you have permission to send that reminder. Closed drafts and drafts for funds or investors you cannot send for have none.

### Creating, updating and managing drafts

**How do drafts get into the Outbox?**
An AI agent drafts them on behalf of a user, for example "reminders for everyone late on Call 4". Each draft is one existing reminder for one record. You make them by asking Jarvis (for example "remind the investors who haven't paid Call 4"); the Outbox screen itself has no button to create a draft.

**How do I get Jarvis to draft reminders?**
Start Jarvis and ask, for example "remind the investors who haven't paid Call 4" or "chase the pending KYCs". Jarvis drafts them into the Outbox and shows a batch card with a link. You can add a short note by saying it ("tell them we'd be grateful this week"); the note cannot hold links, contact details, bank details or amounts.

**Why can't Jarvis just send the reminders when I tell it to?**
A misheard name or number would email the wrong investor and an email cannot be recalled. Jarvis only drafts and proposes; it has no tool that sends, approves or confirms, and "yes, send them" said aloud changes nothing. The send happens only when you tap **Approve** on its card and confirm with your passkey.

**What happens when I tell Jarvis "send all but Bluepeak"?**
Jarvis matches "Bluepeak" to one draft in the batch and shows an **Approve** card listing what will be sent and what is held; no status changes yet. If "Bluepeak" fits two investors, or none in the batch, Jarvis asks instead of guessing. Tapping **Approve** opens the usual approval pop-up for you to confirm.

**Why does Jarvis say "approved and queued" and not "sent"?**
Confirming hands each reminder to the sender, which then re-checks it and queues the email a few seconds later. Jarvis says "sent" only after the Outbox lists the draft as **Sent**; if a draft was skipped at the last check it tells you which.

**Why does Jarvis say it cannot draft or does not see the Outbox tools?**
The Outbox is switched off for your firm (ask CapHive support to switch on the Agent outbox), or you are not a company admin or employee who may send that reminder. On a call page Jarvis drafts only for that call.

**What happens if I approve from the Outbox screen while Jarvis is closed?**
Nothing different: the pop-up works the same and the result is shown on screen. Jarvis is told the outcome only when its panel is open, and nobody is notified by voice.

**How do I check what the investor will receive?**
Click **Preview** on the row, or open the draft. The page shows the real email rendered exactly as it will be sent and the contacts it goes to. Previewing sends nothing.

**How do I edit a draft's note?**
Open the three-dots menu on the row, choose **Edit note**, change the text and save. The note is plain text of up to 600 characters and appears above the reminder text. Saving a note makes the draft's fingerprint again, so what you approve is what you saw.

**How do I hold a draft, and how do I release it?**
Choose **Hold** from the row menu to move it to the **Held** tab, where it stays until you **Release** it (back to **Pending**) or approve it. Holding does not stop the 72-hour expiry.

**How do I discard a draft?**
Choose **Discard** from the row menu or the **Actions** menu on the draft page and confirm. A discarded draft moves to **Other** and cannot be reopened; drafting it again needs a new draft.

**How do I approve several reminders at once?**
Tick the rows on the **Pending** or **Held** tab and click **Approve selected** (up to 50). Check the pop-up, then confirm with your passkey. Each draft is then re-checked on its own.

### Why use the Outbox

**Why does the Outbox exist, and why not just let the AI send reminders?**
An AI can pick the wrong investor or mishear a name, and a reminder email cannot be recalled. The AI only chooses who needs chasing; a person approves, and CapHive sends with the reminder code it already uses. No email text and no address comes from the AI.

**Why do I have to use a passkey to approve?**
It proves that you, and not a script or a misheard voice command, decided to send these exact drafts. The confirmation is tied to the list and the figures you reviewed, so it cannot be reused for anything else.

**Why do drafts show fingerprints and "changed after you reviewed it"?**
Each draft remembers the amounts, contacts, template and note you saw. If any of them differs when you approve, the reminder is not sent, because you did not review those facts. It returns to **Pending** with today's figures.

### What happens when I …

**What happens when I click Approve selected?**
A pop-up opens listing what will happen: how many emails go to how many contacts, any held drafts, and any drafts left out because they no longer apply. Nothing is sent or changed until you confirm. The pop-up is valid for 5 minutes.

**What happens when I confirm with my passkey?**
CapHive re-checks each draft. Unchanged ones are approved and queued; the email goes to the investor's contacts like the **Send Reminder** button, with WhatsApp where your firm has it set up. Changed ones go back to **Pending**, paid ones are withdrawn, and held or discarded ones are moved as you asked. You see a summary such as "5 reminders sent · 1 held."

**What happens to drafts I did not approve?**
They stay in **Pending** or **Held** until they expire 72 hours after being drafted. Expired drafts move to **Other** and are never sent; they must be drafted again for current figures.

**What happens when an investor pays before I approve?**
The draft is withdrawn and moved to **Other** with the reason, for example "paid in full". This happens when you open the proposal, when you approve it and at the hourly upkeep. A part payment instead makes the draft "changed", so you review the new amount first.

**What happens if the email cannot be queued?**
The draft shows **Failed** and you get a bell notification naming the investor. If a send was interrupted and CapHive cannot tell whether the email left, it shows Failed with "may have been sent": check the record's notifications before drafting again. CapHive never sends a second time on its own.

**What happens when my firm needs a second person to approve?**
If your firm has "Require a second person to approve capital calls and distributions" ticked, a draft an AI agent made at your request must be approved by a different person with the same send permission. You see "Waiting for a second approver" and the draft is not sent. If the setting is off, you can approve your own request.

**What happens when I add or remove a passkey?**
The change takes effect immediately and CapHive emails you ("A passkey called … was added/removed"), so a passkey you did not add stands out. Removing one does not affect your two-factor code. You can keep up to 10 passkeys.

### Troubleshooting and edge cases

**Why is Approve with passkey missing or disabled?**
The pop-up says "You need a passkey to approve outbox messages." and links to **Add a passkey** (My profile › Passkeys). Adding one takes about 30 seconds with your fingerprint, face or device PIN; then click **Approve** again. Add a passkey on a second device too, so you can still approve if you lose one.

**Why can't I approve with my two-factor code?**
A code from WhatsApp, SMS or an authenticator app can be read out to a caller or captured by a fake sign-in page; a passkey only works on CapHive's own site and on a device you hold. Sending to investors cannot be undone, so CapHive asks for the stronger proof, and having two-factor switched on does not change that. Two-factor still protects your sign-in.

**Why does it say "This approval expired" or "already been used"?**
An approval is valid for 5 minutes and once. Close the pop-up, tick the drafts again and approve again. Nothing was sent by the expired one.

**Why do I get "Your firm has reached today's limit"?**
Each firm has a daily limit on drafts made and on sends approved (200 each by default, counted from midnight). Approving fewer drafts, or waiting until tomorrow, works. Only CapHive support can raise the limit.

**Why can I see a draft but not approve it?**
You can see a draft whenever you can see its record, but changing or approving needs permission to send that reminder, and approving is blocked while you are signed in as another user through CapHive support. The draft page says which applies.

**Why is a reminder missing for an investor who owes money?**
A draft is made only when the reminder is currently allowed: for capital calls, the notice has been sent, nothing blocks it and an amount is outstanding; for KYC, the investor has approved users and the KYC is not verified or submitted. Records you cannot send for are skipped, and an investor with an open draft is not drafted twice.

**What do investors see?**
Investors never see the Outbox or drafts. They receive the normal reminder email, with your note above the template text if you added one.

## Related Guides

- [Jarvis Voice](jarvis_voice_user_guide) — the voice assistant that drafts reminders into the Outbox and lines up the approval.
- [Capital Calls](capital_calls_user_guide) — the Send Reminder button the Outbox reuses.
- [Security Events](security_events_user_guide) — where code failures and sign-in security are recorded.
