# US SPV investor onboarding — Proposal

> **Changed (user, 29 Dec 2026): US tax IDs are not encrypted in this release.** `tax_id` is only another name for the `PAN` column on the US site, stored as plain text, as typed. There is no new column and no move task. Where this file says otherwise, this note wins. To be revisited later.

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Specs](specs/) · [LLD](lld.md) · [QA checklist](qa-checklist.md) · [Tasks](tasks.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)**.

> **Source:** [docs/gtm/us_spv.md](../../../docs/gtm/us_spv.md) stage 6.4, gaps G2, G3, G11–G14; screens S7 and S8 of [the mocks](../../../docs/gtm/us_spv_mocks/index.html).

---

## Why

- A US SPV may only admit investors who are **allowed** to invest. Today CapHive records nothing that stops an ineligible one from being countersigned (G11).
- No W-9 / W-8 record, no US state field: wrong withholding, late K-1s, and nobody knows which states need a notice (G12, G13).
- Nobody counts investors against the 100-person limit or retirement-plan money against 25% (G14).
- Two defects held back: companies are screened for AML as if they were people (G2); tax IDs, **including US SSNs already held today**, are stored in plain text (G3).

## What Changes

- **Eligibility declaration**: the investor says how they qualify, uploads evidence; the fund accepts or rejects it; it expires.
- **Countersignature gate**: on a US SPV, subscription documents cannot be sent for e-signature until the member is eligible.
- **Tax form record**: W-9 or W-8 with signed date and expiry. The tax ID has its own encrypted field on the US KYC; new screens show only its last 4.
- **Country and US state** as fields on the KYC.
- **Warnings** for the 3(c)(1) investor count and the ERISA 25% limit.
- **Company screening**: companies are marked for a person to check until the screening vendor's company setting is confirmed.
- **Declaration settings**: each firm sets its own statement, wording, statements to tick, validity and reuse, on the SPV template and on each SPV. CapHive's fixed meanings still decide who qualifies.
- **What each SPV needs** on the KYC page: the investor sees, per SPV, what is left to do.
- **Nothing changes for Indian funds and KYCs.**
- **US tax ID**: on the US site the KYC has an encrypted "SSN / EIN / Tax ID" field and no PAN. India and Japan never see it.
- **Existing SSNs** are moved from PAN to the new field by a task run once after deploy.

### Key concepts

```mermaid
flowchart LR
    I["Investing entity<br/>(KYC)"] --> D["Eligibility<br/>declaration"]
    I --> T["Tax form"]
    I --> R["Country and<br/>state"]
    D --> G{"Countersignature<br/>gate"}
    S["AML screening"] --> G
    G --> M["Member of<br/>the SPV"]
    M --> L["Limits:<br/>count, ERISA"]
    R --> F["State notices<br/>(filings)"]
```

| Concept | What it means for you | Example |
|---|---|---|
| SPV | A fund set up to hold one deal, marked US | Northstar SPV I |
| Member | An investor with a commitment in the SPV | Maya Chen, $50,000 |
| Accredited investor | Allowed into a private offering | Income over $200,000 for two years |
| Qualified purchaser (QP) | A higher bar, needed by 3(c)(7) SPVs | Person with $5M+ of investments |
| 3(c)(1) / 3(c)(7) | Which exemption the SPV relies on | 3(c)(1): at most 100 beneficial owners |
| Eligibility declaration | The answers, evidence and the fund's decision | Accepted, valid until 1 Mar 2028 |
| Eligible / Needs review / Blocked | Ready to countersign / the fund must decide / the investor must act | J. Romero: Blocked, evidence expired |
| W-9 / W-8 | US tax form for US / non-US investors | Wei Tan signs a W-8BEN |
| ERISA share | Part of the money that comes from retirement plans | 4.0% of 25% |
| Look-through count | How many people an investing company counts as | An investment club counts as 12 |

#### Eligibility declaration
- **What:** one set of answers per investing entity, reused across the firm's SPVs with identical wording until it expires. A firm may switch reuse off for an SPV.
- **Why:** an examiner needs the answer, who accepted it and when.
- **Does not cover:** third-party verification for 506(c).
- **Example:** Maya declares in March 2027; a June 2027 SPV shows her Eligible without asking again.

#### Countersignature gate
- **What:** the subscription documents of a member who is not eligible cannot be sent for signature.
- **Why:** once the envelope is out, CapHive cannot stop the manager signing it.
- **Does not cover:** documents signed on paper or outside CapHive and uploaded.

### Flow Diagram

**Sending documents for signature**

```mermaid
flowchart LR
    A1["Approve documents"] --> B1["Send for e-sign"] --> C1["Anyone is<br/>countersigned"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C1 manual
```

```mermaid
flowchart LR
    A2["Approve documents"] --> B2{"US SPV member<br/>eligible?"}
    B2 -- "yes" --> C2["Send for e-sign"]
    B2 -- "no" --> D2["No button;<br/>reason shown"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B2,D2 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | Does |
|---|---|---|
| Priya | GP, KYC approver, Juniper Ventures | Reviews members, sends documents |
| Dana | Compliance | Reviews exceptions |
| Maya Chen | Investor, New York | Declares, uploads, signs |
| Wei Tan | Investor, Singapore | Same, with a W-8BEN |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z["SPV exists: US,<br/>3(c)(1) or 3(c)(7)"] --> K["Investor has<br/>a KYC"]
    end
    subgraph P1["Once per investor"]
        S1["1 Declare and<br/>upload evidence"] --> S2["2 Add tax form"] --> S3["3 Fund accepts"]
    end
    subgraph P2["Every SPV"]
        S4["4 Open member<br/>list"] --> D{"Eligible?"}
        D -- "no" --> FIX["Fix the reason"] --> S4
        D -- "yes" --> S5["5 Send documents"]
    end
    subgraph P3["Later"]
        S6["6 Evidence lapses:<br/>ask again"]
    end
    K --> S1
    S3 --> S4
    S5 --> S6 --> S1
```

### Before you start
- The SPV is marked US and says which exemption it uses.
- The investor has a KYC and portal access.

### Part A — once per investor

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| 1 | Maya | KYC page › Eligibility and tax › Complete | Picks country, state, how she qualifies; uploads evidence | Saves a declaration as pending | "Sent to the fund for review" |
| 2 | Maya | Same card › Add tax form | W-9, check the SSN on her KYC, upload signed PDF | Saves the form; no second copy of the SSN | "W-9 · •••••6789" |
| 3 | Priya | Member list › Review | Accept | Sets valid-until | "Eligible until 01 Mar 2028" |

### Part B — every SPV

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| 4 | Priya | SPV › Members eligibility | Opens the tab | Works out each member's status | Cards: 15 Eligible, 2 Need review, 1 Blocked |
| 5 | Priya | Commitment › Documents | Send for e-signature | Checks eligibility again at send time | Envelope sent |

### What you see

```
Northstar SPV I — Members eligibility                 (3(c)(1))
[Eligible 15]  [Need review 2]  [Blocked 1]
Investors counted: 18 of 100        Retirement-plan money: 4.0% of 25%
  = 17 members x 1 + 1 company x 1    = $80,000 / $2,000,000

Member         Qualifies by        Tax form      AML              Status        What to do
Cedar Ridge    Entity, $5M assets  W-9           Company: check   Needs review  Screen and record
Wei Tan        Net worth           W-8BEN missing Clear           Eligible !    Send reminder
J. Romero      Expired 02 Feb      W-9           Clear            Blocked       Ask for new evidence
```

### What goes wrong
- J. Romero's evidence lapsed: the member shows **Blocked**, documents show no send button, and the message reads "Cannot send for e-signature: J. Romero — eligibility evidence expired on 02 Feb 2027."
- Fix: he submits a new declaration (step 1), Priya accepts (step 3), she sends (step 5).

### Summary: the minimum actions

| Who | Actions | How often |
|---|---|---|
| Investor | Declare, tax form | Once, then when it lapses |
| Fund | Accept | Once per declaration |
| Fund | Send documents | Per SPV, as today |

---

## User Stories

### US-1: Declare eligibility
As an investor, I answer once how I qualify so that I am not asked again for each deal.
- Accepted declarations are reused until they expire.
### US-2: Never countersign an ineligible investor
As a GP, I cannot send documents for a member who is not eligible.
- The button is absent and the reason is shown.
### US-3: Give tax details safely
As an investor, I give my SSN once; the new screens show only its last 4.
### US-4: Watch the limits
As a GP, I am warned before the investor count or ERISA share is reached.

## UI Behavior

| Screen | Behaviour | Mock |
|---|---|---|
| KYC page › Eligibility and tax card | Status, reason, Complete / Add tax form / Accept / Reject | S7 |
| Declaration form, tax form | Two short forms, pre-filled from the last declaration | S7 |
| SPV › Members eligibility tab | Cards, limits, member table, status filter | S8 |
| Document page of a commitment | No send button; reason banner | S8 note |

- S7 draws a four-step "Join" wizard. This change builds step 2 (eligibility and tax) only, on the KYC page.
- Country and state appear on the US site only.

## What This Feature Does NOT Cover
- State notice and Form D tracking (`us-spv-filings`), SPV setup and conversion (`us-spv-vehicle-and-conversion`).
- Third-party accreditation vendors, qualified client test, W-8 PDF generation, TIN verification with the IRS.
- Showing or exporting a full TIN.
- Encrypting Indian PANs: that is [encrypt-investor-pii-at-rest](../encrypt-investor-pii-at-rest/proposal.md), no longer needed for US go-live.
- Automatic emails to investors about expiry (staff send the existing KYC reminder).

## Validation Rules
- Country is from the ISO list; state is required when country is the United States, and blank otherwise.
- To add a W-9, the KYC's tax ID must be 9 digits.
- A declaration needs an accredited basis answer (including "none of these") and an evidence file.
- A tax form needs a signed date not in the future and the signed PDF.

## Behavior Rules

| Situation | Message |
|---|---|
| No declaration | "No eligibility declaration yet" |
| Waiting | "Declaration waiting for review" |
| Expired | "Eligibility evidence expired on {date}" |
| Rejected | "Declaration rejected: {note}" |
| Not accredited | "Does not qualify as an accredited investor" |
| 3(c)(7) without QP | "This SPV needs a qualified purchaser" |
| Bad actor answer | "Disclosed a disqualifying event" |
| AML match | "Possible AML match not cleared" |
| Company screening unconfirmed | "Company screened as a person: screen it and record the result" |
| Send refused | "Cannot send for e-signature: {member} — {reason}" |

## Resolved Design Decisions
- The fund's decision, not the investor's answer alone, makes a member eligible.
- A missing tax form warns but does not block.
- Limits warn and never block.

## Capabilities

### New Capabilities
- `kyc/us-investor-residency`: country and US state as fields.
- `kyc/us-eligibility-declaration`: declaration, evidence, review, expiry.
- `kyc/us-tax-forms`: W-9 / W-8 record; the encrypted US tax ID field.
- `kyc/aml-entity-screening`: companies screened as companies, or marked for review.
- `funds/spv-countersignature-gate`: no signature envelope for an ineligible member.
- `funds/spv-member-limits`: investor count and ERISA warnings.

### Modified Capabilities
- None.

## Impact
- KYC form and page (US site), document signing on US SPV commitments, fund page tab, AML screening, a nightly check.
- Depends on `us-spv-vehicle-and-conversion` (SPV marking); feeds `us-spv-filings` (investor states).

## Benefits
- An ineligible investor cannot be countersigned; a repeat investor only confirms what changed.

## FAQ

| Question | Answer |
|---|---|
| Are Indian funds affected? | No. The gate needs a fund that is both an SPV and US. |
| Do existing US KYCs need filling in? | Only for members of US SPVs. Their SSN is reused, not retyped. |
| Are existing SSNs protected? | Not encrypted in this release: they stay in `PAN` as plain text, as today. New screens show only the last 4. |
| Who can accept a declaration? | Whoever may approve KYCs today. |
| Can the gate be overridden? | No. Record a new, accepted declaration. |
| Is this legal advice? | No. Bases, validity periods and limits need US counsel. |

## Design Principle for the Next Phase
- One eligibility check used by every screen, policy and job. No stored "eligible" flag to go stale.
