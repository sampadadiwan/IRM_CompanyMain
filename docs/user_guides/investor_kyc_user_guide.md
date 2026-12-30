# Investor KYC User Guide

This guide covers the full lifecycle of Know Your Customer (KYC) records in CapHive — from creation through verification — for both individual and non-individual investors. It also covers sending the form, investor self-completion, documents, verification sign-off, visibility and imports; form types, verification checks and CKYC/KRA have their own guides.

> **Where to find it:** Sidebar → [**Funds → KYCs**](/investor_kycs) lists all KYC records; for one investor, open Sidebar → [**Stakeholders → View Stakeholders**](/investors) → the stakeholder → **Investment Details → KYC**. Create one with **New KYC** (Individual or Non Individual), or **New KYC → Send KYC to Stakeholder** on the stakeholder tab. Needs the *KYCs* feature on your user plus the *KYC Create/Update/Approve* permissions (or company admin).

---

## Table of Contents

1. [What is Investor KYC?](#what-is-investor-kyc)
2. [KYC Types: Individual vs Non-Individual](#kyc-types-individual-vs-non-individual)
3. [KYC Lifecycle](#kyc-lifecycle)
4. [Tracking a KYC: the Journey Step Bar](#tracking-a-kyc-the-journey-step-bar)
5. [Creating a KYC Record](#creating-a-kyc-record)
6. [Document-First KYC Wizard](#document-first-kyc-wizard)
7. [Core Fields](#core-fields)
8. [Form Types, Wizard Steps and SEBI Fields](#form-types-wizard-steps-and-sebi-fields)
9. [Sending the KYC Form to the Investor](#sending-the-kyc-form-to-the-investor)
10. [Investor Self-Completion](#investor-self-completion)
11. [PAN, Bank and AML Checks](#pan-bank-and-aml-checks)
12. [CKYC and KRA](#ckyc-and-kra)
13. [Document Requirements and Upload](#document-requirements-and-upload)
14. [Admin Verification](#admin-verification)
15. [KYC Expiry](#kyc-expiry)
16. [Who Can See a KYC and Get Its Emails](#who-can-see-a-kyc-and-get-its-emails)
17. [Notifications](#notifications)
18. [Filtering and Finding KYC Records](#filtering-and-finding-kyc-records)
19. [Importing KYC Records](#importing-kyc-records)
20. [Worked Example](#worked-example)
21. [Frequently Asked Questions](#frequently-asked-questions)
22. [Related Guides](#related-guides)

---

## What is Investor KYC?

KYC (Know Your Customer) records store the identity, address, financial, and regulatory information required for each investor before they can participate in a fund. CapHive manages the full workflow: sending forms to investors, receiving completed data, running automated identity checks (PAN, bank, CKYC, KRA), tracking document uploads, and recording verification sign-off by your compliance team.

A KYC record is linked to an investor (folio) and is separate from the investor's contact details stored elsewhere in the system.

---

## KYC Types: Individual vs Non-Individual

CapHive supports two distinct KYC types that determine which fields, documents, and custom field forms apply.

| Type | When to use | Examples |
|---|---|---|
| **Individual** | A natural person investing in their own name | Retail investor, HNI, employee |
| **Non-Individual** | A legal entity or organisation | Company, LLP, trust, family office, HUF, partnership |

The type — and the KYC's Form Type — are set when the KYC record is created and **cannot be changed** afterwards: after the first save the edit screen shows **KYC Type** and **Form** greyed out, and an import **Update Only** row asking for another type or form fails. The underlying data model stores Individual KYC and Non-Individual KYC as separate record types, so the field sets, document checklists, and form configurations are kept entirely distinct.

---

## KYC Lifecycle

A KYC record moves through the following stages:

```
Created
  → Form sent to investor (optional)
  → Investor fills form (interim saves allowed without full validation)
  → Investor submits form (full validation enforced)
  → Admin reviews documents and data
  → CKYC / KRA fetch (optional enrichment)
  → Admin verifies KYC (marks Verified)
  → KYC active until Expiry Date (if set)
```

Until the KYC is verified, the admin can request updates from the investor, which emails a fresh link and resets the status to **Link Sent** so the investor can edit again.

---

## Tracking a KYC: the Journey Step Bar

Every KYC created after your company's KYC journey was set up shows your team a **step bar** at the top of its page, listing every task the KYC goes through, and a **What's needed now** panel with the next thing to do and a button that does it. CapHive works out which task the KYC is on from its own data: sending the form, the investor submitting it, uploading documents, AI document validation, the AML result and verification each move it on by themselves, and the page updates without a refresh, even when a colleague or the investor does the work. You only click **Mark reviewed** for the review tasks. Investors never see the step bar, and KYCs that existed before the journey was set up show none.

Each task in the bar has a mark:

| Mark | Means |
|---|---|
| ✓ | done |
| **●** | **we are here**: the KYC is waiting on this task, it is not done yet |
| ○ | later; not reached yet |
| **↺** | **back here**: this task was done, but something was undone, so it must be done again |
| n/a | this KYC doesn't need the task (hover to see why) |

The panel's button runs the real control on the page: for example it opens **KYC Actions** and clicks **Send KYC Required Notification**, which asks you to confirm as usual, or clicks **Verify**. If you are not allowed to use that control it is not on the page, and the button just links to the KYC.

### The tasks

```mermaid
flowchart LR
    S1["Set up KYC email"] --> S2["Preview the email"] --> A["Send KYC form"] --> B["Submit KYC"]
    B --> C["Upload required documents"] --> D["Validate documents"] --> E["Run AML screening"]
    E --> F["Clear AML match"] --> G["Review KYC"] --> H["Compliance sign-off"] --> I["Verify KYC"]
    classDef email fill:#e8f5e9,stroke:#2e7d32,color:#000
    class S1,S2 email
```

| Task | Done when | Not applicable when | Moves back when |
|---|---|---|---|
| Set up KYC email | someone clicked **Mark reviewed** on it | the form has already been sent, or the fund filled the KYC in itself | your company's KYC email is created, edited or deleted before the form goes out |
| Preview the email | someone clicked **Mark reviewed** on it | the form has already been sent, or the fund filled the KYC in itself | as above |
| Send KYC form | the KYC form link has been emailed to the investor (or the investor has started it) | the fund filled the KYC in itself: it was submitted or verified without a form ever being sent | — |
| Submit KYC | the investor clicked **Submit KYC**, or a fund user ticked **I confirm all details provided are complete…** and saved (with the AI document check on: **Send To Fund** / **Mark as Submitted** on the KYC page — see [Submit KYC, then Send To Fund](#with-the-ai-document-check-submit-kyc-then-send-to-fund)) | — | **Request Updates**, or a fund user unticks the complete box |
| Upload required documents | a document exists for every required name: your company's required KYC document list for the KYC's type plus the KYC form's required document fields | nothing is required | a document is deleted |
| Validate documents | **Check documents** found nothing needing attention (or every item was resolved), or someone checked the documents and clicked **Mark reviewed** | — | a document is uploaded or replaced after the task was done |
| Run AML screening | the KYC has an AML result | AML is not enabled for your company | — |
| Clear AML match | a potential match was overridden to **No Match** (the panel names who and why) | AML found no match, or AML is not enabled | a new AML result is a potential match |
| Review KYC | someone checked the details and clicked **Mark reviewed** | — | the KYC's details are edited after the review |
| Compliance sign-off | an approver on the step approves (any one of them) | no approver has been picked on the step yet | earlier work is undone after the sign-off (the sign-off is reset) |
| Verify KYC | the KYC is verified | — | **UnVerify** (on the KYC or in bulk) |

**Checking the email before the investor gets it.** The journey starts with the email, not the send. **Set up KYC email** names the email that will actually go out — `Your KYC email "Complete your KYC for Urban Fund" will be sent` — with **Open KYC emails** beside **Mark reviewed**. If your company has not set one up, it says CapHive's default text will be sent and offers **Custom KYC Notification** to write your own; marking it reviewed accepts the default. **Preview the email** then offers **Preview KYC Required Notification**, which opens the email as *this* investor will receive it, with their name, your company and their link filled in, so a wrong placeholder is caught before anyone sends. Neither task blocks anything: **Send KYC Required Notification** works whenever you want it. If you change your company's KYC email afterwards, both confirmations are withdrawn on every KYC whose form has not gone out yet and the journey returns to **Set up KYC email** saying "Email template changed after review" — a KYC already sent is left alone, because the investor has the old email either way.

**Validate documents with or without AI.** If your company has [Document Checks](document_checks_user_guide) set up for the KYC's documents, the panel offers **Check documents**; when nothing needs attention, the task ticks itself ("Validated by AI"). When items need attention the panel says how many, offers **Open document checks** to resolve them on the KYC's **Document checks** tab, and a person can still click **Mark reviewed**. Without Document Checks the task is always a manual check.

**Verifying early.** Verify still works at any point — the journey only advises. When a KYC is verified, any earlier task that wasn't done shows n/a "Verified without this step", so an imported, already verified KYC has a complete journey straight away, and the gaps stay visible. **UnVerify** brings those tasks back.

Until the KYC is verified the panel also warns about a failed PAN or bank account verification, a stakeholder with no users to email, and an expired KYC.

### One journey for every KYC, or one per form type

Setup gives your company one journey, **Investor KYC**, used by every KYC: individual and non-individual, whatever its form type. If one KYC form type (for example "Individual — Fund IV") needs different tasks, a company admin opens **Investor KYC** under the [workflow templates](/workflow_templates), clicks **Duplicate**, edits the copy, then adds an auto-assignment rule to the copy with the condition **Form type** is that form type and a priority below 100 (lower numbers are checked first). KYCs of that form type then get the copy; every other form type keeps **Investor KYC**. A rule can also use the KYC's custom fields, for example **Nationality** is **India**; see [How conditions work](workflow_templates_user_guide#how-conditions-work).

### When work is undone

If someone undoes earlier work (**Request Updates**, **UnVerify** on the KYC or **Bulk Actions → Unverify**, unticking the complete box, editing the KYC after it was reviewed, uploading, replacing or deleting a document, or a new AML result with a potential match) the journey moves back at once and shows ↺ with the reason. Reviews and sign-offs on **later** tasks that were given before the change are reset, because they no longer cover what is on the KYC; approvers whose sign-off was reset get an email.

### Setting it up

A company admin of an Investment Fund or Angel Fund company opens the [workflow templates](/workflow_templates) page and chooses **Set up journeys → Set up investor KYC journeys**; once done that item shows **✓ Investor KYC journeys set up**. New fund companies get the journey automatically. Only KYCs created afterwards get a journey. If your company already has its own auto-assignment rule for KYCs, setup adds the **Investor KYC** template but no rule, so your rule keeps deciding.

Setup also fills gaps in a journey you already have: when CapHive adds a task to the standard journey — as it did with **Set up KYC email** and **Preview the email** — running setup again inserts it in the right place and keeps everything you changed, including renamed tasks, tasks you removed and the approver on **Compliance sign-off**. It never adds the same task twice, and if you removed **Send KYC form** (so the journey never emails the investor) it adds neither email task. KYCs that were waiting at **Send KYC form** move back to **Set up KYC email**, since they have emailed nobody yet; KYCs already with their investor are untouched.

---

## Creating a KYC Record

1. Open the stakeholder from Sidebar → **Stakeholders → View Stakeholders** (or go to Sidebar → **Funds → KYCs**).
2. Click **Investment Details → KYC**.
3. Click the **New KYC** dropdown.
4. Choose **Individual** or **Non Individual**. If your entity has several KYC form types, each is listed with its tag, for example **Individual (SEBI)** — picking one selects both the KYC type and the Form Type (see [Custom Fields and Form Types](kyc_form_types_user_guide#custom-fields-and-form-types) below).
5. Fill in the core fields (or leave them for the investor to complete). When CKYC or KRA is enabled, the KYC first opens a short lookup form to pre-fill it from the registries — see [CKYC and KRA](ckyc_kra_user_guide#pre-filling-a-new-kyc-from-ckyckra).
6. Click **Save**.

To create a blank KYC and email it to the stakeholder in one step, use **New KYC → Send KYC to Stakeholder** on the stakeholder's **KYC** tab, choose the **KYC form** and click **Send KYC**.

You can also create a KYC record via bulk import — see [Importing KYC Records](#importing-kyc-records).

### The New KYC dropdown

**New KYC** is shown to employees who can create KYCs. On a stakeholder's **KYC** tab it has only the first two items below: the KYC types and **Send KYC to Stakeholder**. Sidebar → [**Funds → KYCs**](/investor_kycs) has the KYC types and all the other items, which work on your whole company's KYCs:

| Item | What it does |
|---|---|
| **Individual** / **Non Individual** | Opens a new KYC of that type. With several KYC form types, one item per form type with its tag, for example **Individual (SEBI)** |
| **Send KYC to Stakeholder** | Stakeholder's **KYC** tab, not the main KYCs list: asks which **KYC form** to send, then creates a blank KYC on it and emails the stakeholder a link |
| **Report** | Opens the KYC list with the **Filter** panel, to build your own filtered view |
| **View All Custom Notifications** | Lists your company's KYC email templates (custom KYC notifications) |
| **Custom KYC Notification** | Creates a company-wide template for the KYC emails (KYC required, reminder, updates requested, updated, submitted) |
| **Custom Agreement Notification** | Creates a company-wide template for emailing a document with **Send Document** or **Email Using Template:** |
| **Send Status: Not Sent** … **Send Status: Verified** | Filters the list by submission status (Not Sent, Link Sent, Draft Saved, Completed, Verified) |
| **CKYC** / **KRA** → **Success**, **Not done**, **Failed** | Shown when that registry is enabled: filters by the result of the registry lookup. **Not done** is every KYC without a successful lookup, including failed ones and those never looked up |
| **Onboarding Agent: Completed** / **Onboarding Agent: Failed** | Shown when the KYC Onboarding Agent is enabled: filters to KYCs whose onboarding agent report is **Completed** or **Failed** |

Creating and saving the two notification templates needs the Company Admin role; see [Custom Notifications](custom_notifications_user_guide).

---

## Document-First KYC Wizard

When the **Document-First KYC Wizard** is enabled for your organisation, the system shows a document upload screen **before** the regular KYC form whenever a KYC has no documents attached yet. AI scans the uploaded documents and pre-fills the form fields automatically, reducing manual data entry.

This screen appears for both **fund admins** (on the New KYC and Edit KYC pages) and **investors** (via their magic-link edit page).

### What the wizard looks like

The upload screen shows three steps:

| Step | What happens |
|---|---|
| **Upload your documents** | You select files for the PAN / Tax ID field and Address Proof field |
| **Automatic Extraction** | CapHive sends the documents to the AI agent to extract field values |
| **Review and confirm** | You land on the pre-filled KYC edit form and review the extracted data |

### How to use it

1. Navigate to **New KYC** (or open an existing KYC that has no documents).
2. The upload screen appears automatically — you do not need to do anything special.
3. Upload a clear scan or photo for **PAN / Tax ID** and **Address Proof**.
4. Click **Continue to Fill Form →**.
5. CapHive processes the documents and redirects you to the KYC edit form with fields pre-filled from the extracted data.
6. Review and correct any extracted values, then save or submit as normal.

### Skipping the wizard

If you prefer to fill the form manually without uploading documents first, click **Fill Form Manually** at the bottom-left of the upload screen. You will go directly to the standard KYC edit form. You can still upload documents later from the Documents tab.

### When the wizard is shown vs. skipped

| Condition | Wizard shown? |
|---|---|
| Document-First Wizard enabled for the entity | Required |
| AI document extraction configured for the entity | Required |
| KYC has no documents attached yet | Required — the wizard is skipped once any document exists |
| KYC is already submitted or verified (locked) | No — locked KYCs go straight to the edit form |
| You chose to fill the form manually | No — see [Skipping the wizard](#skipping-the-wizard) |

### Flow diagram

```mermaid
sequenceDiagram
    actor U as User (admin or investor)
    participant System as CapHive
    participant AI as AI extraction

    U->>System: Open New KYC or Edit KYC (no docs yet)
    System-->>U: Show the document upload screen
    U->>System: Upload ID and address proof, click Continue
    System->>AI: Read the documents and extract field values
    System-->>U: Show a processing spinner
    AI-->>System: Extraction complete
    System-->>U: Open the KYC form, fields pre-filled
    U->>System: Review, correct, and save / submit
```

### Administrator setup

To enable the document-first wizard for your organisation:

1. A company admin opens Company menu (the **house icon** at the top right) → **Company Profile** → **Edit** and ticks **Enable Document-First KYC Wizard** (shown when KYC is enabled).
2. Under **AI Agents**, ensure the KYC document-extraction agent is created and enabled for your entity.
3. Configure its **extraction rules** — one per document type (e.g. ID document → extract the tax ID, Address Proof → extract the address). Each rule matches a document to the KYC field it should fill.

Contact your CapHive administrator if the wizard does not appear after enabling it.

---

## Core Fields

These fields apply to all KYC records regardless of type. On the KYC form a mandatory field has a red **\*** after its label, and the first step says *Fields marked \* are mandatory* (fund users read *Fields marked \* are mandatory for the investor. You can still save and verify this KYC with them blank.*). The mandatory core fields are **Stakeholder** (new KYCs only), **KYC Type**, **Full Name**, **Date of Birth / Incorporation**, **PAN**, **Permanent Address**, **Bank Name**, **Branch Name**, **Account Type**, **Bank Account Number** and **IFSC**; also the **PAN** and **Address Proof** uploads. Every custom field whose **Required** is **Yes** gets the star too.

### Identity

| Field | Description |
|---|---|
| **Full Name** | Legal name as on identity documents |
| **Date of Birth** | Used for PAN verification and KRA lookup |
| **PAN** | Permanent Account Number (India); triggers automated verification |
| **KYC Type** | Individual or Non-Individual (set at creation, cannot be changed) |

### Address

| Field | Description |
|---|---|
| **Address** | Full registered address |

### Bank Details

| Field | Description |
|---|---|
| **Bank Name** | Name of the investor's bank |
| **Bank Branch** | Branch name or code |
| **Bank Account Type** | Savings, Current, NRE, NRO, etc. |
| **Bank Account Number** | Account number; triggers automated verification |
| **IFSC Code** | Indian bank IFSC code; triggers automated verification |
| **ABA Routing Number** | US servers only: the 9-digit US bank routing number that ACH payout files pay to. Spaces and dashes are dropped, and a number that fails the ABA check digit is refused. Changing it on a verified KYC unverifies the KYC until another KYC approver verifies it, like a change of account number |

### Agreement Details

| Field | Description |
|---|---|
| **Agreement Committed Amount** | The commitment amount referenced in the KYC agreement |
| **Agreement Unit Type** | The unit class referenced in the agreement |

### Status and Control

| Field | Description |
|---|---|
| **Completed by Investor** | Set when the investor clicks **Submit KYC** (status **Completed**). A fund user who fills the KYC in can tick **I confirm all details provided are complete…** and save to mark it submitted the same way; unticking it puts the KYC back to **Draft Saved** |
| **Verified** | Set by the **Verify** button after review; records who verified it |
| **Expiry Date** | Date after which the KYC is considered expired |
| **Send KYC Form to User** | Import-only trigger (**Send Kyc Form To User** column) that emails the form; it is reset after sending and the matching checkbox is not shown on the form |
| **Investor Signatory Emails** | Comma-separated emails of the people who sign documents generated for this KYC (templates in the **KYC Templates** folder with an **Investor Signatories** signature row). Copied into a commitment's own field only when the commitment is created. Shown to your company's users only, in step **3. KYC Details** |
| **Docs Completed** | Auto-updated by the system when all required documents are uploaded |
| **AML Status** | Anti-money-laundering check status |

---

## Form Types, Wizard Steps and SEBI Fields

Custom fields, form types, extra wizard steps (Steps 4–9), jurisdiction tags (SEBI, GIFT, Default) and the SEBI investor category are covered in **[KYC Form Types and Custom Fields](kyc_form_types_user_guide)**.

---

## Sending the KYC Form to the Investor

Once a KYC record is created, you can send the investor a link to fill in their own information online — no password required.

1. Open the KYC record.
2. Open **KYC Actions** and click **Send KYC Required Notification** (first request) or **Send KYC Reminder** (follow-up). Custom KYC notifications appear as extra items with their tag in brackets.
3. Confirm the dialog. Each approved Stakeholder User of the stakeholder who can see the KYC, and whose Notification Topics are blank or include `KYC`, gets an email and in-app notification with a signed link valid for 30 days.
4. The KYC status becomes **Link Sent**. If the stakeholder has no approved users, nothing is sent and you see "KYC form could not be sent as no user has been assigned to the investor."

> **Tip:** To create a KYC and send it in one step, use **New KYC → Send KYC to Stakeholder** on the stakeholder's **KYC** tab. On bulk import, set **Send Kyc Form To User** to `Yes`. There is no send option on the KYC creation form.

### E-Sign emails

**Investor Signatory Emails** (step **3. KYC Details** of the KYC edit form, shown to your company's users only) lists who signs documents generated for this KYC, one signer per comma-separated email. They are the only investor signers: the investor's user emails are not added. Signers are copied onto a document when it is generated, so after changing the field generate the document again.

A commitment has its own **Investor Signatory Emails**, pre-filled from the KYC's value only when the commitment is created. Commitment documents (such as subscription agreements) use the commitment's field, and later changes on the KYC do not reach existing commitments. See [Who Signs](esigning_user_guide#who-signs-signatory-emails-and-labels) in the eSigning guide.

---

## Investor Self-Completion

When an investor clicks their link, they see a form with all the standard and custom fields for their KYC type and Form Type.

### Interim saves

The investor can click **Save Draft** at any point without completing all required fields. This is useful for long forms that the investor completes over multiple sessions. Drafts do **not** trigger full validation — partially complete records are allowed — and the status becomes **Draft Saved**.

### Final submission

When the investor clicks **Submit KYC** and confirms in the **Submit KYC?** dialog, full validation is enforced:
- All required fields must be filled.
- PAN format is checked.
- Bank fields are checked for completeness.

After submission, the status becomes **Completed**, the form is locked for the investor, and everyone who can see the KYC is emailed that it was submitted (see [Who Can See a KYC and Get Its Emails](#who-can-see-a-kyc-and-get-its-emails)).

### With the AI document check: Submit KYC, then Send To Fund

When your firm has the **KYC document-extraction agent** switched on (the entity's AI agent setting **and** an enabled agent with extraction rules), submitting works in two steps, so the investor can fix problems before the fund sees them:

```mermaid
flowchart LR
    A[Save Draft] --> B[Saved — no check]
    C[Submit KYC] --> D[Form validated and saved<br/>documents checked]
    D --> E{Check result}
    E -- no issues --> F[Send To Fund popup<br/>tick, then Send]
    E -- issues --> G[Before you send popup<br/>Edit KYC or Send anyway]
    G -- Send anyway --> H[Tick + type confirm]
    F --> I[Completed · fund notified]
    H --> I
```

1. **Save Draft** saves the form as before. No document check runs.
2. **Submit KYC** validates the form and saves it, then checks the documents: each document is the one its label says, the values on the form match the second documents (e.g. the PAN on the form against the CML), and no document is older than allowed. The KYC is **not** sent yet — it stays **Draft Saved**.
3. The KYC page opens with the result in a bar at the top, and a popup:
   - **No issues** → the **Send To Fund** popup: what happens next, and the tick *I confirm all details provided are complete to the best of my knowledge.* Send stays disabled until it is ticked.
   - **Issues** → the **Before you send your KYC** popup lists each issue and where to fix it. **Edit KYC** goes back to the form; **Send anyway…** opens the send popup, which then also asks to type `confirm`.
4. Sending makes the KYC **Completed**, locks it and emails the fund team, as before. When issues were acknowledged, the fund team sees them on the KYC page (*Sent on … with 1 acknowledged issue: Mismatch: PAN*). When the documents were not checked, or the check could not finish, the page says that too (*The document check could not finish before it was sent*).

**The bar at the top of the KYC page** always shows the latest state, so leaving and coming back is safe:

| Bar says | What to do |
|---|---|
| *Checking your documents…* | Wait, or leave — the result will be there when you come back |
| *Documents checked on … — no issues* | **Send To Fund** |
| *We found 2 issues on …: PAN does not match CML · …* | Fix them and **Submit KYC** again, or **Send To Fund** anyway |
| *Your details or documents changed after the last check* | **Submit KYC** from the form, or **Check again** |
| *We could not finish checking your documents* | **Check again**, or send — the fund team will check them |
| *Complete the form first — 3 required details missing: …* | **Send To Fund** is greyed out (hover for why) until they are filled in |
| *Sent to the fund on …* | Nothing — the fund team reviews it |

With the check on, the form has **no** *I confirm…* tick — the confirmation is given in the Send To Fund popup.

**Fund staff** see the same bar and button, labelled **Mark as Submitted**: no popups open by themselves for staff, a staff **Save** also runs the check, and staff may mark an incomplete KYC as submitted (no one is emailed). To let a submitted KYC be edited again, staff use **Re-open KYC** on the KYC page. Its popup has **Email the investor a link** ticked, with a message you can edit; untick it to re-open without telling anyone; the earlier send, with any acknowledged issues, stays listed in the **Extraction Report** tab under **Sent to the fund**.

---

## PAN, Bank and AML Checks

The automatic PAN and bank account checks, what happens when bank details change (maker-checker), and AML reports are covered in **[KYC Verification Checks: PAN, Bank and AML](kyc_verification_checks_user_guide)**.

---

## CKYC and KRA

Fetching a verified KYC record from CKYC (with an OTP) or KRA (PAN + date of birth), and copying it into the KYC, is covered in **[CKYC and KRA](ckyc_kra_user_guide)**.

---

## Document Requirements and Upload

Each KYC type has a configurable document checklist that a company admin sets up in the KYC document lists on Company menu → **Company Profile** → **Edit**.

### Individual KYC documents (typical)

- PAN card copy
- Address proof (Aadhaar, passport, utility bill, etc.)
- Photograph
- Bank statement or cancelled cheque
- Signature specimen

### Non-Individual KYC documents (typical)

- Certificate of Incorporation / Registration
- MOA / AOA or Trust Deed / Partnership Deed
- Board resolution authorising investment
- Beneficial Ownership Declaration (UBO form)
- PAN card of entity
- Address proof of registered office
- KYC of authorised signatories
- Bank account proof

### How the system tracks document completeness

CapHive maintains a **Docs Completed** flag on each KYC record. This flag is automatically set to true when all documents in the required checklist have been uploaded to the KYC folder. You do not need to manually update this field.

To view the document checklist and upload status:

1. Open the KYC record.
2. Click the **Documents** tab.
3. The checklist shows each required document with its upload status.
4. Upload documents directly from this view.

> The investor sees a version of the same checklist when filling in their form online, allowing them to upload documents as part of self-completion.

### Generating KYC documents

CapHive can auto-generate KYC form documents from templates for e-signing:

1. Open the KYC record.
2. Click **KYC Actions → Generate Docs**.
3. CapHive creates document records from the configured template(s).
4. These documents can then be sent for e-signing using the standard e-signing workflow.

---

## Admin Verification

After the investor has submitted their KYC and all documents are in order, a compliance team member must verify the record.

1. Open the KYC record.
2. Review all fields and documents.
3. Click **Verify** (you need the *KYC Approve* permission or company admin).
4. CapHive records:
   - **Verified** = true, status **Verified**
   - **Verified By** = the current user

If the KYC's bank details changed and wait for a second person, **Verify** opens a **Verify KYC — <name>** popup that shows the new account, who made the change, whether the investor was emailed and any bank check that has not passed; the person who made the change sees **Verify** greyed out (see [When the bank details change](kyc_verification_checks_user_guide#when-the-bank-details-change)).

**Verify works on an incomplete KYC.** Fund staff can verify a KYC even when a required detail is blank; the KYC page and the document check bar still list what is missing, so you can decide. **UnVerify** is never blocked.

Once verified, the KYC is considered compliant and active. A verified KYC cannot be edited or deleted; click **UnVerify** first, which sets the status back to **Completed**. A popup says what will happen before you confirm.

### Re-opening a KYC for the investor

**Re-open KYC** appears on a submitted or verified KYC. It lets the investor edit the form again and removes the verification if there is one. On a verified KYC you need to be a KYC approver.

- Leave **Email the investor a link** ticked to send them your message with a fresh link. The status becomes **Link Sent**.
- Untick it to re-open the KYC without telling them. The status becomes **Draft Saved**.

When an investor clicks **Updates Required**, their message shows in an alert at the top of the KYC page, with **Re-open KYC** and **Dismiss**. It stays until someone re-opens the KYC or dismisses the request. Dismissing tells nobody and leaves the KYC locked.

> **If Verify, Edit, or another button is greyed out:** your organisation may have a review workflow assigned to this KYC record. If so, the button stays disabled until that workflow completes successfully. Check the record's Workflow tab to see the review's current status — see the [Workflow Templates guide](workflow_templates_user_guide.md) for details.

### Requesting updates from the investor

If something needs to be corrected:

1. On a KYC that is not submitted yet, click **Request Updates**. On a submitted or verified KYC, use **Re-open KYC** instead.
2. In the **Request KYC Updates** dialog, enter an optional message explaining what needs to be corrected and click **Send Update Request**.
3. CapHive emails the stakeholder's approved users (filtered by the `KYC` topic) your message and a fresh link, and re-enables the form for editing.
4. The status resets to **Link Sent** and the **Completed by Investor** flag and submitted time are cleared; existing data and documents are kept.

---

## KYC Expiry

KYC records can be set to expire after a defined period (common in SEBI regulations where KYC must be refreshed every 2–3 years).

- Set the **Expiry Date** on the KYC record.
- CapHive counts expired KYC records in the **Expired** tile on the KYC list page and shows an **Expired** badge on the record.
- No expiry email is sent automatically unless the KYC Onboarding Agent is enabled, which sends expiry alerts to your team.
- When a KYC expires, the investor can be sent a new form to re-complete their KYC.

> Expired KYC records are not deleted — they remain for audit purposes. A new KYC record should be created for the renewal rather than editing the expired one.

---

## Who Can See a KYC and Get Its Emails

One rule decides who sees a KYC on the KYCs list, who can open its page, and who gets its fund-side emails (**KYC Submitted** and **KYC Updated**; **KYC Change Requested** goes only to those of them who can re-open the KYC). Because it is one rule, nobody is emailed a KYC they cannot open, and nobody can open a KYC their list hides.

A person in your organisation can see a KYC when **Enable Kycs** is on for them **and** at least one of these is true:

- they are a **company admin**;
- they have **Investor Kyc Read** turned on — every KYC in your organisation, whatever the fund;
- they have **Investor Kyc Update** turned on — every KYC in your organisation, whatever the fund;
- they have access to a fund the KYC is committed to (the fund's **Access** tab).

A KYC with **no commitment yet** has no fund to check, so fund access cannot reveal it: only company admins and people with **Investor Kyc Read** or **Investor Kyc Update** see it and get its emails. This matters during onboarding, when most KYCs have no commitment — give the people who handle onboarding one of those toggles.

Company admins are the one exception to **Enable Kycs**: they always see every KYC, but get the KYC emails only while **Enable Kycs** is on for them.

```mermaid
flowchart TD
    A["Person in your organisation<br/>(or an advisor, judged by their grant)"] --> B{"Enable Kycs on?"}
    B -- No --> N["Does not see the KYC<br/>No KYC emails<br/>(company admins still see it)"]
    B -- Yes --> C{"Company admin?"}
    C -- Yes --> Y["Sees the KYC<br/>Gets its emails"]
    C -- No --> D{"Investor Kyc Read or<br/>Investor Kyc Update on?"}
    D -- Yes --> Y
    D -- No --> E{"KYC has a commitment?"}
    E -- No --> X
    E -- Yes --> F{"Access to one of the<br/>KYC's funds?"}
    F -- Yes --> Y
    F -- No --> X["Does not see the KYC<br/>No KYC emails"]
```

### The matrix: employees

Each cell answers both questions at once — sees the KYC on the list and its page, **and** gets its emails — except where it says otherwise. "Fund A" is a fund the person has access to; "Fund B" is one they do not.

| Employee set up with | KYC committed to Fund A | KYC committed to Fund B | KYC with no commitment yet |
|---|---|---|---|
| Company admin, **Enable Kycs** on | ✅ | ✅ | ✅ |
| Company admin, **Enable Kycs** off | Sees it, no emails | Sees it, no emails | Sees it, no emails |
| **Investor Kyc Read** on | ✅ | ✅ | ✅ |
| **Investor Kyc Update** on | ✅ | ✅ | ✅ |
| Fund access only (no Investor Kyc toggles) | ✅ | ❌ | ❌ |
| No fund access, no Investor Kyc toggles | — | ❌ | ❌ |
| **Enable Kycs** off (any other setup) | ❌ | ❌ | ❌ |

Seeing a KYC is not the same as changing it: editing, **Request Updates** and **KYC Actions → Generate Docs** still need **Investor Kyc Update**, deleting needs **Investor Kyc Delete**, and **Verify** needs **Investor Kyc Approve** — each only on KYCs the person can see.

### The matrix: investor advisors

An investor advisor is judged by their advisor grant on **your** organisation (Company menu → **Advisors**), using the same rule — whichever company they are switched into at the time. That is what lets an advisor keep getting your KYC emails while they work in another client's account or their own firm.

| Advisor grant set up with | KYC committed to Fund A | KYC committed to Fund B | KYC with no commitment yet |
|---|---|---|---|
| **Allowed Roles** includes *company_admin*, **Enable Kycs** on | ✅ | ✅ | ✅ |
| **Investor Kyc Read** or **Investor Kyc Update** on | ✅ | ✅ | ✅ |
| Fund access only | ✅ | ❌ | ❌ |
| **Enable Kycs** off on the grant | ❌ | ❌ | ❌ |
| **Allowed Roles** without *employee* or *company_admin* | Only what the advisor's client relationship allows, as an investor would | | |

For an advisor, "Fund A" means a fund whose **Access** tab lists them under **Select Fund Advisor**, and **Enable Kycs**, **Investor Kyc Read** and **Investor Kyc Update** are the toggles on the grant, not on the advisor's own login.

### Which emails follow this rule

| Email | Sent when |
|---|---|
| **KYC Submitted** | The KYC is submitted and its status becomes **Completed**. A final submit sends only this email, never **KYC Updated** as well. |
| **KYC Updated** | The investor saves the full form (with validation) without it being the final submit. **Save Draft** sends nothing. |
| **KYC Change Requested** | The investor clicks **Updates Required** on a submitted or verified KYC. Of the people above, only those who can re-open the KYC get it; if nobody can, all of them do. |

Each email also appears as an in-app notification. The emails are sent a few seconds after the investor's action, in the background, so the investor's save is never slowed down by a long recipient list.

---

## Notifications

CapHive sends automated email notifications at key points in the KYC lifecycle:

| Notification | Recipient | Triggered when |
|---|---|---|
| **KYC Required** | Investor | KYC form is sent to the investor for the first time |
| **KYC Reminder** | Investor | Sent as a follow-up if the investor has not completed the form |
| **KYC Updated** | Everyone who can see the KYC ([who that is](#who-can-see-a-kyc-and-get-its-emails)), including investor advisors | Investor saves the full form without submitting it |
| **KYC Submitted** | Everyone who can see the KYC, including investor advisors | The KYC is submitted (status becomes **Completed**) |
| **Updates Requested** | The investor's contacts who can open the KYC | Admin clicks **Request Updates** and sends a correction request |
| **KYC Re-opened** | The investor's contacts who can open the KYC | Admin clicks **Re-open KYC** with **Email the investor a link** ticked. Carries the message typed in the popup and a fresh link |
| **KYC Change Requested** | The people who can re-open the KYC (everyone who can see it, if nobody can) | Investor clicks **Updates Required** on a submitted or verified KYC |
| **Your bank details with <firm> were changed** | The investor's contacts who receive KYC emails and existed before the change (never an address typed into the KYC) | The account number, IFSC or a payout field changed from one value to another ([details](kyc_verification_checks_user_guide#when-the-bank-details-change)) |
| **Bank details changed for <KYC> — a second approver must verify** | The firm's KYC approvers who can see the KYC, except the person who made the change (email and bell) | The same bank change |

The **KYC Change Requested** email carries the investor's message. If you write your own wording for it (**notify_kyc_change_requested**), put `{{update_request}}` where the message should appear, or it is left out.

**Re-open KYC** and **Request Updates** send different emails, so your own wording for one is never used for the other. For the re-open email (**notify_kyc_reopened**), put `{{reopen_message}}` where the message typed in the popup should appear. Without it, the message is added below your text. A message typed in the **Request Updates** popup is also added below your own wording for that email.

To use your own wording for any of these emails, create a **Custom KYC Notification** from **New KYC** (see [The New KYC dropdown](#the-new-kyc-dropdown) and [Custom Notifications](custom_notifications_user_guide)). Tagged reminder templates add their own **Send Reminder** items to **Bulk Actions** and **KYC Actions**.

---

## Filtering and Finding KYC Records

### From the main KYC list

Go to Sidebar → [**Funds → KYCs**](/investor_kycs) to see all KYC records your role permits you to view.

### Quick filter tabs

There are no filter tabs; the count tiles at the top of the list act as quick filters. Click a tile to show only those records:

| Tile | Shows |
|---|---|
| **Verified** | KYC records verified by an admin |
| **Unverified** | KYC records not yet verified by an admin |
| **Completed** | KYC records the investor has submitted |
| **Expired** | KYC records whose Expiry Date has passed |
| **Individual** / **Non Individual** | KYC records of that type |

### Search and sort

Use the search bar at the top of the KYC list to search by:
- Full name
- Stakeholder name
- PAN number
- Bank account number
- KYC type

Click any column header to sort. The **New KYC** dropdown also has **Report** and **Send Status** views (Not Sent, Link Sent, Draft Saved, Completed, Verified) that filter the list by submission status.

### Bulk Actions on the KYC list

Use **Bulk Actions** to act on many KYC records at once. Go to Sidebar → [**Funds → KYCs**](/investor_kycs) and apply a filter first — click a count tile (for example **Unverified**), or pick a **Send Status** view from the **New KYC** dropdown. The **Bulk Actions** button appears next to **KYC Documents** only while a filter is applied; on the unfiltered list employees with permission see **Send KYC Reminders** in its place. Typing in the search box alone does not show the button, and bulk actions use the filter, not the search text.

| Action (exact label) | What it does | Shown when |
|---|---|---|
| **Send KYC Link** | Queues the first "KYC required" email for each KYC that is not yet **Completed** or **Verified** and whose stakeholder has approved users. It only emails KYCs still flagged to have the form sent (set by **Send KYC to Stakeholder** or an import with **Send Kyc Form To User** = `Yes`, and cleared once that email goes out), so for most existing KYCs it sends nothing — use **Send Reminder** instead. | Always |
| **Verify** | Marks each KYC **Verified** (status **Verified**) without re-running form validation. Nobody is notified, and the **Verified By** user is not recorded. | Always |
| **Unverify** | Marks each KYC unverified with status **Completed**, the same as the **UnVerify** button on a single KYC. The investor still cannot edit it; use **Re-open KYC** on the KYC to reopen the form for them. | Always |
| **Generate AML Reports** | Queues an AML check for each KYC, the same as **KYC Actions → Generate AML Report**. KYCs with no full name are reported as errors. | AML is enabled for your organisation |
| **Check documents** | Runs [Document Checks](document_checks_user_guide) on each unverified KYC: fills empty fields from its documents and records what needs attention on its **Document checks** tab. Verified KYCs are skipped ("Cannot modify verified KYC"). KYCs are processed one at a time, so large selections take a while. | Doc LLM validation is enabled for your organisation |
| **Send Reminder** | Emails the KYC reminder with a fresh 30-day link to each KYC that is not **Verified** or **Completed**, and sets it to **Link Sent**. KYCs whose stakeholder has no approved users are reported as errors. | Always. If your organisation has custom KYC reminder notifications, you instead see one **Send Reminder** item per custom notification, with the notification's tag after the label |
| **Verify Bank Details** | Queues a bank account check against the bank API for each KYC (same as the automatic check); KYCs without an account number and IFSC code get the status "No Bank Account Number / IFSC Code Entered". | Bank verification is enabled for your organisation |

Each action asks you to confirm, then applies to **every** KYC matching the filter, including those on other pages, and runs in the background with the message "Bulk Action started, please check back in a few mins.". You get an in-app alert per KYC and a final alert "*action* completed for N records"; if any KYC failed, the alert says how many errors and the error list is emailed to you. Emails and bank checks are spread over the next three minutes, so they can arrive after the completion alert. There is no bulk undo: **Verify** and **Unverify** reverse each other, but sent emails, AML reports and extracted document data stay.

---

## Importing KYC Records

You can bulk-import KYC records from a spreadsheet.

### Standard import columns

| Column | Description |
|---|---|
| **Stakeholder** | Must match an existing stakeholder in CapHive |
| **Investing Entity** | Legal name (the KYC's full name) |
| **Pan/Tax Id** | PAN number |
| **Address** / **Correspondence Address** | Full addresses |
| **Kyc Type** | `Individual` or `Non Individual`. Blank means Individual for a new KYC; on an **Update Only** row it keeps the KYC's own type. A different type on an Update Only row fails the row ("Kyc Type cannot be changed once the KYC is saved") |
| **Date Of Birth** | Date of birth |
| **Bank Name** | Bank name |
| **Branch Name** | Branch name |
| **Bank Account Number** | Account number |
| **Account Type** | Account type |
| **Ifsc Code** | Bank IFSC code |
| **ABA Routing Number** | US servers only, optional: the 9-digit ABA routing number (a number Excel shows as `21000021` is read as `021000021`). Ignored on India servers |
| **Verified** | `Yes` to import as verified |
| **Update Only** | `Yes` to update an existing KYC with the same PAN and Investing Entity |
| **Send Kyc Form To User** | `Yes` to email the form to the stakeholder's users |
| **Investor Signatory Emails** | Comma-separated signers for documents generated for this KYC; commitments created later copy it into their own field |
| **Agreement Committed Amount** / **Agreement Unit Type** | Agreement details |
| **Form Tag** | Tag of the form type to use: `Default`, `SEBI`, `GIFT`, or a custom tag |

Plus any custom field columns defined for the selected form type.

### Using the Form Tag column

The **Form Tag** column is the key to loading jurisdiction-specific custom fields during import. The import engine looks up the Form Type using both the KYC type and the tag together:

- `Individual` + `SEBI` tag → loads the Individual SEBI Form Type's custom fields
- `Non Individual` + `GIFT` tag → loads the Non-Individual GIFT Form Type's custom fields
- `Individual` + `Default` tag → loads the Individual Default Form Type

A blank Form Tag is allowed:

- **New KYC, one form of that KYC type** → that form is used.
- **New KYC, several forms (e.g. Default and GIFT)** → the **Default** form is used.
- **New KYC, several forms and none tagged Default** → the row fails with "Form Tag not specified. Set Form Tag to one of: …".
- **Update Only row on an existing KYC** → the KYC keeps the form it already has (a blank tag never moves a GIFT KYC onto Default, nor an older KYC off the older shared form).

On an **Update Only** row, a Form Tag naming another form than the KYC's own fails the row with "Form Tag cannot be changed once the KYC is saved": a KYC's form is fixed at its first save.

A tag with no matching form type fails the row with "Form Type not found".

### Running the import

1. On Sidebar → **Funds → KYCs**, open **Upload/Download → Upload KYC Details**.
2. Download the sample file from the upload page.
3. Fill in your data (including the Form Tag column and any custom field columns for that tag's form type).
4. Upload the completed file.
5. CapHive imports the rows in the background; there is no preview step.
6. Review the upload's results for rows that failed, fix your spreadsheet, and re-upload those rows.

Use **Upload/Download → Upload KYC Documents** to bulk-load the files themselves.

---

## Worked Example

Onboarding an individual investor into a SEBI-regulated fund, end to end:

1. **Create:** on the stakeholder's **KYC** tab, click **New KYC → Individual (SEBI)** (so the SEBI category and sub-category fields appear), and **Save**.
2. **Send:** click **KYC Actions → Send KYC Required Notification** — the stakeholder's approved users receive a 30-day link, no password needed.
3. **Investor completes:** they upload their ID and address proof; the document-first wizard pre-fills the form, they review, fill the SEBI category (**Domestic → Resident Individual**), and click **Submit KYC**.
4. **Automated checks run:** ID and bank verification run in the background. ID comes back **Pass**; bank shows **Fail** because the account is in a joint name.
5. **Resolve:** you click **Request Updates** asking the investor to confirm the bank account name; they update it and resubmit, and the bank check now passes.
6. **Enrich (optional):** you fetch the investor's record from a central registry (**KYC Actions → Fetch CKYC Data** or **Fetch KRA Data**) and use **Select CKYC/KRA Data** to fill any gaps (see [CKYC and KRA](ckyc_kra_user_guide)).
7. **Verify:** you first set an **Expiry Date** two years out (a verified KYC can't be edited), then, with all fields, documents, and checks in order, click **Verify** — it records who verified it. The KYC will show in the **Expired** tile when that date passes; no reminder email is sent unless the KYC Onboarding Agent is enabled.

---

## Frequently Asked Questions

### Navigation and getting there

**Who can see a KYC, and who gets its emails?**
Everyone in your organisation with **Enable Kycs** who is a company admin, has **Investor Kyc Read** or **Investor Kyc Update**, or has access to a fund the KYC is committed to. A KYC with no commitment yet has no fund to check, so only company admins and people with **Investor Kyc Read** or **Investor Kyc Update** see it. The same people get its **KYC Submitted** and **KYC Updated** emails. See the matrix in [Who Can See a KYC and Get Its Emails](#who-can-see-a-kyc-and-get-its-emails).

**Where do I turn on Investor Kyc Read or Investor Kyc Update for someone?**
A company admin opens Company menu → [**User / Company Employees**](/users), opens the person, clicks **Edit** and switches on **Investor Kyc Read** or **Investor Kyc Update**, with **Enable Kycs** on as well. For an investor advisor, edit their grant under Company menu → **Advisors** instead; the advisor's own login settings do not count for your KYCs.

**How do I give an employee or advisor access to one fund's KYCs only?**
Leave **Investor Kyc Read** and **Investor Kyc Update** off and give them fund access: open the fund, go to its **Access** tab, click **Grant Access** and pick them under **Select Employee** (or **Select Fund Advisor**). They then see and are emailed about KYCs committed to that fund only — not KYCs with no commitment yet, which need **Investor Kyc Read** or **Investor Kyc Update**.

**Where do I find KYC records in CapHive?**
Sidebar → [**Funds → KYCs**](/investor_kycs) lists every KYC you are allowed to see, with **Verified**, **Unverified**, **Completed**, **Expired**, **Individual** and **Non Individual** count tiles at the top. The link sits in the **Funds** sidebar block (shown when the *Funds* feature is on) and the page needs the *KYCs* feature on your user. See [Filtering and Finding KYC Records](#filtering-and-finding-kyc-records).

**How do I see the KYCs of one stakeholder (investor)?**
Sidebar → [**Stakeholders → View Stakeholders**](/investors), open the stakeholder and click **Investment Details → KYC**. It only appears when KYC is enabled for your entity. It lists that stakeholder's KYCs, as cards or as a grid, and has its own **New KYC** button.

**How do I open a single KYC record?**
Click the KYC's name in either list. The page has **Edit**, **Delete**, **Verify** / **UnVerify**, **Request Updates** (before submission) or **Re-open KYC** (after it) and a **KYC Actions** menu. Below are tabs such as **Documents**, **Kyc Data**, **AML Reports**, **Extraction Report**, **Document Checks**, **Commitments**, **Emails** and **Workflow**, each shown when it applies to your company and role.

**Where do investors fill in their KYC?**
From the link in the KYC email (valid for 30 days, no password needed), or after logging in via Sidebar → [**Funds → KYCs**](/investor_kycs) and opening the KYC. A [list of only the KYCs still waiting for them](/investor_kycs/investor_pending) has no menu link. See [Investor Self-Completion](#investor-self-completion).

**Where are the CKYC, KRA and AML tools?**
On the KYC, under **KYC Actions**: **Fetch from CKYC/KRA** (the guided lookup), **Fetch** / **View CKYC Data**, **Fetch** / **View KRA Data**, **Select CKYC/KRA Data** once either has returned data, and **Generate AML Report**. AML results are on the **AML Reports** tab. Each shows only when that service is enabled. See [CKYC and KRA](ckyc_kra_user_guide) and [KYC Verification Checks](kyc_verification_checks_user_guide).

**What is in the KYC Actions menu?**
For your team: send the KYC email or a reminder, **Generate Docs**, **Check documents**, **Audit Trail** (KYC approvers), the CKYC and KRA items, **Generate AML Report**, **Re-extract from Documents** and **Run Kyc Onboarding Agent**. Items show only when the feature is enabled and you may use them. Investors see a shorter menu with only the CKYC/KRA items, until they submit.

**Where do I see what the AI read from a KYC's documents?**
Open the KYC and click the **Extraction Report** tab. It lists invalid documents, mismatches, partial matches, old documents, verified and extracted values, and each time the KYC was sent to you with open issues. The investor sees the same tab on their own KYC.

**Where can I preview the KYC emails before sending?**
On the KYC's page open **Preview Notifications** and pick the email. It opens as this investor would receive it, with their name and your company filled in. Nothing is sent.

**Where do I find KYCs whose CKYC or KRA lookup failed or was never done?**
On [**Funds → KYCs**](/investor_kycs) open **New KYC → CKYC** or **KRA** and choose **Failed** or **Not done**. **Not done** includes the failed ones and those never looked up. The menus show only for the registries your company uses.

**What is in the New KYC dropdown on the KYCs list?**
The form-type items (**Individual**, **Non Individual**, or one per tagged form type), **Report** (the list with the **Filter** panel), **View All Custom Notifications**, **Custom KYC Notification**, **Custom Agreement Notification**, the **Send Status: …** filters, **CKYC** and **KRA** result filters when those are enabled and, when the KYC Onboarding Agent is enabled, **Onboarding Agent: Completed** / **Failed**. On a stakeholder's **KYC** tab the dropdown has only the form-type items and **Send KYC to Stakeholder**. See [The New KYC dropdown](#the-new-kyc-dropdown).

**Where do I see all custom KYC notifications (KYC email templates)?**
On Sidebar → [**Funds → KYCs**](/investor_kycs) click **New KYC** → **View All Custom Notifications**; it lists your company's KYC templates with their email, subject, **Enabled** and **Latest**. The list opens for Company Admins. Every template in the company, including agreement templates, is under Profile menu → **My Inbox** → **Custom Notifications**. See [Custom Notifications](custom_notifications_user_guide).

**Where are the bulk actions for KYCs?**
On Sidebar → [**Funds → KYCs**](/investor_kycs), apply a filter (a count tile such as **Unverified**, or a **Send Status** view from **New KYC**) and open the **Bulk Actions** dropdown next to **KYC Documents**. It offers **Send KYC Link**, **Verify**, **Unverify**, **Send Reminder** and, when enabled for your organisation, **Generate AML Reports**, **Check documents** and **Verify Bank Details**. See [Bulk Actions on the KYC list](#bulk-actions-on-the-kyc-list).

**Why don't I see the Bulk Actions button on the KYCs list?**
The button only appears while a filter is applied on **Funds → KYCs**; on the unfiltered list it is replaced by **Send KYC Reminders**. Typing in the search box does not count as a filter, so click a count tile or a **Send Status** view first. The **Generate AML Reports**, **Check documents** and **Verify Bank Details** items also need AML, AI document validation or bank verification switched on for your organisation.

**Where is the KYC step bar (journey) and who sees it?**
At the top of the KYC's page, above its details, for your team only — investors never see it. It shows on KYCs created after your company's KYC journey was set up. See [Tracking a KYC: the Journey Step Bar](#tracking-a-kyc-the-journey-step-bar).

**Why doesn't my KYC show a step bar?**
Either the KYC was created before your company's KYC journey was set up, or the journey was never set up. A company admin sets it up on the [workflow templates](/workflow_templates) page with **Set up journeys → Set up investor KYC journeys**; only KYCs created afterwards get a journey.

**Why does the KYC journey start with the email instead of Send KYC form?**
Because the KYC request is usually the first email an investor gets from you, and the text comes from one company-level template — so a wrong subject or an unfilled placeholder reaches every investor at once. **Set up KYC email** names the email that will actually be sent (or warns that CapHive's default text will be used), and **Preview the email** shows that investor's own copy. Neither blocks anything: you can still send at any time, and both tasks then show n/a.

**What should I do on "Set up KYC email" if we have no KYC email of our own?**
Either click **Custom KYC Notification** in the panel and write one, or click **Mark reviewed** to accept CapHive's default text. The panel tells you which of the two will happen, so nothing goes out unseen.

**Why did my KYC journey move back to "Set up KYC email" saying "Email template changed after review"?**
Someone created, edited or deleted your company's KYC email after the two tasks were confirmed, so those confirmations no longer describe what the investor would receive. Re-read it, preview it and mark both reviewed again. Only KYCs whose form has not gone out are reopened; editing the KYC *reminder* email changes nothing, because these tasks are about the email the form link is sent with.

**Why do the email tasks show n/a on some KYCs?**
Either the form has already been sent (or the investor has started it) — the investor has the email, so a review cannot change it — or the fund filled the KYC in itself, when no email is sent at all. A task someone had already confirmed keeps its ✓ instead.

**Our KYC journey was set up months ago — do we get the two email tasks?**
Yes, the next time a company admin runs **Set up journeys → Set up investor KYC journeys**. They are inserted before **Send KYC form**, everything you have changed on the template is kept, and nothing is added twice. KYCs that were waiting at **Send KYC form** move back one step to **Set up KYC email**.

### Creating, updating and managing KYCs

**How do I save an email on a KYC?**
Open it, click **+** at the top right and choose **Email to this record**, then send or forward the email to that address. It shows on the **Emails** tab with its files. Investors do not see it. See [Email Filing](email_filing_user_guide).

**Does Investor Kyc Read let someone see KYCs in every fund?**
Yes. **Investor Kyc Read** shows every KYC in your organisation on the KYCs list and lets the person open each one, whatever the fund and even without fund access. They also get the KYC emails for all of them. **Investor Kyc Update** does the same and also lets them edit those KYCs.

**Does seeing a KYC let someone change it?**
No. Seeing a KYC only lets them open it and get its emails. Editing it, **Request Updates** and **KYC Actions → Generate Docs** need **Investor Kyc Update**; deleting needs **Investor Kyc Delete**; **Verify** needs **Investor Kyc Approve**. Each works only on KYCs the person can see.

**Why do some fields on the KYC form have a red star?**
The star marks a mandatory field: the core fields listed under [Core Fields](#core-fields), and each custom field set to **Required: Yes** under **Customize Forms**. The **PAN** and **Address Proof** uploads are starred too. Fund users see the same stars as the investor, but for them a star only shows what the investor has to provide: a fund user can save, send and **Verify** a KYC with starred fields or documents blank, so an older KYC can be verified as it stands. Only the investor is held to the stars — the form won't let them submit until every starred field and upload is filled in.

**Can I verify an old KYC that has starred fields blank?**
Yes. For example, a fund user opens a 2019 KYC that has no Address Proof uploaded and no bank branch. Both fields show a star on the form, and the fund user can still save it and click **Verify**. The star is not part of the field's name, so an uploaded document is saved as, for example, **Upload PAN**, not **Upload PAN \***.

**How do I create a KYC record?**
On the stakeholder's **KYC** tab (or on **Funds → KYCs**), click **New KYC** and choose **Individual** or **Non Individual**; if you have several KYC form types, each is listed with its tag, for example **Individual (SEBI)**. Fill in what you have and **Save**. See [Creating a KYC Record](#creating-a-kyc-record).

**How do I create a KYC and send it to the investor in one step?**
On the stakeholder's **KYC** tab, click **New KYC → Send KYC to Stakeholder**, choose the **KYC form** (for example **Individual (SEBI)** or **Non Individual**) and click **Send KYC**. CapHive creates a blank KYC on that form and emails the stakeholder's approved users a link to complete it. The form can't be changed afterwards. The option is only on the stakeholder's tab, not on the main KYCs list.

**How do I send (or resend) the KYC form for an existing KYC?**
Open the KYC and use **KYC Actions → Send KYC Required Notification** for the first request or **KYC Actions → Send KYC Reminder** for a follow-up. If you have custom KYC notifications, each appears as a separate item with its tag in brackets.

**How do I send reminders to everyone who has not submitted?**
On **Funds → KYCs** (with no filter applied) click **Send KYC Reminders** and confirm in the dialog. It reminds every unverified KYC that is not yet **Completed**. To remind only some, filter the list first and use **Bulk Actions → Send Reminder**.

**How do I set up a custom KYC notification (KYC email template)?**
On [**Funds → KYCs**](/investor_kycs) click **New KYC** → **Custom KYC Notification**. In **For Notification** pick the email to replace (**Notify kyc required**, **Kyc required reminder**, **Notify updates requested**, **Notify kyc updated** or **Notify kyc submitted**), optionally add a **Tag**, write the **Subject** and **Body**, keep **Template enabled** on and save. It needs the Company Admin role and applies company-wide. See [Custom Notifications](custom_notifications_user_guide).

**How do I set up a custom agreement notification (agreement email template)?**
On [**Funds → KYCs**](/investor_kycs) click **New KYC** → **Custom Agreement Notification**. **For Notification** is **Send document**; write the subject and body, keep **Template enabled** on and save (Company Admin role). Send a document with it from **Send Document → Send <subject>** on the document's page, or from **Email Using Template:** on a filtered documents list. See [Custom Notifications](custom_notifications_user_guide).

**How do I edit a KYC?**
Open the KYC and click **Edit**. Fund users can edit until the KYC is verified; to change a verified KYC, click **UnVerify** first. Investors can edit until they submit.

**Which Investor Signatory Emails are used for e-sign, the KYC's (investing entity's) or the commitment's?**
Both records have the field. Documents generated for the KYC (templates in the **KYC Templates** folder) use the KYC's **Investor Signatory Emails**, edited in step **3. KYC Details**. Commitment documents such as subscription agreements use the commitment's own **Investor Signatory Emails**, which is copied from the KYC only when the commitment is created. See [eSigning](esigning_user_guide#who-signs-signatory-emails-and-labels).

**How do I verify a KYC?**
Open the KYC, review the fields, documents and PAN/bank results, then click **Verify**. It needs the *KYC Approve* permission (or company admin). See [Admin Verification](#admin-verification).

**How do I ask the investor to correct something?**
Click **Request Updates** on an unverified KYC, add an optional message in **Request KYC Updates**, and click **Send Update Request**. See [Requesting updates from the investor](#requesting-updates-from-the-investor).

**How do I re-open a submitted or verified KYC?**
Open the KYC and click **Re-open KYC**. Keep **Email the investor a link** ticked and edit the message, or untick it to re-open without telling them, then confirm. You need **Investor Kyc Update**, and **Investor Kyc Approve** as well if the KYC is verified. Nothing already filled in is deleted.

**As an investor, how do I change my KYC after I have sent it?**
Open the KYC and click **Updates Required**, say what you want to change and click **Send Request**. The fund team is emailed and can re-open it for you. Until they do, the page shows that your request is waiting. Once it is re-opened, edit the KYC and send it again.

**How do I read a KYC's documents again after replacing one?**
On an unverified KYC choose **KYC Actions → Re-extract from Documents** and confirm. It runs in the background; see the result on the **Extraction Report** tab. It shows only when the KYC Doc Extractor is enabled for your company. See the [KYC Doc Extractor guide](agents/kyc_doc_extractor_agent_user_guide).

**How do I delete a KYC?**
Open the KYC and click **Delete**, then confirm. It needs the *KYC Delete* permission, and verified KYCs cannot be deleted; **UnVerify** first if you really need to remove one.

**How do I use bulk actions to work on many KYCs at once?**
Filter the **Funds → KYCs** list (a count tile or **Send Status** view), then open **Bulk Actions**: **Send KYC Link**, **Verify**, **Unverify**, **Send Reminder**, **Verify Bank Details**, **Generate AML Reports** and **Check documents**. Bulk actions run in the background on every matching KYC, including those on other pages. See [Bulk Actions on the KYC list](#bulk-actions-on-the-kyc-list).

**How do I bulk verify or unverify many KYCs at once?**
Filter **Funds → KYCs** down to the KYCs you want (for example the **Completed** tile), then choose **Bulk Actions → Verify** or **Bulk Actions → Unverify** and confirm. Check the filtered list first: every matching KYC on every page is changed.

**How do I send a KYC reminder to many KYCs at once with bulk actions?**
Filter **Funds → KYCs** (for example **Send Status: Link Sent**), then choose **Bulk Actions → Send Reminder**, or the **Send Reminder** item carrying a custom reminder notification's tag. Verified and completed KYCs are skipped. Prefer this over **Bulk Actions → Send KYC Link**, which normally sends nothing for KYCs that already exist.

**How do I generate AML reports for many KYCs at once with bulk actions?**
With AML enabled for your organisation, filter **Funds → KYCs** and choose **Bulk Actions → Generate AML Reports**. Each KYC gets a background AML check, the same as **KYC Actions → Generate AML Report** on a single record.

**How do I check documents or verify bank details for many KYCs at once?**
Filter **Funds → KYCs**, then choose **Bulk Actions → Check documents** (needs Doc LLM validation enabled) or **Bulk Actions → Verify Bank Details** (needs bank verification enabled). Both run in the background on every matching KYC.

**How do I bulk-import KYC records?**
On **Funds → KYCs** open **Upload/Download → Upload KYC Details**. Use **Upload KYC Documents** for files. See [Importing KYC Records](#importing-kyc-records).

**How do I export KYC data?**
**Upload/Download → Download: IndividualKyc …** or **Download: NonIndividualKyc …** on **Funds → KYCs** downloads an Excel file of the current list for that form type, custom fields included. When CKYC or KRA is enabled, the last columns are **CKYC Last Updated** and **KRA Last Updated**, the date the registry last changed that investor's record. They are blank when nothing was fetched.

**Which permissions do I need?**
Your user needs **Enable Kycs**. Company admins can do everything. Other employees see every KYC with **Investor Kyc Read** or **Investor Kyc Update**, otherwise only KYCs committed to funds they can access (a KYC with no commitment yet stays hidden from them). Changing a KYC needs **Investor Kyc Create**, **Update**, **Delete** or **Approve** as well. **Send KYC Reminders** and **Upload/Download** need the employee role. See [Who Can See a KYC and Get Its Emails](#who-can-see-a-kyc-and-get-its-emails).

**How do I set up the KYC journey for my company?**
As a company admin of an Investment Fund or Angel Fund company, open the [workflow templates](/workflow_templates) page and choose **Set up journeys → Set up investor KYC journeys**. It adds the **Investor KYC** journey and a rule giving it to every new KYC. New fund companies get it automatically.

**How do I give one KYC form type a different journey (workflow)?**
Open **Investor KYC** under the [workflow templates](/workflow_templates), click **Duplicate** and edit the copy. On the copy, add an auto-assignment rule with **Add condition** → **Form type** **is** the type (for example "Individual — Fund IV") and use a priority below 100. New KYCs of that form type get the copy; all other KYCs keep **Investor KYC**.

**Can I use one journey for both individual and non-individual KYCs?**
Yes — that is the default. **Investor KYC** applies to every KYC whatever its type or form type, until you add a rule for a specific KYC form type.

**How do I pick who signs off the Compliance sign-off on the KYC journey?**
Open **Investor KYC** under the [workflow templates](/workflow_templates), edit the **Compliance sign-off** step and pick the approver(s); any one approval passes it. Until someone is picked the step shows n/a, so no KYC waits on it. Approvers are fixed when a KYC's journey starts, so the change affects KYCs created afterwards.

**How do I mark a KYC complete when we filled it in for the investor?**
Edit the KYC, tick **I confirm all details provided are complete to the best of my knowledge.** at the bottom of the form and save. The KYC becomes **Completed**, the journey's **Send KYC form** task shows n/a "Filled in by the fund" and **Submit KYC** is done. Unticking it later puts the KYC back to **Draft Saved**.

**How do I mark documents as checked when AI validation fails?**
When **Validate documents** is current, open the documents (the panel's **Open validation** shows which answers failed), check them yourself and click **Mark reviewed** in the panel. The journey records who checked them and moves on.

### Why use Investor KYC

**Why do the KYC list, the KYC page and the KYC emails use one rule?**
So they can never disagree. Before, someone could be emailed about a KYC and then get "access denied" when they clicked the link, or see a KYC on their list they could not open. Now the emails go to exactly the people who can open the KYC, and the list shows exactly the KYCs they can open.

**Why should I manage KYC in CapHive?**
Regulators require identity, address, bank and category details for every investor before they participate. CapHive collects them from the investor directly, runs PAN, bank, CKYC/KRA and AML checks, keeps documents and an audit trail on the record, and shows at a glance who is still pending or expired.

**What does KYC unlock elsewhere in CapHive?**
A verified KYC is required before you can generate commitment documents or a statement of account for a commitment, and before capital call (remittance), distribution and expression-of-interest documents are generated for that investor. Commitments, calls and distributions all read the investor's name, PAN and bank details from the linked KYC.

**What happens if I do not verify a KYC?**
Document generation for that investor's commitment, remittances and distributions is refused with a "not verified" message, and the record stays in the **Unverified** tile and the reminder pool. The investor can still see and edit the form.

**Who typically uses KYC?**
Compliance or onboarding staff create KYCs, send forms, review documents and verify; fund operations use the verified data for calls and distributions; investors and their advisors complete the form. Company admins grant the *KYC* permissions.

**Why use a Non-Individual KYC instead of Individual?**
Non-Individual KYCs carry the fields and document checklist for companies, LLPs, trusts and other entities, which differ from those for a natural person. The type cannot be changed later, so pick it correctly at creation. See [KYC Types](#kyc-types-individual-vs-non-individual).

**Why use the KYC journey?**
It shows at a glance which step each new KYC is on — form, documents, validation, AML, review, sign-off, verification — and what to do next, with a button that does it. Manual document checks and AML overrides are recorded against a person, and the page updates live when the investor submits or a job finishes.

### What happens when I …

**Why does Submit KYC not send my KYC straight to the fund when the AI document check is on?**
Because the documents are checked first, so you can fix a mismatch or a wrong file before the fund sees it. **Submit KYC** validates and saves the form and checks the documents; the KYC page then opens the **Send To Fund** popup (no issues) or lists the issues. Only **Send** in that popup sends it — until then the KYC stays **Draft Saved**. See [Submit KYC, then Send To Fund](#with-the-ai-document-check-submit-kyc-then-send-to-fund).

**What does the document check compare?**
The values saved on the KYC against the uploaded documents: each document must be the one its label says, each value with a cross-check rule must match the second document (e.g. the PAN on the form against the CML), and documents with an age limit must not be older than allowed. The rules are set by your administrator on the KYC document-extraction agent, per form.

**What happens when I send a KYC that has issues?**
The send popup lists the open issues and asks you to tick the confirmation and type `confirm`. The KYC is then **Completed** and the fund team is notified as usual; the KYC page shows it was *sent with* those issues, so the fund team can review them.

**Why is Send To Fund greyed out?**
For an investor: required details are still missing or invalid (the bar lists them), or the document check is still running. Hover over the button for the reason. Fill in the details and **Submit KYC** again. Fund staff are not held back by missing details: **Mark as Submitted** stays available, and the bar still lists what is blank.

**Can fund staff mark an incomplete KYC as submitted or verified?**
Yes. **Mark as Submitted**, **Verify**, **Bulk Verify**, an import's *Verified = Yes* and the API all work while a required detail is blank, so KYCs already in use can be verified without first back-filling every field. The KYC page and the bar still list what is missing. Be aware that payouts read a KYC's bank details and generated documents print its PAN and address, so a blank there shows up later as an empty field.

**What happens when I leave the page while the documents are being checked?**
Nothing is lost: the check finishes on its own and the result is stored. When you come back, the bar at the top of the KYC page shows it with the next step; the popup opens only on the page you submitted from.

**What happens when a fund user clicks Re-open KYC?**
A submitted or verified KYC can be edited by the investor again, and must be sent again. A verification is removed. With **Email the investor a link** ticked, they get your message and a fresh link and the status becomes **Link Sent**; unticked, nobody is emailed and it becomes **Draft Saved**. The earlier send stays listed in the **Extraction Report** tab.

**What does re-opening a verified KYC stop?**
It loses its verification until it is sent and verified again. Until then, anything that needs a verified KYC, such as commitment documents and capital call or distribution documents, is not generated for that investor. The details, documents and commitments all stay.

**Which client is an advisor working for when they open a KYC email link?**
The one the KYC belongs to. An advisor with several clients is switched into the right client by the link, and a message says which one. See the [Investor Advisor guide](investor_advisor_user_guide).


**What happens when I turn on Investor Kyc Read for an employee?**
From their next page load they see every KYC in your organisation on the KYCs list and can open each one, whatever the fund. From the next KYC that is submitted or saved, they also get those emails for every KYC. An investor's **Updates Required** goes only to those who can re-open the KYC. Nothing is sent to them about earlier activity. Turn it off to return them to their funds' KYCs only.

**What happens when I turn off Enable Kycs for someone?**
An employee or advisor stops seeing KYCs on the list and pages straight away, whatever else they have, and stops getting KYC emails. A company admin still sees every KYC, but no longer gets the KYC emails. Turning it back on restores both.

**What happens when a KYC gets its first commitment?**
Before it, only company admins and people with **Investor Kyc Read** or **Investor Kyc Update** see the KYC, because there is no fund to check. Once it is committed to a fund, people who have access to that fund (with **Enable Kycs** on) see it too and start getting its emails.

**What happens when I save a new KYC?**
The record is saved with status **Not Sent** and gets its own `KYC-<id>` document folder, and KYC is switched on for the investor's portal. PAN and bank verification jobs are queued in the background when the needed fields are present and those checks are enabled for your entity. The investor is not emailed unless you used **Send KYC to Stakeholder**.

**What happens when I send the KYC form or a reminder?**
The status becomes **Link Sent** and each approved user of the stakeholder who can see the KYC, and whose Notification Topics are blank or include `KYC`, gets an email and in-app notification with a 30-day link. If the stakeholder has no approved users, **KYC Actions** shows "could not be sent as no user has been assigned to the investor" and nothing is sent.

**What happens when the investor clicks Save Draft or Submit KYC?**
**Save Draft** keeps partial data without full validation and sets the status to **Draft Saved**. **Submit KYC** enforces required fields, sets the status to **Completed**, locks the form for the investor, and emails everyone who can see the KYC that it was submitted — your employees and investor advisors, under the rule in [Who Can See a KYC and Get Its Emails](#who-can-see-a-kyc-and-get-its-emails). Only the **KYC Submitted** email is sent, not **KYC Updated** as well.

**What happens when I click Verify?**
The status becomes **Verified** and CapHive records who verified it. The KYC can no longer be edited or deleted, and document generation for that investor's commitments, calls and distributions is allowed. Nobody is notified; **UnVerify** reverses it and sets the status back to **Completed**. If the KYC has commitments, a **KYC verified** popup links to them, so you can go on to generate their agreements.

**What happens when I click Request Updates?**
The KYC goes back to **Link Sent**, the submitted flag and time are cleared, and the stakeholder's approved users (filtered by the `KYC` topic) get an email with your message and a fresh link. Existing data and documents are kept; when the investor resubmits, your team is notified again.

**What happens when the investor clicks Updates Required?**
On a submitted or verified KYC, the investor can click **Updates Required** to ask your team to unlock it. A popup opens with a message they can edit, filled in with "Please unlock my KYC so I can change some details." When they click **Send Request**, the people who can re-open the KYC get an email and in-app notification with that message (if nobody can, everyone who can see the KYC gets it); the KYC itself is not changed. Open it and click **Re-open KYC** in the alert at the top of the page, or **Dismiss** the request.

**What is the difference between UnVerify and Re-open KYC?**
**UnVerify** only removes the verification: the status goes back to **Completed**, nobody is emailed and the investor still cannot edit. **Re-open KYC** also lets the investor edit, and can email them a link. There is no bulk **Re-open KYC**.

**What happens when I delete a KYC?**
The KYC is soft-deleted together with its AML reports and CKYC/KRA data records, and disappears from both KYC lists. No one is notified, and there is no restore button in the KYC screens, so recreate or re-import it if deleted by mistake.

**What happens when I import KYCs?**
Each row is matched to a stakeholder by the **Stakeholder** column; a new KYC is created unless one already exists with the same PAN and **Investing Entity** name, in which case the row is skipped unless **Update Only** is `Yes`. Imported rows run the same PAN/bank checks as manual saves, and **Send Kyc Form To User** = `Yes` emails the form.

**What happens when a KYC passes its Expiry Date?**
It moves into the **Expired** tile and shows an **Expired** badge; nothing is deleted. CapHive does not email anyone automatically on expiry unless the KYC Onboarding Agent is enabled, which sends expiry alerts to your team. See [KYC Expiry](#kyc-expiry).

**What happens when I use Bulk Actions → Send KYC Link on the KYCs list?**
For each matching KYC that is not **Completed** or **Verified** and whose stakeholder has approved users, CapHive queues the "KYC required" email. It is only sent to KYCs still flagged to have the form sent (by **Send KYC to Stakeholder** or an import with **Send Kyc Form To User** = `Yes`) and that flag clears after the first email, so for most existing KYCs nothing is sent even though the action reports completion. KYCs already submitted or with no approved users are listed as errors. Use **Send Reminder** to email a link again.

**What happens when I use Bulk Actions → Verify on the KYCs list?**
Every matching KYC you may approve is set to **Verified**, even with details missing, and is then locked against editing. Nobody is notified and the **Verified By** user is not recorded. KYCs you may not approve, and those whose bank details you changed yourself, are left as they are and listed as errors. **Bulk Actions → Unverify** reverses it.

**What happens when I use Bulk Actions → Unverify on the KYCs list?**
Every matching verified KYC is set to unverified with status **Completed**, exactly like the **UnVerify** button on a single KYC, and its journey moves back to **Verify KYC**. Nobody is emailed and the investor still cannot edit it; use **Re-open KYC** to let them. Run **Bulk Actions → Verify** to verify them again.

**What happens when I use Bulk Actions → Generate AML Reports on the KYCs list?**
Each matching KYC gets a background AML check using its full name, exactly as **KYC Actions → Generate AML Report** does; the **AML Status** updates and the report appears on the KYC's **AML Reports** tab. KYCs with no full name are listed as errors. Investors are not notified and reports are not deleted if you run it again.

**What happens when I use Bulk Actions → Check documents on the KYCs list?**
For each matching unverified KYC, the AI reads the documents on its list, empty KYC fields are filled in, and anything needing attention shows on its **Document checks** tab and in **Documents needing attention**. Verified KYCs are skipped ("Cannot modify verified KYC"). KYCs are processed one after another, so a large list can take a long time.

**What happens when I use Bulk Actions → Send Reminder on the KYCs list?**
Each matching KYC that is not **Verified** or **Completed** gets the KYC reminder email and in-app notification, with a 30-day link, sent to the stakeholder's approved users who have access and whose Notification Topics are blank or include `KYC`; its status becomes **Link Sent**. KYCs with no approved users are listed as errors. With custom reminder notifications, each tagged **Send Reminder** item uses that notification's content; emails go out over about three minutes and cannot be recalled.

**What happens when I use Bulk Actions → Verify Bank Details on the KYCs list?**
Each matching KYC is queued for a bank account check against the bank API (spread over about three minutes); the **Bank Verified** and **Bank Verification Status** fields update when it runs. KYCs with no account number or IFSC code get the status "No Bank Account Number / IFSC Code Entered". Nobody is notified.

**What happens to the KYC journey when I click Request Updates?**
The journey moves back to **Submit KYC** with "Updates requested", and the review and Compliance sign-off given before the request are reset, because the investor may change the details. Approvers whose sign-off was reset get an email.

**What happens to the KYC journey when I verify a KYC before every task is done?**
The KYC is verified as usual — the journey never blocks. Any earlier task not yet done shows n/a "Verified without this step" and the journey is complete. If you **UnVerify** it, those tasks come back.

**What happens to the KYC journey when I replace or upload a document?**
If **Validate documents** was already done, it moves back with "Documents changed after validation": click **Check again** on the **Document checks** tab, or check and **Mark reviewed**. An upload before that task is reached changes nothing.

**What happens to the KYC journey when the investor uses the documents-first form?**
Nothing changes until the investor submits: uploading documents first and letting the AI pre-fill the form does not complete **Submit KYC**, and pre-filling is not validation, so **Validate documents** is not ticked.

### Troubleshooting and edge cases

**Why don't I see the ABA Routing Number field on a KYC?**
The field is shown on US servers only, where payout files pay investors by ACH; India's KYC forms, pages, exports and imports never show it. On a US server it is on the bank details page of the KYC form, under the IFSC/SWIFT box.

**Why does my KYC say "ABA routing number must be 9 digits with a valid check digit"?**
Every US routing number has 9 digits and its last digit is a check digit worked out from the other eight, so a mistyped number fails. CapHive refuses it on every save, even an interim save, so a wrong number never reaches a payout file. Check the number against the investor's bank letter or cheque and enter it again.

**Why did entering an ABA routing number unverify a verified KYC?**
The routing number decides which bank receives the investor's money, so on a verified KYC any change, including filling it in for the first time, is treated as a bank change: the KYC goes back to unverified and another KYC approver verifies it. Payout files leave the investor out until then.

**Why did a colleague get a KYC email and I did not?**
You probably cannot see that KYC. Without **Investor Kyc Read** or **Investor Kyc Update** you are emailed only about KYCs committed to funds you have access to — never about a KYC with no commitment yet. Your colleague may have one of those toggles or access to the KYC's fund. If **Enable Kycs** is off for you, you get no KYC emails at all.

**Why do I get KYC emails for funds I do not work on?**
You have **Investor Kyc Read** or **Investor Kyc Update**, which cover every KYC in your organisation. If you should only follow certain funds, ask a company admin to turn those toggles off and give you access on those funds' **Access** tab instead.

**Does an investor advisor still get our KYC emails when switched into another company?**
Yes. An advisor is judged by their grant on your organisation, not by the company they are in at the time. If the grant has **Enable Kycs** and either **Investor Kyc Read**, **Investor Kyc Update**, the *company_admin* role or access to the KYC's fund, they get the email wherever they are working.

**Why does an investor advisor not get our KYC emails?**
Check their grant under Company menu → **Advisors**: **Enable Kycs** must be on, **Allowed Roles** must include *employee* or *company_admin*, and they need **Investor Kyc Read**, **Investor Kyc Update** or access on the fund's **Access** tab. The advisor's own login settings, and the company they are switched into, make no difference.

**Why can a company admin see a KYC but gets no KYC emails?**
Company admins always see every KYC, but the KYC emails also need **Enable Kycs** on for them. Turn it on from Company menu → [**User / Company Employees**](/users) → the admin → **Edit**.

**Can I change a KYC record from Individual to Non-Individual?**
No. The KYC type is fixed at creation. If the wrong type was selected, create a new KYC record with the correct type.

**Can the same investor have multiple KYC records?**
Yes — for example, one SEBI-tagged KYC for an AIF investment and one Default-tagged KYC for a different fund. Each KYC record is independent with its own form, documents, and verification status.

**The investor says they did not receive the KYC form email.**
Ask them to check spam/junk folders; the email comes from the CapHive notification address. Then check the stakeholder's **Users** tab: the person must be **Approved**, have **Email Enabled**, and have blank Notification Topics or `KYC` among them. Resend with **KYC Actions → Send KYC Required Notification**.

**How do I renew an expired KYC?**
Create a new KYC record for the same investor with the updated information. The old expired record is retained for audit purposes. You can reference the previous KYC data when filling in the new one.

**The document-first upload screen is not appearing even though it's enabled.**
Two things must both be set up: **Enable Document-First KYC Wizard** must be ticked on Company menu → **Company Profile** → **Edit**, and the KYC document-extraction agent must be created and enabled under AI Agents. If either is missing, the system falls back to the standard form. Also check that the KYC you are opening has no documents already attached — once any document exists, the upload screen is skipped.

**I see the upload screen on an existing KYC but I already uploaded documents last time.**
The upload screen only appears when the KYC has no documents. If documents from a previous session are still attached, go straight to the edit form. To read the documents again, your team uses **KYC Actions → Re-extract from Documents** on the KYC.

**Can I skip the document-first screen and go straight to the form?**
Yes. Click **Fill Form Manually** at the bottom-left of the upload screen to go directly to the standard KYC wizard. You can still upload documents later from the Documents tab.

**The form fields were not pre-filled after I uploaded documents.**
This usually means the extraction rules don't match the document names or the KYC fields. Ask your administrator to check the agent's extraction rules — each rule must point at the correct document name and the KYC field it should fill.

**The Verify, Edit or Request Updates button is greyed out.**
A review workflow may be assigned to this KYC; gated buttons stay disabled until the workflow completes. Check the KYC's **Workflow** tab. If there is no workflow, **Edit**, **Delete** and **Request Updates** are hidden on verified KYCs, and **Verify** needs the *KYC Approve* permission.

**I changed Investor Signatory Emails on the KYC (investing entity) but the commitment agreement still goes to the old signer — why?**
Existing commitments keep the value copied from the KYC when they were created; KYC changes are not copied to them. Open each commitment, click **Edit**, update its **Investor Signatory Emails** and save, then generate the document again, because signers are fixed when a document is generated (cancel and delete it first if it was already sent). See [eSigning](esigning_user_guide#changing-signers-on-documents-already-generated-or-sent).

**I cannot see some KYCs, or the KYCs menu is missing.**
The **Funds → KYCs** link needs the *Funds* feature and your user needs **Enable Kycs**. Without **Investor Kyc Read** or **Investor Kyc Update** you see only KYCs committed to funds you can access — a KYC with no commitment yet stays hidden until it is committed to one of them. Ask a company admin to turn one of those toggles on for you, or to add you on the fund's **Access** tab.

**The import says "a KYC already exists … Set Update Only to Yes".**
A KYC with the same stakeholder, PAN and **Investing Entity** name is already in CapHive. Set **Update Only** to `Yes` on that row to update it instead of creating a duplicate.

**A KYC bulk action finished but some KYCs did not change — why?**
Each KYC is checked on its own: **Send Reminder** and **Send KYC Link** skip completed or verified KYCs and those whose stakeholder has no approved users, **Check documents** skips verified KYCs, and **Generate AML Reports** skips KYCs with no full name. The final alert says how many errors there were and the list is emailed to you. Emails, AML and bank checks are also queued, so they can finish a few minutes after the "completed" alert.

**Does a bulk action on the KYCs list apply to KYCs on other pages?**
Yes. A KYC bulk action applies to every KYC matching the current filter, including rows on other pages, not just the ones you can see. The text in the search box is not applied, so narrow the list with filters before you run it.

**Bulk Actions → Send KYC Link on the KYCs list sent no emails — why?**
The bulk **Send KYC Link** only emails KYCs still flagged to have the form sent, and that flag is cleared once the first "KYC required" email goes out, so existing KYCs are normally skipped without an error. Use **Bulk Actions → Send Reminder**, or **KYC Actions → Send KYC Required Notification** on a single KYC.

**Can I undo a bulk action on KYCs?**
There is no undo for KYC bulk actions. **Bulk Actions → Verify** and **Bulk Actions → Unverify** reverse each other (bulk unverify leaves the status at **Completed**), but emails already sent, AML reports and data extracted from documents stay.

**Why did the KYC journey move back to Review KYC?**
Someone edited the KYC's details after it was reviewed (or extracted data into it from its documents), so the review no longer covers what is on the KYC. Check the changes and click **Mark reviewed** again.

**Why do I get reminders about a KYC the investor created?**
You don't: reminders about a stalled KYC journey task go to the KYC's creator only when that person works for your company. For KYCs the investor created, pick an owner on the journey's steps under the [workflow templates](/workflow_templates) if you want reminders.

**Why did Bulk Actions → Unverify not let the investor edit the KYC again?**
Bulk **Unverify** now sets the KYCs to **Completed**, the same as **UnVerify** on one KYC, so the form stays locked for the investor. Use **Re-open KYC** on the KYC to reopen it for them with a fresh link.

---

## Related Guides

- [Onboarding Investors](onboarding_user_guide): onboarding into a fund, opportunity, deal or secondary sale, side by side.
- [CKYC and KRA](ckyc_kra_user_guide) — fetch a verified KYC record from the registries and copy it in.
- [KYC Verification Checks: PAN, Bank and AML](kyc_verification_checks_user_guide) — automatic PAN/bank checks, bank changes and AML reports.
- [KYC Form Types and Custom Fields](kyc_form_types_user_guide) — form types, extra wizard steps, tags and SEBI fields.
- [Onboard Stakeholder](investor_onboarding_user_guide) — stakeholder, user, KYC, commitment, advisor and the KYC email in one wizard.
- [Investors (Stakeholders)](investors_user_guide) — the stakeholder whose **KYC** tab holds these records.
- [Capital Commitments](capital_commitments_user_guide) — commitments link to a KYC and need it verified for documents.
- [Workflow Templates](workflow_templates_user_guide) — review workflows that gate **Verify** and **Edit**.
- [KYC Onboarding Agent](agents/kyc_onboarding_agent_user_guide) — automated chasing, checks and expiry alerts.
