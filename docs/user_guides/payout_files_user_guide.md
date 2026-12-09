# Payout Files User Guide

A **payout file** is the bank file CapHive writes for a capital distribution, so you can pay every investor at once by uploading one file to your bank's portal instead of keying each payment by hand.

> **Where to find it:** Set up the file once per fund: Sidebar → [**Funds → Funds**](/funds) → open the fund → **Actions → Fund Setup → Payout File Format**. Then, on an approved distribution, use **Actions → Download Payout File**; every file you download is listed on the distribution's **Payout Files** tab. Available on US servers only, to users who can edit the fund.

This guide explains how to choose a file format (NACHA or your bank's own template), how a second approver confirms it, how to download a file, why some investors are left out, and how to cancel a file or mark its payments completed once the bank has paid. CapHive never sends money and never sends the file to the bank: you download it and upload it to your bank yourself.

---

## Table of Contents

1. [How Payout Files Fit In](#how-payout-files-fit-in)
2. [Key Terms in Plain English](#key-terms-in-plain-english)
3. [Setting Up the Fund's Payout File Format](#setting-up-the-funds-payout-file-format)
4. [Confirming the Format (Second Approver)](#confirming-the-format-second-approver)
5. [Downloading a Payout File](#downloading-a-payout-file)
6. [Why an Investor Is Left Out](#why-an-investor-is-left-out)
7. [The Payout Files Tab and Batches](#the-payout-files-tab-and-batches)
8. [Marking Payments Completed](#marking-payments-completed)
9. [Cancelling a Batch](#cancelling-a-batch)
10. [Who Is Notified](#who-is-notified)
11. [Frequently Asked Questions](#frequently-asked-questions)
12. [Related Guides](#related-guides)

---

## How Payout Files Fit In

```mermaid
flowchart LR
    A[Set up the fund's<br/>Payout File Format] --> B[Another approver<br/>confirms it]
    B --> C[Approve the<br/>distribution]
    C --> D[Download Payout File<br/>preview → Download File]
    D --> E[Upload the file<br/>at your bank]
    E --> F{Bank paid?}
    F -- yes --> G[Mark Completed<br/>on the batch]
    F -- a payment came back --> H[Untick it, or<br/>Cancel Batch]
    H --> D
```

- The format is set up **once per fund** and reused for every distribution of that fund.
- Each download records a **batch**: who downloaded it, when, the file itself and each payment in it.
- Downloading does **not** mark anything paid. You mark payments completed only after your bank confirms them.

## Key Terms in Plain English

| Term | Meaning |
|---|---|
| **Payout File Format** | The fund's setting for which bank file to write: **NACHA (US ACH)** or **Bank template**. |
| **NACHA (US ACH)** | The standard fixed-width file every US bank accepts for bulk ACH payments. USD funds only. |
| **Bank template** | Your bank's own bulk-payment Excel (.xlsx) or CSV file. You upload its sample once and say what fills each column. |
| **ABA routing number** | The 9-digit US bank number. For NACHA, each investor's comes from a KYC field you pick. |
| **Second approver** | Another user with the **Approver** role who confirms a format change before it can be used. |
| **Batch** | One downloaded file, numbered **Batch #1**, **Batch #2** … per distribution. |
| **Effective date** | The date you ask the bank to pay. It becomes each payment's payment date when you mark it completed. |
| **Open / Closed / Cancelled** | A batch is **Open** until every payment in it is completed (**Closed**) or you cancel it (**Cancelled**). |

## Setting Up the Fund's Payout File Format

Open the fund and choose **Actions → Fund Setup → Payout File Format**. The page shows the format's status: **No format**, **Awaiting confirmation** or **Active**.

**For NACHA (US ACH)** fill in:

- **Your bank** — **Bank routing number** (the 9-digit ABA number of the bank holding the fund's account) and **Bank name**.
- **Your fund at the bank** — **Company ID** (the ACH originator ID your bank gave the fund, often 1 + its EIN), **Company name** and **Entry description** (shown on investors' bank statements).
- **LP bank details** — **Routing number field**: which KYC field holds each investor's 9-digit ABA number. Only the bank-code box and KYC fields marked as a bank-code payout field are listed.
- **Account types** — how each KYC account type is paid: **Checking**, **Savings** or **Not ACH** (left out of NACHA files).
- **Add a balancing debit to the fund's account** — only if your bank asks for it; then enter the **Fund account number**. It is stored encrypted and only its last digits are ever shown.

**For Bank template**:

1. Upload the bank's sample file under **Bank template** (.xlsx or .csv, up to 2 MB).
2. Set **Header row** — the row with the column names. Rows above it are copied into every file as they are.
3. For each **Bank column**, choose what to **Fill with**: Investor name, Investing entity (KYC full name), Account number, Bank code, Account type, Bank name, Net payable, Effective date, Folio number, Distribution title, Fund name, a **Fixed value** (the same on every row) or **Leave blank**. Dates and account types also take a format.
4. The **Example** column shows what one investor of the fund's latest approved distribution would get.

Click **Save**. Any real change sends the format to **Awaiting confirmation**.

```mermaid
stateDiagram-v2
    [*] --> NoFormat: fund created
    NoFormat --> Awaiting: Save
    Awaiting --> Active: Confirm Format (another approver)
    Active --> Awaiting: Save with a change
    Awaiting --> Awaiting: Save again
```

## Confirming the Format (Second Approver)

Bank details decide where money goes, so a format change needs a second person. A user with the **Approver** role who can edit the fund opens the same page and clicks **Confirm Format**. The popup lists every setting that changed (old → new) and, in red, any fixed value that names an account, bank code or amount. The person who made the change can confirm it only when no other approver can edit the fund; the page then records "(also made the change)".

## Downloading a Payout File

On an **approved** distribution with an **Active** format, choose **Actions → Download Payout File**. The preview shows:

- **Effective date** — defaults to the next weekday; it can't be in the past.
- **Will be in this file** — each investor's folio, routing, last 4 digits of the account, account type and **Net payable**, with the total.
- **Left out** — each investor who can't be paid by this file, **Why it is left out** and **What to do**.

Nothing is recorded until you click **Download File**. The file name is built from the fund, the distribution and the batch number.

## Why an Investor Is Left Out

| Why it is left out | What to do |
|---|---|
| Already completed | Nothing — it is paid. |
| Already in open Batch #n | Wait for the bank, then mark it completed — or cancel that batch. |
| Nothing to pay | Nothing — the net payable is zero or less. |
| No KYC on this folio | Add a KYC to the investor's commitment. |
| Bank change awaiting a second approver | Another KYC approver verifies the bank change. |
| Account number missing / not valid | Enter the bank account number on the KYC (4–17 letters or digits for NACHA). |
| Routing number missing / not valid (NACHA) | Enter the 9-digit ABA number on the KYC. |
| Account type missing / not set up for ACH (NACHA) | Pick the account type on the KYC, or map it on **Payout File Format**, or pay by wire. |
| Amount over $99,999,999.99 (NACHA) | Pay by wire — one ACH entry can't carry more. |

## The Payout Files Tab and Batches

The distribution's **Payout Files** tab appears once the fund has a format or the distribution has a batch. It lists every batch with **Created by**, **Format**, **Effective date**, **Payments**, **Total** and **Status**. Open one with **View** to see each payment as it was written, and use **Download again** to get exactly the same file, whatever has changed since.

```mermaid
stateDiagram-v2
    [*] --> Open: Download File
    Open --> Closed: every payment completed
    Open --> Cancelled: Cancel Batch (with a reason)
    Closed --> [*]
    Cancelled --> [*]
```

## Marking Payments Completed

When the bank confirms the payments, open the batch and click **Mark Completed**. Every payment not yet completed is ticked; untick any the bank returned. Click **Mark Completed (n)**. CapHive completes them in the background, sets each payment date to the batch's effective date and sends you a message when it is done ("2 of 2 payments marked completed for Batch #1"). An unticked payment stays in the batch; cancel the batch to put it in a new file.

## Cancelling a Batch

If the bank rejected the file, or a payment came back, open the batch and click **Cancel Batch**. Enter a **Reason** (10–500 characters; it is shown on the batch). The batch's unpaid payments can then go in a new file. Completed payments stay completed, and the file is kept so **Download again** still returns what went to the bank. A closed or already cancelled batch can't be cancelled.

## Who Is Notified

| When | Who | How |
|---|---|---|
| A format change is saved | Every other user with the **Approver** role who can edit the fund | Email and bell: "Payout file format for <fund> needs a second approver" |
| A payout file is downloaded | Every other such approver | Email and bell: "Payout file downloaded for <distribution> — n payments, $total" |
| Mark Completed finishes | The user who clicked | An on-screen message |
| Format saved, file downloaded or batch cancelled | Investors | Nobody — the file is internal |
| Payments completed | Investors | Not at completion; as today, they hear when the distribution's notices are sent |

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I set up a fund's payout file (bank file) format?**
Open the fund from [**Funds → Funds**](/funds), then choose **Actions → Fund Setup → Payout File Format**. The format is set once per fund and used for every distribution of that fund.

**Where do I download the payout file for a distribution?**
Open the distribution and choose **Actions → Download Payout File**. The same button is on the distribution's **Payout Files** tab. It opens a preview; nothing is recorded until you click **Download File**.

**Why don't I see Payout File Format or Download Payout File?**
Payout files are available on US servers only, and only to users who can edit the fund (for the format) or the distribution (for the download). A view-only user never sees them. If you should have access, ask a company admin to give you update access on the fund.

**Why is Download Payout File greyed out?**
Hover over it to see the reason. Either the distribution is not approved yet ("Approve the distribution before downloading a payout file") or the fund's format is awaiting a second approver ("This fund's payout file format is awaiting confirmation").

**Why does the Actions menu say "Set up this fund's payout file format first"?**
The fund has no payout file format yet. Click that item to open the fund's **Payout File Format** page, choose NACHA or your bank's template, save it, and have another approver confirm it.

**Why is there no Payout Files tab on my distribution?**
The tab appears once the fund has a payout file format or the distribution already has a downloaded file, and only for users who can edit the distribution on a US server. Set up the fund's format first.

### Creating, updating and managing payout files

**How do I set up a NACHA (US ACH) file for a fund?**
On **Payout File Format** choose **NACHA (US ACH)**, then fill in your bank's routing number and name, the fund's **Company ID**, **Company name** and **Entry description**, the **Routing number field** that holds each investor's ABA number, and how each account type is paid. Click **Save**; another approver then confirms it.

**Why can't I choose NACHA for my fund?**
NACHA files are for US dollar payments only, so the option is disabled for a fund whose currency is not USD. Use **Bank template** with your bank's own file instead.

**How do I use my bank's own bulk payment Excel or CSV template?**
On **Payout File Format** choose **Bank template**, upload the bank's sample .xlsx or .csv (up to 2 MB) and set the **Header row** that holds the column names. For each **Bank column** pick what fills it, then click **Save** and have another approver confirm it.

**How do I map my bank template's columns to investor data?**
In the table under the template, each **Bank column** has a **Fill with** choice: an investor value (name, KYC full name, account number, bank code, account type, bank name, net payable, folio), a distribution value (effective date, title, fund name), a **Fixed value** or **Leave blank**. The **Example** column shows what one investor would get.

**Which columns must a bank template fill?**
At least one column must be filled with **Net payable** and one with **Account number**; otherwise the format can't be saved. Every other column is up to you, and an unmapped column is left blank in the file.

**What is the Header row on a bank template?**
It is the row that holds the column names, for example row 3 if your bank's file has two title rows above it. Rows above the header row are copied into every file exactly as they are, and the payments are written below it.

**Can I put the same value in a column for every investor?**
Yes. Choose **Fixed value** for that column and type the value, up to 100 characters (for example "ACH" for a payment-method column). When the change is confirmed, a fixed value that looks like an account number, bank code or amount is highlighted in red so the approver checks it.

**How do I choose the date and account type format in a bank template?**
After you choose **Effective date** or **Account type** for a column, a format list appears beside it. Dates can be written as MM/DD/YYYY, DD/MM/YYYY, YYYYMMDD, YYYY-MM-DD or DD-MM-YYYY; account types as on the KYC, C / S, 22 / 32 or Checking / Savings.

**Where does the investor's ABA routing number come from?**
From the KYC field you choose as **Routing number field** on the format page. Only the KYC's bank-code box and KYC custom fields marked as a bank-code **Payout field** are offered, so a free-text field can't be picked by mistake.

**How do I change a fund's payout file format?**
Open **Payout File Format**, change what you need and click **Save**. Any real change puts the format back to **Awaiting confirmation** until another approver confirms it, and files can't be downloaded in the meantime. A save that changes nothing keeps the format as it was.

**How do I download the uploaded bank template again?**
On the fund's **Payout File Format** page, the help text under **Bank template** shows the stored file's name with a **Download** link, which returns the template exactly as it was uploaded.

**How do I download a payout file again?**
Open the distribution's **Payout Files** tab, click **View** on the batch and click **Download again**. You get exactly the file that was downloaded the first time, whatever has changed since.

### Why use payout files

**Why use a payout file instead of keying payments into the bank portal?**
One file pays every investor at once, with the amounts and bank details taken from CapHive, so there is no retyping and no copy error. Each download is recorded with who made it and the exact file, and investors already in an open file are left out of the next one so nobody is paid twice.

**Why does a payout file format need a second approver?**
The format decides which bank details go into the file, so a mistake or a bad change could send money to the wrong account. Another user with the **Approver** role checks each change before any file can be downloaded with it.

**Does CapHive send the money or the file to the bank?**
No. CapHive writes the file; you download it and upload it in your bank's portal, where your bank's own approvals apply. Nothing is paid until your bank processes it.

### What happens when I …

**What happens when I save a payout file format?**
The format becomes **Awaiting confirmation** with you recorded as the person who changed it. Every other user with the **Approver** role who can edit the fund gets an email and a bell notification. No file can be downloaded for the fund until the change is confirmed.

**What happens when I confirm a payout file format?**
The format becomes **Active** and is used for every new payout file of the fund. The page records who confirmed it and when. Files already downloaded are not changed.

**What happens if I am the only approver at my firm?**
If no other user with the **Approver** role can edit the fund, you may confirm your own change. The popup says so, and the page records "(also made the change)". Add another approver to have a second person check payout settings.

**What happens when I click Download File?**
CapHive records a new batch (Batch #1, #2 …) with you, the time, the file and each payment in it, and your browser saves the file. The payments in it are left out of later files while the batch is open. Nothing is marked paid, and other approvers get an email and a bell notification.

**What happens to investors when I download a payout file?**
Nothing. Investors are not notified of the format, the download or a cancelled batch; the file is internal. They hear about the payment as they do today, when the distribution's notices are sent.

**What happens when I mark a batch's payments completed?**
The ticked payments are completed in the background, exactly as if you ticked **Completed** on each, with the batch's effective date as the payment date. You get a message when it is done, and the distribution's journey moves on once every payment is completed. Refresh the batch to see the new counts.

**Are investors emailed when I mark payments completed?**
Not at that moment. As when a payment's **Completed** box is ticked by hand, investors are emailed when the distribution's notices are sent, if the distribution's **Send Notification** switch is on.

**What happens when I cancel a batch?**
The batch becomes **Cancelled** and shows your reason, your name and the date. Its unpaid payments can go into a new file; completed payments stay completed. The file is kept, so **Download again** still returns exactly what went to the bank.

**What happens to the payment date when I mark payments completed?**
Each completed payment's payment date is set to the batch's effective date, even if a different date was typed on the payment earlier. A payment already completed meanwhile keeps its own date.

**Can I undo Mark Completed or Cancel Batch?**
A cancelled batch can't be reopened; download a new file for its unpaid payments instead. A payment marked completed can be changed back by editing the payment and unticking **Completed**; it then counts as unpaid in its batch again.

### Troubleshooting and edge cases

**Why is an investor left out of the payout file?**
The preview's **Left out** list gives the reason and what to do for each investor: already completed, already in an open batch, nothing to pay, no KYC on the folio, a bank change awaiting a second approver, or a missing or invalid account number, routing number or account type.

**Why is an investor shown as "Already in open Batch"?**
That payment is in a file you downloaded earlier that is still open, so it is left out to avoid paying it twice. Mark it completed when the bank pays, or cancel that batch on the **Payout Files** tab to put it in a new file.

**Why is an investor left out with "Bank change awaiting a second approver"?**
The investor's bank details were changed on their KYC and the change has not been verified by another KYC approver yet. The payment is left out until then, so money never goes to an account nobody checked.

**Why does an investor's account type say "not set up for ACH"?**
On the fund's **Payout File Format**, that KYC account type is mapped to **Not ACH** or not mapped. Map it to Checking or Savings on the format page (another approver then confirms), or pay that investor by wire.

**Why can't I pay an amount over $99,999,999.99 in a NACHA file?**
One ACH entry can carry at most $99,999,999.99, so a larger payment is left out of NACHA files. Pay that investor by wire.

**Why can't I choose a past effective date?**
The effective date is the date you ask your bank to pay, so it can't be in the past. It defaults to the next weekday; pick around bank holidays yourself.

**Why does the download say the file has more or fewer payments than the preview?**
Something changed between opening the preview and clicking **Download File**, for example another user downloaded a file or a payment was completed. The file always holds what was ready at the moment of download; check the batch on the **Payout Files** tab.

**Why does my bank template upload say it doesn't look like a header row?**
The **Header row** you chose has fewer than two column names. Set **Header row** to the row of your bank's file that holds the column names, then save again.

**Why does saving my bank template say a column is not in the template?**
The template or the header row changed after the columns were filled, so a filled column no longer matches a column name in that row. Check the **Fill with** choices against the columns now listed and save again.

**Why does my bank template upload say it is too large?**
The file is over 2 MB, or the workbook unpacks to more than CapHive reads. Upload the bank's sample with only its title and header rows, not a file full of old payments.

**Why is the Confirm Format button greyed out?**
Hover over it for the reason: nothing is awaiting confirmation, you don't have the **Approver** role with edit access to the fund, or you made the change and another approver must confirm it.

**Why can't I cancel a batch?**
Only an open batch with something left to pay can be cancelled. A batch whose payments are all completed is **Closed**, and a cancelled batch can't be cancelled again.

**Why did Mark Completed say some payments were not completed?**
The message names each payment that was not completed and why: it was already completed (its date is kept), it was deleted, or it could not be saved. If the batch was cancelled while the payments were being marked, the rest stay unpaid and the message says it stopped.

**Why does Mark Completed say the net payable changed since the file?**
Completing a payment recomputes its net payable from the fund's entries, exactly as ticking **Completed** by hand does. If an entry changed after the file was downloaded, the amount saved differs from what the file paid, and the message names each such payment with both amounts so you can check it against the bank.

**Why did Mark Completed and Cancel Batch disappear after I clicked Mark Completed?**
The payments are being marked in the background, so the batch hides its actions until you refresh. Refresh the batch after the message arrives to see the new counts and the remaining actions.

**What does the reason I enter when cancelling a batch need to be?**
Between 10 and 500 characters, for example "Bank returned Oak Trust R03". It is shown on the batch with your name and the date, so others can see why the file was cancelled.

---

## Related Guides

- [Capital Distributions](capital_distributions_user_guide) — declaring, approving and completing distributions.
- [Investor KYC](investor_kyc_user_guide) — where investors' bank details live and how bank changes are verified.
- [Custom Fields](custom_fields_user_guide) — marking a KYC field as a bank-code payout field.
- [Approvals](approvals_user_guide) — the Approver role and second-person checks.
- [Custom Notifications](custom_notifications_user_guide) — the distribution emails investors receive.
