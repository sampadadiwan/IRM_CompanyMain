# Email Filing User Guide

Send or forward an email to CapHive and it is saved, with its files, on the right stakeholder, KYC, commitment or fund.

> **Where to find it:** Unclear emails: Sidebar → [**Stakeholders → Needs Filing**](/needs_filing), or the bell icon → **Needs Filing**. A record's own address: open the stakeholder, KYC, commitment or fund → **+** (top right) → **Email to this record**. Your firm's address: **Company Profile** → **Edit** → **Email address for filing** (company admins).

---

## Table of Contents

1. [How It Works](#how-it-works)
2. [Which Way to Use](#which-way-to-use)
3. [Your Firm's Address](#your-firms-address)
4. [Needs Filing](#needs-filing)
5. [Email to This Record](#email-to-this-record)
6. [Confirmation Emails](#confirmation-emails)
7. [Saving Replies to Notifications](#saving-replies-to-notifications)
8. [Who Can See What](#who-can-see-what)
9. [Frequently Asked Questions](#frequently-asked-questions)
10. [Related Guides](#related-guides)

---

## How It Works

```mermaid
flowchart LR
    A[Email arrives] --> B{Sent to a record's own address?}
    B -->|Yes| C[Saved on that record]
    B -->|No, the firm's address| D{Sent by your team, and exactly one match?}
    D -->|Yes| C
    D -->|No| E[Waits in Needs Filing]
    E -->|Someone picks the record| C
```

CapHive never guesses. If it is not certain, the email waits for a person.

---

## Which Way to Use

| You want to | Use |
|---|---|
| Forward or CC an email and let CapHive find the record | [Your firm's address](#your-firms-address) |
| Send something to one exact record | [Email to this record](#email-to-this-record) |
| Have investors' replies to a CapHive email saved | [Save replies to the record](#saving-replies-to-notifications) |
| File the email you are reading, from your mail program | The [Gmail add-on](gmail_addon_user_guide) or [Outlook add-in](outlook_setup_user_guide) |

---

## Your Firm's Address

A company admin sets the name once, under **Email address for filing** on the company's edit page. Your team then forwards, CCs or BCCs emails to that address.

| CapHive checks | Result |
|---|---|
| The sender is on your team, and the email is proven to come from them | Otherwise it waits |
| Exactly one stakeholder's contact, or primary email, is on the email | Otherwise it waits |
| The sender can see that stakeholder | Otherwise it waits |
| The subject or a file name mentions **KYC**, and the stakeholder has one KYC | Saved on the KYC |
| No mention of KYC | Saved on the stakeholder |

**Example:** Ravi forwards an email from meera@shah.in called "Signed KYC form". Meera is a contact of one stakeholder, with one KYC, so the email and its file are saved on that KYC.

---

## Needs Filing

| Column | What it shows |
|---|---|
| **From** | Who sent it in, and who the forwarded email was from |
| **Why it is here** | What stopped CapHive from filing it |
| **Suggestions** | Likely records. Click one to file the email there |
| **Actions** | **File…** to choose the record yourself; the bin icon to delete the email and its files |

**How it works** (top right) shows the steps, your firm's address and the matching rules.

**File…** opens a popup: choose the **Stakeholder**, then under **Attach to** pick the stakeholder, a KYC or a commitment (type to search the list), and click **File Email**.

---

## Email to This Record

1. Open a stakeholder, KYC, commitment or fund.
2. Click **+** at the top right, then **Email to this record**. The same button is at the top of the record's **Emails** tab.
3. Click **Copy**, or **Open in email** to start a new email to it.

Anyone who has the address can send to it, so share it only with people who should. If it reaches the wrong person, click **Get a new address**; the old one stops filing at once.

---

## Confirmation Emails

After your email arrives, CapHive writes back to you:

| Subject starts with | Means | Link |
|---|---|---|
| **Filed:** | Saved on the record named in the email | **View**, or **Wrong place? Move it** |
| **Needs filing:** | Waiting, with the reason | **Choose where it goes** |

Only your own team gets these. Investors and other outside senders never do.

---

## Saving Replies to Notifications

On a KYC, fund, capital call or distribution [custom notification](custom_notifications_user_guide), switch on **Save replies to the record** in step 4. It is off by default.

| Notification | A reply is saved on |
|---|---|
| KYC | The investor's KYC |
| Fund, sent per commitment | The investor's commitment |
| Fund, sent per KYC | The investor's KYC |
| Capital call or distribution | The investor's commitment |

Your usual reply address still gets every reply.

---

## Who Can See What

| Person | Needs Filing | Emails on a record |
|---|---|---|
| Company admin | Every waiting email | All |
| Other staff | Emails they sent in | Those on records they can see |
| Investors and their advisors | Nothing | Nothing |

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I see emails that CapHive could not match to a record?**
Sidebar → [**Stakeholders → Needs Filing**](/needs_filing), or the bell icon at the top → **Needs Filing**. Company admins see everyone's; other staff see the ones they sent in.

**Where do I find the email address of a KYC, stakeholder (investor), commitment (folio) or fund?**
Open the record, click **+** at the top right and choose **Email to this record**. On a phone it is in the **...** menu. The popup shows the address with **Copy** and **Open in email**.

**Where do I see the emails saved on a record?**
Open the record's **Emails** tab. On a stakeholder it is under **Activity**, and on a fund under **Manage** (an open-ended fund has its own **Emails** tab).

**Where do I set my firm's email address for filing?**
**Company Profile** → **Edit** → **Email address for filing**. Type only the name, such as "acme"; the ending is fixed. After you save, the page shows the full address to copy. You need to be a company admin.

**Is there a list of every email my firm has filed?**
Yes, for company admins: click the bell icon at the top and choose [**All Incoming Emails**](/incoming_emails). It shows each email, the record it is on and how it was filed.

**Why is Email to this record greyed out?**
Automatic filing is not switched on for your site yet. Contact support@caphive.com to switch it on.

**How do I search or filter all incoming emails?**
Open [**All Incoming Emails**](/incoming_emails) from the bell icon and click **Filter**. Choose a field, such as **From**, **Subject**, **Stakeholder**, **Received** or **Filed on**, type a value and click the search icon. Filtering by stakeholder (investor) also finds emails on their KYCs and commitments. Company admins only.

### Creating, updating and managing filed emails

**How do I file an email by forwarding it?**
Forward it to your firm's address from your work email. If one stakeholder's contact is on it, CapHive saves it there with its files and writes back to you. Save the address as a contact called "CapHive" so it is quick to pick.

**How do I file an email I am sending to an investor?**
Put your firm's address in CC or BCC. CapHive reads who the email is to and saves it on that stakeholder. With BCC the investor does not see the address.

**How do I make sure an email goes on the KYC and not the stakeholder?**
Put "KYC" in the subject or a file name, or send it to the KYC's own address from **+** → **Email to this record**. The KYC's own address is the surest way when the stakeholder has more than one KYC.

**How do I file an email that is waiting in Needs Filing?**
Click a green suggestion to file it there in one click. If none is right, click **File…**, choose the **Stakeholder**, pick a record under **Attach to** and click **File Email**.

**How do I read an email before I file it?**
Click its subject in Needs Filing. The page shows the whole message and its files, with **File…** at the top. Pictures loaded from the internet are left out, so the sender is not told you opened it.

**How do I move an email that was filed on the wrong record?**
Open the record's **Emails** tab and click **Move**, or click **Wrong place? Move it** in the confirmation email. Choose the stakeholder and record, then **File Email**. The files move with it.

**How do I file an email on a fund?**
Send it to the fund's own address: open the fund, click **+** and choose **Email to this record**. The **File…** popup offers a stakeholder, their KYCs and their commitments, not funds.

**How do I put one email on two records?**
Send it to both records' addresses in the same email. It is saved on each, with its files.

**How do I replace a record's address?**
Open **+** → **Email to this record** → **Get a new address**, then **Replace Address**. Copy the new address and give it to anyone who used the old one.

**How do I delete an email from CapHive?**
In Needs Filing, click the bin icon on its row. For a filed email, open it from the **Emails** tab and click **Delete**. The email and its files are both deleted.

**How do I have investors' replies saved automatically?**
Edit the custom notification (email template), go to step 4 and switch on **Save replies to the record**. It is offered on KYC, fund, capital call (drawdown) and distribution notifications.

**How do I change or switch off my firm's address?**
A company admin edits **Email address for filing** on the company's edit page. Change the name to use a new address, or clear it to switch it off. Tell your team, because emails to the old name are no longer saved.

### Why use email filing

**Why should I send emails to CapHive?**
The whole team sees what an investor said and sent, on the record it belongs to. Files do not have to be downloaded and uploaded again, and the history stays when someone leaves.

**Why does CapHive ask me instead of guessing?**
A guess could put one investor's papers on another investor's record. When there are two possible records, or the sender cannot be confirmed, a person decides.

**Why would I use a record's address instead of the firm's address?**
The record's address always goes to that one record, whoever sends it. Use it when a stakeholder has several KYCs, or to give an investor one place to send papers.

**Why use the Gmail or Outlook add-in if I can forward emails?**
The add-in lets you check the stakeholder before you save. Forwarding works from a phone and any mail program, with nothing to install.

**Why is Save replies to the record off by default?**
Turning it on adds a second reply address that investors can see. Your firm decides for each notification whether it wants that.

### What happens when I …

**What happens when I forward an email to my firm's address?**
CapHive saves it on the matching stakeholder or KYC, or puts it in Needs Filing. Either way you get an email saying where it went. The investor is not told.

**What happens when an investor writes to my firm's address?**
The email waits in Needs Filing, with the stakeholder suggested if they are a known contact. Company admins see it there. The investor gets no answer from CapHive.

**What happens when an investor emails a record's own address?**
It is saved on that record straight away, with its files, and shows on the **Emails** tab as **Sent to this record's address**. No one is notified.

**What happens when I file or move an email?**
The email and its files go to the new record together. No one is emailed. CapHive keeps a record of who moved it and when.

**What happens when I get a new address for a record?**
The old address stops filing at once. Emails sent to it, including replies to earlier notifications, wait in Needs Filing with the record suggested. Emails already on the record stay there.

**What happens when an investor replies to a notification with Save replies on?**
The reply goes to your usual reply address and is also saved on the investor's record. For capital calls and distributions that is their commitment, not the call or payment.

**What happens if the same email arrives twice?**
It is saved once. This also holds if it was already filed by forwarding and then arrives again.

**What happens to out-of-office replies?**
They are ignored and not saved.

**What happens when an email waits and nobody files it?**
It stays in Needs Filing until someone files or deletes it. Nothing is lost and it is never deleted for you.

### Troubleshooting and edge cases

**Why did my email go to Needs Filing?**
The **Why it is here** column says. The usual reasons: no known contact on the email, two stakeholders on it, a stakeholder with more than one KYC, or a sender outside your team.

**It says "We could not confirm who sent it", but I sent it. Why?**
Your email did not carry proof that it came from your company's mail system. This can happen when you send through another service. File it by hand, and ask your IT team to check the company's email signing (DKIM and SPF).

**It says "No stakeholder found in the email". What do I do?**
No address on the email belongs to an approved contact or is a stakeholder's primary email. File it with **File…**, then add the person as a user of the stakeholder so the next one is matched.

**I got no confirmation email. Did it arrive?**
Check Needs Filing and the record's **Emails** tab. Confirmations go only to staff who wrote from their CapHive login email. If you used another address, a company admin will see it in Needs Filing.

**I sent an email and cannot find it anywhere. Why?**
The address was probably mistyped, or the firm's name was changed; emails to an address nobody uses are not saved. Copy the address again from CapHive and resend.

**A colleague cannot see an email I filed. Why?**
They can see it only if they can open the record it is on. A waiting email is visible to the person who sent it in and to company admins.

**Can investors see these emails?**
No. Investors and their advisors do not see the **Emails** tab, the record's address or the files saved with a filed email.

**Why is Save replies to the record missing on my notification?**
It is offered only where replies have a record to go to: KYC, fund, capital call and distribution notifications. Deal, secondary sale, document and open-ended fund notifications do not have it.

**We used an older address with a number in it. Does it still work?**
Emails sent to it now wait in Needs Filing, with the record suggested, because such an address is easy to guess. Use the new address from **+** → **Email to this record**.

---

## Related Guides

- [Gmail Add-on](gmail_addon_user_guide) — file the email you are reading, from Gmail.
- [Outlook Add-in](outlook_setup_user_guide) — the same from Outlook.
- [Custom Notifications](custom_notifications_user_guide) — where **Save replies to the record** is.
- [Stakeholders (Investors)](investors_user_guide) — the contacts CapHive matches emails with.
- [Investor KYC](investor_kyc_user_guide) — the KYC an email can be saved on.
- [Quick Capture](quick_capture_user_guide) — the rest of the **+** menu.
