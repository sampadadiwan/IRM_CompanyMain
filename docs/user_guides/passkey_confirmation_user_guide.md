# Passkey Confirmation User Guide

When your firm switches on passkey confirmation, approving or deleting anything in CapHive needs a quick fingerprint, face or device-PIN check first, and that one check covers the next 10 minutes. It protects against someone using a browser you left signed in. If your firm has not switched it on, nothing described here happens.

> **Where to find it:** You will meet it as a "Confirm it's you" pop-up the first time you approve or delete after signing in, and as an amber **Confirmed** pill at the top right while your 10 minutes run. Add your passkey under **My profile** → **Passkeys**. The firm switch is set by CapHive support for your firm; ask support to turn it on or off. The trail is in [**Security Events**](/security_events) (company admins).

## Contents

- [What it is](#what-it-is)
- [Example: Priya approves a capital call](#example-priya-approves-a-capital-call)
- [What asks for a passkey and what never does](#what-asks-for-a-passkey-and-what-never-does)
- [Ending early, and the amber pill](#ending-early-and-the-amber-pill)
- [When you cannot confirm](#when-you-cannot-confirm)
- [What is recorded](#what-is-recorded)
- [Frequently Asked Questions](#frequently-asked-questions)
- [Related Guides](#related-guides)

## What it is

A passkey is a sign-in key stored on your device (Touch ID, Windows Hello, a phone). Without confirmation, anyone at an unattended signed-in laptop could approve a capital call or delete a document. With it on, CapHive holds every approve and delete until you prove it is you with your passkey. The proof opens a **10-minute window**: inside it, approvals and deletes only show the usual "Are you sure?" pop-up. The window is fixed. Using CapHive does not extend it, and signing out ends it on that browser.

## Example: Priya approves a capital call

1. At 10:14 Priya opens capital call "Q4 2026 Drawdown", clicks **Approve** and **Proceed** in the usual pop-up.
2. Nothing is approved yet. A pop-up titled **Confirm it's you to approve** appears, listing what will happen and "You stay confirmed for 10 minutes".
3. She clicks **Confirm with passkey** and touches the fingerprint reader. CapHive then re-sends her approval for her. The call is approved, and the top right shows **Confirmed** with the time left.
4. At 10:20 she deletes a document. Only the usual pop-up appears. No passkey is asked.
5. At 10:26 she deletes another. Her window closed at 10:24, so **Confirm it's you to delete** appears again. After one more touch, that delete goes through.

Her colleague Ravi has no passkey. His pop-up says **Add a passkey to approve**, with a button to **Add a passkey**, and nothing is changed until he has one.

## What asks for a passkey and what never does

Asks, when the firm switch is on and you have no open window:

- Every **Approve**, **Unapprove**, **Reject** and **Delete** button, and any other action whose name starts with delete, reject or purge (for example a fund's **Delete all**). Anything the page sends as a delete request is held too.
- The **Approve** and **UnApprove** buttons on a document, and ticking or unticking **Approved** on a stakeholder user. A normal edit that leaves approval as it is does not ask.
- Not yet held: answering an approval response, and closing your own account from your profile. Take care with these until they are covered.
- **Bulk Actions** whose chosen action is Approve or Delete. Other bulk actions, such as sending reminders, do not ask.

Never asks:

- Viewing any page, searching and downloading.
- Signing out.
- Your own housekeeping: favourites, notifications, saved grid layouts, read marks, your chat history, Jarvis sessions and accepting a Jarvis deep-dive offer.
- Computer-to-computer access with an API key (the API, MCP tools and Jarvis tool calls). Those have no browser and no passkey, so they are not part of this check.

## Ending early, and the amber pill

While the window is open, a **Confirmed** pill with a countdown shows at the top right. Click it and choose **End now** to close the window at once, for example before you walk away from a shared screen. The next approve or delete asks again.

## When you cannot confirm

- **No passkey yet:** the pop-up says **Add a passkey to approve** (or delete) and links to your passkeys page. Two-factor codes are not accepted for this check.
- **Signed in as another user (Login-as by CapHive support):** the pop-up says **Can't confirm while signed in as another user**. The passkey belongs to the person, not to support, so ask them to do it.
- **Cancelled or failed check:** the pop-up shows "Cancelled. Nothing was changed." or a reason, and the record is untouched. Try again.

## What is recorded

[Security Events](security_events_user_guide) records three events for each person, visible to company admins:

| Event on screen | When |
|---|---|
| Passkey asked for an approve or delete | You clicked approve or delete with no open window, and nothing was changed. |
| Passkey confirmation started | You confirmed with your passkey and a 10-minute window opened. |
| Passkey confirmation ended | You clicked **End now**. |

## Frequently Asked Questions

### Navigation and getting there

**Where do I add the passkey that confirms approvals and deletes?**
Open **My profile**, click **Passkeys**, type a name such as "MacBook Touch ID" and click **Add a passkey**. Your device then asks for your fingerprint, face or PIN. See the [Agent Outbox guide](agent_outbox_user_guide) for the same screen.

**Why do I see a "Confirm it's you" pop-up when I click Approve or Delete?**
Your firm has switched on passkey confirmation and you have no open 10-minute window. Nothing was approved or deleted. Confirm with your passkey and CapHive re-sends the request for you.

**Why do I never see a passkey pop-up?**
Your firm has not switched on passkey confirmation, or you already confirmed in the last 10 minutes. The switch is set by CapHive support for the whole firm. With it off, approving and deleting work exactly as before, and nothing is recorded.

**Where do I see how long my confirmation lasts?**
An amber **Confirmed** pill with a countdown shows at the top right while the window is open. Click it to see when you confirmed and when it ends.

### Creating, updating and managing passkey confirmation

**How do I confirm with my passkey?**
Click **Confirm with passkey** in the pop-up and answer your device's prompt (fingerprint, face, PIN, or your phone if the device offers that). When the check passes, CapHive re-sends your approve or delete automatically. You do not need to click it again.

**How do I end my confirmation early?**
Click the amber **Confirmed** pill at the top right and choose **End now**. The window closes immediately, and the next approve or delete asks for your passkey again. Signing out also ends it.

**How do I turn passkey confirmation on or off for my firm?**
Ask CapHive support. It is a firm-wide switch. Before you turn it on, make sure every person who approves or deletes has added a passkey, because anyone without one is blocked from approving and deleting until they do.

**Can I use my phone as the passkey?**
If your computer's passkey prompt offers your phone or tablet, you can use it. The passkey is whichever one you added on **My profile** → **Passkeys**, so add the one you will have with you.

### Why use passkey confirmation

**Why a passkey and not a two-factor code?**
A code can be phished, or read off a hijacked phone message. A passkey only works on the real CapHive site and only on your device, so it proves the person at the keyboard is you. Even people with two-factor switched on must use a passkey for this check.

**Why does the confirmation last 10 minutes?**
Approving a capital call or deleting a record is hard or impossible to undo, so the window is short. It lets you work through a batch of approvals with one touch, and it closes on its own if you walk away. It is not extended by activity.

**Why is my approve or delete re-sent instead of me clicking again?**
The pop-up keeps the request you just made and sends it again once your passkey is verified, so you do not have to find the record and click it again. The usual "Are you sure?" pop-up still comes first, and the re-sent request does exactly what you asked, no more.

**Why can't CapHive support confirm for me when they sign in as me?**
The passkey belongs to you and your device, and support does not have it. This is deliberate: when support is signed in as you through Login-as, approving and deleting are refused with **Can't confirm while signed in as another user**, so support can look at your account but cannot approve or delete in your name.

### What happens when I …

**What happens when I confirm with my passkey?**
A 10-minute window opens for your sign-in only. Your request is re-sent, and every approve or delete in the next 10 minutes goes straight to the usual pop-up. A **Passkey confirmation started** event is recorded in [Security Events](security_events_user_guide), and your passkey shows as used just now on the passkeys page.

**What happens when the 10 minutes run out?**
The next approve or delete shows **Confirm it's you** again, and nothing is changed until you confirm. Work already approved or deleted stays as it was.

**What happens when I click Bulk Actions → Approve or Delete?**
With no open window, nothing runs. The pop-up says the selected records will be approved or deleted once you confirm, and your confirmation re-sends the bulk action. Other bulk actions, such as sending reminders, run without asking.

**What happens when I cancel the device prompt?**
The pop-up says "Cancelled. Nothing was changed." and the record is untouched. Click **Confirm with passkey** to try again, or **Cancel** to leave it.

**Does approving a loan's terms ask for a passkey?**
Yes, when your firm has switched passkey confirmation on. Click **Approve** or **Reject** on the loan's terms and confirm with your passkey if you have not done so in the last 10 minutes. The decision then goes through as usual. See [Managing Loans](managing_loans_user_guide).

### Troubleshooting and edge cases

**Why does the pop-up say "Add a passkey to approve" and have no confirm button?**
You have no passkey on your account. Two-factor codes are not accepted for this check, even if you use two-factor. Click **Add a passkey**, add one on **My profile** → **Passkeys**, then try again.

**Why does it say "That took too long. Try again."?**
The fingerprint prompt must be answered within 2 minutes of opening it, and each prompt works once. Click **Confirm with passkey** again for a fresh one.

**Why is a colleague's passkey refused when I try to confirm?**
Each person can only confirm with their own passkeys. A passkey belonging to a colleague is refused, and no window opens.

**Why did my API script or integration not need a passkey?**
Scripts using an API key and tools such as MCP have no browser and no passkey, so this check does not apply to them. Their access is governed by the API key and its permissions.

**Why was something deleted without asking, even with the switch on?**
You were inside your 10-minute window, or it was one of the actions that never asks (for example removing a favourite or signing out), or one of the few edit-form approvals and account actions that are not held yet (see the list above). Company admins can check [Security Events](security_events_user_guide) for the confirmation that opened the window.

## Related Guides

- [Two-Factor Authentication](two_factor_authentication_user_guide) — the sign-in code that is not accepted for this check.
- [Agent Outbox](agent_outbox_user_guide) — the other place passkeys confirm approvals, and where to add one.
- [Security Events](security_events_user_guide) — where the three passkey confirmation events appear.
- [Capital Calls](capital_calls_user_guide) — the approvals most often held by this check.
