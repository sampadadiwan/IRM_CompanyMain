# KYC: how investors ask for changes, and how to re-open a KYC

For the ops and client support teams. Applies from **V9.3.30**.

## In short

- An investor can now **write a message** when they ask to change a submitted or verified KYC.
- The fund sees that message in an email **and** in an alert on the KYC page.
- The email goes only to the people who can re-open that KYC, not to everyone who can see it.
- **Re-open KYC** is the one button that lets the investor edit again. It also removes the verification.
- **UnVerify** only removes the verification. The investor still can't edit.

## Key terms

| Term | Meaning |
|---|---|
| **Locked** | The KYC is submitted (**Completed**) or **Verified**. The investor can't edit it |
| **Re-open** | Lets the investor edit a locked KYC again. They must submit it again |
| **UnVerify** | Takes the approval off. Status goes back to **Completed**, and it stays locked for the investor |
| **KYC approver** | A company admin, or an employee with the **Investor KYC Approve** permission |

## How it works

Example: Asha's KYC is verified, and she has a new bank account. Meera works at the fund.

```mermaid
sequenceDiagram
    actor Asha as Asha (investor)
    participant App as CapHive
    actor Meera as Meera (fund)

    Asha->>App: Updates Required, with a message
    App->>Meera: Email and in-app alert with the message
    Note over App: KYC is still Verified and locked
    Meera->>App: Opens the KYC, sees the request at the top
    alt Meera agrees
        Meera->>App: Re-open KYC (email ticked)
        Note over App: Verification removed, status Link Sent
        App->>Asha: Email with a fresh link and Meera's message
        Asha->>App: Edits and submits again
        App->>Meera: KYC submitted
        Meera->>App: Verify
    else Meera does not agree
        Meera->>App: Dismiss
        Note over App: KYC stays Verified, Asha is not told
    end
```

## What each button does to the status

```mermaid
stateDiagram-v2
    state "Link Sent" as link
    state "Draft Saved" as draft
    state "Completed (locked)" as done
    state "Verified (locked)" as ver

    link --> draft: Investor saves a draft
    link --> done: Investor submits
    draft --> done: Investor submits
    done --> ver: Verify
    ver --> done: UnVerify
    done --> link: Re-open KYC, email ticked
    ver --> link: Re-open KYC, email ticked
    done --> draft: Re-open KYC, email unticked
    ver --> draft: Re-open KYC, email unticked
```

## Which button to use

| You want to... | Use | Investor can edit | Investor is emailed |
|---|---|---|---|
| Let the investor change a locked KYC | **Re-open KYC** | Yes | Yes |
| The same, without telling them | **Re-open KYC**, email unticked | Yes | No |
| Only take back the approval, or edit a verified KYC yourself | **UnVerify** | No | No |
| Ask for changes before the KYC is submitted | **Request Updates** | Yes | Yes |
| Fix a submitted KYC yourself | **Edit** | No | No |

## Which email goes out

| Action | Email | Who gets it |
|---|---|---|
| Investor clicks **Updates Required** | "{KYC name} has asked to update their KYC", with the investor's message | People at the fund who can re-open the KYC |
| Fund clicks **Re-open KYC**, email ticked | "Your KYC is open for changes", with the fund's message and a link to the form | The investor's contacts who can open that KYC |
| Fund clicks **Re-open KYC**, email unticked | None | Nobody |
| Fund clicks **Request Updates** | "Action Required: Please update your KYC details", with the fund's message and a link to the form | The investor's contacts who can open that KYC |
| Fund clicks **UnVerify** or **Dismiss** | None | Nobody |
| Investor saves or submits the KYC | KYC updated, or KYC submitted | Everyone at the fund who can see the KYC |

A firm can replace the subject and text of each email with its own wording. For **Re-open KYC** and **Request Updates**, the message typed in the popup is still added below it.

Example: a firm's own **Request Updates** email says "please share FATCA details". Meera clicks **Request Updates** and types "Please upload a clearer PAN card". Asha gets both texts. When Meera clicks **Re-open KYC** instead, the FATCA text is not used.

## Who gets the investor's request

```mermaid
flowchart TD
    A[Investor clicks Updates Required] --> B[Message is saved on the KYC]
    B --> C[Alert on the KYC page<br/>all fund staff who open it see it]
    B --> D{Can anyone at the fund<br/>re-open this KYC?}
    D -- Yes --> E[Email and in-app alert<br/>only to those people]
    D -- No --> F[Email and in-app alert<br/>to everyone who can see the KYC]
```

Example: 10 people at the fund can see Asha's verified KYC, and 3 of them are KYC approvers. Only those 3 are emailed. Before, all 10 were.

- Each person gets their own email. The firm's CC addresses are not copied.
- Investor advisors get it only if their access at the fund lets them re-open the KYC.
- **KYC Submitted** and **KYC Updated** emails have not changed. They still go to everyone who can see the KYC.
- In a firm set to **sandbox**, every email goes to the sandbox addresses instead, so the same people get one copy per recipient.

## What changed

| Before | Now |
|---|---|
| Investor's **Updates Required** sent a fixed text | They can edit the message. It starts as "Please unlock my KYC so I can change some details." |
| The fund got an email worded for the investor | The fund gets its own email: "{KYC name} has asked to update their KYC" |
| The request was emailed to everyone who can see the KYC | It is emailed only to those who can re-open it |
| The request was only in the email | It also shows on the KYC page until someone re-opens the KYC or dismisses it |
| **Re-open KYC** showed only for firms using the document extractor, and not on verified KYCs | It shows for every firm, on submitted and verified KYCs |
| **Request Updates** showed on submitted KYCs | It shows only before submission. After that, use **Re-open KYC** |
| **UnVerify** acted at once | It first explains what will happen |

## Who can do what

| Action | Who |
|---|---|
| **Updates Required** | The investor, or their advisor |
| **Re-open KYC** on a submitted KYC | Fund staff with **Investor KYC Update** |
| **Re-open KYC** on a verified KYC | The same, and they must be a KYC approver |
| **UnVerify** | KYC approvers |
| **Dismiss** a request | Fund staff with **Investor KYC Update** |

## Watch out for

- **Payouts pause.** Until the KYC is verified again, payouts to that investor wait, and so do documents that need a verified KYC. Check for a payout in progress before re-opening.
- **Dismiss tells nobody.** Reply to the investor yourself if you say no.
- **Only contacts who can open the KYC are emailed.** An advisor without access to that KYC gets nothing. The same goes for **Request Updates**.
- **Nobody with access, no email.** The KYC is still re-opened, and the page says nobody was emailed.
- **No bulk re-open.** Bulk **Unverify** does not let investors edit.
- **Firms with their own email wording** for the new request email must include `{{update_request}}`, or the investor's message is left out.
- **Re-open KYC has its own email** (`notify_kyc_reopened`). A firm's own wording for **Request Updates** is not used for it. In a firm's own wording for the re-open email, `{{reopen_message}}` places the message typed in the popup; without it, the message goes below the firm's text.

## Common questions

**An investor says they still can't edit after we unverified their KYC. Why?**
UnVerify leaves it locked for them. Click **Re-open KYC**.

**Where did Request Updates go?**
The KYC has been submitted. Use **Re-open KYC**; with the email ticked it does the same.

**Why is there no Re-open KYC button on a verified KYC?**
The person is not a KYC approver. The alert says "A KYC approver must re-open it."

**The investor didn't get the email. What should we check?**
That they are an approved user of the stakeholder who can open this KYC, and that their notification topics are blank or include `KYC`.

**Someone at the fund says they no longer get the investor's request by email. Why?**
They can see the KYC but can't re-open it. The request still shows on the KYC page. To get the email they need **Investor KYC Update**, and on a verified KYC they must also be a KYC approver.

**An older KYC used to say "Not sent" although it was verified. What changed?**
The KYC page now shows **Verified** for it. Only the display changed; the KYC itself was not touched.

**Can we see who removed a verification?**
Yes: **KYC Actions → Audit Trail**, for KYC approvers.
