# Meritage Accounting Group: onboarding plan for CapHive

How Meritage Accounting Group (MAG), a US fund administrator, would run its fund-admin SOPs
on CapHive: which features to switch on, which custom fields, workflows, notifications and
imports to set up, and what CapHive cannot do yet.

- **Source:** MAG's SOP workbook "SOPs - Examples.xlsx". Its sheets are High Level Workflows,
  Summary Workflows, FS Workflows, Quarterly FS, Monthly Bank and Cap Call.
- **Written:** 2026-11-22, against `main` plus two unmerged branches:
  - `feature/capital-call-excluded-investors`: call exclusions and cap-at-undrawn.
  - `feature/integration-connections`: the Integrations page, Slack, Salesforce, the
    portfolio-company Xero connector and simulators.

  Anything that exists only on a branch is marked **(branch)**. It reaches MAG only once it is
  merged and released.
- Every CapHive feature named here was checked against the user guides in
  `docs/user_guides/` and the code. Where a guide and the code differ, the code wins.
- Gaps are listed in [section 9](#9-gaps-and-effort-grading), each graded Low, Med or High for
  effort.

The document goes from simple to detailed:

| Part | Read it if you want… |
|---|---|
| [1. The one-page picture](#1-the-one-page-picture) | the elevator version: what moves to CapHive, what stays |
| [2. Onboarding phases](#2-onboarding-phases) | the order of work and what "done" means for each phase |
| [3. Entity, users and roles](#3-entity-users-and-roles) | the first day of setup |
| [4. Custom fields](#4-custom-fields) | every field to create, with an import file |
| [5. Workflows, SOP by SOP](#5-workflows-sop-by-sop) | each MAG SOP mapped step by step, with worked examples |
| [6. Notifications and email](#6-notifications-and-email) | every email, its template and example wording |
| [7. Integrations](#7-integrations) | Xero, Bill.com, e-sign, bank, ARK: what connects and what doesn't |
| [8. Data migration](#8-data-migration) | the import order and templates for moving MAG's existing funds |
| [9. Gaps and effort grading](#9-gaps-and-effort-grading) | what we would have to build, graded Low / Med / High |
| [10. Questions for MAG](#10-questions-for-mag) | what we need answered before go-live |
| [Appendix A](#appendix-a-sop-traceability-matrix) | every SOP line → CapHive feature or gap |

---

## 1. The one-page picture

### 1.1 How MAG works today

MAG runs five recurring processes across several funds, GP entities and a management company.
They use six systems:

```
                ┌───────────── GP / Fund Manager decisions ─────────────┐
                │  cash forecast · call size & timing · valuations      │
                └───────────────────────────────────────────────────────┘
                                         │
   Subscription platform / SignNow ──▶ Excel workbooks ──▶ ARK (investor portal)
   (sub docs, GP consents)             (cumulative cap call,  (LP list, notices, cover emails,
                                        distributions, SOI,    cash receipts, allocations,
                                        allocations, IRR)      quarterly reports)
                                         │
                                         ▼
                                       XERO  (GL: 200 investment / 400 LP / 800 unrealised accounts,
                                              classes, LP invoices per call, bank recs)
                                         │
                                         ▼
                                     BILL.COM (payables; some LPs pay calls via Bill.com invoices)
```

| Process | Frequency | SOP sheet |
|---|---|---|
| Fund closing (new LPs) | per close | High Level / Summary Workflows |
| Capital call | per call | Cap Call (17 tasks) |
| Distribution | per distribution | High Level Workflows |
| Portfolio investment + SOI | per investment, then quarterly | Summary / FS Workflows |
| Quarterly financial statements and LP allocations | quarterly | FS Workflows, Quarterly FS (16 tasks) |
| Bank reconciliation | monthly, per entity and bank account | Monthly Bank (5 tasks) |

### 1.2 What changes on CapHive

| Today | On CapHive | Change |
|---|---|---|
| ARK investor portal | CapHive LP portal + mobile app | **Replace** |
| Cumulative Cap Call Schedule (Excel) | Capital Calls + Remittances + Payments | **Replace** |
| Word call notice + cover email + CSV upload | Call Template (Word, auto-filled per LP) + call email template | **Replace** |
| ARK cash receipts | Remittance payments (manual, import or reconciliation agent) | **Replace** |
| Cumulative distribution workbook + CSV | Distributions + Distribution Payments | **Replace** |
| SOI workbook | Portfolio Investments + Valuations | **Replace** (SAFE/Note terms are custom fields, see gaps) |
| IRR workbook | Fund Ratios (XIRR, Net IRR, TVPI, DPI, RVPI, MOIC) | **Replace** |
| Quarterly allocation workbook → ARK CSV | Account Entries import (per folio), later Allocation Formulas | **Replace the upload; keep the workbook at first** |
| Investor statements in ARK | Investor Statement template, generated per folio | **Replace** |
| SOP checklists in Excel | Tasks (recurring) + Workflow Templates for review sign-offs | **Replace** |
| Outlook calendar reminders | Tasks with due dates + Events calendar (ICS feed) | **Replace partly** |
| Xero (GL, bank recs, invoices) | Stays the GL | **Keep**. No fund-books sync yet; the Xero sign-in, client and account mapping exist on the integrations branch for portfolio companies (section 7.2) |
| Internal "who has paid" tracking | Slack channel posts on call approved, payment received in full and distribution approved **(branch)** | **New**, if MAG uses Slack |
| Bill.com | Stays | **Keep**; no integration |
| SignNow | DocuSign or Zoho Sign in CapHive | **Replace** if MAG accepts DocuSign/Zoho, otherwise a gap |
| Quarterly FS assembly (Xero → Excel → Word → PDF) | Financial Statements module (optional), or keep Xero and publish the PDF through CapHive | **Phase 2** |

### 1.3 The three headline gaps

1. **Accounting stays in Xero.** CapHive has no sync with a fund's Xero books.
   - The integrations branch has a working Xero connection, but only for portfolio companies'
     books, which it turns into KPIs. It is read-only.
   - Pulling the fund's own books is designed but not built. Nothing writes to Xero.
   - So MAG keeps posting in Xero, and CapHive holds the LP side: commitments, calls, payments,
     distributions, capital accounts and the portal.
2. **Prepaid capital, recycled proceeds and netting a distribution against a call are not
   modelled.** There are workarounds for prepaids (section 5.2). The other two need
   development.
3. **Courtesy reminders and Friday payment confirmations are manual.** CapHive has the reminder
   and confirmation emails, but nothing schedules them yet. Tasks remind the IR team to press
   the button.

---

## 2. Onboarding phases

Each phase ends with a check MAG can sign off. Nothing reaches a real investor until phase 6,
because the entity stays in **sandbox** mode, which redirects every email to MAG's own
addresses.

| Phase | Scope | Done when |
|---|---|---|
| **0. Kick-off** (week 1) | MAG's advisor firm and logins; the pilot GP's entity; Fund Advisor grants (roles, fund access); GP employees; settings; sandbox on; custom fields created | Each MAG person can log in with 2FA, switch into the pilot GP and see only its granted funds; custom fields visible on forms |
| **1. Investor register** (weeks 1–2) | Funds, investors, contacts, KYC, commitments for **one pilot fund** | Commitment totals and LP count tie to MAG's cumulative schedule |
| **2. Capital history** (weeks 2–3) | Historical calls, remittances, payments, distributions | Called, paid and distributed per LP tie to the schedule, to the cent |
| **3. Live capital call** (week 3–4) | Templates, email, review workflow; one live call run in sandbox in parallel with ARK | MAG's IR team signs off the notice and email; totals tie to Excel |
| **4. Portfolio + quarterly** (weeks 4–6) | Portfolio companies, investments, valuations, ratios, quarterly allocations import, investor statements, task checklists | Q-end capital account per LP ties to MAG's allocation workbook; TVPI/IRR match the IRR workbook |
| **5. Remaining funds** | Repeat phases 1, 2 and 4 per fund, using the mapping files from the pilot | Each fund reconciled |
| **6. Go-live** | Investor access (portal logins), sandbox off, ARK retired fund by fund | First live call or quarterly report sent from CapHive |

> **Rule from our onboarding playbook (`.claude/skills/client-onboarding`).** Investor access
> is always the last step, after every import has reconciled, and it needs explicit sign-off.
> Sandbox goes off only when MAG says so, and MAG switches it off in the UI.

---

## 3. Entity, users and roles

### 3.1 How to structure MAG on CapHive

MAG administers funds for several GPs. The model is **one entity per GP, with MAG working in
each one as its Fund Advisor**:

```
 Meritage Accounting Group (MAG's own firm, home entity of every MAG login)
   │  one login per MAG person; persona dropdown: "Acme Ventures" / "Birch Capital" / …
   │
   ├── Fund Advisor grant ──▶ Acme Ventures Management  (GP entity)
   │                            ├── Acme Fund I, LP
   │                            ├── Acme Fund II, LP
   │                            └── Acme Opportunity SPV
   │                            GP staff = employees · MAG = advisors (Allowed Roles, Fund Access)
   │
   └── Fund Advisor grant ──▶ Birch Capital Partners  (GP entity)
                                └── Birch Seed Fund I
```

- **One entity per GP**, for example "Acme Ventures Management". All the GP's funds and SPVs
  sit inside it.
  - Each GP gets its own investors, templates, email sender, branding, settings and
    integrations.
  - An LP who invests in two Acme funds is one stakeholder with two commitments, so it gets one
    portal login and one KYC.
- **The GP's own people are employees** of their entity: partners, CFO and any in-house IR.
  They hold the Approver role for GP sign-offs.
- **MAG's people are Fund Advisors of each GP entity**, not employees of it. This is CapHive's
  "advisor for your organisation" grant (`docs/modules/investors/investor_advisors.md`, kind
  ④).
  - Each MAG person has **one login**, whose home is MAG's own firm.
  - The **persona dropdown** in the top bar switches them into a GP. While switched in, they
    work as staff of that GP, with the grant's **Allowed Roles** (`employee`, `approver`,
    `company_admin`, `rm`) and **Permissions**.
  - They see only the funds granted on the advisor's **Fund Access** page, or on each fund's
    **Access** tab → **Grant Access → Advisor**.
  - **Offboarding a GP client**, or a MAG person leaving, is one action: delete the grant
    (Company menu → **Advisors** → **Delete**). Their login and MAG's other clients are
    untouched.
  - The GP stays in control. Its company admin can see, edit and remove MAG's grants, and the
    audit trail names the MAG person behind every action.
- The GP's **management company and GP entities** need bank-rec checklists only (5.6). They are
  not separate CapHive entities: their tasks sit on the GP's entity with an `sop_entity` tag.

**Setting it up**

| Step | Who | How |
|---|---|---|
| 1. MAG's firm and logins | CapHive support, once | Create MAG's firm (Investor Advisor type) and one login per MAG person with the Investor Advisor role. The **New Investor Advisor** form only links people who already have the role; it cannot create logins |
| 2. GP entity | CapHive support, per GP | Create "Acme Ventures Management" (Investment Fund type) with the settings in 3.2 |
| 3. Grants | The GP's company admin (or MAG's lead advisor once it holds `company_admin` there) | Company menu → **Advisors** → **New Investor Advisor** → MAG person's email, **Allowed Roles** and **Permissions** per 3.3 |
| 4. Funds | Same | Advisor → **Show** → **Fund Access** → tick the funds and permissions → **Grant access** |
| 5. Check | Support | **Investor Advisor Health Check** on the user's page |

**How it behaves day to day: known advisor gaps.** These are graded in section 9.

- **Staff emails reach an advisor only while they are switched into that GP.** Investor-side
  emails are not affected. Checked in code and on the dev DB (2026-11-23).
  - **Arrive wherever the advisor is switched:** KYC emails (submitted, updated, updates
    requested), and documents and notices for an investor they advise or their own firm's LP
    record. `email_enabled` in `config/initializers/noticed.rb` deliberately lets a
    switched-out advisor through when the record's policy allows it, and `InvestorKycPolicy` is
    written not to depend on where the advisor is switched. Covered by
    `features/advisor/investor_advisor_notifications.feature`.
  - **Missed when switched out, because the advisor is never picked:** maker-checker "Request
    approval" and "approval withdrawn" (`MakerCheckerNotices` selects
    `User.where(entity_id: record.entity_id)`; its header says recipients are never advisors)
    and the weekly task digest (`entity.employees`).
  - **Missed when switched out, because the email is blocked:** task-assigned and every
    workflow email (step active, reminder, review needed, sign-off reset). The advisor is the
    recipient, but `email_enabled` falls through to `TaskPolicy#show?` /
    `WorkflowInstancePolicy#show?`. Both use `belongs_to_entity?` (the *current* `entity_id`),
    so they return false. Run on a real Fund Advisor grant (#24), switched out: TaskPolicy false,
    WorkflowInstancePolicy false, CapitalCallPolicy false, InvestorKycPolicy true.
  - **Pickers:** the task assignee list and workflow-step actor list show only advisors
    currently switched in. A step's actors must belong to the GP when the template is saved.
  - Workaround until G28 is built: GP-side approvers are GP employees; MAG reviewers check
    their tasks and pending reviews in each GP every day.
- **No cross-client view.** A MAG person sees one GP at a time: tasks, calls due, overdue
  remittances. MAG's "everything due this week across all clients" needs G29.
- **Small persona issues:**
  - Users of an Investor Advisor-type firm are moved into their *first* grant on every full page
    load, in no fixed order.
  - The persona list is cached for 5 days, so a new GP client may not appear until the next
    sign-in.
  - Email links don't switch persona; the Access Denied **Switch to …** button does.
  - **All Notifications** can't be opened while switched.

  These are G30.

> **Decision for MAG ([Q1](#10-questions-for-mag)).** Proposed: one entity per GP, with MAG as
> Fund Advisors. The alternative of one MAG entity holding every GP's funds is simpler for
> MAG's cross-client view. But it mixes GPs' investors, templates, email senders and
> integrations (G27), and GP staff would have to be MAG employees.

### 3.2 Entity settings checklist

| Setting | Where | Value for MAG | Who sets it |
|---|---|---|---|
| Entity type | Admin | Investment Fund (one per GP). MAG's own firm is a separate Investor Advisor-type entity | Support |
| Currency | Company Profile → Edit | **USD** (the default is INR) | Company admin |
| Financial-year offset | Admin | **0** (calendar year; the default 3 means an April year start) | Support |
| User locale | My Profile | **en-US** → screens show `MM/DD/YYYY`; emails always show `Jan 20, 2027` | Each user |
| Sandbox | Company Profile → Edit | **On**, Sandbox Emails = MAG ops + IR mailbox | Company admin |
| E-sign provider | Admin | **DocuSign** (or Zoho Sign); see 7.3 | Support |
| From email / Reply-To | Admin dashboard | From = the GP's address or `support@caphive…`; Reply-To = MAG IR mailbox (`magsupport@…`) | Support |
| CC (entity) | Company Profile → Edit | the GP team distribution address (matches "CC General Partner team") | Company admin |
| Approvals maker-checker | Company Profile → Approvals | **On**: "Require a second person to approve capital calls and distributions" | Company admin |
| Send weekly task digest | Company Profile → Edit | On (Fridays, to employees tagged "Tasks"). MAG advisors get it only if switched into that GP when it runs (G28) | Company admin |
| Mailbox | Company Profile → Edit | Optional: inbound mailbox for filing emails | Company admin |
| Features | Admin | `enable_workflow_templates`, `enable_data_rooms` (optional), `capital_remittance_reconciliation_agent` (optional), Fund Ledger (phase 2, optional) | Support |

### 3.3 MAG roles mapped to CapHive roles

MAG's SOPs name four roles: Preparer, Reviewer #1 (senior), Reviewer #2 (SOC-level) and
Issuer (MAG Support). CapHive has no "preparer" or "reviewer" role by those names. Map them
like this. MAG people are **Fund Advisor grants** on each GP entity; GP people are
**employees**.

| MAG role | Person in the SOP | Kind of user in the GP entity | Allowed Roles / roles | What it lets them do |
|---|---|---|---|---|
| Preparer (staff / junior fund manager) | Bob Smith | MAG · Fund Advisor | `employee` + Permissions incl. Enable Import Uploads | Create calls, distributions, imports, generate notices; **cannot approve** with maker-checker on |
| Reviewer #1 (senior) | Frank Stevens | MAG · Fund Advisor | `employee`, `approver` | Approve calls and distributions as the checker; actor on the "Manager review" / "Senior review" steps (see G28) |
| Reviewer #2 (SOC-level) | Brenda Rogers | MAG · Fund Advisor | `employee`, `approver` | Actor on the "SOC review" step (see G28) |
| Issuer / IR (MAG Support) | Maggie June | MAG · Fund Advisor | `employee` | Send notifications, reminders, investor documents |
| MAG lead / engagement admin | — | MAG · Fund Advisor | `employee`, `company_admin` | Settings, custom fields, templates, workflow templates for that GP. Only an existing company admin can grant `company_admin` |
| Fund Manager / Fund Partner (GP) | — | GP · Employee | Employee + **Approver** (+ Signatory if signing) | "CFO sign-off" step on calls and distributions; GP quarterly consent. Being employees, GP approvers always receive maker-checker emails |
| GP company admin | — | GP · Employee | **Company Admin** | Owns the entity; adds and removes MAG's advisor grants |
| LP contacts | — | Investor (Stakeholder Users) | Investor | Portal, notices, statements |
| LP's CPA / adviser | — | Investor Advisor grant on the LP's entity (kind ③, added from the commitment) | `investor` | Acts on behalf of the LP |

Users in the GP entity can be grouped with **User Tags** such as "Preparer", "Reviewer 1",
"Reviewer 2" and "IR", to keep the SOP names visible.

---

## 4. Custom fields

All custom fields are created under **Company menu → Customize Forms → (form) → Add Field**,
or in bulk with a **FormCustomField** import (`form_custom_fields.xlsx`). Create them
**before** any data import. Otherwise the importer auto-creates untyped text fields from
unknown columns, and those are hard to clean up.

Each table below gives the field, its type and why MAG needs it.

### 4.1 Stakeholder (Investor) and KYC: the US investor profile

| Name | Label | Type | Choices / notes | Why |
|---|---|---|---|---|
| `investor_type` | Investor Type | Select | Individual, Trust, LLC, LP, Corporation, IRA, Foundation/Endowment, Fund of Funds, GP/Affiliate | US taxonomy; K-1 and reporting groupings |
| `tax_id_type` | Tax ID Type | Select | SSN, EIN, ITIN, Foreign TIN | KYC |
| `tax_form` | Tax Form on File | Select + attachment | W-9, W-8BEN, W-8BEN-E, W-8IMY | Tax compliance |
| `accredited_basis` | Accredited Investor Basis | Select | Income, Net worth, Entity assets > $5M, Professional cert., Knowledgeable employee | Reg D |
| `qualified_purchaser` | Qualified Purchaser | CheckBox | | 3(c)(7) funds |
| `erisa_benefit_plan` | ERISA / Benefit Plan Investor | CheckBox | | 25% test |
| `payment_method` | Capital Call Payment Method | Select | Wire, ACH, Check, Bill.com | SOP: "Some LPs use Bill.com, hard copy call notices, checks" |
| `billcom_customer` | Bill.com Customer Name | TextField | shown only when Payment Method = Bill.com (**Only when** condition) | Bill.com invoice step |
| `xero_contact_name` | Xero Contact Name | TextField | exact Xero contact | Xero invoice CSV (section 7.1) |
| `aba_routing` | ABA Routing Number | TextField | the core bank fields are India-centric (IFSC) | Distribution wires |
| `swift_code` | SWIFT / BIC | TextField | for non-US LPs | Wires |
| `hard_copy_notices` | Wants Hard-Copy Notices | CheckBox | | SOP: hard copy call notices |
| `lp_preferences` | LP Notes / Preferences | TextArea | "wires from a different entity", "pays late" | SOP: note LP preferences and wire discrepancies |

### 4.2 Stakeholder Users (contacts): MAG's contact roles

MAG exports ARK contacts by role (Quarterly, Quarterly cc, Primary Contact, Fundraising
Contact) to build email lists.

| Name | Label | Type | Choices |
|---|---|---|---|
| `contact_roles` | Contact Roles | MultiSelect | Quarterly, Quarterly cc, Primary Contact, Fundraising Contact, Capital Calls, Tax/K-1 |

The CapHive contact record also has these native fields:

- **Notification Topics:** CapitalCall, Distribution, KYC, Approval, … A blank value means the
  contact receives everything. Use it to limit, for example, a tax-only contact.
- **Cc:** extra addresses copied on that contact's emails.
- **Primary Contact:** a tick box from LP CRM.
- **Email Enabled** and **Approved:** a contact with Approved unticked is stored but gets no
  email and no login.

> **Gap G16.** Quarterly-report emails cannot yet be *routed* by `contact_roles`. See
> section 9.

### 4.3 Capital Commitment

| Name | Label | Type | Why |
|---|---|---|---|
| `skip_doc_gen` | Skip Notices | Select (Yes/No) | **Built-in name.** "Yes" excludes the folio from notice generation, emails and reminders (for example a GP commitment that is never noticed) |
| `prepaid_capital_balance` | Prepaid Capital Balance | Money | Tracks prepaid cash not yet applied to a call (gap G3) |
| `side_letter` | Side Letter | CheckBox + attachment | Triggers a per-folio notice template variant |
| `gp_commitment` | GP / Affiliate Commitment | CheckBox | GP/LP splits in reports |
| `cc` | CC | TextField | **Built-in.** Commitment-level CC addresses are copied on call emails |
| `transfer_history` | Transfer Notes | TextArea | SOP: "identify any LP transfers during quarter" |

### 4.4 Capital Call

| Name | Label | Type | Why |
|---|---|---|---|
| `call_number` | Call Number | NumberField | SOP naming convention "Call #7" |
| `call_quarter` | Call Quarter | Select | Q1–Q4 + year; was a CSV column in ARK |
| `call_purpose` | Purpose / Uses | MultiSelect | Investments, Fees, Expenses, Dry powder, LOC repayment (SOP step 1.1; LPA may require uses in the notice) |
| `recycled_proceeds` | Recycled Proceeds Used | Money | SOP 1.4, audit trail (gap G4) |
| `recycled_detail` | Recycled Proceeds Breakdown | TextArea | Which investment proceeds |
| `netted_distribution` | Netted Against Distribution | TextField | SOP 1.3 (gap G5) |
| `lpa_review_note` | LPA Compliance Note | TextArea | Manager review: "additional compliance workpaper" |

### 4.5 Capital Distribution

| Name | Label | Type | Why |
|---|---|---|---|
| `distribution_number` | Distribution Number | NumberField | Naming |
| `tax_character` | Tax Character | MultiSelect | Return of capital, LTCG, STCG, Ordinary income, Interest |
| `carry_withheld` | Carried Interest Withheld | Money | Shown on the notice (gap G13) |
| `source_investment` | Source Investment | TextField | Which exit funded it |
| `recallable` | Recallable | CheckBox | Recycling (gap G4) |

### 4.6 Investment Instrument and Portfolio Investment: SOI detail

The SOI workbook tracks equity, SAFEs and notes differently. CapHive's instrument has generic
fields, so these terms are custom fields:

| Form | Name | Label | Type |
|---|---|---|---|
| Instrument | `security_type` | Security Type | Select: Preferred, Common, SAFE, Convertible Note, Warrant, LLC Units |
| Instrument | `series` | Series | TextField (Seed, Series A…) |
| Instrument | `safe_valuation_cap` | SAFE Valuation Cap | Money (**Only when** Security Type = SAFE) |
| Instrument | `safe_discount_pct` | SAFE Discount % | NumberField |
| Instrument | `note_interest_rate` | Note Interest Rate % | NumberField (**Only when** Security Type = Convertible Note) |
| Instrument | `note_maturity_date` | Note Maturity Date | DateField |
| Instrument | `note_compounding` | Interest Basis | Select: Simple, Compound annual |
| Instrument | `xero_account_code` | Xero Investment Account (200-series) | TextField |
| Instrument | `xero_class` | Xero Class / Tracking | TextField |
| Portfolio Investment | `price_per_share` | Price per Share | NumberField |
| Portfolio Investment | `fx_rate_used` | FX Rate Used | NumberField |
| Portfolio Investment | `investment_docs` | Investment Docs (SPA / NPA / SAFE) | File |

### 4.7 Task: SOP checklist metadata

| Name | Label | Type | Choices |
|---|---|---|---|
| `sop_task_no` | SOP Task # | NumberField | |
| `sop_phase` | Phase | Select | Kick-off/Set-up, Preparation, Quarterly Report Prep, FS Report Prep, Manager Review, GP Quarterly Review, Distribution, Bank Rec Review, Complete |
| `sop_role` | SOP Role | Select | Preparer, Reviewer #1, Reviewer #2, Issuer |
| `sop_entity` | Entity / Bank Account | TextField | "Fund #1 – Operating acct" |

> The Task *import* ignores custom-field columns. Set these fields on the form, or put the
> phase and role in **Tags** when importing (shown in 5.5).

### 4.8 Working example: FormCustomField import

One upload per form. The form is picked on the upload screen. Below is the Capital Call file:

| Name | Label | Field Type | Metadata | Required | Position | Help Text | Step |
|---|---|---|---|---|---|---|---|
| call_number | Call Number | NumberField | | true | 1 | Sequential per fund | end |
| call_quarter | Call Quarter | Select | Q1 2027,Q2 2027,Q3 2027,Q4 2027 | false | 2 | | end |
| call_purpose | Purpose / Uses | MultiSelect | Investments,Fees,Expenses,Dry powder,LOC repayment | false | 3 | As required by the LPA | end |
| recycled_proceeds | Recycled Proceeds Used | Money | | false | 4 | Leave blank if none | end |
| netted_distribution | Netted Against Distribution | TextField | | false | 5 | Title of the distribution netted | end |

---

## 5. Workflows, SOP by SOP

For each SOP: the CapHive flow first, then the step-by-step mapping, then a worked example.

### 5.1 Fund closing (new LPs and catch-up call)

**On CapHive:**

```
Investor ─▶ KYC (US form) ─▶ Commitment (Fund Close = "Second Close")
   ─▶ Subscription docs signed (DocuSign / Zoho, or upload the SignNow PDF)
   ─▶ Catch-up call (% per close) ─▶ Investor access (portal login)
```

| MAG step | CapHive |
|---|---|
| GP and legal confirm the close; dry close or with a call % | Decide the call basis (5.2). A dry close is a commitment with no call yet |
| Obtain signed sub docs (SignNow / legal firm / subscription platform) | **Either** generate the subscription agreement from a **Commitment Template** and send it with **Send For eSignatures** (DocuSign/Zoho), **or** keep SignNow and upload the signed PDFs to each commitment (FundDocs zip import, Document Type "Subscription Agreement") |
| Save sub docs to the legal folder on the server | Automatic: `/Funds/<Fund>/Commitments/<Investor>-<Folio>` |
| Enter new LPs in ARK, send ARK invitations | Stakeholder → KYC → Commitment. Portal access is granted at go-live / per close (Stakeholder → **Users** → New Users, **Approved**). No welcome email goes out automatically; the fund-access email goes out when the fund is shared with **Send Notification** ticked |
| Add a closing tab to the cumulative schedule, calculate the catch-up | **New Call** with **Percentage of Commitment** and **different % per close**, e.g. First Close 30%, Second Close 0% → a catch-up call "Second Close catch-up" with Second Close 30% |

**Worked example: catch-up at a second close.**

Fund I has called 30% from First Close LPs. LP E joins at the Second Close with $1,000,000.

1. Import or create Stakeholder "E Family Trust", KYC type Non-Individual (with the US custom
   fields from 4.1), and a Commitment of $1,000,000, Fund Close "Second Close", Commitment
   Date 2027-01-04.
2. **New Call** "Catch-up – Second Close":
   - Call Basis "Percentage of Commitment".
   - Applicable To: Second Close.
   - Percentage 30.
   - Call Date 2027-01-06, Due Date 2027-01-20.
3. CapHive creates one remittance: $300,000 due from LP E. First Close LPs are untouched.
4. Equalisation interest owed to earlier LPs is not computed (gap G14). If the LPA requires
   it, add it as an **Other Fees** line from a named account entry, or settle it outside
   CapHive.

### 5.2 Capital call: MAG's 17-task SOP on CapHive

**The CapHive flow** follows the call's journey bar, the "Full: Notify Investors" journey:

```
New Call ─▶ Remittances created ─▶ Call notice template ─▶ Generate notices ─▶ Approve notices
  ─▶ Review email ─▶ Preview ─▶ CFO sign-off ─▶ Approve call (checker) ─▶ Send notices
  ─▶ Collect payments ─▶ Verify remittances (sends payment confirmation) ─▶ (Allocate units)
```

**Step-by-step mapping:**

| # | MAG SOP task | CapHive feature | Notes |
|---|---|---|---|
| 1 | Confirm timing / amount / % with GP; prepaids, netting, recycled proceeds | Custom fields on the call (`call_purpose`, `recycled_proceeds`, `netted_distribution`) | Netting and recycling are not computed (G4, G5) |
| 1 | Update the cumulative schedule: new tab, names, vlookup commitments, call %, prepaid/payable column | **New Call** wizard. Commitments come from the commitment records; the call % is set on the call; **Allocation preview** on step 3 replaces the tab | No spreadsheet needed. Prepaids: see the two patterns below |
| 2 | Create a capital call folder; copy last call's Word docs and CSV | Automatic folder `/Funds/<Fund>/Capital Calls/<Call name>`. The notice is a **Call Template** set up once on the fund; the cover email is a **call email template** set up once on the fund | No copying per call |
| 3 | Send cover email, notice and CSV to IR (magsupport) for review | Workflow template step "IR review" (actor = IR user), **or** IR reviews in sandbox preview (**Review email** / **Check preview** journey steps) | |
| 4 | Update the cover email template (dates, call #, links) | Fund **Notifications** tab → call email template. Placeholders fill in `{{capital_call_name}}`, `{{due_date}}`, `{{call_amount}}` automatically | Static text (e.g. the portal link) is edited once, not per call |
| 5 | Update the notice template (date, call #, %, uses, wire instructions, logo) | Call Template Word fields: `=capital_call.name`, `=capital_call.date_format_due_date`, `=capital_remittance.money_call_amount`, `=due_amount`, `=capital_commitment.money_committed_amount`, `=capital_call.custom_fields.call_purpose` | Wire instructions and logo live in the template; change them only when they change |
| 6 | Update the CSV: names, amounts, `commitment_custom`, exclude fully prepaid, sort by size | Not needed. Remittances are the per-LP rows. **Excluded investors** removes LPs; the **Allocation** tab sorts and searches | |
| 7 | Bill.com invoices for Bill.com LPs | Stays in Bill.com (G9). Filter remittances by the Stakeholder custom field Payment Method = Bill.com to get the list | Those LPs still get the CapHive notice, as they get the ARK notice today |
| 8 | Manager detail review: recycled proceeds, compliance, % and rounding, totals, wires, netting | Workflow step "Manager review" (Approver). **Validation rules** (blockers/warnings) run on Approve. The call **Allocation** tab shows Base / Excluded share / Cap cut / Final per LP | |
| 9 | GP approval of numbers and wording | Journey step **CFO sign-off**: approvers = GP users (Workflow Templates). Any one approval passes it | |
| 10–11 | ARK mailings: new call, upload docs, pick reviewer (Associate/Manager/Director), View Email, View Recipients, submit for review | **Generate Documents** → approve notices on each remittance's Documents tab → **Run Call Notice Check** (agent: KYC, docs generated, docs approved, notification set up) → **Preview** | Per-call reviewer picking is G7; workflow approvers are fixed per template |
| 12 | Final check: amounts, wording, recipients, contacts, totals agree | Checker (second person) presses **Approve**. Maker-checker blocks the preparer from approving their own call | |
| 13 | Publish and send; notices land in the documents repository; cc'd people get copies | **Actions → Send Notification**. Each LP contact gets an individual email with the PDF; entity, contact and commitment CCs are copied; the notice is on the LP's portal | |
| 14 | Import the call list into Xero as invoices | **Interim:** export the call's remittances to Excel and reshape them to Xero's invoice CSV (7.1). Gap G11 | |
| 15 | Reconcile receipts in Xero and in the schedule; track outstanding | Record **payments** per remittance; status Pending / Paid / Overdue / Overpaid. The call's Remittances tab is the outstanding list | |
| 16 | IR calendar reminders: due date, +5 bd, +10 bd; confirmations every Friday ×6 | Tasks with due dates prompt IR to press **Capital Call Reminder** (all Pending/Overdue) and to **Verify** the week's payments on Fridays. Gaps G1, G2 | Example below |
| 17 | Enter cash receipts in ARK (don't notify), push confirmations on Friday, handle under/over payments | Add payments without verifying during the week; **Verify Pending Remittances** on Friday sends the confirmations. Underpaid → stays Pending/Overdue with the balance; overpaid → **Overpaid**, then **Create Arrears Adjustment** or carry forward manually | Verifying on Fridays reproduces MAG's Friday batch |

#### Worked example: Call #7, Fund I, 10% of commitments

**Facts** (all USD):

| LP | Folio | Commitment | Called so far | Prepaid / payable going in |
|---|---|---|---|---|
| A Capital LLC | F001 | 5,000,000 | 2,000,000 | — |
| B Family Trust | F002 | 2,000,000 | 800,000 | **Prepaid 50,000** |
| C Endowment | F003 | 1,000,000 | 400,000 | **Prepaid 150,000** (covers the whole call) |
| D Smith IRA | F004 | 500,000 | 195,000 | **Payable 5,000** (short-paid Call #6) |
| GP Fund I LLC | F005 | 200,000 | 80,000 | — |
| **Total** | | **8,700,000** | | |

Call #7: Call Date **Wed 2027-01-06**, Due Date **Wed 2027-01-20**, 10% of commitments.

| LP | Base (10%) | Prepaid applied | Cash due |
|---|---|---|---|
| A | 500,000 | — | 500,000 |
| B | 200,000 | 50,000 | 150,000 |
| C | 100,000 | 100,000 | **0** (50,000 prepaid left) |
| D | 50,000 | — | 50,000 (+5,000 still open on Call #6) |
| GP | 20,000 | — | 20,000 |
| **Total** | **870,000** | **150,000** | **720,000** |

**Recommended pattern: "prepaid applied as a payment".** This keeps each LP's contributed
capital right, which matters for capital accounts and IRR.

1. **New Call** "Capital Call #7":
   - Basis **Percentage of Commitment**, Applicable To = All, 10%.
   - Custom fields: Call Number 7, Quarter Q1 2027, Purpose "Investments, Fees".
   - Result: five remittances (500,000 / 200,000 / 100,000 / 50,000 / 20,000).
2. **Payments import** (`capital_remittance_payments.xlsx`) to apply the prepaids, before
   notices are generated:

   | Fund | Capital Call | Folio No | Amount (Folio Currency) | Currency | Amount (Fund Currency) | Verified | Reference No | Payment Date | Notes |
   |---|---|---|---|---|---|---|---|---|---|
   | Fund I | Capital Call #7 | F002 | 50000 | USD | 50000 | No | PREPAID-F002-C7 | 2027-01-06 | Prepaid capital applied |
   | Fund I | Capital Call #7 | F003 | 100000 | USD | 100000 | No | PREPAID-F003-C7 | 2027-01-06 | Prepaid capital applied; 50,000 remains |

   Then update `prepaid_capital_balance`: F002 → 0, F003 → 50,000.
3. **Generate Documents.** The notice uses `=due_amount`, so B's notice shows **$150,000 due**
   and C's shows **$0** with the line "fully covered by your prepaid capital" (a Word `:if`
   block on the due amount).
4. **Don't email C.** On the remittance search page, select F003 → **Bulk Actions → Mark
   Notification Sent**. **Send Notification** then skips it, matching "exclude any LPs who
   are fully prepaid".
5. D's 5,000 stays open on Call #6's remittance and shows as **Overdue** there. To print it on
   the Call #7 notice, a "previous calls outstanding" field is needed (gap G6).
6. GP commitment: if the GP is never noticed, set `skip_doc_gen` = Yes on F005 once.

**Alternative pattern: Excluded investors.** Use this when an LP is excused or in default and
should not be called at all, rather than covered by a prepaid.

- On **New Call** step 3, pick the folio under **Excluded investors**, for example C.
- Leave **"Other investors make up any shortfall"** unticked. C's 100,000 is then reported as
  a shortfall and nobody else pays more.
- Tick it instead and A, B, D and GP absorb C's 100,000 pro rata. The call **Allocation** tab
  shows the working (Base + Excluded share = Final), and each LP sees "how this amount was
  worked out" without other LPs' names.
- Exclusions are fixed when the call is created. To change them, delete and recreate the call.

**Reminders and confirmations: Task import for Call #7** (IR = `ir@mag.example`):

| Description | Status | Due Date | Category | Assignee Email | Owner Type | Owner Name | Recurring | Rrule | Start Date | End Date |
|---|---|---|---|---|---|---|---|---|---|---|
| Call #7 – Courtesy Reminder #1: Remittances tab → Capital Call Reminder | Pending | 2027-01-20 | IR | ir@mag.example | Fund | Fund I | No | | | |
| Call #7 – Courtesy Reminder #2 (+5 business days) | Pending | 2027-01-27 | IR | ir@mag.example | Fund | Fund I | No | | | |
| Call #7 – Final Courtesy Reminder (+10 business days) | Pending | 2027-02-03 | IR | ir@mag.example | Fund | Fund I | No | | | |
| Call #7 – Friday payment confirmations: Verify Pending Remittances | Pending | | IR | ir@mag.example | Fund | Fund I | Yes | FREQ=WEEKLY;BYDAY=FR;COUNT=6 | 2027-01-08 | 2027-02-12 |

The Fridays fall on Jan 8, 15, 22 and 29 and Feb 5 and 12: six weeks, starting the Friday after
the notice is sent, as in the SOP. With gaps G1 and G2 built, this table becomes two settings
on the fund.

**Reconciling (SOP tasks 15 and 17).** Each week, enter the received wires:

- by hand (remittance → Payments → New Payment), or
- as a payments import built from the bank statement, or
- with the **Remittance Reconciliation Agent** (call → Actions → Run Reconciliation). It
  matches a bank-statement xlsx to the call's remittances. Its narration parsers are tuned to
  Indian banks today (gap G20), so expect more "Needs review" lines on US statements.

| Case | What CapHive shows | What MAG does |
|---|---|---|
| A pays 500,000 on Jan 15 | Paid | Verified on Fri Jan 15 → confirmation email |
| B pays 140,000 (short 10,000) | Pending, outstanding 10,000; **Overdue** after Jan 20 once verified | IR raises it with the FM/JFM (SOP 17); the reminder button reaches B |
| D pays 60,000 (5,000 for Call #6 + 5,000 extra) | Record 50,000 on Call #7 (Paid) and 5,000 on Call #6; the extra 5,000 makes Call #7 **Overpaid** | Arrears adjustment, or move it to `prepaid_capital_balance` |

#### Review workflow for calls (Workflow Templates)

Create this once at `/workflow_templates`. Admins can also add steps to the call journey's
CFO sign-off.

| Template | Applies to | Steps (Name → Actors → Quorum → On reject) |
|---|---|---|
| MAG Capital Call Review | Capital Call | 1. IR review → IR users → Any one → Stop · 2. Manager review → Reviewer #1 → Any one → Previous step · 3. GP approval → GP users → Any one → Go to step 1 |

- Auto-reminder interval is 2 days.
- Actors answer from an email magic link without logging in.
- The audit trail exports as CSV, which is useful for MAG's SOC review.
- Locked buttons can stop **Send Notification** until step 3 passes.
- **Caveat for MAG actors (G28).** Steps 1 and 2 are MAG people, who are Fund Advisors of the
  GP. Today the actor picker lists only users currently switched into the GP, and an actor
  must belong to the GP when the template is saved.
  - Until G28 ships, build the template while those MAG people are switched in.
  - Expect the check to refuse a later edit of the template once they have switched away.
  - Step 3 (GP employees) is unaffected.

### 5.3 Distributions

| MAG step | CapHive |
|---|---|
| GP decides size, timing, tax, carry | Distribution custom fields (`tax_character`, `carry_withheld`) |
| Cumulative distribution workbook, carry calculation | **New Distribution**: basis Commitment Percentage, Investable Capital % or **Upload**. Carry is calculated outside CapHive (G13) and entered as an **Expense** adjustment line named "Carried Interest" |
| Distribution notice (Word) + cover email | **Distribution Template** (Word: `=capital_distribution_payment.money_net_payable`) + distribution email template (`{{net_payable_amount}}`) |
| CSV upload to ARK | Not needed. Distribution payments are the per-LP rows |
| Wires / ACH / checks via bank or Bill.com | Outside CapHive (G10 wire file). **Actions → Mark Payments Completed** once paid, then **Send Payment Notifications** |
| Xero bank rec | Stays in Xero |

**Worked example: Distribution #3, $1,000,000 from an exit of Portco X.** It is made up of
$600,000 return of capital, $400,000 long-term gain and $80,000 carry withheld.

1. Basis **Commitment Percentage**:
   - Income 400,000 (gain).
   - Face Value for Redemption 600,000 (return of capital).
   - Expense line "Carried Interest" 80,000, posted as account entries across folios by
     commitment %.
2. LP A (5,000,000 / 8,700,000 = 57.47%) receives:
   - Income 229,885.06
   - ROC 344,827.59
   - Less carry 45,977.01
   - **Net payable 528,735.64**

   The other folios follow the same %. CapHive rounds per folio to the cent.
3. Gross (income + ROC) counts towards DPI and TVPI. Net is what is wired.
4. Approve (checker), wire outside CapHive, **Mark Payments Completed**, **Send Payment
   Notifications**. The subject line is "Capital Distribution: Fund I".

### 5.4 Portfolio investments and SOI

| MAG step | CapHive |
|---|---|
| Add a new investment to the Activity Summary (shares, price, series, FX; SAFE cap/discount; note rate/maturity) | Portfolio company (stakeholder) → **Instrument** (with the custom fields from 4.6) → Fund **Portfolio** tab → **New Investment** (Quantity, Amount, Date) |
| Write-up/down on a follow-on → unrealised gain | **Valuation** (per share value by date). Unrealised gain = FMV − cost of remaining shares, computed for you |
| Accrued interest workbook (notes) | Not computed (G17). Record accrued interest as **Portfolio Income**, or keep the workbook and upload the figure |
| Realised gain + realised schedule | Sell transaction (negative quantity). Cost by FIFO or weighted average (per fund setting). Realised gain is computed |
| Quarter-end FX at the WSJ rate | Company → **Exchange Rates** → Manual rate dated quarter-end. A manual rate beats the ECB feed on the same date |
| Conversion of a note or SAFE into preferred | **Stock conversion**: cost is preserved; the new instrument is "Series A Preferred" |
| Fund IRR workbook | Fund → **Ratios** → **Compute Ratios** (XIRR, Net IRR, TVPI, DPI, RVPI, MOIC). Return Cash Flows gives the CSV of flows for audit |
| SOI in the financial statements | Portfolio aggregate view or Report Builder export → paste into the FS (G15 for a native SOI statement) |
| Xero 200/800 journal entries | Stay in Xero. CapHive's figures are the support for the JE |

**Worked example: SAFE converting into Series A.**

1. 2025-03-01: Fund I invests $250,000 in a Portco Y SAFE.
   - Instrument "Portco Y SAFE": Security Type SAFE, Valuation Cap $10,000,000, Discount 20%.
   - Portfolio Investment: Quantity 1, Amount 250,000.
2. 2026-09-30: Series A priced at $2.00 per share.
   - Conversion price = min(cap price, 80% × 2.00). With a cap price of $1.25,
     250,000 / 1.25 = **200,000 shares**.
   - Record a **Stock conversion** of "Portco Y SAFE" into "Portco Y Series A Preferred",
     200,000 shares. Cost stays $250,000.
3. 2026-12-31: Valuation of Series A at $2.00 per share → FMV $400,000, unrealised gain
   $150,000.
4. CapHive does not compute the conversion share count; MAG enters it. TVPI and IRR update on
   the next **Compute Ratios**.

### 5.5 Quarterly financial statements and LP allocations (Quarterly FS SOP, 16 tasks)

There are two levels. Start with A; B is a phase-2 decision.

**Level A: keep Xero and the allocation workbook; CapHive publishes the results.**

```
Xero + allocation workbook (as today)
   ─▶ Account Entries import per folio (replaces the ARK allocations CSV)
   ─▶ Investor Statement template generated per folio ─▶ approve ─▶ publish
   ─▶ FS PDF + GP letter uploaded as fund documents ─▶ Ad hoc fund notification with the PDF
```

**Worked example: Q4 2026 allocation upload** (`account_entries.xlsx`, one row per folio per
line):

| Fund | Folio No | Reporting Date | Entry Type | Name | Amount (Fund Currency) | Rule For |
|---|---|---|---|---|---|---|
| Fund I | F001 | 2026-12-31 | Capital Account | Opening Capital | 1,850,000.00 | Reporting |
| Fund I | F001 | 2026-12-31 | Capital Account | Contributions | 500,000.00 | Reporting |
| Fund I | F001 | 2026-12-31 | Capital Account | Management Fees | -25,000.00 | Reporting |
| Fund I | F001 | 2026-12-31 | Capital Account | Fund Expenses | -6,200.00 | Reporting |
| Fund I | F001 | 2026-12-31 | Capital Account | Net Unrealized Gain | 86,206.90 | Reporting |
| Fund I | F001 | 2026-12-31 | Capital Account | Carried Interest Allocation | -17,241.38 | Reporting |
| Fund I | F001 | 2026-12-31 | Capital Account | Closing Capital | 2,387,765.52 | Reporting |

- The Investor Statement Word template prints these by name for the quarter, YTD and since
  inception, the same shape as MAG's "current period" and "supplemental from inception"
  statements of partners' capital.
- The **Account Entries Period Report** and the commitment's **LP Account Statement** let the
  reviewer sample statements (SOP: "REVIEW sampling of acct statements").
- "**Turn on quarter**" in ARK becomes **approving the generated statements**. Generated
  statements are saved unapproved, and approving them is the release step. Confirm in sandbox
  exactly what an LP sees before approval.

**Level B: CapHive computes the allocations.**

- **Allocation Formulas** (built by CapHive support) spread fund-level entries across folios by
  commitment % or capital %, run under an **Allocation Run Template** with pre- and post-run
  checks, then lock.
- The **Financial Statements** module (Balance Sheet, P&L, Statement of Changes in Partners'
  Capital, custom schedules; checks for balance and NAV tie-out; lock; Excel/PDF) can replace
  the Excel/Word assembly.
- The fund-level figures still come from Xero, by import until G12 is built.
- GP/LP split, carry allocation, special allocations for new partners and K-1 flow-through
  have no built-in engine (G13, G14, G18). Each would be a custom formula per fund.

**Quarterly checklist as recurring tasks** (Tasks import, quarterly, owner = the fund):

| Description | Due Date | Category | Assignee Email | Recurring | Rrule | Start Date |
|---|---|---|---|---|---|---|
| [Kick-off][Preparer] #1 Sync Bill.com, clear sync errors, reconcile outstanding Xero entries | | Finance | preparer@mag.example | Yes | FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=5 | 2027-01-05 |
| [QR Prep][Preparer] #3 Valuation call with GP; record valuations in CapHive | | Portfolio Company | preparer@mag.example | Yes | FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=10 | 2027-01-10 |
| [QR Prep][Preparer] #6 Upload allocations (Account Entries import); tie out to fund and GP | | Finance | preparer@mag.example | Yes | FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=25 | 2027-01-25 |
| [Mgr Review][Reviewer #1] #11 Senior review of FS and allocation workbook | | Finance | reviewer1@mag.example | Yes | FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=1 | 2027-02-01 |
| [Mgr Review][Reviewer #2] #12 SOC-level review | | Compliance | reviewer2@mag.example | Yes | FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=5 | 2027-02-05 |
| [GP Review][Preparer] #13 Send FS + consent to GP | | Finance | preparer@mag.example | Yes | FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=10 | 2027-02-10 |
| [Distribution][Issuer] #15 Send quarterly report to investors | | IR | ir@mag.example | Yes | FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=15 | 2027-02-15 |

(The other nine SOP tasks follow the same pattern.)

- Phase and role go into the description and **Tags**, because the import skips custom
  fields. The weekly Friday **task digest** gives each person their open list.
- **Two-level review and GP consent:** a Workflow Template **"MAG Quarterly Close"** on the
  quarterly **Folder** `/Funds/Fund I/Quarterly Reports/Q4 2026`. Steps:
  1. Senior review (Reviewer #1)
  2. SOC review (Reviewer #2)
  3. GP consent (GP users, Acknowledge kind)

  Steps 1 and 2 are MAG Fund Advisors, so the same G28 caveat as the call review applies.
  The same goes for the recurring tasks above: a MAG assignee must be switched into the GP
  when the task is created, and gets the weekly digest only while switched in.
- The signed GP consent form itself goes out via DocuSign/Zoho (7.3), or is uploaded to the
  folder if MAG keeps SignNow.
- **Distributing the report:**
  - Upload the assembled PDF with a **FundDocs** import (Folder `Quarterly Reports/Q4 2026`,
    Send Email = No).
  - Then **Send Notification** on a fund **Adhoc fund notification** template with Attachment
    Names `Q4 2026 Quarterly Report*`.
  - Each LP contact gets their own email. The GP team is copied via the entity CC.
  - This replaces "export contacts from ARK, de-dupe in Excel, bcc from Outlook".

### 5.6 Monthly bank reconciliation

This stays in Xero (and the bank). CapHive holds the checklist and the filing:

- **Recurring monthly tasks**, one set per entity and bank account (Fund #1 three accounts,
  Fund #2 two, GP #1, GP #2 and ManCo). For example: `[Bank Rec][Preparer] Fund #1 – Operating
  – #1 Download statement`, `#2 Sync Xero & Bill.com`, `#3 Reconcile`, `#4 Publish & print
  Xero rec`, and `[Bank Rec Review][Reviewer #1] #5 Review`, each with
  `FREQ=MONTHLY;BYMONTHDAY=10`.
  - The SOP substeps go into the task **Details**.
  - Attach the bank statement and the published Xero reconciliation to the task. Files
    attached to a task go to `Tasks/<Category>`.
  - Alternatively, upload them to a manually created folder `/Banking/<Entity>/<YYYY-MM>`.
- **Capital-call receipts** are the one part CapHive can check. The fund ledger's **Cash
  reconciliation** (phase 2, optional) compares CapHive's cash with an uploaded bank balance.

---

## 6. Notifications and email

### 6.1 Every email MAG will send from CapHive

| Email | Trigger | Template ("For Notification") | Configure at | Key placeholders |
|---|---|---|---|---|
| Capital call notice | **Send Notification** on an approved call | Notify capital remittance | Fund → Notifications → New Call Notification (override per call on its Notification tab) | `{{kyc_full_name}}`, `{{fund_name}}`, `{{capital_call_name}}`, `{{remittance_amount}}`, `{{due_date}}`, `{{committed_amount}}` |
| Courtesy reminder | **Capital Call Reminder** button (all Pending/Overdue) or per remittance | Reminder capital remittance | same | same |
| Payment confirmation | **Verify** (per payment, if Send Payment Notification = Yes) | Notify capital remittance payment | same | `{{payment_amount}}` |
| Distribution notice | **Send Payment Notifications** | Send notification (Distribution) | Fund → Notifications | `{{net_payable_amount}}` |
| Quarterly report / K-1 / ad hoc | Fund → Send Notification | Adhoc fund notification (one per commitment) | Fund → Notifications | `{{investor_name}}`, `{{folio_id}}`, Attachment Names `Q4 2026*` |
| KYC request / reminder | KYC actions | Notify kyc required / Kyc required reminder | Custom Notifications | |
| GP or LP consent | Approval activated | Notify new approval / Approval reminder | Approvals | |
| Workflow step (internal) | step becomes active, then auto-reminder | built in | Workflow Templates | |
| Task assigned (internal) | task saved from the form | built in | — | |
| Weekly task digest (internal) | Fridays | built in | Company Profile | |

How emails are addressed:

- Each LP contact receives an **individual** email, so no LP sees another's address. This is
  safer than MAG's current Outlook BCC.
- CC = entity CC + contact CC + commitment CC, de-duplicated.
- Reply-To = MAG IR mailbox.
- Dates in emails always render `Jan 20, 2027`.

### 6.2 Example templates (paste and adjust)

**Call notice email: Notify capital remittance**

> Subject: Fund I – Capital Call #7 – Due Jan 20, 2027
>
> Dear {{kyc_full_name}},
>
> Please find attached your capital call notice for **{{capital_call_name}}** of {{fund_name}}.
> The amount due is **{{remittance_amount}}**, payable by **{{due_date}}**, against your
> commitment of {{committed_amount}} (folio {{folio_id}}).
>
> Wire instructions are on the attached notice. Please confirm any change in wire details by
> phone; we never change bank instructions by email.
>
> Questions? Reply to this email to reach the Meritage Investor Relations team.

Attachment Names: `Drawdown Notice*`, Attachment mandatory = Yes.

**Courtesy reminder: Reminder capital remittance**

> Subject: Reminder – {{capital_call_name}} – {{fund_name}}
>
> Dear {{kyc_full_name}}, our records show an outstanding balance on {{capital_call_name}},
> which was due {{due_date}}. If you have already sent payment, thank you, and please
> disregard this note.

**Payment confirmation: Notify capital remittance payment**

> Subject: Payment received – {{capital_call_name}}
>
> Dear {{kyc_full_name}}, we confirm receipt of **{{payment_amount}}** towards
> {{capital_call_name}} of {{fund_name}}. Thank you.

**Call notice Word template** (Call Template). The fields below use Word MergeFields:

```
Capital Call Notice – «=capital_call.name»                  Date: «=date»
To: «=investor_kyc.full_name»   Folio: «=capital_commitment.folio_id»
Commitment:            «=capital_commitment.money_committed_amount»
This call (10%):       «=capital_remittance.money_call_amount»
Less prepaid applied:  «=capital_remittance.money_collected_amount»
Amount due:            «=due_amount»   («=due_amount_in_words»)
Due date:              «=capital_call.date_format_due_date»
Purpose:               «=capital_call.custom_fields.call_purpose»
«due_amount:if» … wire instructions … «due_amount:endIf»
```

To check field names before going live, use the `context.all_keys` loop in a test template,
and generate in sandbox.

---

## 7. Integrations

| System | Status on CapHive | Plan for MAG |
|---|---|---|
| **Integrations page** (connections, health, activity log, business events) | **(branch)** Built: Settings → Integrations. Every connection shows its health and a history of every exchange | The home for every MAG connection below (7.2) |
| **Xero (fund GL)** | **Not built.** Pulling the fund's books into fund-level account entries is designed (`openspec/changes/xero-pull-sync`, part A). It will be rebuilt on the branch's Xero sign-in, client and account-mapping table before work starts. Nothing writes to Xero | Keep Xero as the GL. Phase 1: import fund-level figures as Account Entries each quarter. Phase 2: G12 |
| **Xero (portfolio companies)** | **(branch)** Built (`xero-connector`, 23 of 24 tasks). Reads a portfolio company's P&L and balance sheet (read-only access) and feeds the figures into the normal KPI import as unapproved KPIs | Useful for MAG's GP clients whose portfolio companies use Xero: no more chasing KPI uploads (7.2) |
| **Slack** | **(branch)** Built. Posts call approved, payment received in full and distribution approved to a channel. "Save to CapHive" turns a Slack message into a note on an investor | Optional internal alerts for MAG's IR team (7.2) |
| **Salesforce** | **(branch)** Built. Matches investors to Salesforce Accounts and pushes each LP's committed, called, paid, unfunded and distributed figures. Closed Won opportunities come back as draft commitments for review. The Fields tab maps to the fund's own objects and fields | Only if a GP client fundraises in Salesforce. Dynamics 365 and HubSpot are designed to follow |
| **Outbound webhook** | **Proposed** (`integration-webhook-out`, 0 of 10 tasks). Signed JSON post of CapHive events to any HTTPS address | Route for Zapier / Make / MAG scripts, e.g. to start the Xero or Bill.com invoice step (G26) |
| **Xero invoices per LP per call** | Not built. The planned webhook message carries no investor data, so a per-LP invoice needs the API as well | Interim export (7.1); G11 |
| **Bill.com** | Not built | Stays manual; G9 |
| **E-sign** | **DocuSign** and **Zoho Sign** (plus Digio, India) | Replace SignNow with DocuSign for sub docs and GP consents, or keep SignNow outside and upload signed PDFs; G8 |
| **ARK** | Not applicable | One-time migration of LPs, contacts and history (section 8); run ARK in parallel for one call cycle |
| **Banks (wires/ACH)** | No wire file; bank statements can be *read* by the reconciliation agent | Wires stay in online banking; G10 |
| **Outlook / Gmail** | Add-ins: **File to CapHive** files LP emails to the stakeholder | Optional, for IR |
| **Calendar** | Events calendar with a private **ICS subscribe** link (call due dates, distribution dates) | Subscribe the MAG Support Outlook calendar to each fund's feed |
| **API** | REST + OpenAPI at `/api-docs`, bearer / OAuth2 client credentials, no outbound webhooks | For MAG's own scripts, if any |

### 7.1 Interim: Xero invoice CSV from a CapHive call (replaces SOP task 14)

Export the call's **Remittances** tab to Excel, then map the columns to MAG's
"FUND TEMPLATE – Xero Capital Call Invoice Upload" columns:

| Xero column | From CapHive |
|---|---|
| *ContactName | Stakeholder custom field `xero_contact_name` (fall back to the investor name) |
| *InvoiceNumber | `C7-` + Folio ID (e.g. `C7-F001`) |
| *InvoiceDate | Call Date |
| *DueDate | Due Date |
| Description | `Capital Call #7 – 10% of commitment` |
| *Quantity | 1 |
| *UnitAmount | Due amount, after prepaid applied |
| *AccountCode | the LP's 400-series account |
| TrackingName1 / TrackingOption1 | Class = `LP` (or `GP` for the GP folio) |

Building this export as a one-click download is gap G11 (Low).

### 7.2 The integrations branch (`feature/integration-connections`): what MAG would use

The branch is a shared base for every connector, followed by the connectors themselves. It is
25 commits ahead of `main` and not merged. Release status is G23.

**Base pieces:**

| Piece | What it does | Status |
|---|---|---|
| **Connections** | A company admin connects a system by signing in on that system's own page; CapHive never sees a password. Pause, Resume, Reconnect, Disconnect | Built (32 of 40 tasks) |
| **Health** | Connected / Sync failing (failing for over 24 h) / Needs reconnecting / Paused, with **one** alert to admins per change | Built |
| **Activity** | One line per exchange: what was sent or fetched, when, and whether it worked | Built |
| **Business events** | **Capital call approved**, **Investor payment received in full** (a remittance becomes Paid) and **Distribution approved**. Each fires once, after the database commits. Messages name the fund and the call, never an LP, unless a setting allows it | Built |
| **Matched records** | Remembers "investor X here = record Y there", so a connector updates instead of duplicating | Built |
| **Review list** | Anything fetched from outside waits for a person to accept it before CapHive creates a record | Built |
| **Built-in feeds** | ECB FX rates and the Indian market feeds appear on the same page with their last run | Built |
| **Simulators + Showcase** | A simulated Slack, Salesforce and Xero run under the real connector code, with demo scenarios side by side ("CapHive" / "the vendor") | Built (simulators 20 of 30, showcase 15 of 16) |

**How each piece fits MAG's SOPs:**

1. **Slack alerts for the IR team** (cap call SOP tasks 15–17).
   - Connect Slack to `#fund-i-ops` and tick the three events.
   - When Call #7 is approved, the channel shows: "Capital call **Capital Call #7** approved for
     **Fund I**: USD 870,000.00 due on Jan 20, 2027."
   - As each LP pays in full: "A payment was received in full on **Capital Call #7** (Fund I): 3
     of 5 investors paid." This is a running count without opening the Remittances tab.
   - **Include investor names and amounts** is off by default. Turning it on names the LP and
     the amount. Only a company admin can turn it on, after a warning, and the change is
     recorded on Security Events. Keep it off for shared channels.
   - "Save to CapHive" on a Slack message (or `/caphive note B Family Trust: wiring 140k
     Friday, balance next week`) files it as a note on the investor. This covers the SOP
     instruction "always add notes … of any issues or discrepancies".
   - Microsoft Teams: designed for capture, not built. If MAG runs on Teams, this item waits
     (Q13).
2. **Portfolio-company Xero → KPIs** (for MAG's GP clients).
   - A fund user, or the founder through a single-use connect link valid for 7 days that needs
     no CapHive login, connects the company's Xero organisation.
   - Each Xero account is mapped once to a KPI on the **Mapping** tab, with **Suggest** to
     help.
   - A daily fetch reads the last three closed months and sends them through the normal KPI
     import as **unapproved** KPIs. Approved values are never overwritten; a changed figure
     waits beside them.
   - Not covered: the fund's own books, tracking categories ("classes"), budgets, currency
     conversion and writing anything to Xero.
3. **Salesforce for GP fundraising** (only if a GP uses it).
   - Closed Won opportunities appear in the Review list. Accepting one creates the investor and
     a commitment marked **onboarding not completed**, which is the start of MAG's closing
     workflow (5.1).
   - Investors are matched by an external id, **tax id (EIN / SSN)**, Contact email or exact
     name.
4. **Demo for MAG before go-live.**
   - The Showcase sets up "Showcase Fund I" with 20 LPs and runs the scenarios "Call approved →
     Slack", "LP pays → Slack" and "Portco books → KPIs".
   - It runs against simulated systems, so MAG sees the flow without connecting anything real.

**Proposed next on the branch.** These are designed and change the effort of some gaps in
section 9:

| Proposal | What it adds | Effect on MAG gaps |
|---|---|---|
| `integration-webhook-out` | Signed webhook of CapHive events to any URL; retries, health, rotate secret, test ping | G26. Lets MAG trigger its own Xero / Bill.com automations on "call approved". The message has no LP data, so the automation reads remittances from the API |
| `integration-configurability` part 3 (inbound through the import pipeline) | Pulled rows go through the existing import templates (remittances, commitments, KPIs) with the same checks | Lowers the risk of G12 (Xero fund books) and of a future bank-receipts feed |
| part 4 (fuller sending) | Events for commitment created / edited, **each payment** (not only paid in full), distribution payments; read-back reconciliation; Force resend | Needed for a Xero/Bill.com push that tracks partial payments (G9, G12 push) |
| part 5 (filters per connection) | Limit a connection to chosen funds, or tie a connection to one fund | G27. MAG runs several GPs' funds, so Fund I's Slack channel must not get Fund II's events |
| `xero-pull-sync` part A | Fund books → fund-level account entries: nightly pull, account mapping, corrections update in place, already-allocated periods held for review | G12 pull |

---

## 8. Data migration

Follow the import order from our onboarding playbook. Sandbox stays on throughout, and ops
reviews each file before it goes in.

```
entity settings + sandbox ─▶ custom fields ─▶ funds (+ unit settings) ─▶ investors ─▶ contacts (InvestorAccess, approved = No)
  ─▶ KYCs ─▶ commitments ─▶ historical calls ─▶ remittances ─▶ payments ─▶ approve calls ─▶ verify
  ─▶ distributions ─▶ distribution payments ─▶ account entries (capital account history)
  ─▶ documents (sub docs, past notices, past quarterly reports)
  ─▶ portfolio companies ─▶ instruments ─▶ investments ─▶ valuations ─▶ exchange rates
  ─▶ reconcile everything ─▶ investor access (approved = Yes), last, with sign-off
```

| Data | Source at MAG | CapHive import (template) | Key columns |
|---|---|---|---|
| Investors | ARK investor export | Investor (`investors.xlsx`) | Name, Primary Email, Category, Tags |
| Contacts | ARK contacts export | InvestorAccess (`investor_access.xlsx`) | Stakeholder, First/Last Name, Email, Email Enabled, Cc, **Approved = No** until go-live, plus `contact_roles` |
| KYC | Subscription platform | InvestorKyc (`investor_kycs.xlsx`) | Stakeholder, Investing Entity, KYC Type, **Send Kyc Form To User = No**, US custom fields |
| Commitments | Cumulative tab | CapitalCommitment (`capital_commitments.xlsx`) | Fund, Stakeholder, Folio No, Committed Amount, Folio Currency USD, Fund Close, Commitment Date |
| Calls | One per call tab | CapitalCall (`capital_calls.xlsx`) | Name "Capital Call #1…", **Call Basis = Upload**, Send Call Notice = No, plus an Exchange Rates sheet (header only) |
| Remittances | Call tabs (actual amounts) | CapitalRemittance (`capital_remittances.xlsx`) | Fund, Capital Call, Folio No, Call Amount |
| Payments | Xero / ARK cash receipts | CapitalRemittancePayment | Folio No, Amount, Currency, Payment Date, Reference No |
| Distributions | Distribution workbook | CapitalDistribution + CapitalDistributionPayment | Income, Face Value For Redemption, Payment Date, Completed |
| Capital account history | Quarterly allocation workbooks | AccountEntry (`account_entries.xlsx`) | Fund, Folio No, Reporting Date, Entry Type, Name, Amount |
| Documents | Remote server folders | Documents zip (folder tree kept) / FundDocs zip (per folio) | Folder, Document Type, Call / Distribution Name |
| Portfolio | SOI, Activity Summary | InvestmentInstrument, PortfolioInvestment, Valuation, ExchangeRate | as in 5.4 |

Migration rules learnt on earlier onboardings:

- Write real Excel date cells, never date text. Text dates are parsed in a locale, and
  `05/04/2021` once became 4 May.
- "Completed" on an upload is not success. Check row counts and per-row errors.
- Historical calls are imported as **Upload** basis with the actual amounts. **Send
  Notification** does nothing on bulk-imported calls (a known gap), and for history that is
  what we want.
- After importing payments, approve each call and **wait for the recount** to finish before
  bulk-verifying.
- **Reconcile before go-live**, per fund. Per LP: committed, called, paid, outstanding and
  distributed must equal MAG's cumulative schedule. Fund totals must equal Xero's partner
  capital accounts.

---

## 9. Gaps and effort grading

**Effort scale** (engineering estimate, not yet sized with the team):

- **Low:** configuration, a report or export, or a small extension of an existing feature;
  about a week or less.
- **Med:** a new behaviour inside an existing module, with UI, tests and docs; about 1–3
  weeks.
- **High:** a new engine, a new external integration, or a change touching capital accounts
  across modules; more than 3 weeks.

**Priority for MAG:**

- **P1:** blocks or seriously slows the core SOP.
- **P2:** MAG can live with the workaround for a while.
- **P3:** nice to have.

| # | Gap (what MAG does that CapHive can't) | Workaround today | Proposed build | Effort | Priority |
|---|---|---|---|---|---|
| G1 | **Scheduled courtesy reminders** (on the due date, +5 and +10 business days) | Tasks remind IR to press **Capital Call Reminder** | A per-fund (or per-call) reminder schedule in business days; a nightly job sends to Pending/Overdue remittances using the existing reminder template; a US holiday calendar | **Low** | P1 |
| G2 | **Batched weekly payment confirmations** (Fridays ×6) | Verify payments only on Fridays | A setting to send confirmations on a weekly day instead of on verify, plus a "resend confirmation" action | **Low** | P2 |
| G3 | **Prepaid / payable balance per LP**, applied automatically to the next call; fully prepaid LPs automatically left out of emails | "Prepaid applied as a payment" + Mark Notification Sent + custom field balance (5.2) | An LP prepaid-capital balance (credit); apply on call creation; show on notice and allocation tab; auto-skip LPs with nothing due | **Med** | P1 |
| G4 | **Recycled proceeds / recallable distributions** (undrawn grows by recallable amounts; notice shows recycling) | Custom fields for audit; manual | Recallable flag on distributions; undrawn = commitment − called + recallable; cap-at-undrawn and ratios updated; notice fields | **High** | P2 |
| G5 | **Netting a distribution against a call** (LPA requires all proceeds distributed) | Two separate events + manual net wire | Link a call and a distribution; net per LP; one combined notice; both remittance and distribution payment settled by the net | **Med** | P3 |
| G6 | **Previous-calls outstanding on a notice** (D's unpaid 5,000) | Mention manually in the email | Notice context fields for outstanding across all prior calls | **Low** | P2 |
| G7 | **Pick the reviewer per call** (Associate / Manager / Director) | Fixed approvers per workflow template; maker-checker | Choose step actors when launching the call journey | **Low** | P3 |
| G8 | **SignNow** e-sign | DocuSign / Zoho Sign; or upload signed SignNow PDFs | A SignNow provider adapter, using the DocuSign/Zoho pattern (send, webhook, signed copy) | **Med** | P2 (P1 if MAG insists on SignNow) |
| G9 | **Bill.com**: LP call invoices; payables sync | Manual in Bill.com; filter LPs by Payment Method | A Bill.com connector on the integrations base (sign-in, health, matched records, review list): customers matched to investors, an invoice per remittance on "call approved", payment status back. Still High: Bill.com is new, and per-payment events (configurability part 4) are not built | **High** | P3 |
| G10 | **Wire / ACH payment file for distributions** (NACHA; US bank fields) | Online banking by hand; ABA/SWIFT as custom fields | Native US bank fields on KYC (ABA, account type, SWIFT) + NACHA / bank CSV export from distribution payments; keep the dual-approval on bank changes | **Med** | P2 |
| G11 | **Xero invoice import file per call** | Excel export + reshape (7.1) | One-click "Xero invoices CSV" download on a call, with account and tracking mapping in fund settings | **Low** | P2 |
| G12 | **Xero GL sync** (fund books → account entries; later journals and invoices → Xero) | Quarterly Account Entries import | **Pull:** build `xero-pull-sync` part A on the branch's existing Xero sign-in, client, account mapping and simulator. It needs an `external_sync_id` column on the very large `account_entries` table. **Push** (invoices per LP, journals, tracking categories): new. It needs Xero write access (today's connector is read-only), per-payment events (part 4) and a fund-level Xero connection (today it is portfolio companies only) | Pull **Med** / Push **High** | P2 |
| G13 | **GP/LP split, carried interest allocation, distribution waterfall** (tiers, catch-up, clawback) | Compute in Excel; upload allocations; carry as an Expense line | A configurable closed-end waterfall + carry allocation engine feeding account entries and distributions | **High** | P2 |
| G14 | **Special allocations for later closes** (equalisation interest, management-fee catch-up / true-up) | Other Fees line on the catch-up call; Excel | Equalisation calculator on a close: interest to earlier LPs, fee catch-up, fee true-up at year end | **High** | P2 |
| G15 | **Native SOI, Statement of Cash Flows and footnotes** in Financial Statements | Custom schedules; Report Builder export; Word | SOI statement from portfolio data; cash-flow statement (indirect); rich-text notes section in the FS PDF | **Med** | P2 |
| G16 | **Contact-role distribution lists** (Quarterly, Quarterly cc, Fundraising) for ad hoc and document emails | `contact_roles` custom field; filter "Select Commitments to Notify" by hand | Add topics (Quarterly Report, Fundraising, Tax) and honour them in ad hoc and document sends; a "copy-only" contact flag | **Low** | P2 |
| G17 | **SAFE / note terms, accrued interest, conversion maths** | Custom fields (4.6); interest as Portfolio Income; conversion shares entered by hand | First-class instrument terms; daily accrual (simple/compound); a conversion helper using cap / discount | **Med** | P2 |
| G18 | **K-1 flow-through by investor** (tax-type allocation per LP) | Tax-type totals are fund level only; K-1 PDFs distributed via FundDocs + ad hoc email | Per-investor tax-character allocation (ties into the planned Tax Center) | **High** | P3 |
| G19 | **Task phases, roles, substeps and checklist templates** (spin up the 16-task quarterly set in one click) | Recurring tasks + Tags + Details text | A Task Template "checklist" that generates a task set with phase, role → assignee, relative due dates and subtasks; Kanban by phase | **Med** | P2 |
| G20 | **US bank statement matching** for receipts | Reconciliation agent with more manual review; payments import | US-bank narration parsers (wire / ACH originator names, Fedwire refs) | **Med** | P3 |
| G21 | **Calendar**: recurring events, external attendees, tasks in the ICS feed | ICS fund feed + tasks | Add task due dates and reminders to the feed; recurring events | **Low** | P3 |
| G22 | **Email sending**: send as MAG's or the GP's own domain (DKIM); working entity BCC | From/Reply-To set by support; individual emails | Self-service sender-domain verification; wire `entity_bcc` into the mailer | **Med** (domain) / **Low** (BCC) | P2 |
| G23 | **Integrations branch not released** (Integrations page, Slack alerts and capture, Salesforce, portco Xero → KPIs, simulators) | — | Finish the open tasks (base 8, Slack capture 4, simulators 10, plus 1 each for Xero, Salesforce, showcase and field mapping), merge `feature/integration-connections` and run its post-deploy steps | **Low** (built; finishing and release) | P2 |
| G24 | **Folder templates** (Banking/<entity>/<month>; final quarterly audit folder) | Create folders by hand once a year | Folder template per entity or fund, created each period | **Low** | P3 |
| G25 | **Native US KYC fields** (W-9/W-8, TIN, accreditation, QP) | Custom fields (4.1) | Already specced in `docs/gtm/us_gtm/us_investor_taxonomy.md` and `us_tax_forms.md` | **Med** | P2 |
| G26 | **Hand CapHive events to MAG's own tools** (Zapier / Make / scripts that start the Xero invoice or Bill.com step) | Manual export (7.1) | Build `integration-webhook-out` (designed: signed JSON, retries, health, rotate secret, test ping, simulated receiver) | **Med** | P3 |
| G27 | **Connections per fund** (Acme Fund I's channel must not get Acme Fund II's events) | With one entity per GP, each GP's connections are already separate; within a GP, one channel for all its funds | Configurability part 5: filters per connection and fund-level connections | **Med** | P3 |
| G28 | **Fund Advisors treated as a GP's staff even while switched elsewhere.** Today task assignees, workflow-step actors (validation "All actors must be employees of this organisation"), maker-checker "Request approval" recipients and the weekly task digest only see users whose *current* `entity_id` is the GP | GP-side approvers are GP employees; MAG reviewers check each GP daily; avoid MAG people as workflow actors until fixed | (a) **Selection:** one "staff of entity" lookup = employees **+** active Fund Advisor grants with `employee`/`approver`/`company_admin`, used by the task form, the `WorkflowStep` actor picker and validation, `MakerCheckerNotices` (whose "never advisors" rule changes for Fund Advisors only) and `WeeklyTaskDigestJob`. (b) **Delivery:** staff advisors pass the email gate exactly as employees do (a named contact's own opt-out still wins). Investor-side emails already work. **Status: built** on branch `feature/fund-advisor-staff-notifications` ([openspec change](../../../openspec/changes/fund-advisor-staff-notifications/proposal.md)), awaiting review and merge | **Med** | **P1** |
| G29 | **MAG cross-client view**: tasks due, calls outstanding, overdue remittances, reviews waiting, across every GP the person advises | Switch into each GP in turn | An advisor home dashboard and "My Tasks" that read across the person's grants (read-only summary, each row linking with **Switch to …**) | **Med** | P2 |
| G30 | **Persona papercuts for advisor firms**: auto-switch into the *first* grant on every page load; persona list cached 5 days; email links don't switch persona; **All Notifications** refused while switched | Pick the GP from the dropdown; use the **Switch to …** button on Access Denied | Remember the last persona, not the first grant; bust the topbar cache on grant change; email links carry the grant and offer the switch; open notifications while switched (listed in `docs/modules/investors/investor_advisors.md` §6) | **Low** | P2 |

### 9.1 Effort summary

| Effort | Count | Gaps |
|---|---|---|
| **Low** | 11 | G1, G2, G6, G7, G11, G16, G21, G22-BCC, G23, G24, G30 |
| **Med** | 15 | G3, G5, G8, G10, G12-pull, G15, G17, G19, G20, G22-domain, G25, G26, G27, G28, G29 |
| **High** | 6 | G4, G9, G12-push, G13, G14, G18 |

(G12 and G22 appear twice because their two halves have different effort.)

### 9.2 Recommended build order for MAG

1. **Before the first live call (P1, mostly Low):**
   - G28: Fund Advisors counted as GP staff. Without it, MAG's reviewers miss maker-checker
     and workflow emails whenever they are switched into another GP
   - G30: persona papercuts, cheap and felt every day by MAG
   - G1: scheduled reminders
   - G3: prepaid balance
   - G6: outstanding on the notice
   - G11: Xero invoice CSV
   - G2: Friday confirmations

   Together these remove almost every manual workaround in the call SOP.
2. **Before the first quarterly report from CapHive:**
   - G23: release the integrations branch, for the Slack IR alerts and portfolio-company Xero →
     KPIs (and G27 if one connection must serve several funds)
   - G16: role-based lists
   - G19: checklist templates
   - G15: SOI / cash-flow statements, only if MAG moves FS assembly into CapHive
3. **Strategic, larger builds** that make CapHive a full fund-admin platform for US
   closed-end funds:
   - G12: Xero sync
   - G13: waterfall / carry
   - G14: equalisation
   - G4: recycling
   - G10: wire files

   These are not needed to onboard MAG, because Xero and Excel already cover them.

---

## 10. Questions for MAG

| # | Question | Why it matters | Needed before |
|---|---|---|---|
| Q1 | Confirm: one CapHive entity per GP (all that GP's funds inside it), with MAG staff as Fund Advisors. Which MAG people need which roles (preparer, approver, company admin) in which GPs? Which GP people approve? | Data separation per GP; grants and roles (3.1, 3.3); G28 / G29 priority | Phase 0 |
| Q1a | Will each GP give MAG `company_admin` on its entity, or keep admin in-house and ask MAG to request changes? | Who sets up templates, custom fields and workflows per GP | Phase 0 |
| Q2 | Will you accept DocuSign or Zoho Sign instead of SignNow for sub docs and GP consents? | Decides whether G8 is P1 | Phase 1 |
| Q3 | How are prepaid capital and payables created today (early wires, overpayments, side letters)? How many LPs per call are affected? | Sizes G3; confirms the "prepaid applied as payment" pattern | Phase 3 |
| Q4 | Which funds use recycled proceeds or netting, and how often? | G4 / G5 priority | Phase 3 |
| Q5 | Which of the ARK CSV `*_custom` columns appear on the notice (e.g. `commitment_custom`)? | Template fields | Phase 3 |
| Q6 | Do LPs see IRR / TVPI on statements today ("if enabled")? Fund-level, folio-level or both? | The "Show fund ratios to LPs" setting | Phase 4 |
| Q7 | Will allocations keep coming from your workbook (Level A), or do you want CapHive to compute them (Level B)? | Formula build effort; G13 / G14 | Phase 4 |
| Q8 | Do you want quarterly FS assembled in CapHive, or keep Xero + Word and publish the PDF through CapHive? | G15 | Phase 4 |
| Q9 | Which bank(s) hold the fund accounts, and can you share a sample statement? | Reconciliation agent fit (G20) | Phase 3 |
| Q10 | Who are the GP approvers per fund, and do they need to sign in CapHive or approve by email link? | Workflow actors must be users of the entity | Phase 3 |
| Q11 | Should notices go to every contact of an LP, or only those with the "Capital Calls" role? | Notification Topics setup | Phase 3 |
| Q12 | When can ARK be retired per fund, and what history must stay downloadable from ARK? | Cut-over plan | Phase 6 |
| Q13 | Does MAG's team work in Slack or Microsoft Teams? Would an IR channel per fund with "call approved / payment received" posts help? | Slack is built on the branch; Teams is not (7.2) | Phase 3 |
| Q14 | Do any GP clients run fundraising in Salesforce (or HubSpot / Dynamics)? Do their portfolio companies keep books in Xero? | Decides whether the Salesforce and portfolio-company Xero connectors are in scope | Phase 4 |
| Q15 | Does MAG use Zapier, Make or its own scripts that could consume a CapHive webhook? | Priority of G26 | Phase 4 |

---

## Appendix A: SOP traceability matrix

Key: **✓** = native in CapHive · **~** = workaround / configuration · **✗** = gap (G#) ·
**X** = stays in Xero / Bill.com / bank by design.

| SOP sheet | Line / task | CapHive | Status |
|---|---|---|---|
| High Level | Fund closing: subscription platform → investor data | Stakeholder + KYC + Commitment; DocuSign sub docs | ✓ / ~ (G8) |
| High Level | Fund closing: Xero investor names | `xero_contact_name` custom field | ~ |
| High Level | Cap call invoices in Bill.com | — | ✗ G9 |
| High Level | Distribution: carry calculations | Expense adjustment from an Excel figure | ~ / ✗ G13 |
| High Level | Distribution: bank wires / ACH / checks | — | X / ✗ G10 |
| Summary | Portfolio: equity shares, price, series, FX | Instrument + Investment + custom fields + Exchange Rates | ✓ / ~ |
| Summary | SAFE cap / discount; note rate / maturity | Custom fields | ~ G17 |
| Summary | Write-up/down → unrealised gain | Valuations | ✓ |
| Summary | Accrued interest workbook | Portfolio Income (manual) | ✗ G17 |
| Summary | IRR workbook | Fund Ratios | ✓ |
| Summary | JE in 200 / 800 accounts, class tracking | Xero | X |
| Cap Call | 1. Confirm with GP; prepaids; netting; recycled proceeds | Call custom fields | ~ G3 G4 G5 |
| Cap Call | 1. Update cumulative schedule (tabs, vlookup, %) | New Call wizard + Allocation preview | ✓ |
| Cap Call | 2. Folders; copy last call's docs | Auto folders; Call Template set up once | ✓ |
| Cap Call | 3. IR review of the 3 docs | Workflow step / sandbox preview | ✓ |
| Cap Call | 4–5. Update cover email and notice | Templates with placeholders | ✓ |
| Cap Call | 6. CSV: exclude fully prepaid, commitment_custom, sort | Remittances; Excluded investors; Mark Notification Sent | ✓ / ~ G3 |
| Cap Call | 7. Bill.com invoices | — | ✗ G9 |
| Cap Call | 8. Manager detail review | Workflow step + validation rules + Allocation tab | ✓ |
| Cap Call | 9. GP approval | CFO sign-off step | ✓ |
| Cap Call | 10–11. ARK upload, reviewer pick, View Email / Recipients | Generate → approve notices → Call Notice Check → Preview | ✓ / ~ G7 |
| Cap Call | 12. Final check | Maker-checker Approve | ✓ |
| Cap Call | 13. Publish and send; cc'd recipients | Send Notification; CC rules | ✓ |
| Cap Call | 14. Import call list into Xero as invoices | Excel export → CSV | ~ G11 |
| Cap Call | 15. Reconcile receipts; track outstanding | Payments; status; Remittances tab | ✓ |
| Cap Call | 15–17. IR team tracking who has paid; notes on discrepancies | Slack "payment received in full · n of m paid" posts; Save to CapHive notes **(branch)** | ✓ (branch) / ~ G23 |
| Cap Call | 16. Reminder schedule (due, +5, +10 bd; Fridays ×6) | Tasks + manual buttons | ~ G1 G2 |
| Cap Call | 17. Cash receipts, no-notify, Friday push, under/overpayment | Payments; Verify on Fridays; Overpaid / arrears | ✓ / ~ |
| FS Workflows | Portfolio reconciliation to Xero portfolio report | Portfolio aggregate view vs Xero | ~ |
| FS Workflows | QE FX with WSJ rate | Manual exchange rate | ✓ |
| FS Workflows | Realised schedule with tax notes | Sell transactions + custom fields | ~ |
| FS Workflows | K-1 flow-through | — | ✗ G18 |
| FS Workflows | Mgmt fee catch-up / true-up | — | ✗ G14 |
| FS Workflows | Prepaid capital reclass JE | Xero | X (and G3) |
| FS Workflows | Prepaid expense amortisation | Xero | X |
| FS Workflows | Draft FS: BS, SOI, Ops, Cash flow, partners' capital, footnotes | Xero + Word (Level A) or Financial Statements module (Level B) | ~ G15 |
| FS Workflows | GP/LP allocations, carry, special allocations | Account Entries import (Level A) | ~ G13 G14 |
| FS Workflows | ARK quarterly allocations upload; download to confirm | Account Entries import; Period Report | ✓ |
| FS Workflows | Upload report, tag to fund and quarter; turn on quarter | FundDocs import into a quarter folder; approve statements | ✓ |
| FS Workflows | Export contacts by role, de-dupe, bcc | Ad hoc fund notification (individual emails, CC de-duped) | ✓ / ~ G16 |
| FS Workflows | IRR and performance metrics on cap account statements | Ratios in the statement template; Show fund ratios to LPs | ✓ |
| Quarterly FS | Tasks 1–16 with phase, role, person | Recurring tasks + Tags + workflow on the quarter folder | ~ G19 |
| Quarterly FS | Task 13: GP consent via SignNow | Workflow Acknowledge step; DocuSign | ~ G8 |
| Quarterly FS | Task 16: save finals for audit | Quarter folder; audit trail export | ✓ / ~ G24 |
| Monthly Bank | Tasks 1–5 per entity and account | Monthly recurring tasks + attachments | ~ |
| Monthly Bank | Xero / Bill.com sync, reconciliation, publish rec | Xero / Bill.com | X |
| Monthly Bank | Review against bank login | Reviewer task | ~ |
