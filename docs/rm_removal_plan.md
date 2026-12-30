# Removing Relationship Managers (RMs)

**Status:** the first release is built on the branch `rm_to_advisor` (no new RMs, the clean-up task `rake rm:cleanup`, and pieces A, B and C). Not merged and not live. Next: run the clean-up on India and US, then the second release removes the rules.

**In short:** CapHive has two ways for an outsider to act for an investor: the *Relationship Manager* and the *Investor Advisor*. We want only the second. No real customer uses RMs, so removing them breaks nobody. Investor Advisors cover part of what RMs do today. Three pieces must be built to cover the rest: a way to add an advisor to a client for a sale, deal or opportunity; a way for an advisor to bring in a brand new client; and one screen where an advisor sees all their clients together.

**Contents**

1. [The words used here](#1-the-words-used-here)
2. [How each one works, with one example](#2-how-each-one-works-with-one-example)
3. [Who uses RMs in production](#3-who-uses-rms-in-production)
4. [Summary of all areas](#4-summary-of-all-areas)
5. [Area by area](#5-area-by-area)
6. [The three pieces to build](#6-the-three-pieces-to-build)
7. [Order of work](#7-order-of-work)
8. [How it will be built](#8-how-it-will-be-built)
9. [Safety points](#9-safety-points)
10. [Decisions for you](#10-decisions-for-you)
11. [Appendix: files and how things were counted](#11-appendix)

---

## 1. The words used here

| Word | What it means |
|---|---|
| **The firm** | The CapHive customer who runs the funds, deals and sales. |
| **Stakeholder** | A record the firm keeps for each outside party, such as an investor. Each has a category, for example "LP" or "RM". |
| **Client** | The real investor whose money it is. |
| **Contact** | A person with a login who is linked to a stakeholder. The firm must approve the link. |
| **Access grant** | A line saying "this party may see this fund, deal, sale or opportunity". Without one, an outsider sees nothing. |
| **Relationship Manager (RM)** | An outsider who acts for several clients from **their own firm's** login. |
| **RM mapping** | A line saying "this RM firm looks after this stakeholder". It carries five switches: read, create, update, approve, generate documents. |
| **Investor Advisor** | An outsider who acts for a client by **switching into that client's company**, one client at a time. |
| **Fund Advisor** | The same kind of login, but given staff roles inside the firm. They work like the firm's own employee. |
| **Switching** | Picking a client from the company list at the top of the screen. From then on the advisor sees what was granted to them for that client. |
| **Opportunity** | An investment the firm offers to investors before anyone commits. |
| **Interest** (or expression of interest) | An investor's "I would like to put in this much" on an opportunity. The firm approves it. |
| **Prospect** | Someone who is not yet a stakeholder of the firm. |
| **KYC** | The identity and bank form each investor must complete. |
| **Secondary sale** | Existing investors sell their shares to buyers. A seller makes an **offer**; a buyer places a **bid** (the screens also call this an "Interest"). The sale contract is the **SPA**. |
| **SPV** | A fund created for one deal. An opportunity's approved interests can be converted into one. This work is on the unfinished branch `spv_phase0`. |

---

## 2. How each one works, with one example

The same people are used all through this document.

| Name | Who they are |
|---|---|
| **Juniper Ventures** | The firm. **Priya** works there. |
| **Nadia** | Works at **Bridgeway Advisors**, a wealth manager outside the firm. |
| **Cedar Holdings** | Nadia's client. Already a stakeholder of Juniper. |
| **Dune Family** | Nadia's new client. Juniper has never heard of them: a prospect. |

### Today: Nadia is an RM

1. Priya adds Bridgeway Advisors as a stakeholder with the category **RM**.
2. Priya adds Nadia as its contact. When Nadia's login is first created, CapHive sees the RM category and gives her the RM role.
3. Priya adds an RM mapping: "Bridgeway looks after Cedar Holdings", and picks the switches.
4. Priya grants Bridgeway access to a sale or an opportunity.
5. Nadia logs in as Bridgeway. She sees rows for every mapped client **together, in one list**.
6. For Dune Family she sends an interest **in Bridgeway's name** and types in Dune's name and email.
7. When Priya's colleague approves it, CapHive creates Dune Family as a stakeholder and moves the KYC from Bridgeway to Dune.

### After: Nadia is an Investor Advisor

1. Priya adds Nadia as the advisor **of Cedar Holdings**, for a particular fund, sale or opportunity.
2. Nadia logs in and picks **Cedar Holdings** in the company list.
3. She now sees only what was granted to her for Cedar. Anything she sends is **in Cedar's name**.
4. To work for another client, she switches to that client.
5. For Dune Family she uses **Onboard LPs**. It creates Dune as a stakeholder straight away, with Nadia as its advisor.

```mermaid
flowchart LR
  subgraph TODAY["Today: RM"]
    N1["Nadia<br/>logged in as Bridgeway"] --> M["RM mappings"]
    M --> C1["Cedar's rows"]
    M --> C2["Other clients' rows"]
    N1 --> D1["Interest for Dune<br/>filed under Bridgeway"]
    D1 -->|"on approval"| D2["Dune is created,<br/>KYC is moved"]
  end
  subgraph AFTER["After: Investor Advisor"]
    N2["Nadia<br/>one login"] -->|"switch"| E1["Inside Cedar:<br/>only Cedar's records"]
    N2 -->|"switch"| E2["Inside another client:<br/>only that client's records"]
    N2 -->|"Onboard LPs"| F1["Dune is created at once,<br/>interest is in Dune's name"]
  end
```

### The real difference

| Question | RM | Investor Advisor |
|---|---|---|
| Whose name is on the work? | Often the RM firm's, corrected later | Always the client's |
| How many clients on one screen? | All of them | To work: one, switch for the next. To look: all of them, once piece C is built |
| What decides access? | Role + mapping + grant, all three | One grant, for one person and one client |
| Used by customers? | No | Yes: 185 people hold advisor links to 572 companies (Investor and Fund Advisors together) |

---

## 3. Who uses RMs in production

I read the India production copy, which ends on **15 December 2026**. The US site has its own database and was **not** counted. It must be checked before the clean-up.

| What was counted | Count | What it tells us |
|---|---|---|
| People with the RM role | **2** | Both belong to one company, "RM1". |
| Firms with an RM set up | **1** | "Demo Startup", CapHive's demo firm. |
| RM mappings | **1** | It maps RM1 **to itself**. No RM looks after any other client. |
| Stakeholders with category RM | **6** | RM1 to RM6, all in Demo Startup. |
| Advisor logins that also give the RM role | **0** | Nothing to repair on the advisor side. |
| Last sign-in by an RM | **26 Nov 2026** | Someone is still trying the feature in the demo firm. Tell them before removal. |

**So:** every RM record found is demo data. In the tables below, "used through RMs" means a record sent by one of these 2 people, or shared with their company RM1.

---

## 4. Summary of all areas

**Work sizes.** **S**: small edits in a few files. **M**: several files, plus tests. **L**: a new feature with its own screen, rules and tests.

| Area | Can an Investor Advisor replace the RM? | Used through RMs in production | Work |
|---|---|---|---|
| [Interests, existing client](#51-interests-on-opportunities) | **Partly.** The rules allow it, but no screen gives an advisor access to an opportunity | 0 | M (piece A) |
| [Interests, prospect](#51-interests-on-opportunities) | **Not yet.** Needs a new feature | 3, all demo, none approved | L (piece B) |
| [Deals](#52-deals) | **Partly.** Same missing screen | 0 | S, plus piece A |
| [Funds and commitments](#53-funds-and-commitments) | **Yes**, and better than the RM | 0 | S |
| [Capital calls](#54-capital-calls) | **No, on purpose.** The advisor sees the client's own payment request | 0 | S |
| [Distributions](#55-distributions) | **No, on purpose.** The advisor sees the client's own payout | 0 | S |
| [Fund reports](#56-fund-reports) | **No, on purpose** | 0 | S |
| [Formulas and ratios](#57-formulas-and-ratios) | **Formulas: no, on purpose. Ratios: yes** | 0 | S |
| [Secondary sales](#58-secondary-sales) | **Partly.** Same missing screen, and three abilities are lost | 1 sale, 3 bids, 0 offers, all demo | M, plus piece A |
| [Mappings and menu](#59-mappings-and-menu) | **Yes**, by the company switcher | 1 mapping, demo | S |
| [All clients on one screen](#510-all-clients-on-one-screen) | **Not yet**, except for KYCs. Needs a new screen | 0 | L (piece C) |
| [Emails, assistant, other places](#511-emails-the-assistant-and-other-places) | **Yes** | See the section | S |

---

## 5. Area by area

### 5.1 Interests on opportunities

**What this area is.** Juniper offers a chance to invest in Acme Robotics. Investors open the opportunity and send an interest. The firm approves or declines it.

**What the RM does today.** Nadia opens the opportunity as Bridgeway and presses **Express Interest**. The form is fixed to Bridgeway, but because she is an RM it shows two more boxes: the client's name and email. She types "Dune Family". The interest is stored under **Bridgeway**. On approval CapHive creates Dune Family as a stakeholder and moves the KYC to them.

**After removal.** Nadia works in the client's name from the start. For Cedar she switches into Cedar and sends the interest. For Dune she uses the new onboarding form.

**Why "partly" and "not yet".** For Cedar, the access rules already accept an advisor's interest. But the "add an advisor" screen only covers **funds**, so nobody can give Nadia access to an opportunity on Cedar's behalf. For Dune, onboarding already lets an advisor create a new client, but again only into a fund.

```mermaid
flowchart TB
  subgraph T["Today"]
    A1["Nadia sends interest<br/>under Bridgeway,<br/>types Dune's name"] --> A2["Firm approves"]
    A2 --> A3["Dune created as stakeholder"]
    A3 --> A4["KYC moved from<br/>Bridgeway to Dune"]
  end
  subgraph N["After"]
    B1["Nadia opens Onboard LPs,<br/>picks the opportunity"] --> B2["Dune, KYC, advisor link and interest<br/>created together, in Dune's name"]
    B2 --> B3["Firm approves"]
    B3 --> B4["Nothing has to move"]
  end
```

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| Send an interest for an **existing** client. In practice the form files it under the RM's own firm | **Partly.** Works once the advisor has access for that client, but no screen gives it | **0.** No RM interest names a mapped client, since there are none | **M**: piece A |
| Send an interest for a **prospect** by typing a name and email | **Not yet.** Needs piece B | **3 interests**, sent 23 to 25 Nov 2026 in the demo firm. None approved, so no client was ever created this way | **L**: piece B |
| Fill in the client's KYC and attach it | **Yes.** An advisor may fill in a client's KYC before there is a commitment. They cannot reopen its page afterwards until there is one | **1** KYC filed under RM1, demo | None |
| See the interests they sent | **Yes**, for the client they are switched into | The same **3** | **M**: remove the RM boxes and the "create client and move KYC" step. Step 4 |

> Three more interests in production have a typed client name. They were entered by the firms' **own staff**, not by RMs, so they are not RM use. They stay readable.

### 5.2 Deals

**What this area is.** A deal tracks a company raising money. Each investor being approached has a line in the deal, with tasks called activities.

**What the RM does today.** If Juniper shares a deal with Bridgeway, Nadia sees the deal and the lines of her mapped clients in a list. The code also tries to let her add investors and activities. That part **does not work**: it looks for a grant label ("create" or "update") that no screen can produce, so she is refused.

**After removal.** Nadia switches into Cedar and sees Cedar's line and the deal overview.

**Why "partly".** The rules are ready, but an advisor needs a personal grant on the deal for that client, and no screen makes one. Nothing working is lost for activities.

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| See deals shared with the RM's firm | **Partly.** Needs piece A to give access | **0** deals are shared with any RM stakeholder | **M**: piece A, shared with interests |
| See the lines of their clients in a deal | **Partly.** One client at a time, same access needed | **0** deal lines belong to RM stakeholders | **S**: delete the RM rule |
| Add investors or activities | **No.** It does not work for RMs either. Someone who truly needs it can be a Fund Advisor, but then sees every investor in the deal | **0** activities on RM stakeholders' lines | **S**: delete the dead rule |

### 5.3 Funds and commitments

**What this area is.** A fund collects money from investors. A **commitment** is how much one investor has promised.

**What the RM does today.** If Juniper shares a fund with Bridgeway and maps Cedar to it, Nadia sees Cedar's commitment in a list. She cannot **open** it, because the page checks that the investor is her own company.

**After removal.** Nadia is added as Cedar's advisor on that fund. She switches into Cedar and can both list and open Cedar's commitment. This is the normal, busy path: people with advisor links hold **1,321** fund grants in production (Fund Advisors included).

**Why "yes".** It exists, customers use it, and it does more than the RM version.

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| Open a fund shared with their firm | **Yes**, for the client they switched into | **0** funds are shared with RM stakeholders | **S**: delete the RM rule |
| List mapped clients' commitments, payment requests and payouts | **Yes**, and can open them too | **0** commitments, payment requests or payouts belong to RM stakeholders | **S**: same change |

### 5.4 Capital calls

**What this area is.** A capital call is the fund asking all its investors for money. It has two parts: the **call itself** (fund-wide, for staff) and one **payment request per investor**.

**What the RM does today.** Nadia can see fund-wide calls in a list, but is refused when she opens one. Ordinary investors do not see this list at all. The RM is a leftover exception.

**After removal.** She no longer sees the fund-wide list. Switched into Cedar, she sees Cedar's own payment request: how much, by when.

**Why "no, on purpose".** A fund-wide call shows the whole fund's numbers. CapHive already decided that investors and their advisors should not see it.

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| List fund-wide capital calls, without opening them | **No, on purpose.** They get the client's own payment request | **0**: no fund is shared with an RM, so no call can be listed | **S**: delete the exception. Investors stay refused |

### 5.5 Distributions

**What this area is.** The reverse of a call: the fund pays money out. Again there is a fund-wide record and one payout per investor.

**What the RM does today.** The same leftover: Nadia can list the fund-wide distributions but not open them.

**After removal.** Switched into Cedar, she sees Cedar's own payout.

**Why "no, on purpose".** The same reason as capital calls.

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| List fund-wide distributions, without opening them | **No, on purpose.** They get the client's own payout | **0**: no fund is shared with an RM | **S**: delete the exception |

### 5.6 Fund reports

**What this area is.** Reports the firm builds about a whole fund, such as regulatory reports.

**What the RM does today.** Nadia can list them for a fund shared with Bridgeway. Investors cannot.

**After removal.** She no longer sees the list. If Juniper wants Cedar to have a report, it shares the document, as it does for any investor.

**Why "no, on purpose".** These are the firm's working papers.

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| List a fund's reports | **No, on purpose.** Share the document instead | **0**: no fund is shared with an RM | **S**: delete the exception |

### 5.7 Formulas and ratios

**What this area is.** **Formulas** are the firm's rules for splitting money and fees. **Unit settings** describe the fund's unit classes. **Ratios** are results such as IRR.

**What the RM does today.** Nadia can list formulas, ratio formulas and unit settings of a fund shared with Bridgeway. Investors cannot. She can also list ratios, except loan ratios.

**After removal.** The formula lists are gone for her. Ratios remain: switched into Cedar, she sees the fund's ratios and Cedar's own, if the fund has switched on showing them to investors.

**Why the split answer.** Formulas are the firm's private method. Ratios are results meant for investors.

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| List formulas, ratio formulas and unit settings | **No, on purpose.** Staff only | **0**: no fund is shared with an RM | **S**: delete the exception in three places |
| List ratios, except loan ratios | **Yes**, if the fund shows ratios to investors | **0**: same reason | **S**: delete the RM check, and keep loan ratios hidden from outsiders |

### 5.8 Secondary sales

**What this area is.** Juniper runs a sale where existing investors sell shares to buyers. This is what RMs were built for.

**What the RM does today.** Juniper shares the sale with Bridgeway, labelled "RM". Nadia opens it and, when making an offer or bid, **picks a client from a list** of mapped clients. Depending on the mapping switches she can also approve offers and generate documents. She can upload many bids from one spreadsheet.

**After removal.** Nadia switches into Cedar, opens the sale, and makes Cedar's offer or bid. She accepts the sale contract for Cedar. For the next client she switches again.

**Why "partly".** The rules accept an advisor whose grant is labelled Buyer or Seller. As with opportunities, no screen makes that grant for a client's advisor. Three abilities have no replacement: approving offers, generating documents and spreadsheet upload. I suggest letting them go. The first two are really the selling firm's job.

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| Open a sale shared with the RM's firm | **Partly.** Needs piece A | **1 sale**, in the demo firm, shared with RM1 and RM2 | **M**: piece A |
| Make an offer (sell) for a client | **Partly.** Same | **0** offers | **S**: remove the client picker |
| Place or change a bid (buy) for a client | **Partly.** Same | **3 bids**, all for RM1 itself, none verified, last one 4 Feb 2025 | **S**: remove the client picker |
| Accept the sale contract | **Yes**, once they have access | **0**: none of the 3 bids was verified, which must happen first | Included above |
| Approve offers | **No.** The selling firm does this | **0**: there are no RM offers | **S**: delete the rule |
| Generate documents | **No.** The selling firm does this | **Can't be measured.** Documents do not record that an RM's right was used. With 3 unverified bids it is very little at most | **S**: delete the rule |
| Upload many bids from a spreadsheet | **No.** One client at a time, or the firm uploads the sheet | **0** uploads by RMs | **S**: delete the rule |

> Another 134 bids belong to stakeholders RM3 to RM6. Demo staff created them, and those stakeholders are labelled Buyer, so this is not RM use.

### 5.9 Mappings and menu

**What this area is.** The setup screens behind RMs. The mapping page has no menu link; people open it by its address.

**What the RM does today.** Priya creates a mapping for Bridgeway and Cedar. Nadia's menu shows **Secondary Sales** where other investors see Offers and Interests.

**After removal.** There is no mapping. Adding Nadia as Cedar's advisor is the whole setup. Her menu is the ordinary investor menu of the client she switched into.

**Why "yes".** The mapping says "Nadia looks after Cedar". The advisor link says exactly that, for one person instead of a whole firm.

| What exists today | Does the advisor setup cover it? | Used through RMs in production | Work required |
|---|---|---|---|
| Mapping an RM firm to a client | **Yes**, by adding the advisor to the client | **1** mapping, RM1 to itself | **S**: remove the screens, keep the stored row |
| The five switches on a mapping | **Partly.** An advisor has module and permission switches, but not "approve" or "generate documents" | The same **1** mapping | None |
| The RM menu item | **Yes**, by the investor menu | Affects **2** people | **S**: remove it |
| The RM role badge and access label | **Not needed** | **2** people; the "RM" label is on **6** grants (2 each for a sale, a folder and a document) | **S**: remove the badge and the label choice |

### 5.10 All clients on one screen

**What this is.** Not a screen, but a habit the RM design allows: one list holding every client's rows.

**What the RM does today.** With Cedar and four others mapped, Nadia sees five clients' bids in one list.

**After removal.** Nadia opens **My Clients**, a new screen (piece C). It lists what is happening for all five clients. To act on a row, she switches into that client.

**Why "not yet".** CapHive already does this for one subject: KYCs. The **Advisor KYC Status** widget and page show an advisor the KYCs of all their clients at once. Nothing similar exists for interests, bids, offers or deals. Emails already reach her whichever client she is in.

**Looking and acting stay separate.** The new screen is for looking. Every change still happens inside one client, so a mistake cannot mix two clients' data.

| What the RM can do | Can an advisor do it? | Used through RMs in production | Work required |
|---|---|---|---|
| See several clients' records in one list | **Not yet**, except KYCs. Needs piece C | **0.** The only mapping is RM1 to itself, so no RM there has more than one | **L**: piece C |
| Act for any client straight from that list | **No.** One extra step: the row's button switches her into the client first | **0**, same reason | Part of piece C |

### 5.11 Emails, the assistant and other places

**What this area is.** Smaller places that mention RMs.

**What happens today.** When a mapped client's bid changes, the RM firm's contacts are emailed. CapHive's assistants (Jarvis and the support assistant) and the agent outbox do the opposite: they explicitly **refuse** RMs.

**After removal.** Nadia is emailed as Cedar's advisor, because adding her also makes her a contact of Cedar. The refusals are no longer needed once no RM exists.

**Why "yes".** Advisors already receive their client's emails.

| What exists today | Does the advisor setup cover it? | Used through RMs in production | Work required |
|---|---|---|---|
| Emails to the RM when a client's bid changes | **Yes**, as a contact of the client | **Can't be measured** as an RM email: RM1 is mapped to itself, so it is emailed as the investor too. At most it concerns the 3 bids | **S**: remove the extra email |
| Assistants, outbox and data lookups refuse RMs | **Not needed.** Investors and advisors have their own refusals | **0**: the rule only blocks | **S**: remove last, see [Safety](#9-safety-points) |
| An advisor login can be given the RM role | **Not needed** | **0** advisor logins have it | **S**: remove the option |

**Two things that look like RMs but are not. Leave them alone.**

- In evergreen funds, "relationship manager" means the firm's **own employee** in the "Managed by" box.
- Some firms have their own custom field called "Relationship manager".

---

## 6. The three pieces to build

### Piece A: add an advisor to a client for a sale, deal or opportunity (M)

**The gap.** Priya can add Nadia as Cedar's advisor only from a **fund**. Production shows it: all 1,321 grants held through advisor links are on funds. None is on a sale, deal or opportunity.

**The change.** Offer the same "add advisor" form on those three. It creates the same three things as today: the advisor login's link to Cedar, a personal grant on that sale, deal or opportunity, and a contact link so emails arrive. For a sale it also asks **Buyer** or **Seller**.

**Who may do it.** A company admin of the firm, for the firm's own stakeholder and own sale, deal or opportunity. This is the same rule as for funds.

### Piece B: an advisor enters an interest for a prospect (L)

This copies **investor onboarding**, which already lets an advisor bring a new client into a fund.

| Step | What happens | Why it is done this way |
|---|---|---|
| 1. Permission | Priya gives Nadia the existing **Onboard** permission, now also possible on an opportunity | It lets Nadia bring clients in and nothing else. She does not become part of Juniper |
| 2. Screen | Nadia's **Onboard LPs** page lists opportunities as well as funds | She has one place for new clients |
| 3. Form | The onboarding form, with "amount of interest" where the commitment would be | Nothing new to learn |
| 4. Submit | Created together: Dune Family as a stakeholder, its login, a blank KYC, Nadia as its advisor, and an **unapproved** interest in Dune's name. If one fails, none is saved | No half-finished clients |
| 5. KYC | Dune gets the usual KYC email. Nadia may also fill it in | Same as onboarding today |
| 6. Already known | If the name or email is already a stakeholder, the form refuses | Otherwise an advisor could attach themselves to someone else's client |
| 7. Approval | An approver at Juniper approves or declines | The firm keeps the decision, as today |
| 8. SPV | Dune's interest becomes Dune's commitment. Nadia is given access to the new SPV fund as well | Without this she would lose sight of her client at that moment |

```mermaid
sequenceDiagram
  actor P as Priya (firm)
  actor N as Nadia (advisor)
  participant C as CapHive
  actor D as Dune Family
  P->>C: Give Nadia Onboard on the opportunity
  N->>C: Onboard LPs: Dune Family, amount
  C->>C: Create Dune, login, KYC, advisor link, interest
  C->>D: Email: complete your KYC
  D->>C: Fill in the KYC (or Nadia does)
  P->>C: Approver approves the interest
  P->>C: Convert the opportunity to an SPV
  C->>N: Nadia can see Dune's commitment
```

**The same for deals and secondary sales.** The Onboard permission, the Onboarding Partners page and the Onboard LPs page work the same way on all of them. A permission on one record never counts for another.

| On a… | What is created for the prospect | How the firm decides |
|---|---|---|
| Opportunity | An unapproved interest | Approves or declines it |
| Deal | A deal investor with the status **Pending** | Changes the status |
| Secondary sale | A **buyer's** interest, never a seller's offer: a seller already holds shares, so the firm knows them | Short-lists or rejects it |

**Whose email may be used.** An advisor may bring in a new company, or one that is an investor on CapHive. The email of any other kind of company (a fund company, a portfolio company) is refused without saying why, because the advisor would become an advisor *of* that company.

**One side effect.** A declined prospect stays on Juniper's stakeholder list. Under RMs, the client was created only on approval. See [decision 1](#10-decisions-for-you).

### Piece C: "My Clients", one screen for all of an advisor's clients (L)

#### What we copy

CapHive already has **Advisor KYC Status**. It comes as a widget on the investor dashboard and as a full page with an Excel download. Nadia sees one row per client and fund, showing where that KYC stands. Only an advisor who is switched into a client gets it. Everyone else sees nothing.

It is worth copying because it solved the hard part: showing many clients **without showing anything extra**. Its own rule is: "Nothing shows that they would not see by switching into each client in turn."

It does not simply collect everything from Nadia's clients. For each client and each fund, it asks these questions, and a single "no" hides the row:

| # | Question | Why it is asked |
|---|---|---|
| 1 | Does Nadia still have an advisor link to this client? | A removed advisor must disappear at once, even if an old grant was left behind |
| 2 | Is the client an active investor company, and not her own firm? | Links to a fund company are staff links, with different rules |
| 3 | Is the module switched on for **both** the client and Nadia's link? | The menu would be hidden after switching, so the row must be too |
| 4 | Was **this fund** granted to her, personally, for **this client**? | A grant for Cedar says nothing about another client |
| 5 | Has the firm approved her as a contact of this client? | One firm's approval says nothing about another firm |
| 6 | Does the record belong to exactly that client **and** that fund? | Stops a grant on one fund from revealing the client's other funds |

#### What "My Clients" shows

One row per record, with the client's name first. Nadia can filter by client, firm and status.

| Section | What a row shows | Example | Needs |
|---|---|---|---|
| **Interests** | Client, opportunity, amount, sent on, approved or not, allocated amount, whether a KYC is attached | Dune Family, Acme Robotics, $250,000, waiting for approval | Pieces A and B |
| **Open opportunities** | Opportunities shared for a client who has **not** sent an interest yet, with the last date | Cedar Holdings, Acme Robotics, closes 15 March | Piece A |
| **Bids and offers** | Client, sale, buying or selling, quantity, price, short-listed, verified, contract accepted | Cedar Holdings, buying 1,000 shares, verified | Piece A |
| **Deals** | Client, deal, stage | Cedar Holdings, Acme Series B, due diligence | Piece A |
| **Payments** | Client, fund, amount asked for, amount paid, due date; payouts received | Cedar Holdings, $50,000 due 1 April | Nothing. Fund grants already exist |

KYCs stay in Advisor KYC Status. The new screen links to it instead of repeating it.

**What it never shows**, although RMs could list some of these: fund-wide capital calls and distributions, fund reports, formulas, the firm's private comments, other investors' records, and any total that includes them.

#### Who sees it

- **An Investor Advisor** switched into any one of their clients. After signing in, CapHive already puts an advisor into their first client, so they find it straight away.
- **Nobody else.** An ordinary investor, a Fund Advisor and the firm's staff do not see it. Staff already have their own lists.

#### How Nadia uses it

1. She signs in and sees the **My Clients** widget on her dashboard. It starts on the client she is in.
2. She picks **Every client**. Five clients' rows appear together.
3. She sees that Cedar has not answered on Acme Robotics.
4. She presses the row's button. CapHive switches her into Cedar and opens the opportunity.
5. She sends the interest, in Cedar's name, under Cedar's ordinary rules.

```mermaid
flowchart LR
  N["Nadia opens<br/>My Clients"] --> Q{"For each client and record:<br/>all six questions yes?"}
  Q -->|"No"| H["Row is not shown"]
  Q -->|"Yes"| L["Row is listed"]
  L -->|"She presses the button"| S["Switch into that client"]
  S --> O["The record's own page<br/>checks her access again"]
```

#### Access rules

| Rule | What it means in practice |
|---|---|
| **Never more than switching would show** | For every client, the rows must equal what Nadia sees after switching into that client. A test compares the two |
| **The six questions apply to every section** | "This fund" becomes "this sale", "this deal" or "this opportunity". Question 3 uses that section's own module |
| **Buying and selling stay separate** | A grant labelled Buyer shows the client's bids, never their offers. Seller is the reverse |
| **A filter can only narrow** | Changing the client or firm in the web address never adds a row |
| **Read only** | No approve, edit or delete on this screen. The record's own page checks access again when it is opened |
| **KYC details stay out** | Before a commitment, an advisor may fill in a KYC but not open its page. The interest row says only "KYC attached: yes or no" |
| **The Excel download has the same rows** | It is made from the same list, so it cannot hold more |

#### Work

| Part | What it involves | Size |
|---|---|---|
| Shared access check | Take the six questions out of the KYC report so that both screens use **one** copy. The KYC report must behave exactly as before, and its existing tests prove it | M |
| Interests and open opportunities | First section, with the widget, full page, filters and Excel | M |
| Bids and offers, deals, payments | Three more sections on the same page | M |
| Speed | Read all clients together, not one at a time. The KYC report's notes mention an advisor with 75 clients, where one pass per client would be about 1,000 database reads | Included |
| Tests and guide | "Same as switching" for each section; removed link; unapproved contact; module switched off; a tampered address. Update the advisor guide | S |

Together this is **L**. Interests and Payments can go first. The other sections follow without changing the design.

---

## 7. Order of work

The work goes out in **two releases**, because the clean-up of existing RMs must happen between them. The first release stops new RMs. Then the clean-up script runs on each site. Only then may the second release remove the rules.

```mermaid
flowchart LR
  S1["1 · Stop new RMs<br/>(first release)"] --> S2["2 · Clean up existing RMs<br/>(India and US)"]
  S2 --> S3["3 · Delete the rules"]
  S3 --> S4["4 · Delete the RM<br/>interest flow"]
  S4 --> S5["5 · Clean up<br/>the Rust app"]
  A["Piece A<br/>add an advisor"] --> B["Piece B<br/>prospects"]
  A --> C["Piece C<br/>My Clients"]
```

| Step | What is done | Release | Waits for |
|---|---|---|---|
| **1. Stop new RMs** | New logins no longer get the RM role. The role cannot be given to advisors. The mapping screens and the "RM" access label close. The clean-up script is included | First | Nothing |
| **2. Clean up existing RMs** | The script first **lists** what it would change, then does it when told to. It switches off the RM people's contact links to RM stakeholders, then removes their RM role, and takes the role off advisors' role lists. It **refuses to run** while an RM's interest for a named client is unsettled (see section 9). Run separately for India and the US | Between | Step 1 is live |
| **3. Delete the rules** | Funds, calls, distributions, reports, formulas, deals, secondary sales, menu, badge, emails, assistants | Second | Step 2 shows zero RMs on both sites |
| **4. Delete the RM interest flow** | The two typed boxes, and the "create client and move KYC" step on approval. Then the last shared RM checks, which that flow still uses | Second | Step 3 |
| **5. Clean up the Rust app** | The separate `irm-rs` app hands RMs over to Rails. Remove that and its RM badge | Its own release | Step 2 on both sites |
| **Piece A** | Add an advisor for a sale, deal or opportunity | Either | Nothing |
| **Piece B** | Interest for a prospect | Either | Piece A |
| **Piece C** | My Clients. Payments can come first, as it needs no new grants | Either | Piece A for the other sections; piece B only for prospects' interests |

The removal does not have to wait for A, B and C, because no customer loses anything in between.

**Tests.** Remove the RM scenarios. Add: a former RM sees nothing; an advisor acts only for the client they switched into; My Clients shows exactly what switching shows; an advisor cannot onboard an existing stakeholder; the whole prospect journey from form to SPV. Run only the features touched.

**Guides to update.** Investors, user roles, secondary sales, opportunities and investor advisors.

---

## 8. How it will be built

A **branch** is a separate line of changes. A **worktree** is a second folder holding a branch, so two people can work without disturbing each other's files.

This work gets its own worktree and its own branch, started from `spv_phase0`.

```mermaid
flowchart LR
  M["main"] --> P["spv_phase0"]
  P -->|"start here"| R["rm_removal<br/>in its own worktree"]
  R -->|"part 1: step 1"| P
  R -->|"part 2: steps 3 and 4,<br/>pieces A, B and C"| P
  P -->|"release"| M
```

**Why start from `spv_phase0` and not `main`?** That branch has rewritten the same interest screens. Starting from `main` would mean changing the old screens and then resolving clashes in about ten files. Starting from `spv_phase0`, we change the new screens once.

**The cost.** Nothing here can reach customers before the SPV work does. That is acceptable, since no customer uses RMs. If the SPV release is delayed for long, step 1 is small enough to be moved to `main` on its own.

| Topic | What will be done |
|---|---|
| **When to start** | After the refresh of the opportunity and interest screens is committed. It is now in commit `7021878d41`, marked "WIP" (work in progress). Start once its author says it is finished. A new worktree contains only committed work |
| **Folder and branch** | `.claude/worktrees/rm-removal`, branch `rm_removal` |
| **Staying up to date** | Merge `spv_phase0` into `rm_removal` often, at least before each part is handed over |
| **Going back** | Merge into `spv_phase0` in two parts, matching the two releases. Then `spv_phase0` goes to `main`. **Part 2 must not reach `main` until step 2 is finished on both sites** |
| **Test databases** | Test runs share numbered databases, and two runs with one number break each other. This work uses its own numbers, **43101 to 43104**, and not the shared `pcuc` command, which always uses numbers 1 to 4 |
| **Set-up** | Link `node_modules` and the test and development keys from the main folder. Without them every screen test fails at sign-in. Never link the staging or production keys |
| **Development database** | Shared with the main folder, so no changes are run on it from here. This plan needs no database change |
| **Pieces kept apart** | One commit or more per step and per piece, so that each can be reviewed or held back alone |

---

## 9. Safety points

| Risk | Example | How the plan avoids it |
|---|---|---|
| **Removing the role alone gives different access** | Every RM is also an investor. Without the RM role, Nadia would be treated as an ordinary investor for Bridgeway and could still open what is shared with it | Step 2 switches off her contact link **before** removing the role. She sees nothing until someone adds her properly |
| **Approving an old RM contact again** | Bridgeway still has access rights from its time as an RM. A contact approved later would see all of it as an ordinary investor | Approving is refused until the firm removes those rights, or changes the category because Bridgeway is now an investor |
| **An interest waiting when the role goes** | Nadia sent an interest for Dune. Approving it makes Dune an investor only while Nadia has the RM role. After that the commitment would go to Bridgeway | The clean-up lists such interests and changes nothing until each is approved or deleted. Approved ones without a KYC are listed too, until the SPV exists |
| **A former RM opening a client's KYC by its address** | The KYC is filed under Bridgeway, her own firm | A KYC of an RM stakeholder opens only for its approved contacts |
| **Removing a refusal too early opens a door** | The assistant refuses RMs by name. If that check goes while an RM with a staff role still exists, they get in | Step 3 starts only when a count shows zero RMs on both sites |
| **An advisor reaching a client that is not theirs** | Nadia types the name of a stakeholder Juniper already has | The form refuses existing stakeholders, as onboarding does |
| **Deleting a stakeholder starts to fail** | The database blocks deleting RM1 while its mapping row exists | Keep the mapping table and its link to stakeholders. Only the screens go |
| **My Clients shows too much** | A grant on one of Cedar's funds reveals another fund, or another client | The same six questions as Advisor KYC Status, held in one shared place, and a test that compares each client's rows with what switching shows |
| **Losing history** | Old interests hold a typed client name and email | **Nothing is deleted.** Old rows stay readable. No database change is needed |

The category "RM" may stay as an ordinary label on a stakeholder. After step 1 it no longer gives anyone a role.

---

## 10. Decisions for you

| # | Question | My recommendation | If you choose the other way |
|---|---|---|---|
| 1 | Create the prospect as a stakeholder **when the advisor submits**, or only **on approval**? | **On submit.** Same as onboarding, and nothing has to move later | On approval keeps declined prospects off your list, but brings back the step that moves the KYC |
| 2 | What should **My Clients** show first? | **Interests, then Payments.** Interests are what RMs did last; Payments needs no new grants | Sales or Deals first is possible, but both wait for piece A |
| 3 | Let outsiders lose **approving offers, generating documents and uploading bids** in sales? | **Yes.** There are no such approvals or uploads in production | Each one needs its own rule for advisors |
| 4 | Remove RMs **before** pieces A, B and C are ready? | **Yes.** Only demo data is affected | Waiting keeps the RM rules alive longer, with no customer benefiting |

---

## 11. Appendix

### Files

Paths are under `app/packs/` unless they start elsewhere.

| Area | Files |
|---|---|
| Role and shared rules | `core/users/models/user.rb` (`setup_defaults`), `core/base/policies/application_policy.rb` (`permissioned_rm?`, `rm_mapping`, `rm?`), `core/investors/models/concerns/for_investor.rb` (`for_rm`), `core/access_rights/models/access_right.rb` (`access_filter_for_rm`), `core/investors/models/investor_advisor.rb` (`ALLOWED_ADVISOR_ROLES`) |
| Mappings and menu | `core/investors/` (`rm_mappings` controller, views, policy, model), `config/routes.rb`, `core/base/views/layouts/sidebars/_sidebar_investor.html.erb`, `core/base/helpers/role_badges_helper.rb`, `core/base/helpers/user_guide_helper.rb`, `core/access_rights/views/access_rights/_form.html.erb` |
| Interests (step 4) | `funds/investment_opportunities/`: `expression_of_interests_controller.rb`, `expression_of_interest.rb`, `expression_of_interest_policy.rb`, `eoi_approve.rb`, `eoi_unapprove.rb`, views `_form`, `_expression_of_interest`, `_preview`. On the SPV branch only: `funds/spv/services/spv_conversion_plan.rb`, `features/funds/spv/spv_rm_interest.feature`, `docs/gtm/us_spv_user_journeys.md` |
| Opportunities (step 3) | `funds/investment_opportunities/policies/io_base_policy.rb` |
| Deals | `startups/deals/policies/`: `deal_policy.rb`, `deal_investor_policy.rb`, `deal_activity_policy.rb` |
| Funds | `funds/funds/policies/`: `fund_base_policy.rb`, `fund_formula_policy.rb`, `ratio_formula_policy.rb`, `fund_unit_setting_policy.rb`, `fund_ratio_policy.rb`; also `capital_call_policy.rb`, `capital_distribution_policy.rb`, `fund_report_policy.rb`, `dealing_date_policy.rb` |
| Secondary sales | `secondaries/`: the four `*_rm_policy.rb` files, `sale_base_policy.rb`, `allocation_policy.rb`, `offer_policy.rb`, `interest_policy.rb`, `interest.rb` (emails), both `_form_wizard.html.erb`, `_secondary_sale_details.html.erb`, `secondary_sales_controller.rb` |
| Assistants | `ai/`: `ai_self_gp_user.rb`, `support_agent_policy.rb`, `agent_outbox_message_policy.rb`, `ledger_lookup.rb`, `fund_fees.rb`, `fund_formula_checks.rb`, `investor_positions_tool.rb` |
| Pieces A and B | `core/investors/services/add_folio_investor_advisor.rb`, `core/investors/controllers/investor_advisors_controller.rb`, `funds/investor_onboardings/` (`onboarding_authority.rb`, `investor_onboard.rb`, `onboard_lps` and `onboarding_partners` screens) |
| Piece C | Existing model to copy: `funds/funds/services/advisor_kyc_status_report.rb` (the rows and access checks), `funds/funds/policies/fund_policy.rb` (`my_advisor_kyc_status?`, who sees it), `core/investors/policies/investor_advisor_policy.rb` (`kyc_status_all_clients?`, questions 1 to 3), `funds/funds/views/funds/widgets/_lp_advisor_kyc_status.html.erb` (widget), `core/base/models/dashboard_widget.rb` (widget list), `features/funds/advisor_kyc_status_report.feature` (tests) |
| Tests | `test/` files named `rm_mapping*`; RM scenarios in `features/security/`, `features/secondaries/`, `features/core/user.feature`, `features/core/investor_advisor.feature`, `features/ai/` |
| Rust app | `irm-rs`: `role_badges_helper.rs`, `user_guide_helper.rs`, and the checks for the `rm` role |

### How the counts were made

- **Source:** the India production copy, read only. Newest data 15 December 2026.
- **RM people:** users holding the role `rm`: 2, both in company RM1.
- **RM stakeholders:** category exactly "RM": 6, all in Demo Startup. One stakeholder in another firm is a "Wealth Manager"; that category gives no RM role.
- **Interests, offers and bids:** records sent by the 2 RM people or filed under RM1. Bids filed under the other RM stakeholders were counted separately.
- **Funds and deals:** access grants naming any of the 6 RM stakeholders: 0. Commitments, payment requests, payouts and deal lines for them: also 0.
- **Advisors, for comparison:** 661 advisor links, 185 people, 572 companies. This includes Fund Advisors, who hold the same kind of link. Grants on funds, deals, sales and opportunities matched to those links: 1,321, all on funds.
- **Page views are not recorded** in a way that shows an RM right was used. So "seen" can't be counted, only records created or shared.
