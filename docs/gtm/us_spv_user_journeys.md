# US SPV: user journeys and key decisions

From an investment opportunity to a filed SPV: who does what, on which screen, and what each decision leads to.

- **For:** a product owner or fund manager new to SPVs.
- **Describes:** what the code does on branch `spv_phase0`, read on 29 Dec 2026, including uncommitted work. The opportunity and interest screens are under review, so labels may move.
- **Not built** marks something designed or suggested that you cannot use today. The full list is in [section 14](#14-designed-or-suggested-not-built).
- **Not legal advice.** Eligibility wording and state filing rules still need review by US counsel.

| If you want | Read |
|---|---|
| The whole idea | Sections 1 to 3 |
| What **you** must do, in pictures | [Role by role](#who-does-what-role-by-role) |
| Who approves what | [Section 4](#4-approvals-at-a-glance) |
| One stage in detail | Sections 5 to 11 |
| What to do when something went wrong | [Section 12](#12-undo-and-exceptions) |
| One page to work from | [Section 15](#15-decision-checklist) |

---

## 1. The whole journey in one picture

**Colours used in the diagrams for each role**

```mermaid
flowchart LR
    A["Investor"]:::inv ~~~ B["Fund staff"]:::staff ~~~ C["Approver"]:::appr ~~~ D["KYC approver"]:::kyc
    E["Company admin"]:::admin ~~~ F["Filings<br/>(Compliance)"]:::comp ~~~ G["CapHive"]:::sys ~~~ H["Stopped, or<br/>take care"]:::stop
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Who does what, in order.** Read down. Each column is a person; an arrow to another column is a handoff.

```mermaid
sequenceDiagram
    box rgb(207,226,255) Investor
    actor I as Investor
    end
    box rgb(209,240,224) Fund staff
    actor S as Staff
    end
    box rgb(255,224,184) Approver
    actor A as Approver
    end
    box rgb(249,208,228) KYC approver
    actor K as KYC approver
    end
    box rgb(226,212,247) Company admin
    actor P as Admin
    end
    box rgb(255,243,176) Filings
    actor F as Compliance
    end
    Note over I,F: Stages 1 to 3: opportunity
    S->>I: Give access, send the deal
    I->>S: Express interest
    S->>A: Ask for approval
    A->>I: Approve (email goes out)
    S->>S: Allocate, then lock
    Note over I,F: Stage 4: create the SPV
    S->>P: Allocations are locked
    P->>P: Preview, Create SPV
    P->>S: SPV is ready
    Note over I,F: Stages 5 and 6: check and sign
    I->>K: Send declaration
    K->>S: Accept: investor may sign
    S->>A: Agreement ready to approve
    A->>S: Approve document
    S->>I: Send for eSign
    I->>F: Sign: filing clock starts
    Note over I,F: Stages 7 and 8, side by side
    S->>A: Capital call ready
    A->>S: Approve call
    S->>I: Send notice
    I->>S: Pay
    F->>F: Confirm date, file
```

Not every handoff sends an alert. [Notifications](#notifications) shows which ones do.

You offer a deal, investors say how much they want, you decide who gets what, and CapHive turns that into an SPV. Then each investor is checked, signs and pays, and you file with the regulators.

```mermaid
flowchart LR
    subgraph O["Opportunity"]
        A["1. Create<br/>opportunity"] --> B["2. Collect<br/>interests"]
        B --> C["3. Approve,<br/>allocate, lock"]
    end
    subgraph S["SPV"]
        D["4. Create<br/>the SPV"] --> E["5. Check each<br/>investor"]
        E --> F["6. Sign"]
        F --> G["7. Call and<br/>receive money"]
        F --> H["8. File with<br/>SEC and states"]
    end
    C --> D
    D -.->|"undo, while nothing<br/>is signed or paid"| C
```

- Stages 7 and 8 run side by side. The filing clock starts at the **first signature**, not at the first payment.
- CapHive does not force the order after stage 4. For example, it lets you call money from someone who has not signed ([section 10](#10-stage-7-capital-calls)).

## 2. Words you need

| Word | Meaning | In our example |
|---|---|---|
| **Opportunity (IO)** | A deal the firm offers to chosen investors | Northstar Robotics |
| **Interest (EOI)** | An investor's "I would like to put in this much". Not binding | Maya asks for $1,000,000 |
| **Raise** | The opportunity's Fund Raise Amount | $2,000,000 |
| **Approved** | The firm accepts the interest. Only approved interests share the raise | Maya, Cedar Ridge, Wei |
| **Verified** (interest) | A manual tick for the firm's own checks. It changes nothing else | |
| **Allocation** | What the investor actually gets | Maya gets $800,000 |
| **Set by hand** | An allocation a person typed. **Allocate** keeps it | |
| **SPV** | A company formed to hold one investment. In CapHive: a fund of type SPV | Northstar Robotics SPV |
| **SPV template** | Settings every new SPV starts with: exemptions, investor cap, fees, documents | |
| **Conversion** | Making an SPV from an opportunity | |
| **Commitment** | An investor's place in the SPV. One is made per allocated interest | Maya, $800,000 |
| **KYC** | The record of who the investor is | |
| **Declaration** | The investor's answers on whether US law lets them invest | "Income over $200,000" |
| **Accredited investor** | Passes the income, wealth or professional test | |
| **Qualified purchaser** | A higher bar, needed only by 3(c)(7) SPVs | |
| **506(b) / 506(c)** | Two routes for a private US offering. 506(c) allows advertising but needs proof that investors qualify | 506(b) |
| **3(c)(1) / 3(c)(7)** | Two reasons an SPV is not regulated as an investment company: few investors, or only qualified purchasers | 3(c)(1) |
| **W-9 / W-8** | Tax forms: W-9 for US persons, W-8 for others | |
| **First sale** | The day the first investor was irrevocably committed. Filing deadlines count from it | 1 Mar 2027 |
| **Form D** | The notice to the US regulator (the SEC) | Due 16 Mar 2027 |
| **State notice** | The notice to each US state where an investor lives | California, New York |
| **CIK** | The SEC's number for the SPV | |
| **Relationship manager (RM)** | Someone who sends interests for their clients | |

## 3. People, and our example

| Person | Role in CapHive | Can do |
|---|---|---|
| **Priya** | Company admin of Juniper Ventures | Create opportunities and SPVs, undo. **Not** approve, unless she also has the Approver role |
| **Arun** | Employee with access and the **Approver** role | Approve interests, documents and capital calls |
| **Dana** | Employee allowed to approve KYCs | Verify KYCs, accept or reject declarations |
| **Sam** | Employee tagged **Compliance**, with update access | Handle filings. Receives the reminders |
| **Maya, Cedar Ridge, Wei, J. Romero** | Investors | Send an interest, a declaration, a tax form; sign; pay |

**Access:** a company admin reaches everything in the firm. Any other employee needs an access right on the opportunity or the SPV.

**The deal:** Northstar Robotics wants $2,000,000. The smallest ticket is $50,000. (People and figures are made up.)

| Investor | Lives in | Asks for | Approved? | Allocated |
|---|---|---|---|---|
| Maya Chen, a person | California | $1,000,000 | Yes | $800,000 |
| Cedar Ridge LLC, a company | New York | $1,000,000 | Yes | $800,000 |
| Wei Tan, a person | Singapore | $500,000 | Yes | $400,000 |
| J. Romero, a person | Texas | $100,000 | No | $0 |
| **Approved total** | | **$2,500,000** | | **$2,000,000** |

Approved interests are 125% of the raise, so each approved investor gets their amount divided by 1.25.

**Switches that must be on**

| Switch | Who sets it | Without it |
|---|---|---|
| `enable_spv` on the firm (off by default) | CapHive support | No SPV menu, no Create SPV |
| Template market set to **US** | Company admin | No Filings tab and no eligibility check for that SPV |
| The US site | CapHive | No declarations, tax forms or signing check. Filings still work |

## Who does what, role by role

One picture per person. Diamonds are decisions; red boxes are where you get stuck. One person can hold several roles.

### Investor

```mermaid
flowchart TD
    A["You get access<br/>to the deal"]:::inv --> B{"Express Interest<br/>button there?"}:::inv
    B -->|"No"| BX["Closed or switched off.<br/>Ask the firm"]:::stop
    B -->|"Yes"| C["Send your amount,<br/>pick your KYC"]:::inv
    C --> D{"Approved<br/>by the firm?"}:::appr
    D -->|"Not yet"| DW["Wait. You can still resize<br/>until the last date"]:::inv
    DW --> D
    D -->|"Yes, by email"| E["SPV appears in your<br/>portal, no email"]:::sys
    E --> F["On your KYC: declaration<br/>and tax form"]:::inv
    F --> G{"Declaration<br/>accepted?"}:::kyc
    G -->|"Rejected"| GX["Read the reason<br/>on your KYC"]:::stop
    GX --> F
    G -->|"Yes"| H["Sign the agreement"]:::inv
    H --> I["Get the call notice<br/>and pay"]:::inv
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

### Fund staff, before the SPV

```mermaid
flowchart TD
    A["Create the<br/>opportunity"]:::staff --> B["Give investors access,<br/>send the deal"]:::staff
    B --> C["Check the Interests tab.<br/>Nobody alerts you"]:::staff
    C --> E{"Treat anyone<br/>differently?"}:::staff
    E -->|"Yes"| F["Set their amount by hand,<br/>before approval"]:::staff
    E -->|"No"| D["Approver approves<br/>the ones you accept"]:::appr
    F --> D
    D --> G["Allocate"]:::staff
    G --> H{"Amounts<br/>right?"}:::staff
    H -->|"No"| E
    H -->|"Yes"| I["Lock Allocations"]:::staff
    I --> J["Company admin<br/>creates the SPV"]:::admin
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
```

An amount can be set by hand only on an unapproved interest, so an approved one must be unapproved first and approved again after.

### Fund staff, after the SPV

```mermaid
flowchart TD
    A["Fill the gaps: signatory<br/>emails, missing KYCs"]:::staff --> B{"Is the member<br/>Eligible?"}:::staff
    B -->|"Blocked"| BX["Chase the KYC<br/>or declaration"]:::stop
    B -->|"Needs review"| BK["Ask the<br/>KYC approver"]:::kyc
    BX --> B
    BK --> B
    B -->|"Yes"| C["Generate the<br/>agreement"]:::staff
    C --> D["Approver approves<br/>the document"]:::appr
    D --> E["Send for eSign"]:::staff
    E --> F{"Signed?"}:::inv
    F -->|"No"| FX["Remind. Do not<br/>call money yet"]:::stop
    FX --> F
    F -->|"Yes"| G["Create the call<br/>and notices"]:::staff
    G --> H["Approver approves<br/>notices and call"]:::appr
    H --> I["Send notices,<br/>verify payments"]:::staff
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

"Do not call money yet" is advice: CapHive does not stop you.

### Approver

```mermaid
flowchart TD
    Q{"What needs<br/>approving?"}:::appr
    Q -->|"Interest"| A{"Is it from an RM<br/>without a KYC?"}:::appr
    A -->|"Yes"| AX["Approve is greyed out.<br/>Staff add the KYC"]:::stop
    A -->|"No"| AY["Approve: shares the raise,<br/>investor is emailed"]:::appr
    Q -->|"Document"| B{"Terms and<br/>names right?"}:::appr
    B -->|"No"| BX["Staff fix and<br/>generate again"]:::staff
    B -->|"Yes"| BY["Approve: can be signed,<br/>investor can see it"]:::appr
    Q -->|"Capital call"| C{"Notices approved?<br/>Members checked?"}:::appr
    C -->|"No"| CX["Approve notices first.<br/>Check members yourself"]:::stop
    C -->|"Yes"| CY["Approve: notices<br/>may go out"]:::appr
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

### KYC approver

```mermaid
flowchart TD
    A["Bell: a declaration<br/>was sent"]:::sys --> B{"Do the answers and<br/>evidence hold up?"}:::kyc
    B -->|"No"| BX["Reject with a reason.<br/>Member is Blocked"]:::stop
    BX --> BI["Investor sends<br/>a new one"]:::inv
    BI --> B
    B -->|"Yes"| C["Accept. Set owners to count<br/>and any exclusions"]:::kyc
    C --> D{"AML result?"}:::kyc
    D -->|"Possible match"| E["Look into it. If cleared,<br/>record No Match and why"]:::kyc
    D -->|"Clear"| F["Verify the KYC<br/>if not yet verified"]:::kyc
    E --> F
    F --> G["Staff can generate and<br/>send the agreement"]:::staff
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

### Company admin

```mermaid
flowchart TD
    A["Set up the SPV<br/>template, once"]:::admin --> B["Open Create SPV,<br/>read the preview"]:::admin
    B --> C{"Any<br/>blockers?"}:::admin
    C -->|"Yes"| CX["Staff fix the interests,<br/>allocations or lock"]:::staff
    CX --> B
    C -->|"No"| D{"Happy with warnings<br/>and Left out?"}:::admin
    D -->|"No"| CX
    D -->|"Yes"| E["Create SPV"]:::admin
    E --> F{"Anything<br/>wrong in it?"}:::admin
    F -->|"No"| G["Hand over<br/>to staff"]:::staff
    F -->|"Yes, and nothing<br/>signed or paid"| H["Undo creation"]:::admin
    H --> CX
    F -->|"Yes, but signed<br/>or paid"| X["Too late to undo.<br/>Correct the SPV itself"]:::stop
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

### Whoever handles filings

```mermaid
flowchart TD
    A["Alert: first sale date<br/>to confirm"]:::sys --> B{"Is the date<br/>right?"}:::comp
    B -->|"Yes, or enter<br/>another"| C["Due dates appear.<br/>Add CIK and amount"]:::comp
    B -->|"Not a sale"| BX["Wait for the<br/>next signature"]:::comp
    C --> D{"Is each<br/>filing owed?"}:::comp
    D -->|"No"| DX["Mark Not required.<br/>Cannot be taken back"]:::stop
    D -->|"Yes"| E["File with the SEC or state,<br/>outside CapHive"]:::comp
    E --> F["Upload proof"]:::comp
    F --> G{"Form D matches<br/>the SEC record?"}:::sys
    G -->|"Differs"| GX["Ask your lawyer:<br/>amend or correct"]:::stop
    G -->|"Yes"| H{"Still taking<br/>investors?"}:::comp
    H -->|"Yes"| I["Next amendment or<br/>renewal appears"]:::sys
    H -->|"No"| J["Mark offering<br/>closed"]:::comp
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

---

## 4. Approvals at a glance

```mermaid
flowchart LR
    A["Approver role"]:::appr --> A1["Interest"]:::appr
    A --> A2["Generated document"]:::appr
    A --> A3["Capital call"]:::appr
    K["KYC approver"]:::kyc --> K1["KYC"]:::kyc
    K --> K2["Eligibility declaration"]:::kyc
    N["No approval asked"]:::stop --> N1["Admin: create or<br/>undo the SPV"]:::admin
    N --> N2["Staff: allocate, set by hand,<br/>tick Approved in a row"]:::staff
    N --> N3["Staff: send to sign,<br/>verify a payment"]:::staff
    N --> N4["Staff: first sale date,<br/>proof, close offering"]:::comp
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

### Needs a named approver

| What | Who may approve | What approving does | Can it be taken back? |
|---|---|---|---|
| Interest (EOI) | **Approver** role, with update access to the opportunity | Lets it share the raise. Emails the investor | Yes, **UnApprove**, until the SPV exists |
| Generated document | **Approver** role, with update access | Lets it be sent to sign, and lets the investor see it | Yes, Unapprove |
| KYC | **KYC approver**: a company admin, or an employee with Investor KYC Approve | Marks the investor verified. Commitment documents need it by default | Yes, UnVerify |
| Eligibility declaration | **KYC approver**. Never the investor, nor CapHive support signed in as staff | Opens the way to signing for 12 months | No. A new declaration replaces it |
| Capital call | **Approver** role, with update access | Allows notices to go out and payments to be verified. Sends no email | Yes, Unapprove |

- **Being a company admin is not enough** for interests, documents and calls. The Approver role is separate.
- If the firm's maker-checker setting is on, whoever prepared a capital call cannot approve it. It is off by default.

### Needs no approval today

| Action | Who may do it | Worth knowing |
|---|---|---|
| Ticking **Approved** in an allocation row | Any employee with update access | It gives the same approval **without the Approver role** ([stage 3](#stage-3-traps)) |
| Running Allocate, setting an amount by hand | Any employee with update access | One person can decide who gets what |
| Unlocking allocations | Any employee with update access | Until the SPV exists |
| **Creating the SPV**, and undoing it | One company admin | No second person is asked |
| Sending an approved document to sign | Anyone who may update the document | The eligibility check still applies |
| Verifying a payment | Any employee with update access to the SPV | Can email the investor |
| Confirming the first sale date, uploading proof, "Not required", closing the offering | Any employee with update access to the SPV | These drive legal deadlines |
| Changing the firm's rule for a state | Company admin | Moves the dates of filings not yet filed |

---

## 5. Stage 1: create the opportunity

**Who:** Priya, or an employee allowed to create. **Screen:** Opportunities, **New Investment Opportunity** (`/investment_opportunities/new`).

```mermaid
flowchart LR
    A["Enter raise, ticket,<br/>date, currency"]:::staff --> B["Add documents,<br/>Preview"]:::staff
    B --> C["Give access<br/>rights"]:::staff
    C --> D{"Right people under<br/>View Who Gets Notified?"}:::staff
    D -->|"No"| C
    D -->|"Yes"| E["Send. Cannot<br/>be recalled"]:::stop
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

1. Enter the company name, raise, smallest ticket, last date and currency.
2. Add documents and content. Use **Preview** to see the investor's page.
3. Under **Manage › Access Rights**, choose which investors may see it.
4. Choose **Notifications › Send Investment Opportunity Open : To LPs**. Check **View Who Gets Notified** first.

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| Who may see the deal | Named investors, a category, or a tag | Only they can see it and send an interest | Yes | Staff with update access |
| Last date | Any date | Investors may send or resize up to and including that day. After it, only staff may add | Yes | Same |
| Currency | USD for a US SPV | The SPV takes it. With another currency the Form D amount is not compared | Fix it before converting | Same |
| Show Express Interest | On or off | Off hides the button. It does not refuse an interest | Yes | Same |
| Shareable | On or off | On: a link that works for 7 days without signing in | Yes | Same |
| Tell investors | Send now, or later | Emails contacts of investors with access | **No**, an email cannot be recalled | Same |

**What blocks you:** the name, raise, smallest ticket, currency and last date are required, and amounts must be above zero.

## 6. Stage 2: collect interests

**Who:** the investor, their RM, or staff for them. **Screen:** the opportunity's preview, **Express Interest**; staff use the **Interests** tab.

```mermaid
sequenceDiagram
    actor M as Maya (investor)
    participant C as CapHive
    actor A as Arun (Approver)
    M->>C: Express Interest, $1,000,000
    C->>C: Check amount, last date and lock
    C-->>M: Interest saved, not approved
    Note over C,A: Staff are not told. They must look.
    A->>C: Approve
    C-->>M: Email and bell: approved
    Note over M,C: Maya can no longer edit it
```

**What you do with a new interest**

```mermaid
flowchart LR
    A["New interest"]:::inv --> B{"Accept<br/>it?"}:::staff
    B -->|"No"| BX["Leave it unapproved.<br/>It gets nothing"]:::sys
    B -->|"Yes"| C{"Need the<br/>data room?"}:::staff
    C -->|"Yes"| D["Show it now, not<br/>after approval"]:::staff
    C -->|"No"| E["Approver presses<br/>Approve"]:::appr
    D --> E
    E --> F["Investor emailed,<br/>cannot edit"]:::sys
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| Amount | From the smallest ticket up to the full raise | Changing it clears any approval | Yes, while unapproved and open | Investor or staff |
| Which KYC | Pick one, or leave blank | It is carried into the SPV. Blank: the investor's latest verified KYC is used, else the latest | Not from the interest once approved | Investor or staff |
| Approve | Approve, or leave it | Approved: shares the raise, and the investor is emailed | Yes, but approving again emails again | Approver |
| Data room | Show or Hide | Shows the private documents section to that investor | Only while **unapproved**, so decide first | Staff with update access |
| Lock EOIs | Lock or Unlock | Locked: nobody can add an interest, staff included | Yes | Staff with update access |

**What blocks you**

```mermaid
flowchart TD
    A["Send an interest"]:::inv --> B{"EOIs locked, or<br/>an SPV exists?"}:::sys
    B -->|"Yes"| X["Nobody can add one,<br/>staff included"]:::stop
    B -->|"No"| C{"Past the<br/>last date?"}:::sys
    C -->|"Yes"| Y["Only staff<br/>can add it"]:::staff
    C -->|"No"| D{"Between smallest ticket<br/>and full raise?"}:::sys
    Y --> D
    D -->|"No"| Z["Refused. Change<br/>the amount"]:::stop
    D -->|"Yes"| E["Saved, waiting<br/>for approval"]:::sys
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

| Message or sign | Why | What to do |
|---|---|---|
| "Should be greater than…" or "less than…" | Outside the smallest ticket and the raise. The exact limits are allowed | Change the amount |
| No Express Interest button | Locked, past the last date, switched off, or an SPV exists | Staff may add a late one, unless it is locked or frozen |
| "expressions of interest are closed" | An investor tried to resize after closing | Staff change it |
| Approve is greyed out | An RM's interest has no KYC | Add the KYC |
| No Edit button | It is approved | An Approver unapproves it first |

**Interests sent by an RM:** pressing **Approve** also creates the client as an investor of your firm and moves the KYC to them.

### The life of an interest

```mermaid
stateDiagram-v2
    state "Not approved" as N
    state "Approved, nothing allocated" as P
    state "Approved and allocated" as L
    state "In an SPV, frozen" as F
    [*] --> N: sent
    N --> N: resized
    N --> P: Approve
    P --> N: UnApprove
    P --> L: Allocate
    L --> N: UnApprove
    L --> F: Create SPV
    F --> L: Undo creation
    N --> [*]: deleted by staff
```

## 7. Stage 3: allocate and lock

**Who:** staff with update access. **Screen:** the opportunity's **Allocation** menu; rows are under **View Allocations** (`/investment_opportunities/:id/finalize_allocation`).

```mermaid
flowchart TD
    A["Decide which interests<br/>you accept"] --> B{"Anyone to treat<br/>differently?"}
    B -->|"Yes"| C["Set their amount<br/>by hand, before approval"]
    B -->|"No"| D["Approver approves them,<br/>then you Allocate"]
    C --> D
    D --> E{"Happy with<br/>the amounts?"}
    E -->|"No"| B
    E -->|"Yes"| F["Lock Allocations"]
    F --> G["Optional: tell investors<br/>it is allocated"]
    F --> H["Create SPV"]
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    class A,B,C,E,F,G staff
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    class D appr
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    class H admin
```

**How Allocate shares the raise**

```mermaid
flowchart LR
    A["Raise<br/>$2,000,000"]:::sys --> B["First: hand-set amounts<br/>Wei $500,000"]:::staff
    A --> C["Then: what is left<br/>$1,500,000"]:::sys
    C --> D["Maya $750,000<br/>asked $1,000,000"]:::inv
    C --> E["Cedar Ridge $750,000<br/>asked $1,000,000"]:::inv
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

| Case | Maya | Cedar Ridge | Wei | Total |
|---|---|---|---|---|
| Asked | $1,000,000 | $1,000,000 | $500,000 | $2,500,000 |
| Nothing set by hand: everyone in proportion | $800,000 | $800,000 | $400,000 | $2,000,000 |
| Wei set by hand at $500,000: the others share $1,500,000 | $750,000 | $750,000 | **$500,000** | $2,000,000 |

If approved interests come to less than the raise, each gets the full amount they asked for.

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| How to share | In proportion, or some by hand | Hand-set amounts are kept and the rest is shared among the others | Yes: **Use Calculated**, then Allocate | Staff with update access |
| Lock Allocations | Lock or keep open | Locked: no running, setting or clearing. **Create SPV needs it** | Yes, until the SPV exists | Lock is shown to those who can create an SPV; anyone with update access can unlock |
| Tell investors | Send "allocated", or not | Emails contacts of **all** investors with access, not only those allocated | **No** | Staff with update access |

**What blocks you**

| Message | Why | What to do |
|---|---|---|
| "Allocations are locked" | Someone locked them | Unlock, change, lock again |
| "should be at most…" | Hand-set amounts together would pass the raise | Lower one |
| "Allocations set by hand are more than the fund raise amount" | The raise was lowered afterwards | Change or clear some |
| No Edit on a row | The interest is approved | Unapprove, set, approve. The investor is emailed again |

### Stage 3 traps

```mermaid
flowchart LR
    A{"How is it<br/>approved?"}:::staff -->|"Approve button"| B["Needs the Approver role"]:::appr
    B --> C["An RM's client becomes<br/>an investor"]:::sys
    C --> D["Create SPV works"]:::sys
    A -->|"Tick in the row"| E["Any staff with<br/>update access"]:::staff
    E --> F["An RM's client is<br/>not created"]:::stop
    F --> G["Create SPV refuses<br/>for that client"]:::stop
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

- **The tick is an approval.** Ticking **Approved** in the row form needs no Approver role. For an RM's interest it also skips creating the client, and Create SPV then refuses until it is approved properly.
- **A hand-set amount holds its share even when unapproved.** Set J. Romero to $100,000 without approving, and the others share $1,900,000. The SPV leaves Romero out, so it is $100,000 short.
- **A hand-set amount can be more than the investor asked for.** Only the raise limits it.
- **Investors see their allocation as soon as it is worked out**, before you lock it or tell them.

## 8. Stage 4: create the SPV

**Who:** a company admin. **Screen:** **Allocation › Create SPV** (`/investment_opportunities/:id/spv_conversion/new`).

**What turns into what**

```mermaid
flowchart LR
    A["Opportunity<br/>Northstar Robotics"]:::staff --> B["SPV<br/>Northstar Robotics SPV"]:::admin
    C["Allocated interest<br/>Maya $800,000"]:::inv --> D["Commitment<br/>Maya $800,000"]:::admin
    E["KYC on the interest"]:::inv --> F["KYC on the commitment"]:::admin
    G["SPV template"]:::admin --> H["Exemptions, cap, fees,<br/>document templates"]:::admin
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
```

### First, a template (once)

**Funds › SPVs › Templates** (`/spv_templates`). Its values are copied, so changing it later never changes SPVs already made.

```mermaid
flowchart LR
    A["SPV template"]:::admin --> B{"Market"}:::admin
    B -->|"US"| B1["Filings, and eligibility<br/>check on the US site"]:::comp
    B -->|"None"| B2["Neither"]:::sys
    A --> C{"Company<br/>exemption"}:::admin
    C -->|"3(c)(1)"| C1["Few investors:<br/>watch the limit"]:::staff
    C -->|"3(c)(7)"| C2["Everyone must be a<br/>qualified purchaser"]:::kyc
    A --> D{"Offering<br/>exemption"}:::admin
    D -->|"506(b)"| D1["No extra reminder"]:::sys
    D -->|"506(c)"| D2["Reviewer reminded to<br/>check evidence"]:::kyc
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

| Decision | Options | Consequence |
|---|---|---|
| Market | US or none | US turns on filings and, on the US site, the eligibility check |
| Offering exemption | 506(b) or 506(c) | 506(c): the members tab reminds the reviewer to check evidence. It does not block |
| Company exemption | 3(c)(1) or 3(c)(7) | 3(c)(7): every member must be a qualified purchaser |
| Investor cap | A number, or blank | Creation is refused above it. Blank means no cap here, though the 3(c)(1) members tab still measures against 100 |
| Fees and carry | Percentages | Saved on the SPV's unit class |
| Copy documents from | One of your funds, or none | Copies its commitment, call, statement and distribution templates |

**Once the SPV exists, no screen changes the exemptions, the cap or the tax number (EIN).** Check the template first. If it is wrong, undo and create again.

### Then the preview and the button

```mermaid
sequenceDiagram
    actor P as Priya (company admin)
    participant V as Preview
    participant J as Background job
    P->>V: Create SPV
    V-->>P: Who gets what, blockers, warnings
    Note over P,V: Nothing is saved yet
    P->>V: Confirm in the popup
    V->>J: Start
    J->>J: Check permissions and blockers again
    alt All good
        J-->>P: SPV created with 3 commitments
    else Something is wrong
        J-->>P: Not created, with the reason. Nothing saved
    end
    Note over P,J: Investors get no email, but see the SPV in their portal
```

For Northstar: three commitments totalling $2,000,000. J. Romero is listed under **Left out**, "Not approved".

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| Go now, or fix warnings first | Create, or go back | A warning never stops you, but a missing KYC blocks signing later on a US SPV | Yes, by undo | Company admin |
| SPV name | Any name not already used | The Form D check compares it with the filed issuer name | Editable on the fund | Same |
| Commitment date | Any date | Goes on every commitment. Used for filing dates until an investor's signed copy exists | Editable on each commitment | Same |
| Which template | An active one | Sets the exemptions, cap, fees and documents | Only by undo | Same |

**Blockers and warnings**

```mermaid
flowchart TD
    A{"Allocations<br/>locked?"}:::admin -->|"No"| X["Fix it first"]:::stop
    A -->|"Yes"| B{"An approved interest<br/>has an allocation?"}:::admin
    B -->|"No"| X
    B -->|"Yes"| C{"Within the cap, name free,<br/>template and date set?"}:::admin
    C -->|"No"| X
    C -->|"Yes"| D{"Every investor has<br/>a verified KYC?"}:::admin
    D -->|"Yes"| E["Create SPV"]:::admin
    D -->|"No, only a warning"| F["You may create. Fix the KYC<br/>before signing"]:::staff
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

| Blocks creation | Only warns |
|---|---|
| Allocations not locked | No KYC, or KYC not verified |
| No approved interest has an allocation | An investor has more than one KYC |
| More investors than the cap; those over it are named | Two interests from one investor (two commitments, one place under the cap) |
| The name is taken, or this opportunity already has an SPV | Total is above the raise |
| No template or no commitment date | |
| An RM's client was never created as an investor | |
| One of the firm's own validation rules refuses a commitment; found when the job runs | |

**What freezes:** interests cannot be added, edited, approved, unapproved or deleted. Allocations cannot be run, changed or unlocked. The opportunity cannot be deleted. Its text and notices still work.

**Without an opportunity:** **Funds › SPVs › New SPV** makes an empty SPV, where you add commitments yourself. It is the only screen where you can enter the EIN. Undo creation is not offered for it.

### The life of a conversion

```mermaid
stateDiagram-v2
    state "Being created" as P
    state "SPV exists, opportunity frozen" as C
    state "Failed, nothing saved" as F
    state "Undone, opportunity open again" as U
    [*] --> P: confirmed
    P --> P: Retry, offered after 15 minutes
    P --> C: all commitments made
    P --> F: any one refused
    F --> [*]: fix, then create again
    C --> U: Undo creation
    U --> [*]: change, then create again
```

## 9. Stages 5 and 6: check each investor, then sign

### Before you start: what conversion does not fill in

| Missing | Where to add it |
|---|---|
| Investor signatory emails | Each commitment |
| Fund signatory emails | The SPV's edit form |
| A KYC, where the preview warned of none | Create it, then link it on the commitment |

### Stage 5: is this investor allowed in?

**Screens:** the KYC page, card **Eligibility and tax**; the SPV page, tab **Members eligibility**. US site only.

1. The investor, or staff for them, opens the KYC and chooses **Complete declaration**. Investors are not asked automatically.
2. KYC approvers get a bell alert when an investor sends one.
3. Dana presses **Accept** or **Reject**.
4. Someone adds a W-9 or W-8 with **Add tax form**.

```mermaid
flowchart TD
    A{"KYC on the<br/>commitment?"} -->|"No"| X["Blocked"]
    A -->|"Yes"| B{"Declaration?"}
    B -->|"None, rejected<br/>or expired"| X
    B -->|"Waiting"| R["Needs review"]
    B -->|"Accepted"| C{"Qualifies for<br/>this SPV?"}
    C -->|"No"| X
    C -->|"Yes"| D{"Sanctions and<br/>AML check clear?"}
    D -->|"Possible match, or company<br/>screened as a person"| R
    D -->|"Clear, or not<br/>screened yet"| E["Eligible"]
    E --> S["May be sent<br/>documents to sign"]
```

"Qualifies" means: has an accredited basis, has disclosed no securities conviction or ban, and is a qualified purchaser if the SPV is 3(c)(7).

**A member is not Eligible: who acts?**

```mermaid
flowchart LR
    A["Blocked"]:::stop --> B{"Why?"}:::staff
    B -->|"No KYC linked"| B1["Staff link one on<br/>the commitment"]:::staff
    B -->|"No declaration,<br/>rejected or expired"| B2["Investor or staff<br/>send a new one"]:::inv
    B -->|"Does not qualify"| B3["Cannot join as<br/>things stand"]:::stop
    C["Needs review"]:::kyc --> D{"Why?"}:::staff
    D -->|"Declaration waiting"| D1["KYC approver<br/>accepts or rejects"]:::kyc
    D -->|"AML check"| D2["KYC approver<br/>records the result"]:::kyc
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| The declaration | Accept or Reject with a reason | Accept: valid 12 months, for every US SPV this KYC is in. Reject: Blocked, even if an older one was accepted | **No**, but a new declaration can be recorded | KYC approver |
| Owners to count (companies) | 1 or more | How many places the company takes towards the investor limit | Only by a new declaration | KYC approver, on accepting |
| Leave out of the investor count | Yes or no | For knowledgeable employees of the manager | Same | Same |
| The manager or its affiliate | Yes or no | Leaves its money out of the retirement-plan share | Same | Same |
| AML result | Record "No Match" with a reason, or not | Clears "Needs review" | A new result can be recorded | KYC approver, with AML on for the firm |

**Worked cases**

| Investor | What happens | Result |
|---|---|---|
| Maya | Declares "Income", Dana accepts | Eligible. "No tax form" is only a warning |
| Cedar Ridge | Accepted, but its AML check went out as a person's | Needs review, until Dana records the result by hand |
| Wei | Declaration not sent yet | Blocked |

**Limits only warn.** The tab shows "near" at 90% of the investor limit and "over" above it. Retirement money shows "near" at 20% and "over" at 25%. Neither stops anything. After creation, commitments added by hand are not refused at the cap.

### Stage 6: sign

```mermaid
sequenceDiagram
    actor S as Staff
    actor A as Arun (Approver)
    participant C as CapHive
    participant E as E-sign provider
    actor M as Maya
    S->>C: Generate Documents on the commitment
    C-->>S: Agreement, not approved
    A->>C: Approve the document
    S->>C: Send for eSign
    C->>C: Is Maya eligible?
    alt Not eligible
        C-->>S: Not sent, with the reason
    else Eligible
        C->>E: Send
        E-->>M: Request to sign
        M->>E: Signs
        E->>C: Everyone has signed
        C->>C: Keep the signed copy
    end
    Note over C: This signed copy later suggests the first sale date
```

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| Approve the document | Approve, or fix and regenerate | Only an approved document can go out | Yes | Approver |
| Send now, or wait | One document, or a whole folder | A folder send skips the members who are not eligible and names them | A company admin can cancel what is out | Whoever may update the document; folders: company admin |
| Who signs last | You set the signers | The signed copy is made when the **last** person signs, so a late countersignature moves the suggested first sale date | You can enter another date | Staff |

**What blocks you**

```mermaid
flowchart TD
    A{"Generate Documents<br/>shown?"}:::staff -->|"No"| A1["KYC approver<br/>verifies the KYC"]:::kyc
    A -->|"Yes"| B{"Document<br/>approved?"}:::staff
    B -->|"No"| B1["Approver<br/>approves it"]:::appr
    B -->|"Yes"| C{"Member<br/>Eligible?"}:::staff
    C -->|"No"| C1["Go back to stage 5.<br/>The reason is shown"]:::stop
    C -->|"Yes"| D{"Every signer<br/>has an email?"}:::staff
    D -->|"No"| D1["Staff add it on the<br/>commitment or SPV"]:::staff
    D -->|"Yes"| E["Send for eSign"]:::staff
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

| Sign | Why |
|---|---|
| Generate Documents missing | No verified KYC. A template can be set to allow an unverified one |
| No Send button, reason shown | The member is not Eligible |
| No Send button, no reason | Not approved, a signer has no email, or it is already out |

- The check covers documents of the **commitment**. Documents attached to the SPV itself or to a remittance are not checked.
- A document already out stays out when a declaration expires, and can still be signed.
- **One signature is enough to end undo**, even if others are waiting.

## 10. Stage 7: capital calls

**Who:** staff with access to the SPV. **Screen:** the SPV, **Cash Flows › Calls**. It works as on any fund: see the [action and email reference](../user_guides/capital_call_actions_and_notifications_matrix.md).

```mermaid
flowchart TD
    A["Create call<br/>100%"] --> B["Generate and<br/>approve notices"]
    B --> C["Approver<br/>approves call"]
    C --> D["Send notices"]
    D --> E["Money<br/>arrives"]
    E --> F["Record and<br/>verify payment"]
    F --> G["Investor gets<br/>confirmation"]
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    class A,B,D,F staff
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    class C appr
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    class E inv
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    class G sys
```

**Who hands to whom**

```mermaid
sequenceDiagram
    actor S as Staff
    actor A as Arun (Approver)
    actor M as Maya
    S->>S: Create call, 100%
    S->>A: Notices and call ready
    A->>S: Approve notices, then the call
    S->>M: Send notice, $800,000 due
    M->>S: Pays by bank transfer
    S->>S: Record and verify payment
    S-->>M: Confirmation, if the call is set to
```

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| How much to call | Up to 100% | At 100%, Maya owes $800,000 | Edit; once sent, investors hold the old notice | Staff who can create or update |
| Who is in the call | Closes; leave out investors | Those left out owe nothing in this call | Exclusions are fixed when the call is created | Same |
| Approve the call | Approve, or fix | Needed before notices and verifying. Refused while a generated notice is unapproved | Yes | Approver |
| Send notices | Send, or wait | Emails each investor's contacts | **No** | Staff with update access |
| Verify a payment | Verify or not | Confirms receipt, and emails the investor if the call is set to | Yes, but the email has gone | Staff with update access |

**Watch out**

**Check each member yourself before you create the call**

```mermaid
flowchart LR
    A{"Has the member<br/>signed?"}:::staff -->|"Yes"| B{"Is the member<br/>Eligible?"}:::staff
    A -->|"No"| X["Leave out of the call.<br/>CapHive will not stop you"]:::stop
    B -->|"No"| X
    B -->|"Yes"| C["Include in<br/>the call"]:::staff
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

Exclusions are fixed when the call is created, so check first.

- **Nothing checks signature or eligibility.** Wei, still Blocked, is included in the call and can pay. Look at Members eligibility before you approve it.
- **The first payment ends undo**, even before it is verified.

## 11. Stage 8: filings

**Who:** staff who can update the SPV. **Screens:** the SPV's **Filings** tab, and **Funds › Filings** (`/spv_filings`) for all SPVs. Rules are under **State rules**.

**CapHive tracks, reminds and checks. It does not file.** You or your lawyer do.

```mermaid
flowchart TD
    A["First document<br/>fully signed"] --> B["CapHive suggests<br/>the first sale date"]
    B --> C{"You decide"}
    C -->|"Confirm"| D["Form D and state<br/>notices, with dates"]
    C -->|"Another date"| D
    C -->|"Not a sale"| B
    D --> E["File outside<br/>CapHive"]
    E --> F["Upload proof"]
    F --> G["Form D compared<br/>with SEC record"]
    F --> H["Next amendment<br/>or renewal appears"]
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    class A inv
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    class B,G,H,D sys
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    class C,E,F comp
```

The suggestion is made by a **nightly job**, not at the moment of signing. **Refresh filings** does it at once. If nothing was e-signed, enter the date yourself.

**Our example**

```mermaid
flowchart LR
    A["Maya signs<br/>Mon 1 Mar 2027"]:::inv --> B["Form D<br/>due Tue 16 Mar"]:::comp
    A --> C["California notice<br/>due Tue 16 Mar"]:::comp
    D["Cedar Ridge signs<br/>Thu 4 Mar"]:::inv --> E["New York notice<br/>due Fri 19 Mar"]:::comp
    F["Wei signs"]:::inv --> G["Outside the US:<br/>no state notice"]:::sys
    B --> H["Filed 12 Mar 2027"]:::comp
    H --> I["Amendment<br/>due 12 Mar 2028"]:::comp
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

| Filing | Why | Counts from | Due |
|---|---|---|---|
| Form D | Maya's agreement was fully signed on Mon 1 Mar 2027 | 1 Mar | **Tue 16 Mar 2027** |
| California notice | Maya lives there | 1 Mar | Tue 16 Mar 2027 |
| New York notice | Cedar Ridge, fully signed Thu 4 Mar | 4 Mar | Fri 19 Mar 2027 |
| Singapore | Wei is outside the US | | No state notice |
| Form D amendment 1 | One year after filing on 12 Mar 2027, while the offering is open | 12 Mar 2027 | 12 Mar 2028 |

- Form D and notice dates on a weekend or US holiday move to the next working day. Amendments and renewals do not move.
- A member who has not signed is still counted. Until Cedar Ridge signs, New York is dated from its commitment date, or from the first sale if that is later.
- The state is taken from the KYC when the sale is recorded. A later move changes nothing.
- The 15 days for California and New York are researched defaults, still marked **Pending legal review**.

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| First sale date | Confirm, use another date, or "Not a sale" | Every deadline counts from it. Confirming late does **not** give more time | The date can be changed with a reason. "Not a sale" cannot be undone on screen | Staff who can update the SPV |
| Filing details | CIK and offering amount | No CIK, no SEC check. No amount, amount not compared | Yes | Same |
| Upload proof | A PDF, PNG or JPG up to 20 MB, the date, who filed; accession number for Form D | Status becomes Evidenced and its dates stop moving | Proof can be replaced; it does not go back to open | Same |
| Not required | Mark with a reason, or keep | Reminders stop | **No**, not on screen | Same |
| Differs | Amend, correct CapHive, or leave it | CapHive shows the difference and does not decide. Ask your lawyer | Check again | Same |
| Mark offering closed | Close or keep open | No more amendments or renewals. What is still owed stays due | **No**, not on screen | Same |
| Your own state rule | Use the default or your own | Moves the dates of filings not yet filed | Add a newer rule | Company admin |

**What blocks you**

| Message or sign | Why |
|---|---|
| "Confirm the first sale date first" | Dates are provisional, so proof is not accepted yet |
| "No country or US state for…" | That KYC is incomplete, so a state notice may be missing from the list |
| "Assumed — check rule" | CapHive has no clear rule for that state and used 15 days |
| "The SEC has no matching Form D yet" | Check the number, or try again tomorrow |

### The life of a filing

```mermaid
stateDiagram-v2
    state "Scheduled, due in over 30 days" as S
    state "Due, within 30 days" as D
    state "Overdue" as O
    state "Evidenced, proof uploaded" as E
    state "Verified against SEC record" as V
    state "Differs from SEC record" as X
    state "Not required" as N
    [*] --> S
    S --> D: time passes
    D --> O: due date passes
    S --> E: proof
    D --> E: proof
    O --> E: proof, late
    E --> V: Form D matches
    E --> X: Form D does not match
    V --> X: later check
    X --> V: later check
    S --> N: marked, or no longer owed
    D --> N: marked, or no longer owed
    O --> N: marked, or no longer owed
```

**What each status asks of you**

```mermaid
flowchart LR
    A["Scheduled"]:::sys --> A1["Prepare. Nothing<br/>due for 30 days"]:::comp
    B["Due"]:::comp --> B1["File outside CapHive,<br/>upload proof"]:::comp
    C["Overdue"]:::stop --> C1["File now, tell<br/>your lawyer"]:::stop
    D["Evidenced"]:::sys --> D1["Form D: wait for the SEC check.<br/>State notice: done"]:::sys
    E["Verified"]:::sys --> E1["Done"]:::sys
    F["Differs"]:::stop --> F1["Amend, or correct<br/>CapHive"]:::comp
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

- A Form D filed without telling CapHive can still be found: the weekly SEC check moves it straight to Verified or Differs. It needs the CIK.
- State notices have no public record to compare with, so they stop at Evidenced.

## 12. Undo and exceptions

**Steps you cannot take back**

```mermaid
flowchart LR
    A["Email sent"]:::staff --> A1["Cannot be recalled"]:::stop
    B["First signature<br/>or first payment"]:::inv --> B1["Undo creation<br/>is over"]:::stop
    C["Declaration accepted<br/>or rejected"]:::kyc --> C1["Only a new declaration<br/>replaces it"]:::stop
    D["Filing marked<br/>Not required"]:::comp --> D1["Reminders stop<br/>for good"]:::stop
    E["Offering marked<br/>closed"]:::comp --> E1["No more amendments<br/>or renewals"]:::stop
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Undo creation** is on the SPV page, under **SPV details**. A company admin can use it.

```mermaid
flowchart TD
    A["Undo creation"] --> B{"Any money<br/>received?"}
    B -->|"Yes"| X["Refused"]
    B -->|"No"| C{"Units, ledger entries,<br/>distributions or commitments<br/>added by hand?"}
    C -->|"Yes"| X
    C -->|"No"| D{"Has anyone<br/>signed?"}
    D -->|"Yes"| X
    D -->|"No"| E["SPV, commitments and<br/>unpaid calls removed"]
    E --> F["Opportunity can change again.<br/>Allocations stay locked"]
```

| Kept | Removed | Not done for you |
|---|---|---|
| Investors, KYCs, declarations, interests | The SPV, its commitments, unpaid calls | Nobody is told. If call notices went out, tell investors yourself |

**Undo does not look at filings.** If everyone signed on paper and no money is recorded, it is allowed even after you confirmed a first sale date or uploaded proof of a filed Form D. Do not undo then.

**Something is wrong. Where do I go?**

```mermaid
flowchart TD
    A{"Does the SPV<br/>exist yet?"}:::staff -->|"No"| B["Unlock, fix,<br/>allocate, lock"]:::staff
    A -->|"Yes"| C{"Signed, paid, or<br/>records added?"}:::admin
    C -->|"Yes"| D["Correct the SPV itself,<br/>with your lawyer"]:::stop
    C -->|"No"| E{"Proof of a filing<br/>uploaded?"}:::comp
    E -->|"Yes"| F["Do not undo, even though<br/>CapHive allows it"]:::stop
    E -->|"No"| G["Admin: Undo creation"]:::admin
    G --> B
    B --> H["Admin: create<br/>it again"]:::admin
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

| Situation | What to do today |
|---|---|
| Wrong amount, nothing signed or paid | Undo, unlock, fix, lock, create again |
| Wrong amount, already signed or paid | Undo is refused. Correct the commitment on the SPV, with your lawyer's advice |
| Wrong exemption, cap or EIN | Undo and create again while you can. After that, ask CapHive support |
| An investor drops out before the SPV | An Approver unapproves; run Allocate again |
| A late investor, after the SPV | Add a commitment to the SPV by hand. The cap is not enforced, and undo is no longer possible |
| Creation failed | Nothing was saved. Read the reason, fix, create again |
| Creation still running after 15 minutes | Press **Retry** on the status page |
| Declaration rejected or expired | Record a new one. Documents already out stay out |
| Investor removed from the SPV | Their state's open notice becomes Not required if nobody else there invested |

## 13. What investors see, and who is told

### What investors see

```mermaid
flowchart TD
    A["Deal<br/>preview"]:::inv --> B["Own interest and<br/>allocation"]:::inv
    B --> C["The SPV in<br/>the portal"]:::inv
    C --> D["Own declaration<br/>and tax form"]:::inv
    D --> E["Own approved<br/>documents"]:::inv
    E --> F["Own amount due<br/>and payments"]:::inv
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
```

| Stage | The investor sees | The investor never sees |
|---|---|---|
| Opportunity | The preview page, once given access | Other investors' interests |
| Interest | Their own: amount, approved, verified, allocation | The firm's comment, the "Set by hand" mark |
| SPV created | The SPV in their portal, straight away | SPV details, the Create and Undo screens |
| Eligibility | Their own declarations, tax forms and any rejection reason | Members eligibility, the reviewer's screens |
| Documents | Theirs, once approved | Generated documents not yet approved |
| Capital call | Their own amount due and payments | The call itself and other investors' amounts |
| Filings | Nothing | The Filings tab, list and reminders |

### Notifications

```mermaid
flowchart LR
    A["Interest approved"]:::sys --> I["Investor contacts"]:::inv
    B["Payment verified,<br/>if the call is set to"]:::sys --> I
    C["Declaration sent"]:::sys --> K["KYC approvers"]:::kyc
    D["SPV created or failed"]:::sys --> P["Admin who<br/>pressed Create"]:::admin
    E["First sale date,<br/>filings due"]:::sys --> F["Staff tagged<br/>Compliance"]:::comp
    G["Declaration expiring,<br/>limits near"]:::sys --> F
    H["New interest, allocation,<br/>declaration decided"]:::sys --> N["Nobody"]:::stop
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

| Event | Who is told | How | Automatic? |
|---|---|---|---|
| Opportunity open, or allocated | Contacts of investors with access | Email and bell | No, you send it |
| A new interest arrives | **Nobody** | | |
| Interest approved | That investor's contacts | Email and bell | Yes |
| Allocations run, set or locked | Nobody | | |
| SPV created or failed | The admin who pressed Create | On-screen alert | Yes |
| SPV created | **Investors are not told** | | |
| Investor sends a declaration | KYC approvers | Bell | Yes |
| Declaration accepted or rejected | **Nobody**. The investor sees it on the KYC | | |
| Declaration or W-8 runs out within 30 days | Staff tagged Compliance | Bell, once | Yes, nightly |
| Investor limit or retirement share near or over | Staff tagged Compliance | Bell, once per level | Yes, nightly |
| Document to sign | The signers | From the e-sign provider | When you send it |
| Capital call notice | Contacts of investors in the call | Email | No, you send it |
| Payment verified | That investor's contacts | Email, if the call is set to | Yes |
| First sale date to confirm | Staff tagged Compliance and those who can update the SPV. Company admins too from 3 days before Form D is due, or if there is nobody else | Email and bell, daily until decided | Yes |
| New filings, due within 7 days, overdue, differs | Staff tagged Compliance. If none, company admins | Email and bell, once each | Yes |

**Tag someone Compliance before the first SPV.** If nobody is tagged, eligibility and limit alerts go to no one.

## 14. Designed or suggested, not built

| Not built | Until then |
|---|---|
| Interest screens: bell when an interest arrives, investor withdrawing one, hiding allocations until locked, Approver role for the row tick (proposed in the [screen review](../../openspec/changes/io-eoi-screen-refresh/review.md)) | Check the Interests tab yourself |
| Waitlist or priority allocation | Set amounts by hand |
| Guided way to add late investors, with the cap enforced | Add commitments by hand and watch the limits |
| Forming the legal entity, getting an EIN, opening a bank account | Your lawyer or a partner |
| Filing the Form D or state notices from CapHive | File outside, upload proof |
| Emailing investors when their declaration expires | **Send reminder** on a Blocked member sends the usual KYC reminder |
| Non-accredited investors under 506(b) | They are Blocked |
| Requiring third-party proof under 506(c) | The reviewer checks the evidence before accepting |
| Screening companies as companies | The type is waiting on the AML provider. Record the result by hand |
| Profit-share payout calculation (waterfall), K-1 tax delivery, wind-down | Outside CapHive |

## 15. Decision checklist

**Before you offer the deal**
- [ ] The firm has SPVs switched on, and someone is tagged Compliance
- [ ] Someone other than the preparer has the Approver role
- [ ] The template's exemptions, cap, fees and documents are right. They cannot be edited on the SPV
- [ ] The right investors have access, the currency is right, and the last date is right

**Before you lock**
- [ ] Every interest you accept is approved with the **Approve** button, not the row tick
- [ ] Data room access is given, since it cannot change after approval
- [ ] No unapproved interest has an amount set by hand
- [ ] The allocations add up to what you want to raise

**Before you press Create SPV**
- [ ] Warnings read: who has no KYC, or an unverified one?
- [ ] **Left out** shows only the people you mean to leave out
- [ ] Name, template and commitment date are right

**Before anyone signs (last easy chance to undo)**
- [ ] Amounts and names are checked. One signature or one payment ends undo
- [ ] Investor and fund signatory emails are filled in
- [ ] Every member is **Eligible**; country, state and tax form are on file
- [ ] The investor limit and retirement-plan share are within bounds

**Before you call money**
- [ ] Everyone in the call has signed and is Eligible. CapHive does not check this

**After the first signature**
- [ ] First sale date confirmed. The 15 days are already running
- [ ] CIK and offering amount entered
- [ ] No member is missing a country or state
- [ ] State rules checked with your lawyer
- [ ] Form D and each notice filed, with proof uploaded
- [ ] Offering marked closed only when no more investors will join

## 16. Where this comes from

| Topic | Code | Design |
|---|---|---|
| Opportunity, interest, allocation | `app/packs/funds/investment_opportunities/` | [SPV business rules](../../openspec/changes/us-spv-vehicle-and-conversion/business-rules.md) |
| Template, conversion, undo, freeze | `app/packs/funds/spv/` | [SPV design](../../openspec/changes/us-spv-vehicle-and-conversion/design.md) |
| Declarations, tax forms, signing check | `app/packs/core/investor_eligibility/`, `DocumentPolicy`, `EsignJob` | [Onboarding design](../../openspec/changes/us-spv-investor-onboarding/design.md) |
| Filings | `app/packs/funds/spv_filings/` | [Filings design](../../openspec/changes/us-spv-filings/design.md) |
| Why the US needs this | | [US SPV analysis](us_spv.md) |
