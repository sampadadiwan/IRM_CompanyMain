# Advisor LP Onboarding — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Grant](#-grant)
  - [② Entry](#-entry)
  - [③ Authority check](#-authority-check)
  - [④ Two doors](#-two-doors)
  - [⑤ Onboarding engine](#-onboarding-engine)
  - [⑥ Default advisor](#-default-advisor)
  - [⑦ What the advisor sees after](#-what-the-advisor-sees-after)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Architecture and design patterns](#architecture-and-design-patterns)
  - [Security](#security)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A new per-fund permission, **Onboard**, on `AccessRight`, and a way for an advisor who holds it to run the existing Onboard Stakeholder wizard and onboarding import against that fund's company, from their own home firm.
- It follows the pattern already used for folio advisors: `InvestorOnboard` creates every record through the same models and operations the individual screens use. The change adds one authority check in front of it and one default (the advisor) inside it.

### The idea in one picture

```mermaid
flowchart LR
  G["① Grant<br/>fund gives Onboard<br/>on one fund"] --> E["② Entry<br/>advisor sees the funds<br/>that gave Onboard"]
  E --> D["④ Two doors<br/>wizard or sheet,<br/>for one fund"]
  D --> C["③ Authority check<br/>may this person onboard<br/>into this fund?"]
  C -->|yes| N["⑤ Onboarding engine<br/>creates LP, KYC,<br/>commitment, all or nothing"]
  C -->|no| X["refused"]
  N --> A["⑥ Default advisor<br/>onboarder becomes<br/>the LP's advisor"]
  A --> S["⑦ What they see after<br/>only the LPs they advise"]
```

| Box | In one line |
|---|---|
| ① Grant | The fund gives one person one narrow right on one fund |
| ② Entry | The advisor's menu lists where they may onboard |
| ③ Authority check | One rule, asked at every door and again at the engine |
| ④ Two doors | The wizard and the sheet import, both pointed at one fund |
| ⑤ Onboarding engine | Does the creating, as the existing wizard does |
| ⑥ Default advisor | The onboarder is the LP's advisor unless told otherwise |
| ⑦ What they see after | The existing advisor visibility rules, unchanged |

### Key concepts

```mermaid
flowchart LR
  AR["Access right<br/>(fund + person)"] -- "carries" --> OP["Onboard permission"]
  OP -- "lets" --> ADV["Advisor at home"]
  ADV -- "runs" --> ON["Onboarding"]
  ON -- "creates" --> CM["Commitment"]
  ADV -- "is advisor of" --> CM
  CM -- "is the only way<br/>advisor sees LP" --> SEE["Advisor visibility"]
```

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Access right | A row saying "this person has these permissions on this fund" | Priya on Alpha AIF I | `access_rights` |
| Onboard permission | A new bit in the access right's permission set; means "may onboard LPs into this fund" and nothing else | Priya: Onboard | `access_rights.permissions` |
| Advisor at home | An advisor working in their own firm, not switched into a client | Priya in Wealthwise | `users.entity_id` = her firm |
| Fund company | The company that owns the fund; it owns the LP records created | Alpha Capital | `funds.entity_id` |
| Onboarding | One LP in one go: stakeholder, login, KYC, commitment, advisor | Rahul Mehta | `InvestorOnboarding` (form object) |
| Investor advisor of a commitment | The advisor link that makes an LP visible to that advisor | Priya advises Rahul | `investor_advisors`, `access_rights` |
| Delegated authority | The engine acts for the fund company because the fund granted Onboard, not because the user is fund staff | Priya creating Rahul's KYC | `OnboardingAuthority` |

#### Onboard permission

- **What + why:** a separate right so that nothing granted by Create (calls, documents, formulas) is ever implied.
- **Kinds:** one only: on a fund. No entity-wide Onboard.
- **Does NOT cover:** reading the fund, its commitments, other LPs, or editing anything afterwards.
- **Timeline:** granted by the fund → used any number of times → removed by the fund; removal stops new onboarding only.
- **Rules:** an advisor with Onboard and nothing else has no Read; the fund then stays invisible to them in every list.

```mermaid
sequenceDiagram
  participant M as Fund admin
  participant P as Advisor
  participant S as System
  M->>S: grant Onboard on Alpha AIF I
  P->>S: open Onboard LPs
  S-->>P: Alpha AIF I listed
  P->>S: onboard Rahul
  S-->>P: done, you advise Rahul
  M->>S: remove Onboard
  P->>S: open Onboard LPs
  S-->>P: empty
```

### Walkthrough: one example, start to finish

**Setup.** Alpha Capital runs *Alpha AIF I* and *Alpha AIF II*. Meera is a company admin there. Priya Nair is an advisor at *Wealthwise Advisors*. Meera wants Priya to onboard LPs into AIF I only.

**Legend.** ✓ done, ● we are here (not done yet), ○ not started, ↺ undone.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mon | Meera gives Priya **Onboarding only** on AIF I | Grant (①) saves an access right with Onboard and no Read | ✓ Grant Onboard<br/>● Priya's first onboarding<br/>○ Priya sees her LPs |
| 2 | Mon | Priya opens **Onboard LPs** | The entry (②) asks for her funds with Onboard: one row | Same as row 1 |
| 3 | Mon | Priya picks AIF I and fills Rahul Mehta, ₹50,00,000 | Door (④) builds the form for Alpha Capital; the advisor step is filled with Priya (⑥) | ✓ Grant Onboard<br/>● Rahul's form |
| 4 | Mon | Priya submits | Authority check (③) passes; engine (⑤) creates stakeholder, login, KYC, commitment, advisor in one transaction | ✓ Grant<br/>✓ Rahul onboarded<br/>● Priya sees her LPs |
| 5 | Mon | Priya opens her KYC list | Existing advisor rules (⑦): Rahul's KYC has a commitment she advises | ✓ all three |
| 6 (stall) | Tue | Priya uploads a sheet with one row for AIF II | Door (④) → check (③) refuses that row only; others import | ✓ 9 rows<br/>● 1 row failed: "You can't onboard into Alpha AIF II" |
| 7 (undo) | Wed | Meera removes Onboard | Access right updated; the check (③) now refuses | ↺ Grant removed<br/>✓ Rahul stays with Priya |

```
 Onboard LPs                                   Priya Nair · Wealthwise
 ┌───────────────────────────────────────────────────────────────┐
 │  Alpha Capital                                                │
 │   ● Alpha AIF I     [ Onboard one LP ]  [ Upload a sheet ]    │
 └───────────────────────────────────────────────────────────────┘
```

**What to notice**
- Priya is never inside Alpha Capital's company; Alpha's records are created on her behalf.
- The same check runs at the screen and again at the engine.
- Removing Onboard leaves Rahul with Priya.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Onboard is its own bit | Never piggy-back on Create | [①](#-grant) |
| Advisors stay home | Entry lists funds, no switching | [②](#-entry) |
| One authority rule | Asked at doors and engine | [③](#-authority-check) |
| Same wizard, same sheet | No second onboarding path | [④](#-two-doors) |
| Engine acts for the fund | Replaces staff-only policy checks | [⑤](#-onboarding-engine) |
| Onboarder is advisor | Default, changeable | [⑥](#-default-advisor) |
| Visibility is unchanged | Advisors see by commitment | [⑦](#-what-the-advisor-sees-after) |

**FAQ**

| Question | Answer |
|---|---|
| Why not just make the advisor staff? | Staff see every LP and fund; the fund wants one narrow door. |
| Why is the check asked twice? | A tampered request must fail at the engine even if a door is bypassed. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
  G["① Grant<br/>AccessRight permissions: onboard<br/>Users::FundAccessesController<br/>InvestorAdvisors::FundAccessesController"] --> E["② Entry<br/>OnboardLpsController<br/>menu item"]
  E --> D["④ Two doors<br/>InvestorOnboardingsController<br/>ImportUploadsController"]
  D --> C["③ Authority check<br/>OnboardingAuthority"]
  C --> N["⑤ Onboarding engine<br/>InvestorOnboard<br/>ImportInvestorOnboarding"]
  N --> A["⑥ Default advisor<br/>InvestorOnboarding.advisor defaults<br/>AddFolioInvestorAdvisor"]
  A --> S["⑦ Existing visibility<br/>InvestorKyc.for_investor_advisor"]
  classDef new fill:#e6f4ea,stroke:#2e7d32
  classDef mod fill:#fff4d6,stroke:#b8860b
  classDef reuse fill:#eee,stroke:#888
  class E,C new
  class G,D,N,A mod
  class S reuse
  click G "#-grant"
  click E "#-entry"
  click C "#-authority-check"
  click D "#-two-doors"
  click N "#-onboarding-engine"
  click A "#-default-advisor"
  click S "#-what-the-advisor-sees-after"
```

*① adds a permission to a screen that exists. ② is a new list page. ③ is one new service. ④⑤⑥ are existing and gain a second kind of user. ⑦ is untouched.*

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Grant | `AccessRight`, `Users::FundAccessesController`, `InvestorAdvisors::FundAccessesController`, fund Access tab | Stores Onboard for a person on a fund | When the fund admin grants or removes | Which funds a person may onboard into | [card](#-grant) |
| ② | Entry | `OnboardLpsController`, menu partial | Lists funds the signed-in user holds Onboard on | When the advisor opens the menu | What the advisor may pick | [card](#-entry) |
| ③ | Authority check | `OnboardingAuthority` | Answers "may this user onboard into this fund?" | Every door, every row, the engine | Allow or refuse | [card](#-authority-check) |
| ④ | Two doors | `InvestorOnboardingsController`, `ImportUploadsController`, `ImportUploadPolicy` | Opens the wizard and the sheet import for a chosen fund | On each request | Which company the form works for | [card](#-two-doors) |
| ⑤ | Engine | `InvestorOnboard`, `ImportInvestorOnboarding` | Creates the records | On submit | Delegated or staff authority | [card](#-onboarding-engine) |
| ⑥ | Default advisor | `InvestorOnboarding`, `AddFolioInvestorAdvisor` | Fills the advisor step with the onboarder | On form build and on blank sheet cells | Who becomes advisor | [card](#-default-advisor) |
| ⑦ | After | `InvestorKyc.for_investor_advisor`, `InvestorKycPolicy` | Shows only advised LPs | On every advisor list | Nothing new | [card](#-what-the-advisor-sees-after) |

### One run, end to end

```mermaid
sequenceDiagram
  participant P as Advisor
  participant EN as OnboardLpsController
  participant WZ as InvestorOnboardingsController
  participant AU as OnboardingAuthority
  participant IO as InvestorOnboard
  participant AF as AddFolioInvestorAdvisor
  P->>EN: open Onboard LPs
  EN->>AU: funds_for(user)
  AU-->>EN: [Alpha AIF I]
  P->>WZ: new?fund_id=AIF I
  WZ->>AU: allowed?(user, fund)
  AU-->>WZ: true
  P->>WZ: POST form
  WZ->>AU: allowed?(user, fund)
  WZ->>IO: call(onboarding, delegated)
  IO->>AU: allowed?(user, fund)
  IO->>IO: investor, access, KYC, commitment
  IO->>AF: advisor = user
  AF-->>IO: advisor + access
  IO-->>WZ: success
  WZ-->>P: redirect to the KYC
```

### Lifecycles

```mermaid
stateDiagram-v2
  [*] --> Granted: fund admin grants
  Granted --> Granted: used
  Granted --> Removed: fund admin<br/>removes
  Removed --> Granted: granted again
  Removed --> [*]
```

- **Stored:** the `onboard` bit on the access right. **Derived:** "may onboard" is read live from it; nothing is cached.
- Removed leaves records already onboarded untouched.

### What users see

| Screen | Before | After |
|---|---|---|
| Fund Actions menu | No onboarding partners | **Onboarding Partners**: add by email, list, remove |
| Advisor menu | No onboarding | **Onboard LPs** when a grant exists |
| Wizard | Staff only | Staff and advisors with Onboard |
| Import | Many types for staff | Advisors: onboarding type only |

**Main journey: advisor onboards one LP**

```
 ① Onboard LPs ─ pick fund ─►  ② wizard (advisor step = you)  ─► ③ Submit ─► ④ KYC page
```

| Step | The user… | They see |
|---|---|---|
| ① | opens Onboard LPs | Funds grouped by fund company |
| ② | fills the wizard | Fund fixed; commitment step required; Investor advisor step = themselves |
| ③ | submits | Green result or field errors |
| ④ | lands on the LP's KYC | The LP they advise |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Onboard LPs | index | `capital_calls/_index` | Home › Onboard LPs | none | none | none (a handful of rows) | none | row buttons: Onboard one LP, Upload a sheet | title ⓘ tooltip; empty state "No fund has given you Onboard yet" | `container-fluid mw-100` |
| Onboarding Partners | index + add form | the fund's Access tab look (`access_rights/_index`) | Funds › fund › Onboarding Partners | none | none (full-page forms) | none | none | Remove button per row | title ⓘ tooltip; empty state "No advisor can onboard LPs into this fund yet" | `container-fluid mw-100` |
| Wizard (advisor mode) | form | existing `investor_onboardings/new` | existing | existing | existing | existing | existing | existing | existing | existing |

### Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | `onboard` is a new bit, appended last | Existing grants keep their meaning; no migration |
| D2 | The grant is an `AccessRight` on the Fund with the advisor's `user_id` | Same record the fund's "Grant Access › Advisor" creates; no new table |
| D3 | The advisor never switches into the fund company | Switching makes them staff; they must see nothing |
| D4 | The fund company comes from the fund, never from the request or the user | A user's own entity is their firm, not the fund's |
| D5 | One `OnboardingAuthority`, asked at doors and engine | One rule, no drift |
| D6 | The engine runs in *delegated mode*: the check replaces staff-only policy checks | The wizard's checks need fund-staff roles the advisor does not hold |
| D7 | The onboarder is the default advisor | Visibility depends on it |
| D8 | An advisor onboarding must include a commitment | Advisors see LPs only through commitments |
| D9 | The import is limited to the onboarding type for advisors | Other types need staff powers |
| D10 | An advisor's sheet is bound to the fund it was uploaded for | The sheet needs no Fund column and no row can land in the wrong fund |

#### D1 — Onboard is its own bit

- **Problem:** Create on a fund also unlocks other things. Giving it to an advisor over-grants.
- **Decision:** append `onboard` to `AccessRight`'s permission flag, after `destroy`.
- **Why:** bits are positional, so appending keeps every existing row's meaning; column is `bigint` default 0.
- **Not chosen:** reuse Create (over-grants); a user-level `investor_kyc_onboarding` extended permission (exists, unused, not per fund).
- **Where:** `AccessRight`.

#### D2 — The grant is an access right on the fund

- **Problem:** the fund needs to say "this advisor, this fund".
- **Decision:** an `AccessRight` (owner Fund, `user_id` = the advisor, permissions = onboard). Cross-firm user grants are already legitimate for advisors. It is given and removed on a new **Onboarding Partners** screen on the fund (`OnboardingPartnersController`), reached from the fund's Actions menu.
- **Why:** no new table; and no `InvestorAdvisor` row on the fund company. That row would make the advisor staff-shaped, and the app switches an advisor at home into the first client row it finds on every page, which would put the partner inside the fund company.
- **Not chosen:** a new `OnboardingGrant` table (a second place to remove access); an `InvestorAdvisor` row with no roles (auto-switch, "no roles" health blocker); the Fund Access screens (they list only staff-role grants and always add Read).
- **Where:** `AccessRight`, `OnboardingPartnersController`.

#### D3 — No switching

- **Problem:** the wizard works for `current_user.entity`.
- **Decision:** the advisor stays at home; the entry page names the fund company; the wizard is built for that company.
- **Why:** a switched advisor sees the fund company's data as staff.
- **Not chosen:** a limited switch (still staff-shaped).
- **Where:** `OnboardLpsController`, `InvestorOnboarding`.

#### D4 — The fund company comes from the fund

- **Problem:** `InvestorOnboarding#entity` is the user's entity, and the fund lookup is `entity.funds`.
- **Decision:** in advisor mode, resolve the fund first from the user's Onboard set, then take `fund.entity` as the company. A request value for the entity is never read.
- **Why:** closes the tampered `entity_id` / `fund_id` path (root causes 1 and 4).
- **Not chosen:** trusting a hidden entity field.
- **Where:** `InvestorOnboarding`, `OnboardingAuthority`.

#### D5 — One authority rule

- **Problem:** the screen, the sheet row and the engine must agree.
- **Decision:** `OnboardingAuthority.allowed?(user, fund)` reads the live access right; all three call it.
- **Why:** one place to test and to change.
- **Not chosen:** the access-rights cache (stale after removal).
- **Where:** new service.

#### D6 — Delegated mode in the engine

- **Problem:** `InvestorOnboard` asks the policies for Investor, InvestorAccess, InvestorKyc, the fund's `update?` and `create_for_investor?`. An advisor passes none of them, and loosening each would weaken staff rules.
- **Decision:** `InvestorOnboard` receives its authority from a small value: *staff* (today, unchanged) or *delegated* (the check passed). In delegated mode the policy calls are replaced by that value; everything else (operations, callbacks, folders) runs unchanged. The acting user stays the advisor on every record.
- **Why:** staff behaviour is untouched; the advisor's power is bounded by one fund.
- **Not chosen:** giving the advisor employee roles; loosening each policy.
- **Where:** `InvestorOnboard`.

#### D7 — Default advisor

- **Problem:** the advisor must see what they onboard.
- **Decision:** the advisor step defaults to the signed-in advisor (name, email, firm); a blank advisor cell in the sheet means the uploader. They may choose another advisor or none; none shows a warning.
- **Why:** visibility comes from this link.
- **Not chosen:** forcing self (an advisor may hand the LP to a colleague).
- **Where:** `InvestorOnboarding`, `InvestorOnboardingColumns`, `AddFolioInvestorAdvisor`.

#### D8 — A commitment is required

- **Problem:** an advisor sees an LP's KYC only through a commitment.
- **Decision:** advisor-mode onboarding requires the commitment step.
- **Why:** otherwise the advisor creates an LP they cannot see.
- **Not chosen:** allow KYC-only (invisible result).
- **Where:** `InvestorOnboarding` validation.

#### D10 — An advisor's sheet is bound to its fund

- **Problem:** with a Fund column in the sheet, one typo or a copied row could onboard an LP into the wrong fund.
- **Decision:** the upload is owned by the fund chosen on Onboard LPs. Every row goes into that fund and the sheet needs no Fund column. A row whose Fund cell names another fund fails with "this upload is for <fund>"; a cell naming the same fund is accepted.
- **Why:** removes the error class, and shortens the sheet.
- **Not chosen:** reading the fund from each row (error-prone); ignoring a wrong Fund cell silently (hides a mistake).
- **Where:** `InvestorOnboarding#bind_to_upload_fund`, `ImportInvestorOnboarding#save_row`, `ImportUploadPolicy`.

#### D9 — Import limited to one type

- **Problem:** other import types need staff powers.
- **Decision:** for a user with no staff access to the fund company, `ImportUploadPolicy#create?` allows only `InvestorOnboarding`, only for a fund company where they hold Onboard.
- **Why:** endpoint, not button (security item 16).
- **Not chosen:** hiding the other types in the UI only.
- **Where:** `ImportUploadPolicy`.

**FAQ**

| Question | Answer |
|---|---|
| Why no new table? | The access right already means "this person on this fund". |
| Why live reads, not the cache? | A removal must bite on the next request. |
| What if the advisor picks no advisor? | The LP is onboarded; the advisor will not see it. The screen warns first. |

---

## 3. One card per box

### ① Grant

| Owns | Reads / receives | Produces |
|---|---|---|
| The `onboard` bit and the grant screens | Fund admin's choice | An access right with Onboard |

- The fund's Actions menu gains **Onboarding Partners** (`/funds/:id/onboarding_partners`): add an advisor by email, see who holds Onboard, remove it.
- A grant carries Onboard and nothing else, so no Read. If the person already has a grant from this company on the fund, it gains the Onboard bit and keeps the rest.
- The email must belong to an active user with the advisor role who is not staff of the fund's company. "No such user" and "not an advisor" give the same message.
- Only someone who may edit the fund (`FundPolicy#update?`, the rule the Access tab uses) can give or remove it.
- The generic Access forms do not offer Onboard, so it is never mixed into staff permissions.
- Removing it takes the bit off; a row left with no permissions is deleted.

**Worked examples:** H1, E1, X1.

**FAQ**

| Question | Answer |
|---|---|
| Why no Read? | Read would show the fund in the advisor's lists. |
| Can Onboard be combined with others? | Yes, on the fund's Access tab; the "Onboarding only" choice is the narrow default. |

### ② Entry

| Owns | Reads / receives | Produces |
|---|---|---|
| The Onboard LPs page and menu item | `OnboardingAuthority.funds_for(user)` | A list grouped by fund company |

- Menu item shows only when the list is non-empty (one query, cached per request).
- Each row has two buttons: **Onboard one LP** (wizard for that fund) and **Upload a sheet** (import for that fund company).
- Users with none see an empty state; staff do not use this page.

**Worked examples:** H1, E2.

**FAQ**

| Question | Answer |
|---|---|
| Why not use the wizard's own fund dropdown? | The advisor's own firm has no funds; the fund must come first. |

### ③ Authority check

| Owns | Reads / receives | Produces |
|---|---|---|
| The single rule | User, fund | allowed / refused, or a list of funds |

```mermaid
flowchart TD
  Q["allowed?(user, fund)"] --> S{"Fund staff of<br/>the fund company?"}
  S -->|yes| ST["staff rules, unchanged"]
  S -->|no| R{"Access right on fund<br/>for this user with onboard?"}
  R -->|yes| OK["delegated: allowed"]
  R -->|no| NO["refused"]
```

- Reads the live access right: owner is the fund, `user_id` is the user, the bit is set. Nothing else counts.
- Snapshot funds (`snapshot: true`) never qualify.
- A user who is staff keeps today's rules; the check does not run for them.

**Worked examples:** H2, E3, E4, X2, X3.

**FAQ**

| Question | Answer |
|---|---|
| What about an expired or disabled advisor? | A deactivated user cannot sign in; the check also requires `active`. |

### ④ Two doors

| Owns | Reads / receives | Produces |
|---|---|---|
| Fund selection and authorization at both doors | `fund_id` | A form or an import upload for one fund company |

- **Wizard:** `new`, `create`, `fund_fields`, and the helper endpoints (`advisor_lookup`, `stakeholder_check`, `tax_id_check`) all use the same authorization. The helpers check duplicates inside the **fund company**, not the advisor's firm, and give an advisor only "already exists" without naming or linking records they cannot open (existing behaviour for users who cannot open the record).
- **Import:** the upload is owned by the fund (D10), so the company is the fund's; the uploader is recorded. Every row goes into that fund; a Fund cell naming another fund fails that row. Each row asks the authority again when it is read.
- The sheet's Fund column is optional for an advisor; its commitment columns (Fund Close, Folio Id...) are still needed.

**Worked examples:** H3, H4, E5, E6, X4, X5.

**FAQ**

| Question | Answer |
|---|---|
| Why does `stakeholder_check` matter? | It is a lookup into the fund company's data; it must not reveal other LPs to an advisor. |

### ⑤ Onboarding engine

| Owns | Reads / receives | Produces |
|---|---|---|
| Creating the records, all or nothing | `InvestorOnboarding`, authority value | Investor, access, KYC, commitment, advisor |

- Staff path unchanged. Delegated path swaps the staff policy calls for the authority value (D6).
- Records are created for the fund company's entity; the acting user is the advisor, so audits name them.
- Jobs deferred to commit, as today.

```mermaid
flowchart TD
  A["call(onboarding, authority)"] --> B{"authority"}
  B -->|staff| C["policy checks as today"]
  B -->|delegated| D["OnboardingAuthority.allowed? again"]
  C --> E["create records"]
  D -->|yes| E
  D -->|no| F["refuse, nothing created"]
```

**Worked examples:** H1, E7, X6.

**FAQ**

| Question | Answer |
|---|---|
| Why re-check in the engine? | A job or a future caller must not bypass the doors. |

### ⑥ Default advisor

| Owns | Reads / receives | Produces |
|---|---|---|
| Who becomes advisor | Signed-in advisor, form or sheet advisor cells | An `InvestorAdvisor` grant and investor access for the advisor |

- The wizard's advisor step is switched on and filled with the advisor's name, email and firm.
- The firm check (`advisor_firm_is_known`) accepts the advisor's own firm as well as the fund company's known firms.
- A different advisor email goes through the existing lookup rules; "none" shows a warning card before submit.
- Existing `AddFolioInvestorAdvisor` path for a user who already exists is used: no new user is made for the onboarder.

**Worked examples:** H1, E8, E9, X7.

**FAQ**

| Question | Answer |
|---|---|
| What if the advisor picks a colleague? | The colleague must be an existing advisor user; the onboarder then may not see the LP. |

### ⑦ What the advisor sees after

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing new | Existing `for_investor_advisor` scopes | Advisor lists |

- No change. Landing after submit is the LP's KYC page (the advisor can open a KYC with a commitment); the wizard's staff landing on the investor page is kept for staff.
- Anything without a commitment the advisor advises stays invisible, by design (decided 2026-12-13).

**Worked examples:** H5, X8.

**FAQ**

| Question | Answer |
|---|---|
| Can the advisor see other LPs of the fund? | No. The scope joins through their own advisor link. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
  namespace Access {
    class AccessRight {
      <<model, modified>>
      +permissions onboard
    }
    class OnboardingAuthority {
      <<service, new>>
      +allowed?(user, fund)
      +funds_for(user)
    }
  }
  namespace Onboarding {
    class InvestorOnboarding {
      <<form object, modified>>
      +delegated?
      +default advisor
    }
    class InvestorOnboard {
      <<service, modified>>
      +call(onboarding, authority)
    }
    class ImportInvestorOnboarding {
      <<import, modified>>
      +row check
    }
  }
  namespace Web {
    class OnboardLpsController {
      <<controller, new>>
      +index
    }
    class InvestorOnboardingsController {
      <<controller, modified>>
    }
    class ImportUploadPolicy {
      <<policy, modified>>
    }
  }
  OnboardLpsController --> OnboardingAuthority
  InvestorOnboardingsController --> OnboardingAuthority
  ImportUploadPolicy --> OnboardingAuthority
  InvestorOnboard --> OnboardingAuthority
  OnboardingAuthority --> AccessRight
  InvestorOnboardingsController --> InvestorOnboard
  ImportInvestorOnboarding --> InvestorOnboard
  InvestorOnboard --> InvestorOnboarding
```

### Data model and schema changes

No tables or columns change.

- `access_rights.permissions` is a `bigint` bitmask (default 0). `onboard` is appended as the fifth bit, so existing rows are unchanged.
- **Existing model changed:** `AccessRight` (one flag name) — flagged for approval.
- The user's cached access-rights hash carries permissions; the new bit rides along, but `OnboardingAuthority` never reads it.
- Audits already record the acting user; no new "created by" column is needed (LLD to confirm for each of the five record types).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ③ | `access_rights` row, bit `onboard` | ③ reads; ① writes |
| ② → ③ | `funds_for(user)` → funds | ② never reads the table |
| ④ → ③ | `allowed?(user, fund)` | at every request and every row |
| ④ → ⑤ | `InvestorOnboarding` + authority value | the door decides staff or delegated |
| ⑤ → ③ | `allowed?(user, fund)` | the engine asks again |
| ⑤ → ⑥ | advisor fields on the form | defaults applied before validation |
| ⑥ → ⑦ | investor advisor link | existing contract |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| LP KYC email | A KYC is onboarded with "send KYC email", and when the KYC is sent to the fund | The LP's user and the fund's KYC recipients, as today | Email (existing) | Yes (CustomNotification) | On, as today | Queued after commit |
| Advisor notification | Advisor added to a stakeholder | The advisor, per their topics | Email (existing) | Yes | As today | Existing |
| Grant notification | Fund admin gives Onboard (Onboarding Partners screen) | The advisor | Existing grant notice | As today | As today | Per grant |
| New: fund team alert | — | — | — | — | Not added | — |

- Decided 2026-12-21: no commitment emails or alerts, and no "advisor onboarded N LPs" alert to the fund team. Mailers stay untouched.
- The KYC email behaves exactly as the wizard and KYC flow send it today, including the notice sent when the KYC is sent to the fund. Nothing is added, changed or suppressed.
- Imports keep the existing rule that imported stakeholders do not send "stakeholder added".

### Cross-cutting concerns

**Transactions and queries.** One transaction per LP, as today; deferred jobs after commit.

**Exception handling and monitoring.** A refused authority is a normal validation error on the form or row, not an exception. A security event `onboard_refused` is recorded (see Security item 20).

**Performance — Query budget**

| Page / frame / job | Rows | Queries budget | Preloads | Per-row lookups avoided |
|---|---|---|---|---|
| Onboard LPs | funds granted | 3 (grants with fund and company, user) | `includes(:owner)` on grants | no per-fund count |
| Menu item | — | 1, memoised per request | — | — |
| Wizard `new` / `fund_fields` | one fund | today's count + 1 (authority) | — | — |
| Wizard `create` | one LP | today's count + 2 (authority at door and engine) | — | — |
| Onboarding import | N rows | today's count + 2 per row (authority at validation and at the engine, two small indexed reads) | — | see Changed during the build, log 3 |
| Onboarding Partners screen | funds | new | new | new |

- Each row becomes a Cucumber query-count scenario (E-IDs below) with at least 15 funds granted and a 20-row sheet.
- Nothing runs in a row loop. Prosopite runs at every phase gate on the changed code and the existing code the pages call.

### Architecture and design patterns

| Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|
| 1. Pack boundaries | New code in the investor onboarding pack; access rights stay in `core/access_rights`; `package.yml` dependency from onboarding to access rights declared | existing pack layout | ②③④⑤ |
| 2. Thin controllers | Controllers authorize, load and render; the rule is a service | `InvestorOnboard` | ②③④ |
| 3. Deep modules | `OnboardingAuthority` has two methods and hides the query | — | ③ |
| 4. Reuse before you add | Wizard, sheet, `AddFolioInvestorAdvisor`, `for_investor_advisor` reused; the grant is a new Onboarding Partners screen (see "Changed during the build" #1); `AccessRight` change flagged for approval | listed | all |
| 5. Configuration as data | The grant is data (an access right); no new rule table | `AccessRight` | ① |
| 6. State machines | Not needed — a grant is present or absent | — | — |
| 7. Append-only audit | Existing `Trackable` audits; `SecurityEvents` for refusals | `Trackable` | ⑤ |
| 8. Background work | None added; existing deferred jobs | `DeferJobsToCommit` | ⑤ |
| 9. Notifications | None added | — | — |
| 10. UI | Copy named screens; no new CSS; ViewComponents not needed | `capital_calls/_index` | ② |
| 11. Queries and data | One grant query; sets in memory for sheets | CLAUDE.md rules | ②④ |
| 12. AI | Not used | — | — |
| 13. Rollout | Behind the existing per-entity `enable_*` switches; nothing visible until a grant exists | — | ① |
| 14. YAGNI / DRY | One rule used in four places; no new tables | — | ③ |

### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | Every new action authorizes through `OnboardingAuthority`; `OnboardLpsController` has `verify_authorized`; funds are loaded from the user's Onboard set, then authorized; the rule lives in the authority, not in a flag | ②③④ | X2, X3 |
| 2 | Tenant isolation | Fund company is derived from the fund; `fund_id` must be in the user's set; duplicate checks run in the fund company only; `for_investor_advisor` unchanged | ③④ | X2, X4 |
| 3 | Mass assignment | `fund_id` accepted only after the set check; no `entity_id`, advisor-role or status field is permitted for advisors | ④ | X4 |
| 4 | No code from data | N/A — no evaluation of strings; the permission name is a fixed list | — | — |
| 5 | Injection | Bound parameters only; no new Ransack attributes | ③ | — |
| 6 | Background jobs | Deferred jobs take ids and reload; the upload job re-checks Onboard per row at run time | ④⑤ | E6 |
| 7 | Files and documents | Sheet type and size checks as today | ④ | — |
| 8 | AI / LLM | N/A — none | — | — |
| 9 | Webhooks, tokens, links | N/A — none | — | — |
| 10 | Rate limiting | Existing import limits; no new expensive endpoint | ④ | — |
| 11 | Audit and logging | Records created as the advisor; grant records `granted_by`; no PII in logs (existing filters) | ①⑤ | H1 |
| 12 | Verification | Brakeman and bundler-audit; a `features/security/` scenario per new action and the import | all | X1–X6 |
| 13 | Stored paths | N/A | — | — |
| 14 | File names from data | Sheet file name handling is the existing `import_file_path` | ④ | — |
| 15 | Hosts and URLs | N/A — no stored links | — | — |
| 16 | Enforce at endpoint | The import type, `fund_fields`, the three helper endpoints and the engine refuse without Onboard even when the button is hidden | ③④⑤ | X3, X5 |
| 17 | Impersonation | Support signed in as an advisor is judged as that advisor; nothing new | — | — |
| 18 | Second person on money | Decided 2026-12-21: an advisor-created commitment takes effect with no fund approval, exactly like one a fund user creates in the wizard; the amount is entered by the advisor and is not a payout | ⑤ | H1 |
| 19 | Verification flags | No `verified`/`approved` flag permitted from an advisor request | ④ | X4 |
| 20 | Security events | Grant and removal of Onboard record a security event; a refused attempt records `onboard_refused` (new catalogue entry: when normal / what to do) | ①③ | H1, X3 |
| 21 | PII and secrets | The LP's PII is entered as today; no new columns | — | — |
| 22 | Emails that carry access | Existing KYC link rules | — | — |
| 23 | Front end | The Onboard LPs page escapes names (ERB default); no `innerHTML` | ② | — |
| 24 | Inbound and switch-on | N/A | — | — |

### Worked examples

**Shared setup**

| Item | Value |
|---|---|
| Fund company | Alpha Capital (admin Meera) |
| Funds | Alpha AIF I (Priya has Onboard), Alpha AIF II (Priya has none) |
| Advisor | Priya Nair, Wealthwise Advisors, signed in at home |
| Other advisor | Dev Rao, Wealthwise Advisors |
| LP | Rahul Mehta, ₹50,00,000 |

**Happy path**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Onboard one LP | Priya has Onboard on AIF I | She submits the wizard for Rahul | Rahul, KYC, commitment exist in Alpha Capital; Priya is advisor; audits name Priya | R3 Wizard | advisor_onboarding |
| H2 | Grant to the entry | Meera grants Onboarding only | Priya opens Onboard LPs | AIF I is listed; nothing else | R1 Grant | advisor_onboarding |
| H3 | Sheet of three | Onboard on AIF I | She uploads three valid rows | Three LPs; she advises all; each stamped with the upload | R4 Import | advisor_onboarding |
| H4 | Blank advisor cell | Sheet row has no advisor | Import runs | Priya is advisor | R5 Default | advisor_onboarding |
| H5 | Sees her LP only | Rahul exists; Alpha has other LPs | Priya opens the KYC list | Only Rahul | R6 Visibility | advisor_onboarding |

**Edge cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Onboarding only has no Read | Meera chooses Onboarding only | Grant saved | Bit set is onboard only | R1 | advisor_onboarding |
| E2 | No grant, empty entry | Priya has no grant | She opens Onboard LPs | Empty state; no menu item | R2 Entry | advisor_onboarding |
| E3 | Grant removed | Priya had Onboard | Meera removes it, Priya submits | Refused; Rahul stays with Priya | R1 | advisor_onboarding |
| E4 | Read but no Onboard | Priya has Read only | She opens the wizard URL | Refused | R2 | advisor_onboarding |
| E5 | Mixed sheet | Rows for AIF I and AIF II | Import | AIF I rows import; AIF II rows fail with a message | R4 | advisor_onboarding |
| E6 | Removed mid-upload | Onboard removed after upload starts | Job runs | Remaining rows fail | R4 | advisor_onboarding |
| E7 | Failure rolls back | Commitment invalid | Submit | Nothing created | R3 | advisor_onboarding |
| E8 | Hand to colleague | Advisor step set to Dev | Submit | Dev is advisor; Priya sees no LP | R5 | advisor_onboarding |
| E9 | No advisor | Advisor step off | Warning confirmed, submit | LP created; Priya does not see it | R5 | advisor_onboarding |
| E10 | Staff unchanged | Meera uses the wizard | Submit | Exactly as today | R3 | existing onboarding features |
| E11 | Duplicate stakeholder | Name exists in Alpha | Priya submits | Error without naming or linking the existing one | R3 | advisor_onboarding |
| E12 | Query budget | 15 funds granted, 20-row sheet | Open pages, import | Within the budget table | R2, R4 | advisor_onboarding |

**Error cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Non-admin grants | A user who may not update the fund | Opens Onboarding Partners | Refused | R1 | security |
| X2 | Other company's fund id | Fund of another company | Priya posts that fund id | Refused; nothing created | R3 | security |
| X3 | Direct post without Onboard | Priya lacks Onboard on AIF II | Posts the wizard form for AIF II | Refused | R3 | security |
| X4 | Tampered entity / flags | Form carries `entity_id`, `approved` | Submit | Ignored or refused; records in the fund's company | R3 | security |
| X5 | Other import type | Priya picks Investor import | Opens new / posts | Refused | R4 | security |
| X6 | Engine called without authority | Delegated call without Onboard | Engine runs | Refused, nothing created | R3 | security |
| X7 | Unknown advisor firm | Firm not known to Alpha | Submit | Firm error | R5 | advisor_onboarding |
| X8 | Fund staff list | Priya | Opens funds, commitments, fund pages | Nothing of Alpha shown | R6 | security |

Spec requirements named above (R1–R6) are written into `specs/investors/advisor-lp-onboarding/spec.md`.

### Testing

- Cucumber only, driving the real screens with Playwright; one new feature, `features/investor_onboardings/advisor_onboarding.feature`, plus `features/security/advisor_onboarding_security.feature`. Existing onboarding features run unchanged as the staff regression.
- Shared setup is the table above; the existing onboarding and advisor steps are reused, new steps are added only for the grant screens. Step text is searched before adding.
- Each scenario carries a comment naming its ID and path, and code comments name the IDs they implement.

### Risks and open questions

- **Staff checks bypassed wrongly.** Mitigation: delegated mode is a value passed in, defaulting to staff; the engine re-checks; X3 and X6.
- **Fund appears through another scope.** `AccessRight` rows with a `user_id` feed several scopes (`for_employee`, `access_filter`). Mitigation: X8 opens every fund list as Priya with Onboard only.
- **Invisible LP.** Choosing "no advisor" hides the LP from the advisor. Mitigation: the warning card; E9.
- **Landing page.** The investor page may be refused to an advisor at home. Mitigation: land on the KYC; LLD confirms.
- **Decided (2026-12-21), not open:** no approval step for advisor-created commitments, and no email or alert about commitments. No open questions remain.

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| P1 | production_in, production_us | Add `onboard_refused` and the grant events to the security-event catalogue check (no command; confirm in deploy log) | New event kinds exist | Catalogue spec passes |
| P2 | all | CS tells fund admins: give Onboard from the fund's Actions › Onboarding Partners | Nothing is visible until a grant exists | First grant made |

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | The grant is on a new Onboarding Partners screen on the fund, not on the Fund Access screens | An advisor at home is switched into the first client row on every page, so an `InvestorAdvisor` row on the fund company would put them inside it; Fund Access lists only grants with staff roles |
| 2 | The sidebar item's visibility is part of the sidebar cache key | The sidebar is cached for days and a grant does not touch the user |
| 3 | The authority is read per row, not once per upload | Simpler and always live; two indexed reads per row. Revisit only if sheets become large |
| 4 | The advisor's sheet is bound to its fund (D10) | Requested 2026-12-21: no one can be onboarded into the wrong fund |
| 5 | An outside advisor gets no live Tax ID or advisor-lookup answers; the duplicate check says only that a name or email exists | Those answers would disclose the fund company's other records |
| 6 | After onboarding an advisor lands on the KYC page, not the stakeholder page | They can open the KYC through their commitment |

**FAQ**

| Question | Answer |
|---|---|
| Is there a migration? | No. |
| Is there a backfill? | No. |
| Is there a rollback? | Revert the code; the bit stays unused in the data. |
