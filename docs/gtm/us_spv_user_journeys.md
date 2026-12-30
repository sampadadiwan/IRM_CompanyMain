# US SPV: user journeys and key decisions

From an investment opportunity to a filed SPV: who does what, on which screen, and what each decision leads to.

- **For:** a product owner or fund manager new to SPVs.
- **Describes:** the code on branch `spv_phase0`, read on 29 Dec 2026. The opportunity and interest screens are under review, so labels may move.
- **New** marks behaviour that is written and committed on this branch, but **not yet released**. Until it is released, the older behaviour applies: see [what is changing](#what-is-changing).
- **Not built** marks other things that were designed or suggested. The full list is in [section 14](#14-designed-or-suggested-not-built).
- **Not legal advice.** Eligibility wording and state filing rules still need review by US counsel.

| If you want | Read |
|---|---|
| The whole idea | Sections 1 to 3 |
| What **you** must do, in pictures | [Role by role](#who-does-what-role-by-role) |
| How a relationship manager (RM) sends interests for clients | [Relationship manager](#relationship-manager) |
| Who approves what | [Section 4](#4-approvals-at-a-glance) |
| One stage in detail | Sections 5 to 11 |
| What to do when something went wrong | [Section 12](#12-undo-and-exceptions) |
| One page to work from | [Section 15](#15-decision-checklist) |
| What is new | [What is changing](#what-is-changing) |

---

## What is changing

**New: written and committed on this branch, not yet released.** The rest of this document already describes the right-hand column.

| Topic | Until it is released | New |
|---|---|---|
| A Blocked investor and money | Could be called and could pay | No call notice or reminder goes to them, and a payment from them is refused |
| Undo after filing | Allowed if signing was on paper and no money was recorded | Refused once the first sale is confirmed, proof is uploaded, or a Form D is found at the SEC |
| Approving in the allocation row | Any employee with update access could tick it | Needs the Approver role, and does the same as the **Approve** button |
| EIN, exemptions and investor cap | Fixed once the SPV existed | A company admin can edit them on the SPV |
| Signatory emails | Left empty at creation | Copied from the KYC or the interest, and from the template's source fund. The preview warns if there are none |
| First sale date | Suggested overnight | Suggested as soon as the last signer signs |
| A new interest | Nobody was told | Bell and email to employees tagged **IO**, or to all active employees if nobody has the tag |
| The SPV is created | Investors were not told | Each investor's contacts are told once, by bell and email, what to do next |
| Eligibility and tax card | On every KYC | Only on KYCs of a firm that has a US SPV |
| Country and state, off the US site | Not asked | Asked for members of a US SPV, because state notices need them. The KYC has no US tax ID field there: the number given with a W-9 is kept in, and shown as, its PAN |

**New:** firms set the declaration's wording and rules themselves: see [your firm's own declaration](#your-firms-own-declaration).

---

## 1. The whole journey in one picture

**Colours used in the diagrams for each role**

```mermaid
flowchart LR
    A["Investor"]:::inv ~~~ B["Fund staff"]:::staff ~~~ C["Approver"]:::appr ~~~ D["KYC approver"]:::kyc
    E["Company admin"]:::admin ~~~ F["Filings<br/>(Compliance)"]:::comp ~~~ G["CapHive"]:::sys ~~~ H["Stopped, or<br/>take care"]:::stop
    R["Relationship<br/>manager (RM)"]:::rm
    classDef rm fill:#c5f0ee,stroke:#0f766e,color:#1f2328
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**How to read every diagram here**

- **Box:** a step. Its colour says who does it. Its number matches the explanation underneath.
- **Six-sided box:** a question. The words on each line leaving it are the possible answers.
- **Arrow going back up:** fix something, then go through the same question again.
- **Red box:** you are stopped, or CapHive lets you do something you should think about first.
- **Grey box:** CapHive does it, or it is just a result. Nobody has to act.

**Who does what, in order.** Read down. Each column is a person; an arrow to another column is a handoff.

```mermaid
sequenceDiagram
    autonumber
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

**What the arrows mean**, using Maya, an investor from California:

- **1 to 2. The offer.** Staff let Maya see the Northstar Robotics deal. She answers "I would like to put in $1,000,000". This is an *interest*: a request, not a promise.
- **3 to 5. Who gets what.** The Approver accepts her interest. Staff then share out the $2,000,000 on offer (*allocate*), and Maya gets $800,000. *Lock* means the amounts can no longer change.
- **6 to 8. The company is made.** The company admin creates the *SPV*, a company formed just to hold this one investment. Maya now has a place in it.
- **9 to 10. Is Maya allowed in?** US law limits who may invest in private deals. Maya answers questions about her income or wealth (the *declaration*), and the KYC approver accepts or rejects the answers.
- **11 to 14. Signing.** Staff prepare her agreement, the Approver checks it, and she signs. The first signature starts a legal countdown for the filings.
- **15 to 18. The money.** Staff ask for the money (*a capital call*), the Approver approves the request, and Maya pays.
- **19. The paperwork for regulators.** Whoever handles filings confirms the date of the first sale and files the notices.

Not every handoff sends an alert. [Notifications](#notifications) shows which ones do.

You offer a deal, investors say how much they want, you decide who gets what, and CapHive turns that into an SPV. Then each investor is checked, signs and pays, and you file with the regulators.

```mermaid
flowchart LR
    subgraph O["Opportunity"]
        A["1 · Create<br/>opportunity"] --> B["2 · Collect<br/>interests"]
        B --> C["3 · Approve,<br/>allocate, lock"]
    end
    subgraph S["SPV"]
        D["4 · Create<br/>the SPV"] --> E["5 · Check each<br/>investor"]
        E --> F["6 · Sign"]
        F --> G["7 · Call and<br/>receive money"]
        F --> H["8 · File with<br/>SEC and states"]
    end
    C --> D
    D -.->|"undo, while nothing is<br/>signed, paid or filed"| C
```

**In words**

- **1 to 3** happen on the *opportunity*, which is the offer. Nobody is committed yet.
- **4** turns the offer into an SPV. From here each investor has a real place with an amount.
- **5 to 6** check that each investor is allowed in, then get their signature.
- **7 and 8** start together after signing: collecting the money, and telling the regulators. The *SEC* is the US securities regulator, and each US state has its own as well.
- **The dotted arrow back** is **Undo creation**. It takes the SPV away and lets you change the offer again, but only until the first person signs or pays, or (**New**) the first sale is confirmed or a filing is made.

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
| **SPV template** | Settings every new SPV starts with: exemptions, investor cap, fees, documents and the declaration | |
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
| **Relationship manager (RM)** | Someone outside your firm who sends interests for their clients. [Full explanation](#relationship-manager) | Nadia, for Dune Family |

## 3. People, and our example

| Person | Role in CapHive | Can do |
|---|---|---|
| **Priya** | Company admin of Juniper Ventures | Create opportunities and SPVs, undo. **Not** approve, unless she also has the Approver role |
| **Arun** | Employee with access and the **Approver** role | Approve interests, documents and capital calls |
| **Dana** | Employee allowed to approve KYCs | Verify KYCs, accept or reject declarations |
| **Sam** | Employee tagged **Compliance**, with update access | Handle filings. Receives the reminders |
| **Nadia** | [Relationship manager](#relationship-manager) at Bridgeway Advisors, outside the firm | Send an interest for a client. **Not** approve |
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
| The SPV feature for the firm | CapHive | No SPVs, declarations, tax forms, signing check or payment check. It works the same on every site; only the KYC's tax number is called PAN off the US site |
| The **IO** tag on employees (**New**) | Company admin | Every active employee is told about each new interest |

## Who does what, role by role

One picture per person. Six-sided boxes are decisions; red boxes are where you get stuck. Long journeys are split into parts, and the numbers run on from one part to the next. One person can hold several roles.

### Investor

```mermaid
flowchart TD
    A["1 · You get access<br/>to the deal"]:::inv --> B{{"2 · Express Interest<br/>button there?"}}:::inv
    B -->|"No"| X["Closed or switched off.<br/>Ask the firm"]:::stop
    B -->|"Yes"| C["3 · Send your amount,<br/>pick your KYC"]:::inv
    C --> D{{"4 · Has the firm<br/>approved it?"}}:::appr
    D -->|"Not yet"| W["Wait. You may still<br/>change the amount"]:::inv
    D -->|"Yes"| E["5 · You get an email.<br/>The amount is now fixed"]:::sys
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Part 1: asking for a place.** Maya wants to invest in Northstar Robotics.

1. **You get access.** The firm chooses who sees the deal. Maya usually hears by email.
2. **Is the button there?** *No* means the firm has stopped taking interests, the last date has passed, or the firm hid the button. Maya can only ask the firm.
3. **Send your amount.** Maya asks for $1,000,000. She also picks her *KYC* ("know your customer"): the record that proves who she is. She may leave it blank.
4. **Has the firm approved it?** *Not yet* means there is nothing to do but wait. Until the last date she can still change the amount.
5. **Approved.** Maya gets an email and can no longer edit her interest. The firm then decides how much she really gets: $800,000.

```mermaid
flowchart TD
    A["6 · You are told you are<br/>in the SPV (New)"]:::sys --> B["7 · Fill in the<br/>declaration on your KYC"]:::inv
    B --> C["8 · Add your<br/>tax form"]:::inv
    C --> D{{"9 · Did the firm accept<br/>your declaration?"}}:::kyc
    D -->|"No"| X["Read the reason, then<br/>send a new one (step 7)"]:::stop
    D -->|"Yes"| E["10 · You may<br/>be sent the agreement"]:::sys
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Part 2: showing you are allowed to invest.** US law lets only certain people into private deals like this one.

6. **You are told.** The firm has created the company that will hold the investment. **New:** Maya gets one bell alert and one email, "Your commitment in Northstar Robotics SPV: what to do next", with a link to her KYC. The SPV is also in her portal.
7. **The declaration.** A short form on her KYC page asking how she qualifies as an *accredited investor*, meaning someone the law treats as able to take the risk. Maya ticks "Income over $200,000 in each of the last two years, and expected this year". Other ways to qualify include a net worth over $1,000,000 without the main home. The form also asks about retirement money, borrowed money, and any securities conviction or ban.
8. **The tax form.** It tells the SPV how to treat her for US tax. **W-9** is for US persons, so Maya and Cedar Ridge use it. **W-8** is for everyone else, so Wei in Singapore uses a W-8BEN. A missing tax form is only a warning and does not stop signing.
9. **Did the firm accept it?** A person at the firm reads the answers. *No* means Maya sees the reason on her KYC and goes back to step 7 with a new declaration. The old one cannot be edited.
10. **Accepted.** It is good for 12 months, unless the firm set another period, and counts in every US SPV with the same wording that takes a declaration already on file ([details](#your-firms-own-declaration)).

**What if Maya's KYC is already verified?** She does both steps in the same way. The declaration and the tax form are **separate records attached to the KYC**, not part of the KYC form itself.

- The buttons **Complete declaration** and **Add tax form**, in the card **Eligibility and tax**, stay available on a verified KYC, even though its own form can no longer be edited. **New:** the card is shown only if the firm has a US SPV.
- Sending them does **not** unverify the KYC or reopen it. Nobody has to verify it again.
- The one thing they may add to the KYC itself is her country, state or tax ID, and only if that was empty.
- Neither record is ever edited. A newer one is added and the old one is kept.

```mermaid
flowchart TD
    A["11 · You get a<br/>request to sign"]:::inv --> B["12 · Sign the<br/>agreement"]:::inv
    B --> C["13 · You get a notice<br/>saying how much to pay"]:::sys
    C --> D["14 · Pay into the<br/>SPV's bank account"]:::inv
    D --> E["15 · The firm records it<br/>and may confirm by email"]:::staff
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**Part 3: signing and paying.**

11. **The request** comes from the e-signing service, not from CapHive.
12. **Signing** makes it binding: Maya is now committed to $800,000.
13. **The notice** is called a *capital call*: "please send your $800,000 by this date".
14. **Paying** happens at Maya's bank, outside CapHive.
15. **The firm records the payment.** Maya gets a confirmation email if the firm turned that on for the call.

### Relationship manager

A **relationship manager (RM)** is someone **outside your firm**, such as a wealth manager, who brings their own clients to your deals. In CapHive an RM is a contact of a stakeholder whose category is **RM**. They log in on the investor side, but may send an interest **for someone else**.

**How an RM differs from the people around them**

| | Fund staff | Relationship manager | Client (the real investor) |
|---|---|---|---|
| Works for | Your firm | Their own firm | Themselves |
| Logs in to | Your firm's screens | The investor side | The investor side, only if you add them as a contact |
| Sends an interest for | Any investor on your list | A client they name, or themselves | Themselves |
| Can approve or allocate | Yes, with the right role | **Never** | **Never** |
| Ends up owning the investment | No | No, unless they invest for themselves | **Yes** |

**The one idea to remember:** the RM *asks*, but the client *owns*. **Approve** is the moment ownership passes from one to the other.

**Example used below.** (Separate from the Northstar table in section 3, so its totals do not change.)

| Who | Is |
|---|---|
| **Nadia** | The RM. She works at **Bridgeway Advisors**, a stakeholder of Juniper Ventures with category RM |
| **Dune Family LLC** | Nadia's client. Not yet known to Juniper Ventures. Email `office@dune.example` |
| **Arun** | The Approver at Juniper Ventures |
| **Priya** | The company admin at Juniper Ventures |

#### Setting an RM up (once)

```mermaid
flowchart LR
    A["1 · Add the RM's firm,<br/>category RM"]:::staff --> B["2 · Add the RM<br/>as a contact"]:::staff
    B --> C["3 · Give them access<br/>to the deal"]:::staff
    C --> D["4 · Company admin adds<br/>an RM mapping"]:::admin
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
```

1. **Add the firm.** Bridgeway Advisors goes on your stakeholder list with the category **RM**. The category "Wealth Manager" does not make its contacts RMs.
2. **Add Nadia as a contact**, and approve her access. CapHive gives her the RM role when her login is **first created**. If she already had a login, check that she has the role: without it she is an ordinary investor and cannot name a client.
3. **Give access to the deal**, as for any investor. Without it she cannot see the opportunity.
4. **Add an RM mapping.** A *mapping* is a line saying "this RM may see this stakeholder's records". For Nadia to find her own interests **in a list**, map Bridgeway Advisors **to itself**, because her interests are filed under Bridgeway. Without it she can still open an interest from its link, but her list is empty.

#### The RM's journey

```mermaid
flowchart TD
    A["1 · Open the deal"]:::rm --> B["2 · Fill in a KYC with<br/>the client's details"]:::rm
    B --> C["3 · Express Interest: client's<br/>name, email, amount, KYC"]:::rm
    C --> D{{"4 · Approved?"}}:::appr
    D -->|"Not yet"| E["Wait. You may still<br/>edit it"]:::rm
    D -->|"Refused"| X["Firm sees why. You are<br/>not told"]:::stop
    D -->|"Yes"| F["5 · You get<br/>the email"]:::sys
    F --> G["6 · KYC is now<br/>the client's"]:::sys
    G --> H["7 · Client carries on:<br/>declaration, sign, pay"]:::inv
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef rm fill:#c5f0ee,stroke:#0f766e,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

1. **Open the deal.** Nadia sees the same preview page as an investor.
2. **Fill in a KYC.** Nadia does it from her own login, but writes **Dune Family's** details in it. For now it is filed under Bridgeway. Use **one KYC per client**: once it has moved to one client, it cannot be used for another.
3. **Express Interest.** Nadia gets two boxes other investors do not: the client's **name** and **email**. She adds $100,000 and picks the KYC. If she leaves the client's name empty, the interest is for Bridgeway itself.
4. **Approved?** Until then she can edit the interest while the deal is open. If CapHive refuses the approval, the reason appears to the firm's staff only, so they must tell her.
5. **The email goes to Nadia**, not to Dune Family, because the interest stays under her firm.
6. **The KYC moves** to Dune Family. Nadia can no longer open it.
7. **Dune Family takes over** as an ordinary investor. The rest is the [investor's journey](#investor), from step 6.

#### What happens to the interest, the KYC and the commitment

**Part 1: from sending to approval**

```mermaid
sequenceDiagram
    autonumber
    actor N as Nadia (RM)
    participant C as CapHive
    actor A as Arun (Approver)
    N->>C: Interest for Dune Family, $100,000, with KYC
    C-->>N: Saved, not approved
    C-->>A: Staff told: new interest (New)
    A->>C: Approve
    C->>C: Is the KYC Nadia's, or the client's?
    C->>C: Find or create Dune Family as an investor
    C->>C: Move the KYC to Dune Family
    C-->>N: Email and bell: approved
```

1. **Nadia sends it.** She names Dune Family and picks the KYC she filled in.
2. **Saved.** The interest and the KYC both belong to Bridgeway. Dune Family is only a name typed on the interest.
3. **Staff are told**, as for any new interest: employees tagged **IO**, or everyone if nobody has the tag.
4. **Arun approves.** The button and the tick in the allocation row do the same.
5. **Whose KYC is it?** It must be Nadia's firm's, or already Dune Family's. Anyone else's is refused.
6. **Find or create the client.** CapHive looks on your stakeholder list for the same name **and** the same email. If there is no match it adds Dune Family with category **LP** (an ordinary investor).
7. **The KYC moves** to Dune Family, and its history records the move.
8. **Nadia is told.** Dune Family is not.

If step 5 or 6 fails, **nothing is saved**: no approval, no new investor, no move.

**Part 2: changing your mind, then making the SPV**

```mermaid
sequenceDiagram
    autonumber
    actor A as Arun (Approver)
    participant C as CapHive
    actor P as Priya (admin)
    actor D as Dune Family
    A->>C: UnApprove
    C->>C: KYC goes back to Bridgeway
    A->>C: Approve again
    C->>C: KYC moves to Dune Family again
    Note over A,C: Staff set the allocation and lock it
    P->>C: Create SPV
    C->>C: Commitment made for Dune Family
    C-->>D: "You are in the SPV" (New)
```

1. **Arun unapproves**, perhaps because the amount is wrong.
2. **The KYC goes back** to Bridgeway, so Nadia can open it again. This happens only if approving is what moved it; a KYC Dune Family already owned stays with them. Dune Family **stays on your stakeholder list**.
3. **Arun approves again** once it is fixed.
4. **The KYC moves again.** Dune Family is found this time, not created twice. Nadia gets the approval email again.
5. **Priya creates the SPV.** From here the interest is frozen: nobody can unapprove it unless she first undoes the creation.
6. **The commitment is Dune Family's**, with their KYC. Bridgeway gets no place in the SPV and does not count towards the investor cap.
7. **Dune Family is told**, but only if they have a contact with a login. A client CapHive has just created has none, so [add one](#after-you-approve-an-rms-interest).

#### Who owns what

| | Before approval | After approval | After unapproval | After Create SPV |
|---|---|---|---|---|
| **Interest** | RM's firm | RM's firm | RM's firm | RM's firm, frozen |
| **Client's name on the interest** | Typed text only | Matched to a stakeholder | The stakeholder stays on your list | Same |
| **KYC the RM filled in** | RM's firm | **Client** | RM's firm again | **Client** |
| **KYC the client already had** | Client | Client | Client | Client |
| **Commitment** | None | None | None | **Client** |

The interest never changes hands. It is the record of who asked.

#### Who sees what

| Point | RM (Nadia) | Client (Dune Family) | Fund staff with access |
|---|---|---|---|
| Interest sent | The interest and the KYC | Nothing | Interest, and the KYC if they may see KYCs |
| Approved | The interest and its allocation. **Not the KYC** | The KYC, once they have a login. **Not the interest** | Everything, including the KYC's history |
| Unapproved | The interest and the KYC again | Not that KYC | Everything |
| SPV created | The interest only. Not the client's commitment | Their commitment, KYC and documents, once they have a login | Everything |
| Declaration, signing, calls | Nothing | Their own | Everything |

An RM never sees another investor's interest, or the firm's private comment.

#### After you approve an RM's interest

```mermaid
flowchart LR
    A["1 · Approved"]:::appr --> B{{"2 · Was the client<br/>just created?"}}:::staff
    B -->|"Yes"| C["3 · Add their contact<br/>and login"]:::staff
    B -->|"No"| D["Check their contacts<br/>are right"]:::staff
    C --> E["4 · Client can do the<br/>declaration and sign"]:::inv
    D --> E
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
```

1. **Approved.** The client is now on your stakeholder list.
2. **Just created?** A new client has a name and an email, but nobody who can log in.
3. **Add a contact** on the client's stakeholder page, and approve their access. **Do it before Create SPV**, because the "you are in the SPV" message goes out then, once.
4. **The client carries on** by themselves. Check the signatory email on the KYC too, in case Nadia put her own there.

#### When it is refused, and what to do

| You see | Why | What to do |
|---|---|---|
| **Approve** is greyed out, or "Needs a KYC first" | An RM sent it without a KYC | The RM edits the interest and picks a KYC, or staff add it |
| "Investor kyc belongs to another investor" | The KYC is neither the RM's nor this client's. Often the RM reused one that already moved to another client | The RM fills in a new KYC for this client and picks that one |
| "The client could not be made an investor: … this name already exists in your stakeholder list" | The client's name is on your list with a **different email** | Ask the RM to edit the interest so the email matches your list, then approve again |
| "The client could not be made an investor: … has already been used for a different stakeholder" | The email is on your list under a **different name** | Ask the RM to edit the interest so the name matches your list exactly, then approve again |
| "Approve this expression of interest again so its investor record is created" on the SPV preview | The interest has no KYC and its client is not on your list | Unapprove, add the KYC, approve again |
| No client name or email boxes on the form | The person does not have the RM role | See [setting an RM up](#setting-an-rm-up-once) |

**Trap: staff typing it in for the RM.** The client step works only when **the RM's own login** sent the interest. If staff enter it and choose Bridgeway as the investor, CapHive treats it as Bridgeway's own, and Bridgeway gets the commitment. Staff should add Dune Family as a stakeholder first and choose **them** as the investor.

#### The example from start to finish

| Step | Who | What happens | KYC belongs to |
|---|---|---|---|
| 1 | Nadia | Fills in a KYC with Dune Family's details | Bridgeway |
| 2 | Nadia | Sends an interest: Dune Family LLC, `office@dune.example`, $100,000 | Bridgeway |
| 3 | Arun | Approves. Dune Family LLC is added to the stakeholder list | **Dune Family** |
| 4 | Arun | Sees the amount should be $80,000 and unapproves | Bridgeway |
| 5 | Nadia | Changes the amount to $80,000 | Bridgeway |
| 6 | Arun | Approves again. Dune Family is found, not created twice | **Dune Family** |
| 7 | Staff | Add a login for Dune Family; set the allocation to $80,000 and lock | **Dune Family** |
| 8 | Priya | Creates the SPV: one commitment, **Dune Family LLC, $80,000** | **Dune Family** |
| 9 | Dune Family | Gets the message, does the declaration, signs and pays | **Dune Family** |

At the end Nadia still sees the interest she sent, and Bridgeway owns nothing in the SPV.

### Fund staff, before the SPV

```mermaid
flowchart TD
    A["1 · Create the<br/>opportunity"]:::staff --> B["2 · Give investors access,<br/>send the deal"]:::staff
    B --> C["3 · You are told about each<br/>new interest (New)"]:::staff
    C --> D["4 · Decide which<br/>interests you accept"]:::staff
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
```

**Part 1: offer the deal and collect interests**

1. **Create the opportunity:** the offer page for Northstar Robotics, with the raise of $2,000,000, the smallest ticket of $50,000 and the last date.
2. **Give access and send.** An investor sees nothing until you give them access. Sending the email is a separate step.
3. **You are told.** **New:** when Maya or Wei sends an interest, employees tagged **IO** get a bell alert and an email. If nobody has the tag, all active employees do. An interest that staff enter themselves alerts nobody.
4. **Decide.** Here you want Maya, Cedar Ridge and Wei, but not J. Romero.

```mermaid
flowchart TD
    E{{"5 · Give anyone a<br/>special amount?"}}:::staff -->|"Yes"| F["6 · Set it by hand,<br/>before approval"]:::staff
    E -->|"No"| G["7 · Approver approves<br/>the ones you accept"]:::appr
    F --> G
    G --> H["8 · Allocate"]:::staff
    H --> I{{"9 · Amounts<br/>right?"}}:::staff
    I -->|"No"| X["Approver unapproves,<br/>then repeat from step 5"]:::stop
    I -->|"Yes"| J["10 · Lock Allocations"]:::staff
    J --> K["11 · Company admin<br/>creates the SPV"]:::admin
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Part 2: decide who gets what**

5. **A special amount?** Usually everyone is cut back equally. Choose *Yes* if you promised someone a fixed amount, for example Wei's full $500,000.
6. **Set it by hand** while the interest is still unapproved. An approved row has no Edit.
7. **Approve.** Staff cannot do this unless they also hold the Approver role. Each approved investor is emailed.
8. **Allocate** shares the raise among the approved investors: Maya $800,000, Cedar Ridge $800,000, Wei $400,000.
9. **Right?** *No* sends you round again. To change one person by hand, their interest must first be unapproved, and approving again sends them another email.
10. **Lock** freezes the amounts. Create SPV refuses to run without it.
11. **Hand over** to a company admin. Only they can create the SPV.

An amount can be set by hand only on an unapproved interest, so an approved one must be unapproved first and approved again after.

### Fund staff, after the SPV

```mermaid
flowchart TD
    A["1 · Check signatory emails,<br/>add missing KYCs"]:::staff --> B{{"2 · Is the member<br/>Eligible?"}}:::staff
    B -->|"Blocked"| X["3 · Chase the investor, KYC<br/>or declaration, check again"]:::stop
    B -->|"Needs review"| Y["4 · Ask the KYC approver,<br/>then check again"]:::kyc
    B -->|"Yes"| C["5 · Generate the<br/>agreement"]:::staff
    C --> D["6 · Approver approves<br/>the document"]:::appr
    D --> E["7 · Send for eSign"]:::staff
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Part 1: get each investor to signing.** A *member* is an investor who has a place in the SPV.

1. **Check who signs.** **New:** creating the SPV copies the investor's signatory emails to the commitment, and the fund's to the SPV. The preview warned you where it found none, so add those now. If an investor had no KYC, add and link it.
2. **Is the member Eligible?** Look at the **Members eligibility** tab. It answers "may this person be sent documents to sign?"
3. **Blocked** means something is missing or fails. Wei has not sent his declaration, so ask him for it and look again.
4. **Needs review** means a person at your firm must decide. Cedar Ridge's money-laundering check was run as if it were a person, so the KYC approver must record the right result.
5. **Generate** makes the agreement from a template. It needs a verified KYC, unless the template allows otherwise.
6. **Approve.** An unapproved document cannot be sent.
7. **Send.** The signers get an email from the e-signing service.

```mermaid
flowchart TD
    F{{"8 · Has the<br/>investor signed?"}}:::inv -->|"No"| X["Remind them. Do not<br/>call money yet"]:::stop
    F -->|"Yes"| G["9 · Create the call<br/>and its notices"]:::staff
    G --> H["10 · Approver approves<br/>notices, then the call"]:::appr
    H --> I["11 · Send<br/>the notices"]:::staff
    I --> J["12 · Record and<br/>verify payments"]:::staff
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Part 2: collect the money**

8. **Signed?** *No* means wait and remind. This is a rule for you to follow, because CapHive does not check signatures before a call. It only stops members who are *Blocked* (**New**).
9. **Create the call.** A *call* is the request for money: here 100%, so $800,000 from Maya.
10. **Approve.** The Approver approves the notices first. The call itself cannot be approved while a notice is still waiting.
11. **Send.** Each investor's contacts get the notice by email.
12. **Record and verify.** When the bank shows the money, enter the payment and mark it verified.

"Do not call money yet" is advice: CapHive does not stop you.

### Approver

```mermaid
flowchart LR
    A{{"1 · From an RM,<br/>with no KYC?"}}:::appr -->|"Yes"| X["Approve is greyed out.<br/>Staff add the KYC"]:::stop
    A -->|"No"| Y["2 · Approve"]:::appr
    Y --> Z["3 · It shares the raise,<br/>investor is emailed"]:::sys
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Approving an interest**

1. **From an RM?** A *relationship manager* can send an interest for a client. Approving it creates the client as an investor of your firm, and that needs a KYC. Without one the button is greyed out. See [what approving does for an RM's client](#relationship-manager).
2. **Approve** says "we will take this investor". It does not set the amount.
3. **Result.** The interest now counts when the raise is shared out. You can unapprove until the SPV exists.

```mermaid
flowchart LR
    A{{"4 · Names, amounts,<br/>terms right?"}}:::appr -->|"No"| X["Staff fix and<br/>generate again"]:::staff
    A -->|"Yes"| Y["5 · Approve"]:::appr
    Y --> Z["6 · It can be sent to sign,<br/>and the investor sees it"]:::sys
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**Approving a generated document**, such as Maya's agreement

4. **Read it.** Is it Maya's name, and $800,000? If not, leave it unapproved and ask staff to make a new one.
5. **Approve** when it is right.
6. **Result.** Two things open up: staff can send it for signature, and Maya can see it in her portal.

```mermaid
flowchart LR
    A{{"7 · Notices approved,<br/>members checked?"}}:::appr -->|"No"| X["Approve the notices and<br/>check who has signed"]:::stop
    A -->|"Yes"| Y["8 · Approve<br/>the call"]:::appr
    Y --> Z["9 · Notices may be sent,<br/>payments verified"]:::sys
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Approving a capital call**, the request for money

7. **Two checks.** CapHive refuses if a generated notice is still unapproved. It does **not** check that every investor has signed, so look yourself. **New:** members who are *Blocked* get no notice and cannot pay, but you can still approve the call for the others.
8. **Approve.** No email goes out at this point.
9. **Result.** Staff can now send the notices and verify payments.

### KYC approver

```mermaid
flowchart TD
    A["1 · Bell: a declaration<br/>was sent"]:::sys --> B{{"2 · Do the answers and<br/>evidence hold up?"}}:::kyc
    B -->|"No"| X["3 · Reject with a reason.<br/>Investor must send a new one"]:::stop
    B -->|"Yes"| C["4 · Accept"]:::kyc
    C --> D["5 · Set owners to count<br/>and any exclusions"]:::kyc
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Part 1: the declaration.** This is the investor's own statement of why US law lets them invest.

1. **The bell** rings in CapHive when an investor sends one.
2. **Do they hold up?** Maya says her income is over $200,000. She may attach a letter from her accountant or a tax return. You decide if it is believable.
3. **Reject** if not, and say why. Maya sees the reason, but nobody emails her. She is *Blocked* until a new declaration is accepted.
4. **Accept** makes it valid for 12 months. You cannot take it back.
5. **Set while accepting.** The law limits how many investors some SPVs may have.
   - **Owners to count** is usually 1. A company formed just to make this investment counts as the number of its owners.
   - **Exclusions** are for people who do not count, such as knowledgeable employees of the manager.

```mermaid
flowchart TD
    A{{"6 · Money-laundering<br/>check clear?"}}:::kyc -->|"No"| B["7 · Look into it. If it is<br/>fine, record No Match<br/>and why"]:::kyc
    A -->|"Yes"| C["8 · Verify the KYC,<br/>if not yet done"]:::kyc
    B --> C
    C --> D["9 · Staff can make and<br/>send the agreement"]:::staff
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
```

**Part 2: the other two checks**

6. **The AML check** (*anti-money-laundering*) compares the investor with sanctions and watch lists. *No* means a possible match, or a company that was checked as if it were a person, like Cedar Ridge.
7. **Look into it.** If it is a different person with the same name, record **No Match** and your reason. If it is a real match, do not clear it.
8. **Verify the KYC.** This is separate from the declaration. It says "we have checked who this is". If it was verified long ago, it stays verified: a new declaration or tax form does not undo that, and you only decide on the declaration.
9. **Done.** With the declaration accepted, the check clear and the KYC verified, staff can go on to signing.

### Company admin

```mermaid
flowchart TD
    A["1 · Set up the SPV<br/>template, once"]:::admin --> B["2 · Open Create SPV,<br/>read the preview"]:::admin
    B --> C{{"3 · Any blockers?"}}:::admin
    C -->|"Yes"| X["Staff fix them,<br/>then start at step 2"]:::staff
    C -->|"No"| D{{"4 · Happy with warnings<br/>and Left out?"}}:::admin
    D -->|"No"| Y["Go back and fix,<br/>then start at step 2"]:::staff
    D -->|"Yes"| E["5 · Create SPV"]:::admin
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
```

**Part 1: create the SPV**

1. **The template** holds the choices every new SPV starts with: legal exemptions, the most investors allowed, fees and documents. Check it carefully, because every new SPV copies it. **New:** a company admin can still correct the exemptions and the cap on the SPV afterwards.
2. **The preview** shows who gets what. Nothing is saved while you look.
3. **Blockers** stop you, for example "allocations are not locked". Fix them on the opportunity.
4. **Warnings** do not stop you. Wei's KYC may not be verified yet, for example. **Left out** lists the people who get no place: here only J. Romero. If someone is there by mistake, go back.
5. **Create.** CapHive makes the SPV and three places in it, totalling $2,000,000. If any one place fails, nothing is saved.

```mermaid
flowchart TD
    A{{"6 · Is anything in<br/>the SPV wrong?"}}:::admin -->|"No"| B["7 · Hand over<br/>to staff"]:::staff
    A -->|"Yes"| C{{"8 · Anything signed,<br/>paid or filed?"}}:::admin
    C -->|"No"| D["9 · Undo creation,<br/>fix, create again"]:::admin
    C -->|"Yes"| X["10 · Too late to undo.<br/>Correct the SPV itself"]:::stop
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Part 2: check it straight away**

6. **Anything wrong?** Check names and amounts now, while it is easy to go back. **New:** a wrong EIN, exemption or cap needs no undo. Use **Actions › Edit Fund**, step **SPV Details**.
7. **All good.** Staff take over with eligibility and signing.
8. **Signed, paid or filed?** One signature or one payment is enough to close the way back. **New:** so is a confirmed first sale date or a filing.
9. **Undo** removes the SPV and its places. Investors, KYCs and interests stay. The allocations are still locked, so unlock them before changing an amount.
10. **Too late.** Fix the commitment on the SPV itself, with your lawyer's advice.

### Whoever handles filings

```mermaid
flowchart TD
    A["1 · Alert: first sale date<br/>to confirm"]:::sys --> B{{"2 · Is the suggested<br/>date right?"}}:::comp
    B -->|"Not a sale"| X["Wait for the<br/>next signature"]:::comp
    B -->|"Yes"| C["3 · Confirm it"]:::comp
    B -->|"Wrong date"| D["4 · Enter the<br/>right one"]:::comp
    C --> E["5 · Due dates appear.<br/>Add CIK and amount"]:::comp
    D --> E
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**Part 1: set the starting date**

1. **The alert.** After the first agreement is fully signed, CapHive suggests that day as the *first sale*: the day the first investor was committed for good. Here that is Maya, on 1 March 2027. **New:** the suggestion and the alert come as soon as the last signer signs.
2. **Is it right?** Every deadline counts from this date, so ask your lawyer if unsure. **Not a sale** means that signature did not commit anyone, and it cannot be undone on screen.
3. **Confirm** if it is right.
4. **Enter another date** if it is not, for example when someone signed on paper earlier.
5. **Due dates appear.** Add the SPV's *CIK*, the number the SEC gives each company that files with it, and the offering amount. CapHive needs both to compare your filing with the SEC's record.

```mermaid
flowchart TD
    A{{"6 · Do you owe<br/>this filing?"}}:::comp -->|"No"| X["Mark Not required.<br/>Cannot be taken back"]:::stop
    A -->|"Yes"| B["7 · File it<br/>outside CapHive"]:::comp
    B --> C["8 · Upload proof"]:::comp
    C --> D{{"9 · Form D matches<br/>the SEC record?"}}:::sys
    D -->|"No"| Y["Ask your lawyer:<br/>amend or correct"]:::stop
    D -->|"Yes"| E["10 · Verified"]:::sys
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Part 2: each filing.** There are two kinds:

- **Form D** is a short notice to the SEC saying "we are raising money privately".
- **State notices**, also called *Blue Sky* filings, tell the regulator of each state where an investor lives. "Blue Sky" is just the nickname for state securities laws.

6. **Do you owe it?** The list comes from where your investors live. Mark one **Not required** only if your lawyer agrees.
7. **File it** on the regulator's own site, or have your lawyer do it. CapHive does not file.
8. **Upload proof**, such as the receipt, with the date. For Form D add the *accession number*, the SEC's receipt number.
9. **Does it match?** CapHive compares the Form D with the SEC's public record. State notices have no public record, so they stop at step 8.
10. **Verified** means they agree.

```mermaid
flowchart TD
    A{{"11 · Still taking<br/>new investors?"}}:::comp -->|"Yes"| B["12 · Next amendment or<br/>renewal appears"]:::sys
    B --> C["File it the same way,<br/>steps 6 to 10"]:::comp
    A -->|"No"| D["13 · Mark the<br/>offering closed"]:::comp
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**Part 3: afterwards**

11. **Still taking investors?** An offering that stays open has to be reported again.
12. **The next one appears** after you upload proof. An *amendment* is the yearly update of Form D. A *renewal* is the same idea for a state notice.
13. **Close** when nobody else will join. No new amendments or renewals are added. What you already owe stays due, and closing cannot be undone on screen.

---

## 4. Approvals at a glance

```mermaid
flowchart LR
    A["Approver role"]:::appr --> A1["Interest: button<br/>or row tick (New)"]:::appr
    A --> A2["Generated document"]:::appr
    A --> A3["Capital call"]:::appr
    K["KYC approver"]:::kyc --> K1["KYC"]:::kyc
    K --> K2["Eligibility declaration"]:::kyc
    N["No approval asked"]:::stop --> N1["Admin: create, edit<br/>or undo the SPV"]:::admin
    N --> N2["Staff: allocate,<br/>set by hand"]:::staff
    N --> N3["Staff: send to sign,<br/>verify a payment"]:::staff
    N --> N4["Staff: first sale date,<br/>proof, close offering"]:::comp
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**In words**

- **Orange: ask someone with the Approver role**, like Arun. He says yes to investors (interests), to paperwork (documents) and to asking for money (capital calls).
- **Pink: ask a KYC approver**, like Dana. She says yes to who the investor is (KYC) and to whether they may invest (declaration).
- **Red: nobody has to say yes.** One person with access can do these alone. If your firm wants a second pair of eyes here, agree that among yourselves.

### Needs a named approver

| What | Who may approve | What approving does | Can it be taken back? |
|---|---|---|---|
| Interest (EOI) | **Approver** role, with update access to the opportunity | Lets it share the raise. Emails the investor. **New:** the tick in the allocation row needs the same role | Yes, **UnApprove**, until the SPV exists |
| Generated document | **Approver** role, with update access | Lets it be sent to sign, and lets the investor see it | Yes, Unapprove |
| KYC | **KYC approver**: a company admin, or an employee with Investor KYC Approve | Marks the investor verified. Commitment documents need it by default | Yes, UnVerify |
| Eligibility declaration | **KYC approver**. Never the investor, nor CapHive support signed in as staff | Opens the way to signing for 12 months, or the period the firm sets | No. A new declaration replaces it |
| Capital call | **Approver** role, with update access | Allows notices to go out and payments to be verified. Sends no email | Yes, Unapprove |

- **Being a company admin is not enough** for interests, documents and calls. The Approver role is separate.
- If the firm's maker-checker setting is on, whoever prepared a capital call cannot approve it. It is off by default.

### Needs no approval today

| Action | Who may do it | Worth knowing |
|---|---|---|
| Changing the SPV's EIN, exemptions or investor cap (**New**) | One company admin | Choosing 3(c)(7) makes members who are not qualified purchasers Blocked |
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
    A["1 · Enter raise, ticket,<br/>date, currency"]:::staff --> B["2 · Add documents,<br/>Preview"]:::staff
    B --> C["3 · Give<br/>access"]:::staff
    C --> D{{"4 · Right<br/>people?"}}:::staff
    D -->|"No"| C
    D -->|"Yes"| E["5 · Send. Cannot<br/>be recalled"]:::stop
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Step by step**

1. **The basics.** The *raise* is the total on offer: $2,000,000. The *ticket* is the smallest amount one investor may ask for: $50,000.
2. **Preview** shows exactly what Maya will see.
3. **Give access** to named investors, a category or a tag. Without access they cannot open the deal.
4. **Right people?** Open **View Who Gets Notified**. If someone is missing or should not be there, the arrow takes you back to step 3.
5. **Send** the email. It is red because you cannot call it back.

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

**Who:** the investor, their [RM](#relationship-manager), or staff for them. **Screen:** the opportunity's preview, **Express Interest**; staff use the **Interests** tab.

```mermaid
sequenceDiagram
    autonumber
    actor M as Maya (investor)
    participant C as CapHive
    actor A as Arun (Approver)
    M->>C: Express Interest, $1,000,000
    C->>C: Check amount, last date and lock
    C-->>M: Interest saved, not approved
    Note over C,A: Staff get a bell and email (New)
    A->>C: Approve
    C-->>M: Email and bell: approved
    Note over M,C: Maya can no longer edit it
```

**Step by step**

1. **Maya asks** for $1,000,000.
2. **CapHive checks** three things: is the amount between $50,000 and $2,000,000, is it on or before the last date, and are interests still open?
3. **Saved.** It is only a request so far. **New:** employees tagged **IO** are told by bell and email, or all active employees if nobody has the tag.
4. **Arun approves.** He holds the Approver role.
5. **Maya is told** by email and by the bell in CapHive. From now on only the firm can reopen her interest.

**What you do with a new interest**

```mermaid
flowchart LR
    A["1 · New<br/>interest"]:::inv --> B{{"2 · Accept<br/>it?"}}:::staff
    B -->|"No"| X["Leave it<br/>unapproved"]:::sys
    B -->|"Yes"| C{{"3 · Data room<br/>needed?"}}:::staff
    C -->|"Yes"| D["4 · Show<br/>it now"]:::staff
    C -->|"No"| E["5 · Approver<br/>approves"]:::appr
    D --> E
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**Step by step**

1. **A new interest** arrives, for example from J. Romero.
2. **Accept it?** *No* needs no action. There is no reject button: an unapproved interest gets nothing and is left out of the SPV. The investor is not told.
3. **Data room needed?** The *data room* is the private set of documents, such as financials. Decide whether this investor should see it.
4. **Show it now**, because this switch cannot be changed once the interest is approved.
5. **Approve.** The investor is emailed and can no longer edit.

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
    A{{"1 · Interests locked,<br/>or an SPV exists?"}}:::sys -->|"Yes"| X["Nobody can add one,<br/>staff included"]:::stop
    A -->|"No"| B{{"2 · Past the<br/>last date?"}}:::sys
    B -->|"Yes"| Y["Only staff<br/>can add it"]:::staff
    B -->|"No"| C{{"3 · Amount within<br/>the limits?"}}:::sys
    Y --> C
    C -->|"No"| Z["Refused. Change<br/>the amount"]:::stop
    C -->|"Yes"| D["4 · Saved, waiting<br/>for approval"]:::sys
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Why an interest is refused.** CapHive asks these questions in order:

1. **Locked, or an SPV exists?** Staff can lock interests to stop new ones. Creating the SPV also stops them. Either way nobody can add one, not even staff.
2. **Past the last date?** Maya can no longer send one herself. Staff can still enter it for her.
3. **Within the limits?** From $50,000 up to $2,000,000 in our example. This applies to staff as well.
4. **Saved.** It now waits for an Approver.

| Message or sign | Why | What to do |
|---|---|---|
| "Should be greater than…" or "less than…" | Outside the smallest ticket and the raise. The exact limits are allowed | Change the amount |
| No Express Interest button | Locked, past the last date, switched off, or an SPV exists | Staff may add a late one, unless it is locked or frozen |
| "expressions of interest are closed" | An investor tried to resize after closing | Staff change it |
| Approve is greyed out | An RM's interest has no KYC | Add the KYC. [Other RM refusals](#when-it-is-refused-and-what-to-do) |
| No Edit button | It is approved | An Approver unapproves it first |

**Interests sent by an RM:** pressing **Approve** also creates the client as an investor of your firm and moves the KYC to them. [The whole RM flow, with pictures](#relationship-manager).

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

**How to read it:** each box is a state the interest can be in, and each arrow is what moves it.

- **Not approved.** Where every interest starts. Maya can still change the amount (*resized*), and staff can delete it.
- **Approved, nothing allocated.** The firm has said yes, but no amount is worked out yet.
- **Approved and allocated.** Maya now has a figure: $800,000. **UnApprove** takes it back to the start, and Maya can edit again if the last date has not passed.
- **In an SPV, frozen.** The SPV has been made from it, so nothing about the interest can change. Only **Undo creation** goes back.

## 7. Stage 3: allocate and lock

**Who:** staff with update access. **Screen:** the opportunity's **Allocation** menu; rows are under **View Allocations** (`/investment_opportunities/:id/finalize_allocation`).

```mermaid
flowchart TD
    A["1 · Decide which<br/>interests you accept"]:::staff --> B{{"2 · Anyone to treat<br/>differently?"}}:::staff
    B -->|"Yes"| C["3 · Set their amount<br/>by hand"]:::staff
    B -->|"No"| D["4 · Approver<br/>approves them"]:::appr
    C --> D
    D --> E["5 · Allocate"]:::staff
    E --> F{{"6 · Happy with<br/>the amounts?"}}:::staff
    F -->|"No"| X["Repeat from<br/>step 2"]:::stop
    F -->|"Yes"| G["7 · Lock<br/>Allocations"]:::staff
    G --> H["8 · Tell investors<br/>(optional)"]:::staff
    G --> I["9 · Create SPV"]:::admin
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Step by step**

1. **Who are you taking?** Maya, Cedar Ridge and Wei. Together they ask for $2,500,000, but only $2,000,000 is on offer.
2. **Anyone special?** *No* means everyone is cut back in the same proportion.
3. **By hand.** If Wei was promised his full $500,000, type it on his row before he is approved.
4. **Approve** the ones you accept, with the **Approve** button.
5. **Allocate** works out everyone else's share.
6. **Happy?** *No* means go round again. An interest that is already approved must be unapproved before you can type an amount on it.
7. **Lock** stops further changes and is needed for step 9.
8. **Telling investors** is your choice. The email goes to every investor with access to the deal, including J. Romero.
9. **Create SPV** is done by a company admin.

**How Allocate shares the raise**

```mermaid
flowchart LR
    A["1 · Raise<br/>$2,000,000"]:::sys --> B["2 · Set by hand:<br/>Wei $500,000"]:::staff
    A --> C["3 · What is left:<br/>$1,500,000"]:::sys
    C --> D["4 · Maya $750,000<br/>asked $1,000,000"]:::inv
    C --> E["4 · Cedar Ridge $750,000<br/>asked $1,000,000"]:::inv
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**What the picture shows:** the case where Wei's amount was typed by hand.

1. **The whole amount on offer** is $2,000,000.
2. **Hand-set amounts come out first.** Wei gets the $500,000 you typed.
3. **The rest** is $2,000,000 minus $500,000, which is $1,500,000.
4. **The others share the rest** in proportion. Maya and Cedar Ridge asked for $2,000,000 together, so each gets three quarters of what they asked for: $750,000.

With nobody set by hand, step 2 is skipped and all three are cut back equally. That is the second line of the table below.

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
    A["1 · Approve<br/>button"]:::appr --> C{{"3 · Approver role?"}}:::sys
    B["2 · Tick in<br/>the row"]:::appr --> C
    C -->|"No"| X["Not approved"]:::stop
    C -->|"Yes"| D["4 · Approved. An RM's client<br/>becomes an investor"]:::sys
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**There are two ways to approve. New: they now do the same thing.**

1. **The Approve button** on the interest.
2. **The tick in the allocation row**, handy when you are working down the list.
3. **Approver role?** Both need it. For anyone else the row shows "Needs the Approver role" instead of a tick box. If an *RM* (a relationship manager acting for a client) sent the interest without a KYC, the row shows "Needs a KYC first".
4. **Approved.** The investor is emailed. An RM's client is also added to your list of investors, so Create SPV will not refuse them later. [More on RMs](#relationship-manager).

- **The tick is an approval.** **New:** it needs the Approver role, like the button. It also emails the investor, so do not tick it as a private note.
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

**In words:** the left side is what you have now, and the right side is what CapHive makes from it.

- **The offer becomes a company.** Northstar Robotics SPV is a new record, and the opportunity stays as history.
- **Each allocated interest becomes a commitment**, the investor's place in the SPV. Maya's $800,000 carries over.
- **The identity record (KYC) is linked**, not copied. If Maya picked none, CapHive uses her latest verified one.
- **The template's settings are copied in.** Changing the template later does not change this SPV.

### First, a template (once)

**Funds › SPVs › Templates** (`/spv_templates`). Its values are copied, so changing it later never changes SPVs already made.

```mermaid
flowchart LR
    A["SPV template"]:::admin --> B{{"1 · Market"}}:::admin
    B -->|"US"| B1["Filings and<br/>eligibility check"]:::comp
    B -->|"None"| B2["Neither"]:::sys
    A --> C{{"2 · Company<br/>exemption"}}:::admin
    C -->|"3(c)(1)"| C1["Few investors:<br/>watch the limit"]:::staff
    C -->|"3(c)(7)"| C2["Everyone must be a<br/>qualified purchaser"]:::kyc
    A --> D{{"3 · Offering<br/>exemption"}}:::admin
    D -->|"506(b)"| D1["No extra reminder"]:::sys
    D -->|"506(c)"| D2["Reviewer reminded to<br/>check evidence"]:::kyc
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**The three choices.** An *exemption* is a legal reason why normal, heavier rules do not apply. Your lawyer picks them, and you enter them.

1. **Market.** Choose **US** for an SPV with US rules. It turns on the filings list and the check on each investor.
2. **Company exemption:** why the SPV need not register as an investment company.
   - **3(c)(1)** means few investors, normally up to 100.
   - **3(c)(7)** has no such count here, but every investor must be a *qualified purchaser*. That is a much higher bar than accredited: for a person, at least $5,000,000 in investments. Maya would need to meet it too.
3. **Offering exemption:** how you may find investors.
   - **506(b)** means no public advertising.
   - **506(c)** allows advertising, but you must check proof that each investor qualifies. CapHive reminds the reviewer and does not enforce it.

| Decision | Options | Consequence |
|---|---|---|
| Market | US or none | US turns on filings and the eligibility check, on every site. A new template starts with the site's own market: US on the US site, None elsewhere |
| Offering exemption | 506(b) or 506(c) | 506(c): the members tab reminds the reviewer to check evidence. It does not block |
| Company exemption | 3(c)(1) or 3(c)(7) | 3(c)(7): every member must be a qualified purchaser |
| Investor cap | A number, or blank | Creation is refused above it. Blank means no cap here, though the 3(c)(1) members tab still measures against 100 |
| Declaration (**New**) | Your own wording, checkboxes, validity and reuse | Copied to each new SPV, where it can be edited. See [your firm's own declaration](#your-firms-own-declaration) |
| Fees and carry | Percentages | Saved on the SPV's unit class |
| Copy documents from | One of your funds, or none | Copies its commitment, call, statement and distribution templates |

**After the SPV exists (New):** a company admin can change its target company, formation state, EIN, exemptions and investor cap with **Actions › Edit Fund**, step **SPV Details**.

- A blank EIN box keeps the EIN already stored. Only its last four digits are ever shown.
- The cap cannot be set below the number of investors already in the SPV.
- Switching to 3(c)(7) makes members who are not qualified purchasers *Blocked*.
- Fees and documents come from the template only when the SPV is made.

### Then the preview and the button

```mermaid
sequenceDiagram
    autonumber
    actor P as Priya (company admin)
    participant V as Preview
    participant J as Background job
    P->>V: Create SPV
    V-->>P: Who gets what, blockers, warnings
    Note over P,V: Nothing is saved yet
    P->>V: Confirm in the popup
    V->>J: Start
    J->>J: Check everything again
    alt All good
        J-->>P: SPV created with 3 commitments
    else Something is wrong
        J-->>P: Not created, with the reason
    end
    Note over P,J: Each investor is told once, by bell and email (New)
```

**Step by step**

1. **Priya chooses Create SPV** from the Allocation menu.
2. **The preview** lists Maya, Cedar Ridge and Wei with their amounts, and anything that stops or worries CapHive. She can leave without changing anything.
3. **She confirms** in the popup.
4. **The work starts in the background**, so she can carry on with something else.
5. **It checks again**, permissions and blockers, in case someone changed something in between.
6. **or 7. The answer.** The dashed frame marked *alt* means "one of these two happens". Either the SPV and all three commitments are made, or nothing is and Priya sees why.

**New:** once it is made, Maya, Cedar Ridge and Wei are each told once what to do next. If Priya undoes the SPV soon after, that message has already gone, so check the preview first.

For Northstar: three commitments totalling $2,000,000. J. Romero is listed under **Left out**, "Not approved".

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| Go now, or fix warnings first | Create, or go back | A warning never stops you, but a missing KYC blocks signing later on a US SPV | Yes, by undo | Company admin |
| SPV name | Any name not already used | The Form D check compares it with the filed issuer name | Editable on the fund | Same |
| Commitment date | Any date | Goes on every commitment. Used for filing dates until an investor's signed copy exists | Editable on each commitment | Same |
| Which template | An active one | Sets the exemptions, cap, fees and documents | Exemptions and cap can be edited (**New**). The rest only by undo | Same |

**Blockers and warnings**

```mermaid
flowchart TD
    A{{"1 · Allocations<br/>locked?"}}:::admin -->|"No"| X["Staff lock them"]:::stop
    A -->|"Yes"| B{{"2 · An approved interest<br/>has an allocation?"}}:::admin
    B -->|"No"| Y["Approve and<br/>allocate first"]:::stop
    B -->|"Yes"| C{{"3 · Within the cap, name free,<br/>template and date set?"}}:::admin
    C -->|"No"| Z["Correct it<br/>on the form"]:::stop
    C -->|"Yes"| D{{"4 · Every KYC<br/>verified?"}}:::admin
    D -->|"No"| W["Only a warning. Create,<br/>and verify before signing"]:::staff
    D -->|"Yes"| E["5 · Create SPV"]:::admin
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Can I press Create?** Work down the questions:

1. **Locked?** The amounts must be fixed first.
2. **Is there anyone to put in?** At least one approved investor needs an amount.
3. **The form.** The *cap* is the most investors the template allows. Too many, a name already used, or a missing template or date all stop you. If you are over the cap, you must leave someone out or use another template.
4. **KYCs verified?** *No* does not stop you. If Wei's identity is not verified yet you can still create the SPV, but his agreement normally cannot be made until it is.
5. **Create.** The table below has the few rarer blockers.

| Blocks creation | Only warns |
|---|---|
| Allocations not locked | No KYC, or KYC not verified |
| No approved interest has an allocation | An investor has more than one KYC |
| More investors than the cap; those over it are named | Two interests from one investor (two commitments, one place under the cap) |
| The name is taken, or this opportunity already has an SPV | Total is above the raise |
| No template or no commitment date | No signatory email for an investor, or none for the fund (**New**) |
| An RM's client was never created as an investor ([what to do](#when-it-is-refused-and-what-to-do)) | |
| One of the firm's own validation rules refuses a commitment; found when the job runs | |

**What freezes:** interests cannot be added, edited, approved, unapproved or deleted. Allocations cannot be run, changed or unlocked. The opportunity cannot be deleted. Its text and notices still work.

**Without an opportunity:** **Funds › SPVs › New SPV** makes an empty SPV, where you add commitments yourself. You can enter the EIN there, or later with **Actions › Edit Fund** (**New**). Undo creation is not offered for it. **New:** each investor you add by hand is told once, as after a conversion. Imported ones are not.

### The life of a conversion

```mermaid
stateDiagram-v2
    state "Being created" as P
    state "SPV exists, opportunity frozen" as C
    state "Failed, nothing saved" as F
    state "Undone, opportunity open again" as U
    [*] --> P: confirmed
    P --> P: Retry, after 15 minutes
    P --> C: all commitments made
    P --> F: any one refused
    F --> [*]: fix, then create again
    C --> U: Undo creation
    U --> [*]: change, then create again
```

**How to read it:** the black dot at the top is where Priya confirms.

- **Being created.** Normally short. If it is still here after 15 minutes, a **Retry** button appears.
- **SPV exists.** All three commitments were made. The opportunity is now *frozen*: its interests and amounts cannot change.
- **Failed.** Even if only Wei's commitment was refused, nothing is saved, so there is never half an SPV. Fix the reason and create again.
- **Undone.** Priya used **Undo creation**. The opportunity opens again, and she can create a new SPV from it.

## 9. Stages 5 and 6: check each investor, then sign

### Before you start: what may still be missing

| Missing | Where to add it |
|---|---|
| Investor signatory emails, if the preview warned of none (**New:** otherwise copied from the KYC or the interest) | Each commitment |
| Fund signatory emails, if the preview warned of none (**New:** otherwise copied from the template's source fund) | The SPV's edit form |
| A KYC, where the preview warned of none | Create it, then link it on the commitment |

### Stage 5: is this investor allowed in?

**Screens:** the KYC page, card **Eligibility and tax**; the SPV page, tab **Members eligibility**. Firms with the SPV feature, on every site.

1. The investor, or staff for them, opens the KYC and chooses **Complete declaration**. **New:** the message sent when the SPV is created asks them to. They are not reminded automatically after that.
2. KYC approvers get a bell alert when an investor sends one.
3. Dana presses **Accept** or **Reject**.
4. Someone adds a W-9 or W-8 with **Add tax form**.

```mermaid
flowchart TD
    A{{"1 · KYC on the<br/>commitment?"}}:::sys -->|"No"| X1["Blocked"]:::stop
    A -->|"Yes"| B{{"2 · Declaration?"}}:::sys
    B -->|"None, rejected<br/>or expired"| X2["Blocked"]:::stop
    B -->|"Waiting"| R1["Needs review"]:::kyc
    B -->|"Accepted"| C{{"3 · Qualifies for<br/>this SPV?"}}:::sys
    C -->|"No"| X3["Blocked"]:::stop
    C -->|"Yes"| D{{"4 · AML check<br/>clear?"}}:::sys
    D -->|"Possible match, or company<br/>screened as a person"| R2["Needs review"]:::kyc
    D -->|"Clear, or not<br/>screened yet"| E["5 · Eligible: may be<br/>sent documents to sign"]:::sys
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**How CapHive decides.** It works this out itself each time you look, going down the questions:

1. **KYC?** Without an identity record there is nothing to check.
2. **Declaration?** The investor's statement of why they may invest. Wei has not sent his, so he is **Blocked** here. If it is waiting for Dana, the member **Needs review**.
3. **Qualifies?** An accepted declaration can still fail, for example if the investor ticked "None of these", disclosed a securities ban, or is not a *qualified purchaser* in a 3(c)(7) SPV.
4. **AML?** The *anti-money-laundering* check against sanctions and watch lists. Cedar Ridge was checked as a person instead of a company, so it **Needs review**. Not being checked at all is only a warning.
5. **Eligible.** Maya passes all four and can be sent her agreement.

**Blocked** means the investor or staff must supply something. **Needs review** means a KYC approver must decide. Neither can be sent documents to sign. **New:** a Blocked member also gets no call notice and cannot pay. One who needs review can.

"Qualifies" means: has an accredited basis, has disclosed no securities conviction or ban, and is a qualified purchaser if the SPV is 3(c)(7).

**A member is not Eligible: who acts?**

```mermaid
flowchart LR
    A["1 · Blocked"]:::stop --> B{{"Why?"}}:::staff
    B -->|"No KYC linked"| B1["Staff link one on<br/>the commitment"]:::staff
    B -->|"No declaration,<br/>rejected or expired"| B2["Investor or staff<br/>send a new one"]:::inv
    B -->|"Does not qualify"| B3["Cannot join as<br/>things stand"]:::stop
    C["2 · Needs review"]:::kyc --> D{{"Why?"}}:::staff
    D -->|"Declaration waiting"| D1["KYC approver<br/>accepts or rejects"]:::kyc
    D -->|"AML check"| D2["KYC approver<br/>records the result"]:::kyc
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**What to do.** The tab shows the reason next to each member.

- **1. Blocked** has three kinds of cause:
  - *No KYC:* staff link the investor's identity record to the commitment.
  - *No good declaration:* Wei fills one in, or staff do it for him. A declaration lasts 12 months, or the period your firm sets, so an old one may have run out. A KYC that is already verified still takes a new one, and stays verified.
  - *Does not qualify:* the answers themselves rule the investor out. Only a new declaration with different, true answers would change that. Ask your lawyer.
- **2. Needs review** is always for the KYC approver: read Wei's waiting declaration, or look into Cedar Ridge's AML result.

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| The declaration | Accept or Reject with a reason | Accept: valid 12 months unless the SPV says otherwise, in every US SPV with the same wording that takes it. Reject: Blocked, even if an older one was accepted | **No**, but a new declaration can be recorded | KYC approver |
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

### Your firm's own declaration

**New.** Company admins set it under SPV templates, **Declaration**, or on an SPV's page: open the fund details panel, then **SPV details**, **Edit declaration**. If you change nothing, investors see CapHive's wording, a declaration lasts 12 months, and it covers every US SPV the KYC is in.

**Why:** a firm's lawyers will want the exact words. CapHive still has to know what each answer *means*, or it could not tell who may sign.

**Where the wording lives**

```mermaid
flowchart LR
    A["1 · SPV template:<br/>your wording and rules"]:::admin --> B["2 · Copied to<br/>each new SPV"]:::sys
    B --> C["3 · Edit it for<br/>this SPV"]:::admin
    C --> D["4 · Maya answers<br/>and ticks the boxes"]:::inv
    D --> E["5 · Her answers are kept with<br/>the exact words she saw"]:::sys
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

1. **The template.** The firm writes the statement and the wording of each choice, once.
2. **Copied.** Each new SPV starts with that wording. Changing the template later does not change SPVs already made.
3. **Edit.** If the lawyers want other words for Northstar Robotics SPV, change them there only.
4. **Maya answers.** She picks how she qualifies, then ticks the *acknowledgements*: statements such as "I have read the offering documents". Those are ticked for each SPV.
5. **Kept.** **View** beside a declaration shows it. If anyone asks in three years what Maya agreed to, the exact text is there, even if the firm has changed its wording since.

**How CapHive decides when the words are yours**

```mermaid
flowchart LR
    A["1 · Your words:<br/>I earn over $200,000 a year"]:::admin --> B["2 · Fixed meaning:<br/>Income"]:::sys
    B --> C["3 · May pass"]:::sys
    D["4 · Always offered:<br/>None of these"]:::sys --> E["Blocked"]:::stop
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

1. **Your words** are what Maya reads.
2. **The fixed meaning** is what CapHive uses. When you write or add a choice, you say which meaning it has.
3. **The meaning decides**, not the words. "Income" can pass, once a KYC approver accepts it.
4. **None of these** is always there, so nobody is pushed into a false answer. You may hide or add other choices, but not this one.

**When is an earlier declaration reused?** Say Maya already has one from another SPV of the same firm.

```mermaid
flowchart TD
    A{{"1 · Reuse<br/>switched on?"}}:::sys -->|"No"| X["Maya sends<br/>a new one"]:::inv
    A -->|"Yes"| B{{"2 · Accepted and<br/>still valid?"}}:::sys
    B -->|"No"| Y["Maya sends<br/>a new one"]:::inv
    B -->|"Yes"| C{{"3 · Wording<br/>identical?"}}:::sys
    C -->|"No"| Z["Maya sends<br/>a new one"]:::inv
    C -->|"Yes"| D["4 · Reused. She only ticks<br/>this SPV's checkboxes"]:::sys
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

1. **Reuse** is a setting. Off means a new declaration for every SPV.
2. **Still valid?** The firm sets how long one lasts.
3. **Identical?** Even a small change in wording means Maya never agreed to these words, so she is asked again.
4. **Reused.** Her answers carry over, but the acknowledgements are about this SPV, so she ticks them again.

| Setting | Choices | If you leave it |
|---|---|---|
| Statement and choice wording | Your own text; each choice keeps one of CapHive's meanings | CapHive's wording, no statement. Have your lawyer review it |
| Which choices are offered | Hide or add; "None of these" stays | All of CapHive's |
| Acknowledgement checkboxes | Each one required or optional. A required one holds signing and calls until the investor ticks it; staff cannot | None |
| Validity | 1 to 60 months | 12 months |
| Reuse across SPVs | On or off | On |

- **Changing the wording of an SPV with members** Blocks them until they answer the new words. The popup says how many, before you save.
- **Maya sees what each SPV needs** on her KYC page, card **Eligibility and tax**.

### Stage 6: sign

```mermaid
sequenceDiagram
    autonumber
    actor S as Staff
    actor A as Arun (Approver)
    participant C as CapHive
    participant E as E-sign provider
    actor M as Maya
    S->>C: Generate Documents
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
```

**Step by step**

1. **Staff press Generate Documents** on Maya's commitment.
2. **CapHive makes the agreement** from the template, with her name and $800,000 filled in.
3. **Arun reads and approves it.**
4. **Staff press Send for eSign.**
5. **CapHive checks** that Maya is Eligible at that moment.
6. **If not,** nothing is sent and staff see why.
7. **to 11. If she is,** the agreement goes to the e-signing service, an outside company that collects signatures. It emails Maya, she signs, and once **everyone** has signed, including the fund's own signatory, the signed copy comes back to CapHive.

The signed copy is what later makes CapHive suggest the first sale date.

| Decision | Options | Consequence | Reversible? | Who may |
|---|---|---|---|---|
| Approve the document | Approve, or fix and regenerate | Only an approved document can go out | Yes | Approver |
| Send now, or wait | One document, or a whole folder | A folder send skips the members who are not eligible and names them | A company admin can cancel what is out | Whoever may update the document; folders: company admin |
| Who signs last | You set the signers | The signed copy is made when the **last** person signs, so a late countersignature moves the suggested first sale date | You can enter another date | Staff |

**What blocks you**

```mermaid
flowchart TD
    A{{"1 · Generate Documents<br/>shown?"}}:::staff -->|"No"| A1["KYC approver<br/>verifies the KYC"]:::kyc
    A -->|"Yes"| B{{"2 · Document<br/>approved?"}}:::staff
    B -->|"No"| B1["Approver<br/>approves it"]:::appr
    B -->|"Yes"| C{{"3 · Member<br/>Eligible?"}}:::staff
    C -->|"No"| C1["Back to stage 5.<br/>The reason is shown"]:::stop
    C -->|"Yes"| D{{"4 · Every signer<br/>has an email?"}}:::staff
    D -->|"No"| D1["Add it on the<br/>commitment or SPV"]:::staff
    D -->|"Yes"| E["5 · Send for eSign"]:::staff
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**"I cannot send Maya's agreement."** Find the first *No*:

1. **No Generate Documents button?** Her identity record is not verified yet.
2. **Not approved?** Ask Arun.
3. **Not Eligible?** The page says why, for example "No eligibility declaration yet". Go back to stage 5.
4. **A signer without an email?** The investor's signatory emails are on the commitment, and the fund's are on the SPV. **New:** creating the SPV fills them in where it can, and the preview warns where it cannot.
5. **All yes:** the button is there. If it still is not, the document may already be out for signature.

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
    A["1 · Create call, 100%"]:::staff --> B["2 · Generate and<br/>approve notices"]:::staff
    B --> C["3 · Approver<br/>approves the call"]:::appr
    C --> D["4 · Send notices"]:::staff
    D --> E["5 · Money arrives"]:::inv
    E --> F["6 · Record and<br/>verify payment"]:::staff
    F --> G["7 · Investor gets<br/>confirmation"]:::sys
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef appr fill:#ffe0b8,stroke:#c77700,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**Step by step.** A *capital call* is the SPV asking its investors to send the money they committed.

1. **Create the call.** 100% means "send everything now". Many SPVs call it all at once, because there is only one investment.
2. **Generate notices**, one letter per investor saying how much, by when and to which account. The Approver approves them.
3. **Approve the call** itself.
4. **Send** the notices by email.
5. **The money arrives** in the SPV's bank account. CapHive does not move it.
6. **Record it.** *Verify* means "I have seen it in the bank".
7. **Confirmation** goes to the investor only if the call is set to send it.

**Who hands to whom**

```mermaid
sequenceDiagram
    autonumber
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

**The same steps, showing who waits for whom**

- **1 to 3.** Staff cannot go on until Arun has approved. Tell him yourself that it is ready.
- **4 to 5.** Now the wait is for Maya's bank transfer.
- **6 to 7.** Staff match the money to Maya. The dotted arrow means it only happens if the call was set to confirm payments.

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
    A{{"1 · Has the<br/>member signed?"}}:::staff -->|"No"| X["Leave out of the call.<br/>CapHive will not stop you"]:::stop
    A -->|"Yes"| B{{"2 · Is the member<br/>Eligible?"}}:::staff
    B -->|"Needs review"| Y["Settle it first.<br/>CapHive will not stop you"]:::stop
    B -->|"Blocked"| Z["No notice goes out and<br/>payment is refused (New)"]:::stop
    B -->|"Yes"| C["3 · Include in<br/>the call"]:::staff
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Why this check is still yours.** CapHive now stops one case for you, a *Blocked* member. It does not check signatures.

1. **Signed?** Without a signature, Wei has not agreed to pay anything.
2. **Eligible?** Taking money from someone the law does not allow in can put the whole offering at risk.
   - *Blocked* (**New**): Wei gets no notice or reminder, and nobody can record a payment from him. Whoever sent the notices is told his was held back. Once he is Eligible, send again and he gets it.
   - *Needs review*: nothing is stopped, so have the KYC approver decide first.
3. **Include** only those with two yeses. Here Maya goes in and Wei stays out. You can call Wei's money later, in a second call.

Exclusions are fixed when the call is created, so check first.

- **Nothing checks signatures.** An unsigned investor in the call gets a notice and can pay. **New:** a Blocked one, like Wei, is still listed in the call but gets no notice, and a payment from him is refused with the reason. Refunds and corrections still work.
- **The first payment ends undo**, even before it is verified.

## 11. Stage 8: filings

**Who:** staff who can update the SPV. **Screens:** the SPV's **Filings** tab, and **Funds › Filings** (`/spv_filings`) for all SPVs. Rules are under **State rules**.

**CapHive tracks, reminds and checks. It does not file.** You or your lawyer do.

```mermaid
flowchart TD
    A["1 · First document<br/>fully signed"]:::inv --> B["2 · CapHive suggests<br/>the first sale date"]:::sys
    B --> C{{"3 · You decide"}}:::comp
    C -->|"Not a sale"| X["Wait for the<br/>next signature"]:::comp
    C -->|"Confirm, or<br/>another date"| D["4 · Form D and state<br/>notices, with dates"]:::sys
    D --> E["5 · File outside<br/>CapHive"]:::comp
    E --> F["6 · Upload proof"]:::comp
    F --> G["7 · Form D compared<br/>with SEC record"]:::sys
    F --> H["8 · Next amendment<br/>or renewal appears"]:::sys
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**Step by step**

1. **Fully signed** means the last person has signed, which may be the fund's own signatory and not Maya.
2. **CapHive suggests** that day as the *first sale*: when the first investor was committed for good.
3. **You decide**, because it is a legal question. **Not a sale** means "this signature does not count", and CapHive waits for the next one.
4. **The list appears.** **Form D** is the notice to the *SEC*, the US regulator. **State notices** (*Blue Sky* filings) go to each state where an investor lives: California for Maya, New York for Cedar Ridge.
5. **You or your lawyer file them** on the regulators' own sites.
6. **Upload proof** so everyone can see it was done.
7. **CapHive looks up the Form D** in the SEC's public record and compares.
8. **The next one** appears while you are still taking investors: Form D is updated yearly, and some state notices are renewed.

**New:** the suggestion is made as soon as the last person signs. A nightly job and **Refresh filings** also check. If nothing was e-signed, enter the date yourself.

**Our example**

```mermaid
flowchart LR
    A["1 · Maya signs<br/>Mon 1 Mar 2027"]:::inv --> B["2 · Form D<br/>due Tue 16 Mar"]:::comp
    A --> C["3 · California notice<br/>due Tue 16 Mar"]:::comp
    D["4 · Cedar Ridge signs<br/>Thu 4 Mar"]:::inv --> E["New York notice<br/>due Fri 19 Mar"]:::comp
    F["5 · Wei signs"]:::inv --> G["Outside the US:<br/>no state notice"]:::sys
    B --> H["6 · Filed<br/>12 Mar 2027"]:::comp
    H --> I["Amendment<br/>due 12 Mar 2028"]:::comp
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
```

**Reading the dates**

1. **Maya signs first**, so 1 March is the first sale.
2. **Form D** is due 15 days later: 16 March. There is one Form D for the whole SPV.
3. **California** has its own notice because Maya lives there. It counts 15 days from the first sale to someone in that state, which is also 1 March.
4. **New York** starts later, because its first investor, Cedar Ridge, signed on 4 March. 15 days later is 19 March.
5. **Wei lives in Singapore**, so no US state needs a notice for him.
6. **One year after filing**, Form D must be updated if the offering is still open.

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
    direction LR
    state "Not filed yet" as Open {
        direction LR
        state "Scheduled" as S
        state "Due" as D
        state "Overdue" as O
        S --> D: 30 days left
        D --> O: date passes
    }
    state "Evidenced" as E
    state "Not required" as N
    [*] --> Open
    Open --> E: proof uploaded
    Open --> N: marked, or not owed
```

**Before you file.** The large box holds the three states of a filing nobody has proved yet:

- **Scheduled:** more than 30 days left.
- **Due:** 30 days or less. A Form D is nearly always here from the start, as it has only 15 days.
- **Overdue:** the date has passed. You can still file late and upload proof.

There are two ways out of the large box, whichever state you are in:

- **Evidenced:** you filed and uploaded the proof.
- **Not required:** someone marked it so, or it is no longer owed, for example because the only investor in that state was removed.

```mermaid
stateDiagram-v2
    direction LR
    state "Evidenced" as E
    state "Verified" as V
    state "Differs" as X
    [*] --> E: proof uploaded
    E --> V: matches SEC
    E --> X: does not match
    V --> X: later check
    X --> V: later check
```

**After you file.** Only Form D goes past *Evidenced*, because only the SEC's record can be looked up.

- **Verified:** the SEC's public record agrees with CapHive.
- **Differs:** something is not the same, such as the SPV's name or the amount. CapHive shows what, and your lawyer says which side is wrong.
- **The arrows between them:** CapHive checks again later, so a corrected filing can become Verified, and a changed one can become Differs.

**What each status asks of you**

```mermaid
flowchart LR
    A["Scheduled"]:::sys --> A1["Prepare. More than<br/>30 days left"]:::comp
    B["Due"]:::comp --> B1["File outside CapHive,<br/>upload proof"]:::comp
    C["Overdue"]:::stop --> C1["File now, tell<br/>your lawyer"]:::stop
    D["Evidenced"]:::sys --> D1["Form D: wait for the SEC check.<br/>State notice: done"]:::sys
    E["Verified"]:::sys --> E1["Done"]:::sys
    F["Differs"]:::stop --> F1["Amend, or correct<br/>CapHive"]:::comp
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**How to use it:** find the status shown on the filing on the left, and do what is on the right.

- **You have work to do** for *Due*, *Overdue* and *Differs*.
- **You can wait** for *Scheduled*, and for a Form D that is *Evidenced*. A new Form D can take a while to show up in the SEC's record.
- **To amend** means to send the SEC a corrected Form D. **To correct CapHive** means the filing was right and our record was wrong.

- A Form D filed without telling CapHive can still be found: the weekly SEC check moves it straight to Verified or Differs. It needs the CIK.
- State notices have no public record to compare with, so they stop at Evidenced.

## 12. Undo and exceptions

**Steps you cannot take back**

```mermaid
flowchart LR
    A["Email sent"]:::staff --> A1["Cannot be recalled"]:::stop
    B["First signature, payment,<br/>confirmed sale or filing"]:::inv --> B1["Undo creation<br/>is over"]:::stop
    C["Declaration accepted<br/>or rejected"]:::kyc --> C1["Only a new declaration<br/>replaces it"]:::stop
    D["Filing marked<br/>Not required"]:::comp --> D1["Reminders stop<br/>for good"]:::stop
    E["Offering marked<br/>closed"]:::comp --> E1["No more amendments<br/>or renewals"]:::stop
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**In words:** pause before each step on the left. The right side is what you are left with.

- **Emails:** once Maya has read "you are allocated $800,000", changing it means an awkward second message.
- **First signature or payment, or (New) a confirmed first sale or a filing:** before it you can remove the SPV and start again. After it you can only correct the SPV.
- **Declaration decided:** if Dana accepts Wei's by mistake, the way back is a new declaration that she then rejects.
- **Not required, and closed:** no button reopens either of them, so get your lawyer's yes first.

**Undo SPV creation** is on the SPV page, in the **Actions** menu. A company admin can use it.

```mermaid
flowchart TD
    A{{"1 · Any money<br/>received?"}}:::sys -->|"Yes"| X1["Refused"]:::stop
    A -->|"No"| B{{"2 · Anything added<br/>by hand?"}}:::sys
    B -->|"Yes"| X2["Refused"]:::stop
    B -->|"No"| C{{"3 · Has anyone<br/>signed?"}}:::sys
    C -->|"Yes"| X3["Refused"]:::stop
    C -->|"No"| F{{"4 · First sale confirmed<br/>or filing made? (New)"}}:::sys
    F -->|"Yes"| X4["Refused"]:::stop
    F -->|"No"| D["5 · SPV removed.<br/>Allocations stay locked"]:::sys
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**What happens when Priya presses Undo creation.** CapHive asks four questions, and one *Yes* is enough to refuse:

1. **Money?** Any payment counts, even one not yet verified.
2. **Added by hand?** This means units, ledger entries (bookkeeping lines), distributions (money paid out) or extra commitments. Undo only removes what creation made, so it will not throw away someone's later work.
3. **Signed?** One signature by one person counts, even if others are still waiting.
4. **Filed? (New)** A confirmed first sale date, uploaded proof, or a Form D found on the SEC's record. A regulator may already know about this SPV. Filings that are only listed as owed do not count.
5. **Removed.** The SPV goes, with its three commitments and any call nobody has paid. The opportunity can change again. Unlock the allocations if you want to change an amount.

| Kept | Removed | Not done for you |
|---|---|---|
| Investors, KYCs, declarations, interests | The SPV, its commitments, unpaid calls | Nobody is told. Investors have already heard about the SPV (**New**), so tell them yourself |

**Undo now looks at filings (New).** If everyone signed on paper and you have not yet confirmed a first sale date, CapHive cannot know, and still allows undo. Do not undo then.

**Something is wrong. Where do I go?**

```mermaid
flowchart TD
    A{{"1 · Does the SPV<br/>exist yet?"}}:::staff -->|"No"| B["2 · Unlock, fix,<br/>allocate, lock"]:::staff
    A -->|"Yes"| C{{"3 · Is it only the EIN,<br/>exemption or cap?"}}:::admin
    C -->|"Yes"| E["4 · Admin: Edit Fund,<br/>SPV Details step (New)"]:::admin
    C -->|"No"| D{{"5 · Signed, paid, filed or<br/>records added?"}}:::admin
    D -->|"Yes"| F["Correct the SPV itself,<br/>with your lawyer"]:::stop
    D -->|"No"| G["6 · Admin: Undo creation,<br/>then do step 2 and<br/>create again"]:::admin
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
```

**Example: Cedar Ridge should have had $700,000, not $800,000.**

1. **No SPV yet?** This is the easy case.
2. **Fix it on the opportunity:** unlock, correct the amount, allocate and lock again.
3. **What is wrong?** Here it is an amount, so go on to step 5.
4. **A wrong EIN, exemption or cap** is simply edited. No undo is needed. If a filing already went out with the old details, ask your lawyer.
5. **Has anything happened in the SPV?** If someone signed or paid, or it was filed, undo is refused. Change Cedar Ridge's commitment itself, and ask your lawyer what the investor must sign again. If signing was on paper, CapHive does not know, so do not undo.
6. **Otherwise undo**, fix as in step 2, and create it again.

| Situation | What to do today |
|---|---|
| Wrong amount, nothing signed or paid | Undo, unlock, fix, lock, create again |
| Wrong amount, already signed, paid or filed | Undo is refused. Correct the commitment on the SPV, with your lawyer's advice |
| Wrong exemption, cap or EIN | **New:** a company admin edits it with **Actions › Edit Fund**, step **SPV Details** |
| An investor drops out before the SPV | An Approver unapproves; run Allocate again |
| A late investor, after the SPV | Add a commitment to the SPV by hand. The investor is told what to do next (**New**). The cap is not enforced, and undo is no longer possible |
| Creation failed | Nothing was saved. Read the reason, fix, create again |
| Creation still running after 15 minutes | Press **Retry** on the status page |
| Declaration rejected or expired | Record a new one. Documents already out stay out |
| Investor removed from the SPV | Their state's open notice becomes Not required if nobody else there invested |

## 13. What investors see, and who is told

### What investors see

```mermaid
flowchart TD
    A["1 · Deal preview"]:::inv --> B["2 · Own interest<br/>and allocation"]:::inv
    B --> C["3 · The SPV in<br/>the portal"]:::inv
    C --> D["4 · Own declaration<br/>and tax form"]:::inv
    D --> E["5 · Own approved<br/>documents"]:::inv
    E --> F["6 · Own amount due<br/>and payments"]:::inv
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
```

**What Maya sees as time goes on**

1. **The deal page**, once she has access.
2. **Her own request and what she was given.** The $800,000 shows as soon as staff press Allocate, even before they lock it.
3. **The SPV**, as soon as it is created.
4. **Her answers and tax form**, and the reason if a declaration was rejected.
5. **Her agreement**, once the Approver has approved it.
6. **What she owes and has paid.**

The word *own* matters: she never sees Cedar Ridge's or Wei's figures.

| Stage | The investor sees | The investor never sees |
|---|---|---|
| Opportunity | The preview page, once given access | Other investors' interests |
| Interest | Their own: amount, approved, verified, allocation | The firm's comment, the "Set by hand" mark |
| SPV created | The SPV in their portal, straight away, and one message saying what to do next (**New**) | SPV details, the Create and Undo screens |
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
    J["SPV created (New)"]:::sys --> I
    L["New interest (New)"]:::sys --> S["Staff tagged IO,<br/>else all employees"]:::staff
    H["Allocation run,<br/>declaration decided"]:::sys --> N["Nobody"]:::stop
    classDef inv fill:#cfe2ff,stroke:#3b6fc4,color:#1f2328
    classDef admin fill:#e2d4f7,stroke:#7048b6,color:#1f2328
    classDef kyc fill:#f9d0e4,stroke:#b83280,color:#1f2328
    classDef comp fill:#fff3b0,stroke:#a68a00,color:#1f2328
    classDef sys fill:#e9ecef,stroke:#6c757d,color:#1f2328
    classDef stop fill:#f8c9c9,stroke:#c0392b,color:#1f2328
    classDef staff fill:#d1f0e0,stroke:#2f855a,color:#1f2328
```

**In words:** the left side is what happened, and the right side is who CapHive tells without being asked.

- **Investors** hear about their approval, about being placed in an SPV (**New**), and about a verified payment if the call is set to say so.
- **KYC approvers** hear that a declaration is waiting for them.
- **Staff tagged Compliance** hear about deadlines, declarations running out, and an SPV getting close to its investor or retirement-money limit.
- **Employees tagged IO** hear about each new interest (**New**). If nobody has the tag, every active employee does, so tag the right people.
- **Nobody** hears about the red row. Tell Maya yourself if you accept or reject her declaration.

This shows the automatic alerts only. The table below has the full list, including the emails you send yourself.

| Event | Who is told | How | Automatic? |
|---|---|---|---|
| Opportunity open, or allocated | Contacts of investors with access | Email and bell | No, you send it |
| A new interest arrives, from an investor or an RM (**New**) | Employees tagged **IO**. If none, all active employees | Email and bell | Yes |
| Interest approved | That investor's contacts. For an [RM's interest](#relationship-manager): the RM, not the client | Email and bell | Yes |
| Allocations run, set or locked | Nobody | | |
| SPV created or failed | The admin who pressed Create | On-screen alert | Yes |
| Investor placed in an SPV, by creation or by hand (**New**) | That investor's contacts | Email and bell, once | Yes |
| Call notice held back, the member is Blocked (**New**) | Whoever pressed Send | On-screen alert | Yes |
| Investor sends a declaration | KYC approvers | Bell | Yes |
| Declaration accepted or rejected | **Nobody**. The investor sees it on the KYC | | |
| Declaration or W-8 runs out within 30 days | Staff tagged Compliance | Bell, once | Yes, nightly |
| Investor limit or retirement share near or over | Staff tagged Compliance | Bell, once per level | Yes, nightly |
| Document to sign | The signers | From the e-sign provider | When you send it |
| Capital call notice | Contacts of investors in the call | Email | No, you send it |
| Payment verified | That investor's contacts | Email, if the call is set to | Yes |
| First sale date to confirm | Staff tagged Compliance and those who can update the SPV. Company admins too from 3 days before Form D is due, or if there is nobody else | Email and bell, from the day of the last signature (**New**), then daily until decided | Yes |
| New filings, due within 7 days, overdue, differs | Staff tagged Compliance. If none, company admins | Email and bell, once each | Yes |

**Tag someone IO before the first opportunity (New)**, or every active employee is told about each interest.

**Tag someone Compliance before the first SPV.** If nobody is tagged, eligibility and limit alerts go to no one.

## 14. Designed or suggested, not built

| Not built | Until then |
|---|---|
| Interest screens: investor withdrawing an interest, hiding allocations until locked (proposed in the [screen review](../../openspec/changes/io-eoi-screen-refresh/review.md)) | Staff delete an unapproved interest; allocate only when you are ready for investors to see it |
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
- [ ] The firm has SPVs switched on, and someone is tagged Compliance and IO
- [ ] Someone other than the preparer has the Approver role
- [ ] The template's exemptions, cap, fees and documents are right. Fees and documents are fixed at creation
- [ ] The right investors have access, the currency is right, and the last date is right

**Before you lock**
- [ ] Every interest you accept is approved by someone with the Approver role
- [ ] Data room access is given, since it cannot change after approval
- [ ] No unapproved interest has an amount set by hand
- [ ] The allocations add up to what you want to raise

**Before you press Create SPV**
- [ ] Warnings read: who has no KYC, or an unverified one?
- [ ] **Left out** shows only the people you mean to leave out
- [ ] Name, template and commitment date are right
- [ ] You are ready for investors to be told: the message goes out at once (**New**)

**Before anyone signs (last easy chance to undo)**
- [ ] Amounts and names are checked. One signature or payment, a confirmed first sale or a filing ends undo
- [ ] Investor and fund signatory emails are right, and none are missing
- [ ] Every member is **Eligible**; country, state and tax form are on file
- [ ] The investor limit and retirement-plan share are within bounds

**Before you call money**
- [ ] Everyone in the call has signed and is Eligible. CapHive stops only Blocked members (**New**)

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
