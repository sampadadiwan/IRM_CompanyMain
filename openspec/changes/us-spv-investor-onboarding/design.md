# US SPV investor onboarding — Design

> **Changed (user, 29 Dec 2026): US tax IDs are not encrypted in this release.** `tax_id` is only another name for the `PAN` column on the US site, stored as plain text, as typed. There is no new column and no move task. Where this file says otherwise, this note wins. To be revisited later.

> **Changed (user, 30 Dec 2026): no masking, ever.** Tax IDs and the SPV's EIN are shown in full on every screen. Where this file says masked or last 4, this note wins.

> **Changed (user, 30 Dec 2026): the firm's SPV switch (`enable_spv`) decides, not the site.** Declarations, W-9 / W-8 forms, statements, the members tab, the nightly notices and the holds on signing, calls and payments work on every site for a US-market SPV of a firm with the switch on (`SpvEligibility.enabled_for?`). Off the US site the KYC keeps its PAN field; a tax form's number is saved there, and a nine-digit US number is never sent to the Indian PAN check. A new SPV template starts with the site's market (US on the US site, None elsewhere). Where this file says "US site" for any of these, this note wins.

> **Audience:** Engineering.
> **Companion documents:** [Proposal](proposal.md) · [Specs](specs/) · [Business rules](business-rules.md) · [LLD](lld.md) · [QA checklist](qa-checklist.md) · [Tasks](tasks.md)
> **Screens:** S7 and S8 of [the SPV mocks](../../../docs/gtm/us_spv_mocks/index.html).

## Changes to existing models and code — approved 29 Dec 2026

Approved by the user with one change: the US tax ID gets its **own encrypted column, `investor_kycs.tax_id`**, instead of reusing `PAN` ([D6](#d6-a-separate-encrypted-tax_id), [D9](#d9-moving-the-existing-ssns)). India and Japan show no trace of it.

| # | Existing thing | Change | Why | Effect on Indian funds / KYCs |
|---|---|---|---|---|
| M1 | `investor_kycs` table | add `country_code`, `us_state_code`, `tax_id` (nullable) | Gate reasons, state notices, US tax ID | Columns stay blank; outside the US site the model ignores `tax_id` altogether |
| M2 | `InvestorKyc` | two inclusion validations, run only when the value changes; `has_many` declarations and tax forms (`restrict_with_error`) | Structured values; evidence is not deleted with a KYC | None: no values, no rows |
| M3 | US site: `PAN` is replaced by `tax_id` on KYC forms, page, Excel, import, onboarding wizard, completeness, duplicate checks and document fields. The AI document reader skips it on the US site, because it keeps what it reads as plain text; the tax form fills `tax_id` only when blank | One encrypted home for the SSN / EIN | None: every branch asks `InvestorKyc.us_tax_id?` |
| M4 | `InvestorKycPolicy#permitted_attributes`, KYC form and show views | country, state, eligibility card (US site) | S7 | Not rendered |
| M5 | `DocumentPolicy#send_for_esign?`, `resend_for_esign?`, `force_send_for_esign?` | also ask the gate | Hide and refuse | True for every non-US-SPV document |
| M6 | `EsignJob#process_document` | ask the gate before calling the provider | Bulk and job paths skip the policy | Same as M5 |
| M7 | `AmlApiResponseService#get_request_body` | entity type from `AmlEntityType`, not the literal `individual` | G2 | Identical payload |
| M8 | Fund page tabs (`funds/_owner_fund_details`) | "Members eligibility" tab for US SPVs | S8 | Tab hidden |
| M9 | `ImportInvestorKyc`, `ImportKycDocs`, onboarding import | US site: `SSN / EIN / Tax ID` header (the old `Pan/Tax Id` header still works and fills `tax_id`); optional `Residence Country`, `Residence State` (not `Country` / `State`, which firms may already use as custom fields) | Members often arrive by import | Headers unchanged |
| M11 | `spv_templates`, `spv_settings`, `SpvFactory` | declaration wording, checkboxes, validity, reuse; copied to each new SPV ([card ⑧](#-declaration-settings)) | Each firm's lawyers need exact words | None: unused off the US site |
| M10 | `config/schedule.rb`, locales, user guide | nightly job, wording | Expiry | Job selects only US SPVs |

**No go-live dependency on `encrypt-investor-pii-at-rest`.** Existing US SSNs in `PAN` are moved, encrypted, by a rake task; see [D9](#d9-moving-the-existing-ssns).

Not changed: the `PAN` column and its rules outside the US site, `CapitalCommitment`, `Document`, `Investor`, `AccountEntry`, any mailer.

## Contents

- [1. The idea](#1-the-idea)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
- [3. One card per box](#3-one-card-per-box)
- [4. Reference](#4-reference)

## 1. The idea

### What this adds

- Typed records for eligibility and tax forms beside the KYC, and one gate that reads them.
- Follows the existing pattern of a computed check asked by a Pundit policy and re-asked by the job (as `KycVerificationGate` answers for screen and server).

### The idea in one picture

```mermaid
flowchart LR
    A["① Investor facts<br/>country, state"] -->|"about"| B["② Declaration<br/>and tax form"]
    B -->|"answers"| C["③ Eligibility<br/>check"]
    D["④ Screening"] -->|"match result"| C
    C -->|"allow / refuse"| E["⑤ Sending for<br/>signature"]
    C -->|"status"| F["⑥ Member list<br/>and limits"]
    F -->|"alerts"| G["⑦ Nightly<br/>check"]
    H["⑧ Declaration<br/>settings"] -->|"words, rules"| B
    H -->|"what counts"| C
```

### Key concepts

```mermaid
flowchart LR
    KYC --> Decl["Declaration"]
    KYC --> Tax["Tax form"]
    KYC --> Res["Residency"]
    Decl --> Status["Member status"]
    AML["Screening"] --> Status
    Status --> Gate
    Decl --> Limits
```

| Concept | What it is | Example | Stored in |
|---|---|---|---|
| US SPV | Fund with `vehicle_type="spv"` and `market="us"` | Northstar SPV I | `funds` (sibling change) |
| Exemption and cap | 3(c)(1) or 3(c)(7), and the investor cap | 3(c)(1), 100 | `spv_settings.ic_exemption`, `max_investors` (sibling change) |
| Member | A commitment in a US SPV, with its KYC | Maya, $50,000 | `capital_commitments` |
| Residency | ISO country and US state of the investing entity | US, NY | `investor_kycs` |
| Declaration | One submission of eligibility answers and evidence | Income basis, accepted | `investor_eligibility_declarations` |
| Accredited / QP basis | The category the investor claims | `income`, `net_worth` | same |
| Tax form | One W-9 or W-8; holds no tax ID | W-9, signed 1 Mar | `investor_tax_forms` |
| Tax ID (TIN) | SSN / EIN / ITIN / foreign ID | ••••• 6789 | `investor_kycs.tax_id` only, encrypted |
| Member status | Eligible, Needs review, Blocked (computed) | Blocked | not stored |
| Gate | Status is Eligible | open / closed | not stored |
| Look-through count | People one member counts as | 5 | declaration |
| Affiliate | Manager-side money left out of the ERISA total | GP commitment | declaration |
| ERISA share | Benefit-plan money / non-affiliate money | 20% | computed |
| Declaration settings | One SPV's statement, words, checkboxes, validity and reuse | "I earn over $200,000 a year" | `spv_templates`, `spv_settings` |
| Meaning | CapHive's fixed value behind a choice; only it decides | `income` may pass, `none` blocks | inside the settings |
| Wording fingerprint | SHA-256 of exactly what one investor reads. Equal means identical | — | `investor_eligibility_declarations.wording_digest` |
| Statement to tick | An acknowledgement checkbox, answered once per SPV and KYC | "I have read the offering documents" | `spv_acknowledgements` |

#### Declaration and member status
- **What:** an append-only submission; the fund's decision is written on it once.
- **Which one counts:** the latest *reviewed* declaration given on this SPV's wording ([card ⑧](#-declaration-settings)). A pending one does not remove an earlier acceptance, **unless** it discloses a disqualifying event.
- **Does not cover:** verifying the evidence with a third party.

```mermaid
stateDiagram-v2
    [*] --> pending_review: submit
    pending_review --> accepted: approver<br/>accepts
    pending_review --> rejected: approver<br/>rejects
    accepted --> [*]: newer one<br/>reviewed
```

"Expired" is derived (`valid_until < today`), never stored.

| Status | Gate | Reasons | Who acts |
|---|---|---|---|
| Eligible | open | none (warnings allowed: no tax form, W-8 expired, AML not run, money borrowed, no state) | nobody / optional |
| Needs review | closed | declaration pending with nothing accepted, or disclosing an event; AML potential match; company screening unconfirmed | fund |
| Blocked | closed | no KYC, no declaration, rejected, expired, not accredited, QP missing, disqualifying event | investor |

#### Basis values

| Kind | Values |
|---|---|
| Accredited (person) | `income`, `joint_income`, `net_worth`, `professional_licence`, `none` |
| Accredited (entity) | `entity_assets`, `all_owners_accredited`, `regulated_institution`, `none` |
| QP | `individual_investments`, `family_company`, `entity_investments`, `none` |

- Labels carry the dollar thresholds in locale text; **counsel must confirm wording and values**. No income or net-worth figures are collected.

### Walkthrough: one example, start to finish

Northstar SPV I, 3(c)(1). Legend: ✓ done · ● we are here, not done · ○ not started · ↺ redone.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 1 Mar 2027 | Maya gives NY, income basis, evidence | residency (①), declaration (②) | ✓ Declare<br/>**● Add tax form**<br/>○ Accept<br/>○ Send documents |
| 2 | 1 Mar | She adds a W-9 | form row saved; SSN already on the KYC (②) | ✓ Declare<br/>✓ Add tax form<br/>**● Accept**<br/>○ Send documents |
| 3 | 2 Mar | Priya accepts | valid to 2 Mar 2028; check (③) says Eligible | ✓ Declare<br/>✓ Add tax form<br/>✓ Accept<br/>**● Send documents** |
| 4 | 2 Mar | Priya sends documents | gate (⑤) asked by policy and job | ✓ Declare<br/>✓ Add tax form<br/>✓ Accept<br/>✓ Send documents |
| 5 | 5 Mar | Romero's documents: no button (stall) | check (③): expired | ✓ Declare<br/>✓ Add tax form<br/>**↺ Accept**<br/>○ Send documents |
| 6 | 6 Mar | Romero submits again; Priya rejects (unreadable file) | latest reviewed = rejected | **● Declare**<br/>✓ Add tax form<br/>○ Accept<br/>○ Send documents |

```
Cannot send for e-signature: J. Romero — eligibility evidence expired on 02 Feb 2027.
```

**What to notice:** nothing flips a flag; each screen recomputes. A repeat investor skips rows 1–3.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Typed tables, not custom fields | Rules can read them | [②](#-declaration-and-tax-form) |
| Computed status | No stored flag to go stale | [③](#-eligibility-check) |
| Gate at the job too | Every send path ends in `EsignJob` | [⑤](#-sending-for-signature) |
| Warn on limits, block on eligibility | Limits need judgement | [⑥](#-member-list-and-limits) |

**FAQ**

| Question | Answer |
|---|---|
| Why per KYC, not per investor? | A person investing directly and through an LLC has different answers. |
| Why not the `US_QUALIFICATION` form-type plan in `us_gtm`? | `json_fields` cannot be trusted by a gate and is editable with the KYC. |

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    A["① investor_kycs<br/><i>residency columns</i>"] -->|"belongs_to"| B["② EligibilityDeclaration<br/>InvestorTaxForm<br/><i>evidence</i>"]
    B -->|"latest rows"| C["③ SpvEligibility<br/><i>status + reasons</i>"]
    D["④ AmlEntityType<br/>AmlReport<br/><i>company vs person</i>"] -->|"aml_status,<br/>request_data"| C
    C -->|"eligible?"| E["⑤ DocumentPolicy<br/>EsignJob<br/><i>gate</i>"]
    C -->|"results"| F["⑥ SpvMembersController<br/>SpvLimits<br/><i>list, limits</i>"]
    F -->|"levels"| G["⑦ SpvComplianceNightlyJob<br/><i>alerts once</i>"]
    H["⑧ DeclarationWording<br/>SpvDeclarationRule<br/>SpvAcknowledgement"] -->|"shown_to"| B
    H -->|"covers?"| C
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    class B,C,F,G,H new
    class A,D,E mod
    click B "#-declaration-and-tax-form"
    click C "#-eligibility-check"
    click E "#-sending-for-signature"
    click F "#-member-list-and-limits"
```

### What each box does

| # | Box | Real parts | What it does | When | Decides | Details |
|---|---|---|---|---|---|---|
| ① | Residency | `investor_kycs.country_code`, `us_state_code` | Holds where the entity resides | KYC save, declaration, import | Valid codes | [card](#-residency) |
| ② | Declaration and tax form | two models, policies, controllers | Capture and review | Investor / staff action | Who may accept | [card](#-declaration-and-tax-form) |
| ③ | Eligibility check | `SpvEligibility` | Status and reasons | Each read | Open or closed | [card](#-eligibility-check) |
| ④ | Screening | `AmlEntityType` | Chooses entity type | AML run | Person or company | [card](#-screening) |
| ⑤ | Gate | `DocumentPolicy`, `EsignJob` | Refuses envelopes | Send / resend | Send or not | [card](#-sending-for-signature) |
| ⑥ | Members and limits | `SpvMembersController`, `SpvLimits` | List, counts, warnings | Page view | Warning level | [card](#-member-list-and-limits) |
| ⑦ | Nightly check | `SpvComplianceNightlyJob` | Expiry and limit alerts | Daily | Alert once | [card](#-nightly-check) |
| ⑧ | Declaration settings | `DeclarationWording`, `SpvDeclarationRules`, `SpvDeclarationRule`, `SpvAcknowledgement`, `KycSpvs` | The firm's words, and which declaration counts where | Settings save; every check | Identical or not | [card](#-declaration-settings) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Maya
    actor P as Priya
    participant D as Declaration
    participant C as SpvEligibility
    participant J as EsignJob
    participant E as eSign provider
    M->>D: submit answers, evidence
    P->>D: accept (valid_until)
    P->>J: send for eSignature (policy asks C)
    J->>C: eligible?
    C-->>J: yes
    J->>E: create envelope
```

### Lifecycles

- Declaration: see [Key concepts](#declaration-and-member-status). Stored: `status`; derived: expired.
- Tax form: no status column; "expired" derived from `expires_on`; a newer row replaces an older one.

### What users see

| At a glance | Before | After |
|---|---|---|
| KYC page (US) | Tax ID field | Country, state, Eligibility and tax card |
| Fund page (US SPV) | — | Members eligibility tab |
| Document page | Send button | Button absent with reason when closed |

```
Members eligibility                                   [Status: All v]
① [Eligible 15] [Need review 2] [Blocked 1]
② Investors counted 18 of 100     Retirement-plan money 4.0% of 25%
③ Member | Qualifies by | State | Tax form | AML | Status | What to do | Actions
```

| Step | The user… | They see |
|---|---|---|
| ① | opens the tab | counts that add to the number of commitments |
| ② | reads limits | how the figure is made, on an ⓘ tooltip |
| ③ | clicks Review | the KYC page's card with Accept / Reject |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter | Actions | Help | Width |
|---|---|---|---|---|---|---|---|---|---|---|
| Members eligibility | index in tab | `capital_commitments/_index` | fund | lazy pill, as `_owner_fund_details` | frame; filter reloads frame | 3 status counts = rows | status select | row Actions: Review, Open KYC, Send reminder | title ⓘ, column tooltips, empty state "No commitments yet" | fluid mw-100 |
| Eligibility and tax card | card on show | `capital_commitments/_show` card | KYC | existing | accept/reject replace card by `dom_id` | none | none | Complete, Add tax form, Accept, Reject | ⓘ on each basis | full |
| Declaration settings | form | `spv_templates/_form` FormCard, `workflow_templates/_form` add / remove rows | SPVs › SPV or Templates | none | full submit | none | none | Save (popup for an SPV) | effect beside each choice, ⓘ, lawyer notice | FormCard col-md-10 |
| Statements to tick, declaration wording | form / read | `eligibility_declarations/new` FormCard | KYC › Statements | none | full submit | none | none | Save, Back | note under the title | FormCard |
| Declaration form, tax form | form | `capital_calls/_form` FormCard | KYC › New | none | full submit | none | none | Save | field help, tooltips | FormCard |

- Status badges `badge bg-{success,info,danger}-subtle` with a `ti` icon. No new CSS.
- Differences from the mocks: S7 shows a four-step "Join" wizard; only its step 2 is built, as two forms on the KYC page. S8's SPV header and other tabs belong to the vehicle change. **Confirm, or ask for new HTML mocks.**

### Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | Two new tables | Typed, reviewable, append-only |
| D2 | Status computed | Never stale |
| D3 | Gate the envelope | Countersignature itself happens at the provider |
| D4 | No override button | An override is how ineligible investors get in |
| D5 | Missing tax form warns | Affects tax, not the offering exemption |
| D6 | A separate encrypted `tax_id` | An SSN is not a PAN; protected from day one |
| D7 | US site switch for KYC fields; fund switch for gate | KYC has no fund |
| D8 | Company screening value is configuration | IDfy's value is unknown |
| D9 | Existing SSNs are moved by a rake task | No plain-text SSN left behind |
| D10 | The firm writes the words, CapHive fixes the meanings | Exact wording without a rule nobody can check |
| D11 | Wording is compared by fingerprint, for every SPV | "Identical" is a yes or no, not a judgement |
| D12 | Checkboxes are their own rows | They are about one SPV; the declaration may be reused |

#### D1. Two new tables
- **Problem:** "I am accredited" as a custom field neither blocks nor expires.
- **Decision:** `investor_eligibility_declarations`, `investor_tax_forms`, pack `app/packs/core/investor_eligibility`.
- **Why:** append-only history; no change to KYC callbacks.
- **Not chosen:** custom fields on the KYC form types (`us_tax_forms.md` plan): no expiry or history a gate can rely on.
- **Where:** boxes ②.

#### D2. Status computed
- **Problem:** a stored `eligible` flag is wrong the day evidence lapses.
- **Decision:** `SpvEligibility.for(commitments)` returns status, reasons, warnings.
- **Why:** one rule for screen, policy, job; bulk-loads so lists stay cheap.
- **Not chosen:** column on KYC kept by jobs and callbacks.
- **Where:** ③.

#### D3. Gate the envelope
- **Problem:** investor and fund signatories are in one envelope; the provider collects the GP signature without asking CapHive.
- **Decision:** refuse to create, resend or force-send an envelope for any e-sign document owned by a commitment of a US SPV.
- **Why:** the only point CapHive controls.
- **Not chosen:** blocking only the fund signer (needs two envelopes and new templates).
- **Where:** ⑤. Consequence: the investor cannot sign first either.

#### D4. No override button
- **Problem:** exceptions happen (a counsel opinion).
- **Decision:** the approver records and accepts a new declaration with the opinion as evidence.
- **Why:** the exception then has a basis, evidence, name and date.
- **Not chosen:** "Send anyway".
- **Where:** ②.

#### D5. Missing tax form warns
- **Problem:** Wei signed on time, W-8 arrives a week later.
- **Decision:** a warning on the list and document page.
- **Why:** matches S8 (W-8 missing is not "Blocked").
- **Not chosen:** blocking.
- **Where:** ③.

#### D6. A separate encrypted tax_id
- **Superseded (user, 29 Dec 2026):** not released. On the US site `tax_id` is an alias of `PAN`, in plain text as today, to be revisited. No new column and nothing to move.
- **Problem:** US KYCs hold SSNs in `investor_kycs.PAN`, in plain text and under an Indian name.
- **Decision (user, 29 Dec 2026):** a new column `investor_kycs.tax_id`, encrypted by Active Record with `deterministic: true`, stored without spaces and dashes. `investor_tax_forms` stores no TIN: it reads the KYC's.
- **Why deterministic:** the import and the duplicate check look a tax ID up exactly; equality works on ciphertext, "contains" does not and is not offered.
- **How India and Japan see nothing:** outside `CURRENT_SITE=US` the model lists `tax_id` in `ignored_columns`, so forms, grids, JSON, exports, reports, document fields and AI tools that list columns never learn of it. One question, `InvestorKyc.us_tax_id?`, drives every US branch.
- **Not chosen:** reusing `PAN` (plain text, relabelled); a `tin` column on the tax form (two copies).
- **Where:** ①②. The KYC form, page and Excel show it in full to those who see `PAN` there today; new screens and JSON show the last 4.

#### D7. Two switches
- **Problem:** a KYC is not tied to one fund.
- **Decision:** KYC fields follow `CURRENT_SITE=US` (the `aba_routing_enabled?` pattern); gate, tab and alerts follow `Fund#vehicle_type` + `market`.
- **Why:** India behaves exactly as before.
- **Not chosen:** a new entity flag.
- **Where:** ①, ⑤.

#### D8. Company screening value is configuration
- **Problem:** `aml_api_response_service.rb` sends `entity_type: "individual"` for everyone; the right value for a company is not known from the code.
- **Decision:** `AmlEntityType` returns the credential `IDFY_AML_COMPANY_ENTITY_TYPE` for a non-individual KYC that is a member of a US SPV; unset → `individual` (today), and ③ reports "company screening unconfirmed". What was sent is read from the report's stored `request_data`, so no new column.
- **Why:** no invented value; no silent pass.
- **Not chosen:** guessing `organisation` / `company`.
- **Where:** ④, ③.

#### D9. Moving the existing SSNs
- **Superseded (user, 29 Dec 2026):** not released. On the US site `tax_id` is an alias of `PAN`, in plain text as today, to be revisited. No new column and nothing to move.
- **Problem:** US SSNs already sit in `PAN` in plain text.
- **Decision:** `bin/rails us_tax_ids:move`, US site only, dry run by default, `EXECUTE=1` to write. Per KYC: copy `PAN` to `tax_id`, blank `PAN`, and blank `PAN` in that KYC's audit rows. Safe to run again.
- **Conflicts:** a KYC whose `tax_id` already differs is listed by id and left alone.
- **PAN-shaped values** (ABCDE1234F) are left alone and listed: they are Indian PANs.
- **Also moved:** a notification whose PDF password is `investor_kyc.PAN` now reads `investor_kyc.tax_id`. Templates using the `PAN` field print the tax ID on the US site.
- **Not chosen:** a data migration (not reviewable before it runs).
- **Where:** `lib/tasks/us_tax_ids.rake`, `UsTaxIdMove`.

#### D10. Words are the firm's, meanings are CapHive's
- **Problem:** lawyers need exact wording, but free text cannot decide who may sign.
- **Decision:** every choice carries one of CapHive's meanings; the gate reads only the meaning. "None of these" is always offered.
- **Why:** no wording can open the gate by accident, and nobody is pushed into a false answer.
- **Not chosen:** a rule builder per firm (nobody could review it); locale overrides per firm (not kept with the answer).
- **Where:** ⑧, ②.

#### D11. Compared by fingerprint
- **Problem:** when does a declaration given for one SPV count for another?
- **Decision:** when the words the investor read are identical to what this SPV would show them now, the SPV takes earlier declarations, and its months have not run out.
- **Same rule after an edit:** changing an SPV's words asks its own members again too. Putting the old words back makes the old answers count again.
- **Why:** the investor never agreed to the new words.
- **Not chosen:** ignoring small edits (who decides what is small?); letting an SPV's own members keep old answers silently.
- **Where:** `SpvDeclarationRule#covers?`.

#### D12. Checkboxes are their own rows
- **Problem:** "I have read the offering documents" is about one SPV.
- **Decision:** `spv_acknowledgements`, one row per checkbox, SPV and KYC, with the text, who and when. Only the investor's side can answer.
- **Why:** the declaration stays reusable; the fund cannot lift its own hold.
- **Not chosen:** a list inside the declaration.
- **Where:** ⑧.

**What reads the tax ID on the US site**

| Use | India / Japan | US |
|---|---|---|
| KYC form, page, Excel, fund Excel, approval KYC list | `PAN` | `tax_id` |
| KYC import, KYC document import, onboarding wizard and import | match on `PAN` | imports: as India; wizard: with or without dashes |
| Required details, KYC agent completeness | `PAN` required | `tax_id` required |
| Search box, filters, reports | `PAN` | not offered (encrypted); agent list search matches a full tax ID exactly |
| AML, PAN verification, CKYC / KRA | `PAN` | never sent |
| AI document reader, Document Checks | read `PAN` | read the tax ID, as before (kept in `PAN`; decided 30 Dec 2026) |
| Document fields | `investor_kyc.PAN` | `investor_kyc.tax_id`, `investor_kyc.masked_tax_id` |

**FAQ**

| Question | Answer |
|---|---|
| Can a manager sign a blocked member on paper? | Yes; CapHive cannot stop that. The list still shows Blocked. |
| Does the gate need eSign to be enabled? | It only acts on e-signature sends. |

## 3. One card per box

### ① Residency

Country and state of the investing entity. **Owns:** two KYC columns, code lists. **Reads:** KYC form, declaration form, import. **Produces:** contract for `us-spv-filings`.

| Contract for `us-spv-filings` | |
|---|---|
| Read path | `fund.capital_commitments` → `investor_kyc.country_code`, `us_state_code` |
| Value | ISO 3166-1 alpha-2; USPS state code; both nil when unknown |
| Unknown | filings must list the member as "state missing", never skip |
| Reader | `SpvSales#location(commitment)` in the filings design is the only reader |
| History | current value only; filings keeps its own copy per sale |
| Non-accredited count | always 0: the gate requires accredited (Q3) |

- The declaration form writes these two columns when blank, even on a verified KYC (audited). Changing a filled value goes through the existing KYC edit / request-updates path.

**Worked examples:** [H1, H2, E1, E2, X1](business-rules.md#1-residency-and-declaration--phase-1)

**FAQ**

| Question | Answer |
|---|---|
| Why not parse `address`? | Free text; a wrong state means a missed notice. |

### ② Declaration and tax form

**Owns:** two tables, evidence and signed-form documents. **Reads:** KYC. **Produces:** latest rows.

| Component | Responsibility |
|---|---|
| `EligibilityDeclarationsController` | new, create, accept, reject |
| `InvestorTaxFormsController` | new, create |
| `InvestorEligibilityDeclaration#review!` | one-way, row-locked status change |
| `InvestorTaxForm` | sets `expires_on`; checks the KYC's TIN for a W-9 |

| Role | Submit | Accept / reject | See |
|---|---|---|---|
| Investor with access to the KYC | own | no | own |
| Investor advisor | as KYC edit rules | no | as KYC show |
| Fund staff with KYC access | with KYC update | no | yes |
| KYC approver | yes | yes | yes |
| Other firm | no | no | no |

- Documents belong to the declaration / tax form, not to the KYC, so the KYC document extractor and doc checks never read them.
- The tax form page shows the KYC's tax ID masked, with an input only when it is blank.
- Company members: beneficial owners are screened with the existing `additional_aml_report_attributes` custom field (screened as people).

**Worked examples:** [H3–H8, E3–E7, X2–X5](business-rules.md)

**FAQ**

| Question | Answer |
|---|---|
| Who accepts a staff-recorded one? | Any KYC approver, including the recorder; both names are kept. |

### ③ Eligibility check

**Owns:** the rules. **Reads:** commitments, KYC, latest declaration and tax form, latest AML report, `fund.spv_setting.ic_exemption`. **Produces:** `status`, `reasons`, `warnings`.

```mermaid
flowchart TD
    A{"KYC and<br/>declaration?"} -->|no| B["Blocked"]
    A -->|yes| C{"Latest reviewed<br/>accepted, in date?"}
    C -->|"no, pending<br/>only"| R["Needs review"]
    C -->|no| B
    C -->|yes| D{"Accredited,<br/>QP, no event?"}
    D -->|no| B
    D -->|yes| E{"Pending event,<br/>AML open?"}
    E -->|yes| R
    E -->|no| F["Eligible"]
```

- A US SPV is `fund.us_spv?`, and the check applies on every site where the firm's SPV switch is on (`SpvEligibility.applies_to?`). With the switch off nobody is held back, as the screens that open the gate are off too. A missing `ic_exemption` is treated as `3c1`, with a warning on the tab.

**Worked examples:** [E8, E10, E12–E15](business-rules.md#3-screening-and-gate--phase-3)

**FAQ**

| Question | Answer |
|---|---|
| Does 506(b) allow 35 non-accredited? | Yes in law; this gate requires accredited for all (open question Q3). |

### ④ Screening

**Owns:** entity type choice. **Reads:** KYC type, membership, credential. **Produces:** request payload.

| Screened | Sent |
|---|---|
| Individual KYC | `individual` |
| Named owner (`custom_name`) | `individual` |
| Company KYC, US SPV member, value set | the configured value |
| Company KYC, value unset or not a US SPV member | `individual` (as today) |

- Recording a company result uses the existing `override_aml_status!` (reason required); `aml_manual_override` clears reasons "unconfirmed" and "potential match" when the status is `no_match`.
- AML off for the firm: warning "Not screened", gate open.

**Worked examples:** [H10, H11, E8, E9](business-rules.md#3-screening-and-gate--phase-3)

**FAQ**

| Question | Answer |
|---|---|
| Why not fix Indian company KYCs too? | "Behave exactly as before" (Q2). |

### ⑤ Sending for signature

**Owns:** nothing. **Reads:** ③. **Produces:** allow / refuse.

| Path | Where refused |
|---|---|
| Send / resend / force-send button | `DocumentPolicy` (button absent) |
| Direct request | same policy |
| Folder send, bulk action, `ResendDocumentForEsign` | `EsignJob#process_document`, alert names the member |

- The gate applies when `document.owner` is a `CapitalCommitment` whose fund is a US SPV; other owners return early with no query beyond the owner's fund.
- A KYC or fund-level e-sign document (NDA, consent) is not gated.

**Worked examples:** [H9, E11, E16, X6–X8](business-rules.md#3-screening-and-gate--phase-3)

**FAQ**

| Question | Answer |
|---|---|
| Envelope already out when evidence lapses? | Left alone; the list shows Blocked. |
| Manually uploaded "Signed" document? | Not gated. |

### ⑥ Member list and limits

**Owns:** `SpvLimits`. **Reads:** ③, commitments. **Produces:** list, counts, levels.

| Limit | Sum | Warn | Over |
|---|---|---|---|
| Beneficial owners, 3(c)(1) only; limit `spv_settings.max_investors` (blank = 100) | per distinct investor, its latest `look_through_count` (default 1), skipping `excluded_from_headcount` | ≥ 90% | > limit |
| ERISA | benefit-plan committed cents / committed cents of non-affiliates | ≥ 20% | ≥ 25% |

- A venture-fund 250 limit is set by editing the cap; the venture size test is not tracked.
- The vehicle change blocks conversion above the cap counting stakeholders; this tab warns afterwards counting look-through owners.
- ERISA is per fund; an SPV with several unit classes needs a per-class test (open question Q4).

**Worked examples:** [H12–H14, E17–E22](business-rules.md#4-members-and-limits--phase-4)

**FAQ**

| Question | Answer |
|---|---|
| Are blocked members counted? | Yes, every commitment counts: warn early. |

### ⑦ Nightly check

**Owns:** `spv_limit_alerts`, `expiry_alerted_at`. **Reads:** US SPVs only. **Produces:** in-app alerts.

- One job, idempotent: unique `(fund_id, kind, level)` for limits; `expiry_alerted_at` set in the same update that claims the row.

**Worked examples:** [E5, H13](business-rules.md)

**FAQ**

| Question | Answer |
|---|---|
| Why not on commitment save? | No callback added to `CapitalCommitment`; the tab is live anyway. |

### ⑧ Declaration settings

The words an investor reads, and which declaration counts in which SPV. **Owns:** the settings on `spv_templates` and `spv_settings`, `spv_acknowledgements`. **Reads:** declarations. **Produces:** `shown_to`, `covers?`, `expires_on`, the open checkboxes.

```mermaid
flowchart LR
    T["Template<br/>settings"] -->|"copied once"| S["SPV<br/>settings"]
    S -->|"words"| F["Declaration<br/>form"]
    F -->|"words kept"| D["Declaration"]
    S -->|"checkboxes"| A["Statements<br/>page"]
    A --> K["Answers"]
    D --> G["Eligibility<br/>check ③"]
    K --> G
```

| Setting | Values | Default |
|---|---|---|
| Statement | up to 10,000 characters, or none | none |
| Question and help text | up to 1,000 characters each | CapHive's words, marked for lawyer review |
| Choices | words + meaning; hide any but "None of these"; add up to 15 a list | CapHive's lists |
| Statements to tick | up to 20, each required or optional | none |
| Months it lasts | 1–60, from acceptance | 12 |
| Take one already on file | yes / no | yes |

**Does a declaration count here?**

```mermaid
flowchart TD
    A{"Words read =<br/>this SPV's words?"} -->|no| N["New one needed"]
    A -->|yes| B{"Given for this SPV,<br/>or reuse is on?"}
    B -->|no| N
    B -->|yes| C{"Within this SPV's<br/>months?"}
    C -->|no| X["Expired"]
    C -->|yes| D["Counts"]
```

**What each answer does**

| Question | Answer | Effect |
|---|---|---|
| How the investor qualifies | any meaning but `none` | may pass, once accepted |
| | `none` | blocks |
| Qualified purchaser | `none` or not answered | blocks in a 3(c)(7) SPV only |
| Disqualifying event | ticked | blocks; an event told in a newer declaration on another SPV's words counts too |
| Retirement money, borrowed money, owners to count | — | never block |
| Required statement | not ticked | blocks signing and calls |

- **Exactly what was read:** the declaration stores the statement, questions, help and offered choices for that audience (person or company). Changing only the company choices does not ask people again.
- **Changed while open:** the form posts the fingerprint of what it showed. If the SPV's words have changed, nothing is saved and the new words are shown.
- **Before any commitment** there is no SPV to take words from: the standard words are offered only if some SPV of the firm would take them.
- **Nothing stored = CapHive's words, version 1.** Those words are never edited in code; new ones become version 2.
- **On the KYC card** a table lists each SPV: declaration, statements, what to do. It never names the fund's own checks, such as an AML match.

**Worked examples:** [H18–H22, E29–E39, X11–X17](business-rules.md#5-declaration-settings--phase-6)

**FAQ**

| Question | Answer |
|---|---|
| Why does a typo fix ask everyone again? | The popup says how many. Fix typos before members answer, or accept that they answer the corrected words. |
| Can staff tick statements for an investor? | No. They can still record a declaration, which a KYC approver must accept. |
| What if an investor cannot log in? | Make the statement optional, or collect it on paper in the agreement. |
| Does saving tell investors? | No. Send reminder on Members eligibility does. |

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Capture {
        class InvestorEligibilityDeclaration {
            <<model>>
            +review!(decision, user)
            +expired?()
        }
        class InvestorTaxForm {
            <<model>>
            +tin() reads KYC tax_id
            +expired?()
        }
    }
    namespace Rules {
        class SpvEligibility {
            <<query>>
            +for(commitments)
            +allows_esign?(document)
        }
        class SpvDeclarationRule {
            <<query>>
            +covers?(declaration)
            +expires_on(declaration)
        }
        class DeclarationWording {
            <<value>>
            +shown_to(audience)
            +digest_for(audience)
        }
        class SpvAcknowledgement {
            <<model>>
            +answer()
        }
        class SpvLimits {
            <<query>>
            +for(fund)
        }
        class AmlEntityType {
            <<service>>
            +for(aml_report)
        }
    }
    namespace Run {
        class SpvComplianceNightlyJob {
            <<job>>
            +perform()
        }
    }
    SpvEligibility --> InvestorEligibilityDeclaration
    SpvEligibility --> InvestorTaxForm
    SpvEligibility --> SpvDeclarationRule
    SpvEligibility --> SpvAcknowledgement
    SpvDeclarationRule --> DeclarationWording
    SpvLimits --> SpvDeclarationRule
    SpvLimits --> InvestorEligibilityDeclaration
    SpvComplianceNightlyJob --> SpvLimits
```

### Data model and schema changes

```mermaid
erDiagram
    investor_kycs ||--o{ investor_eligibility_declarations : has
    investor_kycs ||--o{ investor_tax_forms : has
    funds ||--o| spv_settings : has
    funds ||--o{ spv_limit_alerts : has
    funds ||--o{ spv_acknowledgements : has
    investor_kycs ||--o{ spv_acknowledgements : has
```

**`investor_kycs`** — filings need residency.

| Column | Changed | Why |
|---|---|---|
| `country_code` | added | Blue Sky, W-8 need |
| `us_state_code` | added | state notice |

**`spv_templates`, `spv_settings`** — owned by `us-spv-vehicle-and-conversion`; three columns added, the same on both.

| Column | Why |
|---|---|
| `declaration_terms` (JSON) | statement, questions, choices with meanings, checkboxes; empty = CapHive's words |
| `declaration_valid_months` | 1–60, from acceptance |
| `declaration_reuse` | take a declaration already on file |

**`investor_eligibility_declarations`** (new) — evidence record.

| Column / index | Why |
|---|---|
| `entity_id` | tenant scope |
| `investor_id`, `investor_kyc_id` | who |
| `accredited_basis`, `qp_basis` | how they qualify |
| `benefit_plan` | ERISA sum |
| `borrowed_to_invest` | warning (mock question) |
| `disqualifying_event` | bad-actor block |
| `look_through_count` | 3(c)(1) count |
| `excluded_from_headcount`, `gp_affiliate` | reviewer-only exclusions |
| `status`, `review_note` | decision |
| `declared_by_id`, `declared_at` | who said it |
| `reviewed_by_id`, `reviewed_at` | who decided |
| `valid_until` | expiry |
| `expiry_alerted_at` | alert once |
| `fund_id` | the SPV it was given for; empty before any commitment |
| `wording`, `wording_digest` | exactly what was read, and its fingerprint; empty on older rows = the standard words |
| `accredited_choice`, `qp_choice` | which choice, as two may share a meaning |
| `valid_months` | the months `valid_until` was worked out with |
| index `(investor_kyc_id, id)` | latest per KYC |
| index `(entity_id, status)` | pending list |
| index `(valid_until)` | nightly scan |

**`investor_tax_forms`** (new) — tax record.

| Column / index | Why |
|---|---|
| `entity_id`, `investor_id`, `investor_kyc_id` | tenant, who |
| `form_kind` | w9, w8ben, w8bene, w8imy, w8exp |
| `tin_type` | SSN / EIN / ITIN / foreign; no TIN value here |
| `signed_on`, `expires_on` | validity |
| `treaty_country`, `fatca_status` | withholding and entity classification |
| `created_by_id`, `expiry_alerted_at` | audit, alert once |
| index `(investor_kyc_id, id)` | latest |
| index `(expires_on)` | nightly scan |

**`spv_acknowledgements`** (new) — one answer to one statement.

| Column / index | Why |
|---|---|
| `entity_id`, `fund_id`, `investor_kyc_id` | tenant, SPV, who |
| `text`, `text_digest` | exact words, and how they are found |
| `required`, `agreed` | what it was when answered, and the answer |
| `answered_by_id`, `answered_at` | who and when |
| unique `(fund_id, investor_kyc_id, text_digest, agreed)` | answered once, even on a double click |

**`spv_limit_alerts`** (new) — alert once: `entity_id` (scope), `fund_id`, `kind`, `level`; unique `(fund_id, kind, level)`.

### Component contracts

| From → To | Contract | Direction |
|---|---|---|
| ① → ② | `investor_kyc_id` | ② depends on KYC |
| ② → ③ | latest reviewed and latest pending per KYC | read only |
| ④ → ③ | `aml_status`, `aml_manual_override`, last `request_data` | read only |
| ③ → ⑤ | `allows_esign?(document)` | ⑤ never re-implements rules |
| ③ → ⑥ | `status`, `reasons`, `warnings` | read only |
| ⑥ → ⑦ | `level` per kind | ⑦ writes alerts only |
| ⑧ → ③⑥⑦ | `covers?`, `expires_on`, open checkboxes | nobody else compares wording |

### Cross-cutting concerns

#### Transactions and queries
- Review: row lock, one transition from `pending_review`.
- Declaration + residency + evidence saved in one transaction.

#### Exception handling and monitoring
- Gate errors fail closed (refuse and report through `ErrorReport`).
- Nightly job rescues per fund and reports.

#### Architecture and design patterns

| Pattern | Applied | Reused | Where |
|---|---|---|---|
| Pack boundaries | new pack `core/investor_eligibility`; public query used by documents | `core/investor_kycs` | ②③ |
| Thin controllers | authorize, save, render | KYC controllers | ② |
| Deep modules | one rule object | `KycVerificationGate` | ③ |
| Reuse | `WithFolder`, `Trackable`, `NumberStatsComponent`, `investor_kycs.tax_id`, KYC reminder | — | ②⑥ |
| Configuration as data | not needed beyond the AML credential; thresholds are locale text | — | ④ |
| State machine | `pending_review → accepted / rejected` | `audited` | ② |
| Append-only | declarations, tax forms | bank detail changes | ② |
| Background work | idempotent nightly job | `config/initializers/sidekiq.rb`, beside the SPV filings jobs | ⑦ |
| Notifications | Noticed, bell only | `BaseNotifier` with no delivery methods (`UserAlerts` prints its message as raw HTML, and these name investors) | ⑦ |
| UI | frames, FormCard | see Screen standards | ②⑥ |
| Queries | bulk load latest rows; SQL sums | — | ③⑥ |
| AI | not needed | — | — |
| Rollout | data-driven: nothing happens without a US SPV | — | all |
| YAGNI / DRY | no rules engine, no qualification service per fund | — | ③ |

#### Performance

| Page / job | Rows | Query budget | Preloads | Avoided |
|---|---|---|---|---|
| Members tab | members | ≤ 12 | KYC, latest declarations, tax forms, AML reports in one query each | per-row status |
| KYC page card | 1 | ≤ 6 | latest rows | — |
| Document page gate | 1 | ≤ 6 | owner, fund | — |
| Folder send | documents | ≤ 6 per job | — | each job checks one |
| Nightly job | US SPVs | ≤ 8 per SPV | as members tab | per-member queries |
| Declaration / tax form pages | 1 | ≤ 10 | — | — |

#### Security

| # | Item | How met | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | every action `authorize`; policies delegate to `InvestorKycPolicy`; accept needs `kyc_approver?` | ② | X2 |
| 2 | Tenant isolation | `policy_scope`; `entity_id`, KYC, investor copied from the KYC and read-only | ② | X3, X5 |
| 3 | Mass assignment | status, reviewer, exclusions, `valid_until` never permitted on create | ② | X2 |
| 4 | No code from data | fixed enums, no `send` on input | ②③ | review |
| 5 | Injection | enum filter on the tab; no Ransack on new models | ⑥ | review |
| 6 | Background jobs | `EsignJob` re-checks the gate; nightly job scoped per fund entity | ⑤⑦ | X8 |
| 7 | Files | type/size limits, existing authorized URLs | ② | H6 |
| 8 | AI and folder sharing | files belong to the declaration or tax form, so the KYC document reader never opens them; assistant and Jarvis document search list names only, through `DocumentPolicy`, and never read contents; no folder access right ever shares them (`KYC_EVIDENCE_OWNERS`) | ② | features/security |
| 9 | Webhooks, tokens | N/A — none added; signed KYC links do not reach these pages | — | X5 |
| 10 | Rate limiting | N/A — no AI or paid call added | — | — |
| 11 | Audit and logging | `audited` (writes `[FILTERED]` for encrypted columns); `tax_id` filtered from logs; no TIN in new tables or messages | ② | E7 |
| 12 | Verification | Brakeman; security feature | all | X2, X3, X5, X7 |
| 13 | Stored paths | N/A — none stored | — | — |
| 14 | File names from data | N/A — no import of files | — | — |
| 15 | Hosts and URLs | N/A — none built from data | — | — |
| 16 | Enforce at endpoint | policy and job, not only the button | ⑤ | X7, X8 |
| 17 | Impersonation | support signed in cannot accept a declaration | ② | features/security |
| 18 | Second person | N/A — no money or payout data; investor submissions always need the fund | ② | X2 |
| 19 | Verification flags | `status`, `gp_affiliate`, `excluded_from_headcount` only via review action | ② | X2 |
| 20 | Security events | `SecurityEvents.record` on accept / reject | ② | features/security |
| 21 | PII | TIN only in `tax_id`: deterministic Active Record encryption; filtered from logs; emptied by `DevPiiScrubber`; left out of the KYC's JSON and of the search index | ② | E7, E23 |
| 22 | Emails with access | N/A — no email added | — | — |
| 23 | Front end | names escaped by ERB | ⑥ | QA C11 |
| 24 | Switch-on | no flag; active by data | — | — |
| 25 | Declaration settings | `declaration?` on the template's and SPV's policies: company admin of the firm, US market, US site | ⑧ | X16, E39 |
| 26 | SPV by id on a KYC page | `KycSpvs#funds`: only SPVs this KYC is in; staff and advisors only those they may open | ⑧ | X15 |
| 27 | Statements | investor's side only, never support signed in as them; required ones checked on the server | ⑧ | X13, X17 |
| 28 | The firm's words | plain text, escaped; unknown meanings and hidden choices refused | ⑧ | H18, X11, X14 |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Declaration to review | investor submits | KYC approvers who can see the KYC | in-app | no | on | per declaration |
| Evidence / W-8 expiring | 30 days before | staff tagged Compliance | in-app | no | on | `expiry_alerted_at` |
| Count / ERISA near or over | nightly | staff tagged Compliance | in-app | no | on | unique alert row |
| Send skipped | bulk send hits a closed gate | the sender | existing on-screen alert | no | on | per job |
| Investor reminder | staff clicks Send reminder | investor's KYC users | existing KYC reminder email | as today | manual | manual |

- Changing the settings, and ticking statements, tell nobody: the members tab and the KYC card show it.
- No automatic investor email: it would need a mailer change (off limits without approval) — open question Q6.

### Worked examples

See [business-rules.md](business-rules.md): H1–H22, E1–E41, X1–X17.

### Testing

- Cucumber only, four features plus `features/security/us_spv_eligibility.feature`; When-steps drive the browser; eSign and IDfy stubbed.
- Each scenario and code branch names its ID. An India control firm proves nothing changed.

### Risks and open questions

| Risk | Mitigation |
|---|---|
| Existing SSNs sit in `PAN`, unseen by the new screens, until the move runs | run it right after deploy (post-deploy step) |
| Old plain-text SSNs remain in audit history and backups | the move blanks `PAN` in the KYC's audits, AI readings, Document Checks results and search index; backups age out |
| A KYC with a declaration or tax form cannot be deleted (US site) | intended: it is evidence for the filings |
| Signed W-9 PDF holds the full TIN | document access only through the tax form policy; no AI reads it |
| `pan_verification` on for a US firm would send an SSN to IDfy (`VerifyPanJob`) | the PAN check is skipped on the US site in code; keep the setting off too (post-deploy check) |
| Legal thresholds, validity, typed W-9 upload wrong | counsel review before first client |
| Depends on sibling `funds` columns and `spv_settings` | build after `us-spv-vehicle-and-conversion` |
| Its conversion may create commitments without a KYC (it leaves KYC creation here) | they show Blocked "No KYC"; staff use the existing New KYC / send form; no blank KYCs are auto-created |
| 506(c) SPVs need verified, not self-declared, accreditation | tab warns on `spv_settings.exemption = 506c`; approver must check third-party evidence (Q3) |

| # | Open question | Recommendation |
|---|---|---|
| Q1 | **IDfy: company `entity_type` value** (a search of IDfy's public documentation on 29 Dec 2026 found no AML request reference) | Send the question below; keep "Needs review" until answered |
| Q2 | Apply the company type to Indian company KYCs too? | Yes, as a separate approved change once Q1 is answered |
| Q3 | Allow 506(b) non-accredited investors? Require a third-party letter type for 506(c)? | No at launch; counsel on 506(c) |
| Q4 | Validity period 12 months; ERISA per class? | Counsel |
| Q8 | CapHive's standard wording, and that it has no statement | Counsel, before the first client |
| Q6 | Automatic investor expiry email? | Later, with mailer approval |
| Q7 | Closed: US SSNs no longer wait for `encrypt-investor-pii-at-rest` | — |

**Question to send IDfy (Q1):**

> For `POST https://api.idfy.com/v3/tasks/async/verify_with_source/aml` we send `data.filters.entity_type: "individual"`. (1) Which exact values does `entity_type` accept, and which one screens a company or other legal entity? (2) For that value, must we omit `birth_year`, `birth_year_fuzziness` and `pan_number`, and can we pass country or registration number? (3) Does the screening cover US lists (OFAC SDN and consolidated)? Please send the request reference and a sample company request and response.

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| idfy-company-type | production_us | set credential `IDFY_AML_COMPANY_ENTITY_TYPE` once Q1 is answered | company screening | a company report shows the type sent |
| us-residency-backfill | production_us | ask CS to fill country/state for members of existing US SPVs | filings | members tab shows no "state missing" |
| existing-spv-members | production_us | ask each firm with a US SPV to collect declarations | documents cannot go out until then | no member Blocked for want of one |
| pan-verification-off | production_us | confirm `pan_verification` is off for every US firm | SSN must not go to IDfy | all off |

**FAQ**

| Question | Answer |
|---|---|
| Data migration? | New columns and tables; on the US site one rake task moves `PAN` to `tax_id`. |
| Rollback? | Revert code; new tables can stay. |
