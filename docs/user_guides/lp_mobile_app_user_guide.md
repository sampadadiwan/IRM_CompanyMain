# CapHive Mobile App (for Investors) User Guide

The CapHive app puts an investor's funds, capital calls, documents and alerts on their phone, with notifications the moment a fund manager needs something from them.

> **Where to find it:** Install **CapHive** from the App Store or Google Play and sign in with your CapHive website email and password. Phones you have signed in on are listed on the website under [**Mobile Devices**](/users/mobile_devices) (profile menu → **My Profile** → **Mobile Devices**). For investors, investor advisors and family-office users.

This guide is written for investors (stakeholders) and for the fund-manager teams who support them.

---

## Table of Contents

1. [What the App Does](#what-the-app-does)
2. [Signing In](#signing-in)
3. [Home](#home)
4. [Funds and Capital Calls](#funds-and-capital-calls)
5. [Documents and Signing](#documents-and-signing)
6. [Alerts and Push Notifications](#alerts-and-push-notifications)
7. [Profile, Security and Lost Phones](#profile-security-and-lost-phones)
8. [Frequently Asked Questions](#frequently-asked-questions)
9. [Related Guides](#related-guides)

---

## What the App Does

The app shows the same investments, with the same permissions, as the CapHive website — it never shows an investor more than the website would. It deliberately has only the screens an investor needs on the go: four tabs (**Home**, **Documents**, **Alerts**, **Profile**) and a screen for each thing you open from them. The rest opens the matching website page inside the app, already signed in.

| In the app | On the website page, opened inside the app |
|---|---|
| Funds, with performance, portfolio and units where your fund manager shows them | A portfolio company's own page |
| Capital calls and distributions, with their notices | Evergreen **Subscribe** and **Redeem** |
| Documents and Digio signing | Filling in a KYC form |
| Approvals: read and answer | Answering an approval that asks for extra details |
| KYC status, and asking for changes | Deals and other alerts with no app screen |

```mermaid
flowchart LR
    GP["Fund manager issues a call,<br/>uploads a document"] --> N["CapHive sends the<br/>usual email"]
    GP --> P["…and a phone notification<br/>to the investor's phones"]
    P --> T["Investor taps it"]
    T --> S{"Has an app screen?"}
    S -- "yes" --> A["Capital call / distribution /<br/>approval / document / fund<br/>screen opens"]
    S -- "no" --> W["Website page opens<br/>in the app, signed in"]
```

---

## Signing In

1. Choose your region — **India** or **US**. Each is a separate CapHive site with its own accounts, the same as on the web. If your account is in both, you can switch later without signing in again (**Profile → Switch region**).
2. Enter the email and password you use on the CapHive website.
3. If you use two-factor authentication on the website, enter the same code (authenticator app, SMS or WhatsApp).
4. Allow notifications when asked, and turn on Face ID / fingerprint unlock if you want it.

---

## Home

- **The dial** shows how much of your total commitment has been called so far (for example *46% of ₹7.00 Cr called*), with **Called**, **Due** and **Distributed to you** below it.
- **To do** lists unpaid capital calls (earliest due date first), approvals waiting for your answer and documents waiting for your signature. When there is nothing, it says *You're all caught up*.
- **One fund manager at a time.** If you invest with more than one fund manager, the name at the top (for example *Arka Capital ▾*) is a picker — the same list as the fund manager dropdown on the website dashboard. Home, Documents and Alerts show only the fund manager you pick; the app remembers your choice. With one fund manager, its name is shown without a picker.
- **One card per fund** (per folio) of that fund manager, with committed, called, due and distributed amounts — the same figures as the fund card on the website. Tap a card for the fund screen.

---

## Funds and Capital Calls

The fund screen shows the exact committed, called, received, due and distributed amounts, then a list of sections, each opening its own screen: **Capital calls**, **Distributions** and **Documents**, plus **Portfolio** and **Units** when your fund manager shows them. A **Performance** card shows the main ratios when they are shared; tap it for all of them. Tap a call to open the capital call screen: the amount due, the due date, the status (**Pending**, **Paid**, **Overdue**) and **View call notice**. The call notice carries the payment instructions and the fund's bank details.

For evergreen (open-ended) funds the fund screen shows value, units, NAV per unit and gain; **Subscribe** and **Redeem** open your commitment's website page inside the app, where you continue.

Tap a distribution to see the gross amount, tax and deductions, the net amount, whether it is **Scheduled** or **Paid**, and **View distribution notice** once it is available.

### Approvals

An approval shows its title, due date, who it is for and its documents. Pick an answer, tap **Submit response** and confirm; it goes to your fund manager straight away. If the fund manager asks for extra details with the answer, the button is **Respond on the website** instead, and opens the form inside the app. After the due date an approval can only be read.

### KYC

**Profile → KYC** lists your KYCs with the fund manager you picked and their status. **Complete KYC** opens the form inside the app. On a submitted or verified KYC, **Updates required** asks your fund manager to re-open it.

---

## Documents and Signing

The **Documents** tab lists the documents on your own commitments, capital calls and distributions — statements, call notices, distribution advices, agreements — newest first, with search and a **To sign** filter. Data room documents are not listed in the app; open them on the website, where any NDA you need to accept is shown first.

Opening a document is recorded as viewed, exactly as on the website. If your signature is needed, **Sign** opens the signing page inside the app for documents sent through Digio; for DocuSign documents, sign from the email DocuSign sent you.

---

## Alerts and Push Notifications

The **Alerts** tab shows the same notifications as the bell on the website, and reading one marks it read in both places. **Mark all read** clears them all.

A phone notification is sent for every notification that would also be emailed to you, so if your fund manager has switched off emails for your access, you get no push either. You choose which kinds reach your phone under **Profile → Notifications**: **Capital calls & reminders**, **Distributions**, **Documents & signatures** and **Everything else** (KYC, approvals, deals, fund news). These switches apply to all your phones and never change your emails.

---

## Profile, Security and Lost Phones

- **Switch region** appears when your account is in both India and US. Tap the other region to move there — no password or code is asked, the same as the region dropdown on the website. Switching back is instant.
- **Sign out** ends the app's session on this phone — in every region you are signed in to — and stops its notifications.
- The app locks after more than 5 minutes in the background when Face ID / fingerprint is on.
- A phone unused for 90 days must sign in again; changing your password signs every phone out.
- On the website, the profile menu → **My Profile** → [**Mobile Devices**](/users/mobile_devices) lists your phones (the button shows once you have signed in on one). **Sign out** next to a phone ends its session at once — use it for a lost phone.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I get the CapHive mobile app?**
Install **CapHive** from the App Store (iPhone) or Google Play (Android). It is the app for investors, investor advisors and family-office users; fund-manager teams keep using the website.

**Which region do I choose when the app asks India or US?**
Choose the site you sign in to on the web — India accounts live on the India site and US accounts on the US site, and they are separate. If you pick the wrong one the app says *Incorrect email or password* and offers **Switch region**; you can also go back to the region list under **Profile → Change site**.

**Why don't I see Switch region in Profile?**
It appears only when your account belongs to more than one region — the same rule as the region dropdown on the website. The list comes from your account's regions on the CapHive server, so if you expect both and see one, ask your fund manager or CapHive support to add the other region to your account.

**Why does Home show only one fund manager's funds?**
The app always shows one fund manager at a time, like the fund manager dropdown on the website dashboard, so totals and To do items are never mixed across fund managers. Use the picker at the top of Home, Documents or Alerts to change it.

**Where do I see the phones I have signed in on?**
On the website, open the profile menu → **My Profile** and click [**Mobile Devices**](/users/mobile_devices). The button appears once you have signed in on at least one phone; the page lists each phone with its region, last use, notification setting and last delivery.

**Where are capital calls in the app?**
Unpaid calls appear in **To do** on **Home**. Every call, paid or not, is under **Capital calls** on the fund screen: tap the fund's card on **Home**, tap **Capital calls**, then tap a call to see the amount due, due date, status and call notice.

**Where do I approve a request or complete my KYC in the app?**
Approvals waiting for you are in **To do** on **Home**, and in **Alerts**; tap one to read and answer it in the app. Your KYCs are under **Profile → KYC**, where **Complete KYC** opens the form inside the app, already signed in.

**Where do I see my distributions, units and fund performance in the app?**
Tap the fund's card on **Home**. **Distributions** and **Documents** are always listed. **Portfolio**, **Units** and the **Performance** card appear only when your fund manager has chosen to show them to investors for that fund, as on the website.

### Creating, updating and managing the app and notifications

**How do I sign in to the CapHive app?**
Choose your region, then enter the email and password you use on the CapHive website. If you use two-factor authentication on the website, the app asks for the same code from your authenticator app, SMS or WhatsApp before it opens.

**How do I turn push notifications on or off?**
Go to **Profile → Notifications**. **Push notifications on this phone** turns them on or off for this phone; the four category switches below it choose which kinds you get on all your phones. Your emails are not affected.

**How do I choose which notifications reach my phone?**
Under **Profile → Notifications**, switch **Capital calls & reminders**, **Distributions**, **Documents & signatures** or **Everything else** (KYC, approvals, deals and fund news) on or off. The choice applies to every phone you are signed in on.

**How do I turn on Face ID or fingerprint unlock?**
The app offers it after your first sign-in. You can also switch **Unlock with Face ID / fingerprint** on or off under **Profile** — the option appears when your phone has Face ID or a fingerprint set up.

**How do I sign a document from my phone?**
Open the document from **To do** or the **Documents** tab and tap **Sign**. Digio documents open their signing page inside the app and show **Signed** when you return. For DocuSign documents, open the email DocuSign sent you on the phone and sign there.

**How do I answer an approval (consent request) in the app?**
Open it from **To do** on **Home** or from **Alerts**, read its documents, pick your answer, tap **Submit response** and confirm. If you see **Respond on the website** instead, the fund manager wants extra details with the answer; the button opens that form inside the app.

**How do I ask for changes to a KYC I already sent, from the app?**
Go to **Profile → KYC**, open the KYC, say what needs updating and tap **Updates required**, then **Send**. Your fund manager is told and decides whether to re-open it. Until then the KYC stays as it is.

**How do I sign out a lost phone?**
On the website, open the profile menu → **My Profile** → [**Mobile Devices**](/users/mobile_devices) and click **Sign out** next to that phone, then confirm. The phone's session ends straight away and it gets no more notifications.

**How do I switch investor as an investor advisor?**
On **Home**, tap **Switch to** followed by the investor's name. The app uses the same switch as the website's persona selector, and **Home** then shows that investor's funds.

### Why use the CapHive app

**Why use the app instead of the website on my phone?**
The app tells you the moment a capital call or document needs you, and opens it in one tap. Home shows what you have committed, what has been called and what is due at a glance, without logging in to a desktop-style website.

**Is the app as secure as the website?**
Yes. It uses the same password, the same two-factor code and the same permissions, so it never shows more than the website would. Sign-in details are kept in your phone's secure storage, and you can sign a phone out from the website at any time.

**Do I still get emails if I use the app?**
Yes. Phone notifications are sent in addition to emails and WhatsApp messages, never instead of them. Switching a category off in the app only stops that kind of phone notification.

### What happens when I …

**What happens when my fund manager issues a capital call?**
You get the usual email and, on each phone you are signed in on, a notification titled with the fund manager's name and the email's subject line. Tapping it opens the capital call screen, and the call appears in **To do** until it is paid.

**What happens when I tap a notification?**
The app unlocks and opens the item — a capital call, distribution, approval, fund or document screen, or the matching website page for anything else — and marks the notification as read, on the website too. If the notification is from another fund manager or the other region, the app first switches to that fund manager and region.

**What happens when I submit an approval response in the app?**
Your answer is recorded in CapHive straight away, the same as on the website, and your fund manager sees it. The approval leaves your **To do** list, and opening it again shows what you answered and when.

**What happens when I switch region?**
The region you are on creates a one-time sign-in link for the other region, valid for five minutes and usable once, and the other region signs this phone in with it — no password or code. Both regions stay signed in on the phone, so switching back is instant, and each region can send you notifications. Signing out signs you out of both.

**What happens when I mark an alert as read in the app?**
It is marked read everywhere: the bell on the website shows the same read state. **Mark all read** on the **Alerts** tab clears every unread alert at once.

**What happens when I open a document in the app?**
The document opens in the phone's viewer and is recorded as viewed by you, exactly as when you open it on the website.

**What happens when I change my password?**
Every phone signed in to your account is signed out and must sign in again with the new password.

**What happens when I sign out of the app?**
That phone's session ends and it stops receiving notifications. Your other phones stay signed in.

**What happens if I don't use the app for a long time?**
A phone unused for 90 days must sign in again with your password and code. After more than 5 minutes in the background, the app also asks for Face ID or your fingerprint if you turned that on.

### Troubleshooting and edge cases

**Why don't I get notifications on my phone?**
Check **Profile → Notifications**: if it says **Off in phone settings**, allow notifications for CapHive in your phone's settings. If the switches are on, ask your fund manager whether emails are switched on for your investor access — phone notifications follow the same setting.

**Why does the app say my account is not for the app?**
The app is for investors, investor advisors and family-office users. Fund-manager staff see *This app is for investors. Please use the CapHive website.* and keep using the website.

**Why does the app say "Too many failed attempts. Please sign in again."?**
Three wrong two-factor codes end the sign-in, the same as on the website. Enter your email and password again and use a fresh code.

**Why does the app say my account is locked?**
Six wrong passwords lock the account for 5 minutes, on the website and in the app alike. Wait and try again, or reset your password from **Forgot password?** on the sign-in screen.

**Why does the app say "Finish setting up two-factor authentication on the CapHive website"?**
Two-factor authentication is switched on for your account but no method has been chosen yet. Sign in on the website once to choose and confirm a method, then sign in to the app.

**Why can't I see a document in the app that I can see on the website?**
The app lists documents on your own commitments, capital calls and distributions. Data room documents stay on the website, where any NDA you need to accept is shown first.

**Why does a capital call say "The call notice isn't available yet"?**
The fund manager has not yet generated and approved the notice for your call. It appears on the capital call screen as soon as they do; the amount and due date are already correct.

**Why does an alert open the website instead of an app screen?**
KYC forms, deals and some other items have no screen in the app. They open the matching website page inside the app, already signed in, so you can still finish them from your phone. Capital calls, distributions, approvals, funds and documents open in the app itself.

**Why can't I answer an approval in the app?**
If it says the approval is past its due date, it can no longer be answered; ask your fund manager to extend it. If it shows your earlier answer, it has already been answered. If it offers **Respond on the website**, extra details are needed, so use that button.

**Why is there no approval in my To do list?**
**To do** shows approvals that are still open and wait for your answer. Answered ones, those past their due date, and those from another fund manager are not listed. Check the fund manager picked at the top of **Home** first.

**Why does the app show "You no longer have access to this item"?**
The item is no longer shared with you — for example, the fund manager removed your access after the notification was sent. Contact the fund manager if you think you should still see it.

**Why does the app ask me to update?**
Your version of the app is older than the one CapHive now supports. Tap **Update** to install the latest version from the App Store or Google Play.

**Why does the app show "offline"?**
Your phone has no internet connection. The app shows what it last loaded with the time it was updated; signing documents is disabled until you are back online.

---

## Related Guides

- [Investor Access Tutorial](investor_access_tutorial) — how fund managers give investors access, including the email setting that also controls phone notifications.
- [Investor Advisor User Guide](investor_advisor_user_guide) — how advisors switch between the investors they advise.
- [Authenticator App Setup](authenticator_app_setup_user_guide) — setting up the two-factor code the app asks for.
- [E-signing User Guide](esigning_user_guide) — how documents are sent for signature through Digio and DocuSign.
- [Capital Calls User Guide](capital_calls_user_guide) — how calls and call notices are created and sent.
- [Approvals](approvals_user_guide) — how fund managers send approvals and choose the answers.
- [Custom Notifications User Guide](custom_notifications_user_guide) — how fund managers customise the subject line that also becomes the phone notification text.
