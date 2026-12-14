# KYC email link: finish the CKYC/KRA lookup without logging in — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Zoom one picture.** Part 1 draws the idea in plain words; Part 2 redraws the same picture with real
> names; Part 3 has one card per box in the same order; Part 4 is reference. ①②③ mean the same box everywhere.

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
  - [① Email link](#-email-link)
  - [② Link check](#-link-check)
  - [③ Lookup steps](#-lookup-steps)
  - [④ Access rules](#-access-rules)
  - [⑤ Registry calls](#-registry-calls)
  - [⑥ Next screen keeps the link](#-next-screen-keeps-the-link)
  - [⑦ Investor check on the lookup form](#-investor-check-on-the-lookup-form)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- The KYC email link (`signed_id`) is already accepted by the KYC page, the KYC form, its save and the
  document upload. This change lets the same link through every CKYC/KRA lookup step that follows.
- It follows the existing pattern exactly: the token travels in each URL/form as `signed_id`, the step
  skips sign-in only when it is present, resolves the link's person, and Pundit runs as that person.
- Separately, the lookup form submit refuses a **new** KYC without an investor before saving.

### The idea in one picture

```mermaid
flowchart LR
    A["① Email link<br/>30-day pass: one person, one KYC"]
    B["② Link check<br/>valid, this KYC, still allowed?"]
    G["⑦ Investor check<br/>a new KYC needs an investor"]
    C["③ Lookup step<br/>submit, KRA, CKYC, OTP, review, apply"]
    D["④ Access rules<br/>what the link's person may do"]
    E["⑤ Registry calls<br/>CKYC / KRA, unchanged"]
    F["⑥ Next screen<br/>every button keeps the link"]
    A -- "token in URL" --> B
    B -- "as the<br/>link's person" --> G
    G -- "investor present" --> C
    C -- "may I?" --> D
    C -- "search / OTP<br/>/ download" --> E
    C -- "renders" --> F
    F -- "next click<br/>carries token" --> B
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph EMAIL["Sent by the fund"]
        T["Email link (token)"] --> P["Link's person"]
        T --> K["Link's KYC"]
    end
    subgraph REQ["Each request"]
        S["Lookup step"] --> R["Step's KYC"]
    end
    K -- "must equal" --> R
    P -- "acts as" --> S
```

- The fund's email holds a token naming one person and one KYC.
- Each lookup step names a KYC (directly, or through a CKYC/KRA record).
- A step carrying the token runs only if both KYCs are the same, and then runs as the link's person.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Email link | Signed, expiring token for one person and one KYC | `signed_id` in "Update Your KYC", 30 days | Not stored (signed message) |
| Link's person | The user the token names, still entitled to the KYC | Rahul, contact of "SRK" | `users` (by email in the token) |
| Link's KYC | The KYC the token names | KYC 2027 | `investor_kycs` |
| Step's KYC | The KYC a request acts on | `investor_kyc[id]`, `investor_kyc_id`, or a KYC data row's KYC | request params / `kyc_datas.investor_kyc_id` |
| Lookup step | One request of the CKYC/KRA flow | OTP submit | — |
| Registry record | One CKYC or KRA answer kept for a KYC | KRA row 51 for KYC 2027 | `kyc_datas` |
| Link visitor | A request carrying a valid email link | Rahul, logged out | Not stored |
| Locked KYC | Submitted or verified; the link may no longer change it | "submission_completed" | `investor_kycs.submission_status`, `verified` |

#### Email link — what it may reach

- **What:** a 30-day pass minted by `InvestorKycMailer` for each recipient of the KYC emails.
- **Why:** investors fill their KYC without a password.

| Kind of step | Accepts the link today | After this change |
|---|---|---|
| KYC page, KYC form, save, document upload | Yes | Yes (unchanged) |
| Lookup form submit, KRA step, CKYC fetch | No | Yes |
| OTP send / resend / submit, choose record | No | Yes |
| Review screen, Use selected, Select data, Re-fetch | No | Yes |
| CKYC 2.0 consent / face check, KRA data page, KYC data edit/delete | No | No |

**What it does NOT cover:** any page outside the KYC, the fund's data pages, a locked KYC.

```mermaid
sequenceDiagram
    actor R as Rahul
    participant App as CapHive
    participant CK as CKYC
    R->>App: open email link (KYC 2027)
    App-->>R: lookup form (link kept)
    R->>App: Next + link
    App->>CK: search, send OTP
    App-->>R: OTP screen (link kept)
    R->>App: OTP + link
    App->>CK: download
    App-->>R: review (link kept)
```

**Rules**
- Valid signature, not expired, person still entitled (`shared_link_allowed_for?`) — as today.
- Step's KYC must equal the link's KYC; otherwise the "expired or invalid" page (410), no call, no write.
- A locked KYC refuses every lookup step from the link.

### Walkthrough: one example, start to finish

Setup: Awesome Fund (CKYC 1.0 on), investor "SRK", contact Rahul (no password), KYC 2027 status "link
sent". Rahul's browser is still logged in as Priya, an investor of another firm (the staging case).
Legend: ✓ done · ● we are here (waiting on this, not done yet) · ○ not reached.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:00 | Meera clicks Request updates | Email link (①) minted for Rahul | ●&nbsp;Open&nbsp;link<br>○&nbsp;Look&nbsp;up<br>○&nbsp;Enter&nbsp;OTP<br>○&nbsp;Review |
| 2 | 10:05 | Rahul opens the link | Link check (②) passes; lookup form rendered by the next screen (⑥) with the link | ✓&nbsp;Open&nbsp;link<br>**●&nbsp;Look&nbsp;up**<br>○&nbsp;Enter&nbsp;OTP<br>○&nbsp;Review |
| 3 | 10:06 | Next with PAN + mobile | Link check (②) sets Rahul over Priya; investor check (⑦) passes; lookup step (③) saves; access rules (④) allow; registry calls (⑤) send OTP | ✓&nbsp;Open&nbsp;link<br>✓&nbsp;Look&nbsp;up<br>**●&nbsp;Enter&nbsp;OTP**<br>○&nbsp;Review |
| 4 | 10:07 | Wrong OTP (mistake) | Lookup step (③) keeps the OTP open; screen (⑥) keeps link | Same as row 3 |
| 5 | 10:08 | Right OTP | Registry calls (⑤) download; review screen (⑥) with link | ✓&nbsp;Open&nbsp;link<br>✓&nbsp;Look&nbsp;up<br>✓&nbsp;Enter&nbsp;OTP<br>**●&nbsp;Review** |
| 6 | 10:09 | Edits the URL to KYC 2028's review | Link check (②): step's KYC ≠ link's KYC → 410 (stall) | Same as row 5 |
| 7 | 10:10 | Use selected | Lookup step (③) copies fields; redirect to KYC form with link | ✓&nbsp;Open&nbsp;link<br>✓&nbsp;Look&nbsp;up<br>✓&nbsp;Enter&nbsp;OTP<br>✓&nbsp;Review |

```
┌ Enter the CKYC OTP ──────────────────────────────┐
│ Sent to ******2345                               │
│ OTP [ ______ ]   [ Submit ]   Resend OTP (0:58)  │
│ ← Back                                           │
└──────────────────────────────────────────────────┘
 URL: /investor_kycs/2027/fetch_ckyc_data?signed_id=eyJf…
```

**What to notice**
- One check (②) on every step; no per-action code beyond listing the action.
- The link's person wins over Priya's session only on requests that carry the link.
- A mismatched KYC is refused before any registry call.
- Screens never build a link-less URL inside the flow, so no step drops to the login page.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Token on every step | `signed_id` travels in URLs and forms, as the KYC form already does | [⑥](#-next-screen-keeps-the-link) |
| 2 | One link check | A concern resolves the link and compares KYCs for both controllers | [②](#-link-check) |
| 3 | Same rules as logged in | Pundit runs as the link's person; no new policy rules | [④](#-access-rules) |
| 4 | Refuse before calling | Mismatch / locked / expired stop the request before any registry call | [②](#-link-check) |
| 5 | Investor guard | A new KYC without an investor is refused on the server | [⑦](#-investor-check-on-the-lookup-form) |

**FAQ**

| Question | Answer |
|---|---|
| Is this a new kind of login? | No. The same token and the same per-request override the KYC form uses today |
| Why not log the investor in from the link? | That would open the whole app; the link should reach one KYC only |
| What if the investor opens the review page without the link? | They get the login page, as today |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① InvestorKycMailer +<br/>ApplicationRecord.signed_id_for_user<br/><i>mints the token</i>"]:::reuse
    B["② SignedKycLink concern<br/><i>resolves link, compares KYCs</i>"]:::new
    G["⑦ InvestorKycsController<br/>#compare_kyc_datas guard<br/><i>new KYC needs investor</i>"]:::mod
    C["③ InvestorKycsController +<br/>KycDatasController lookup actions<br/><i>run the step</i>"]:::mod
    D["④ InvestorKycPolicy +<br/>KycDataPolicy<br/><i>allow as the link's person</i>"]:::reuse
    E["⑤ CkycKraService<br/><i>CKYC / KRA calls</i>"]:::reuse
    F["⑥ KycLinkHelper +<br/>lookup views<br/><i>keep signed_id</i>"]:::mod
    A -- "signed_id" --> B
    B -- "@signed_id_user" --> G
    G -- "kyc_params" --> C
    C -- "authorize" --> D
    C -- "search / OTP<br/>/ download" --> E
    C -- "render / redirect" --> F
    F -- "signed_id param" --> B
    click A "#-email-link" "Open card ①"
    click B "#-link-check" "Open card ②"
    click G "#-investor-check-on-the-lookup-form" "Open card ⑦"
    click C "#-lookup-steps" "Open card ③"
    click D "#-access-rules" "Open card ④"
    click E "#-registry-calls" "Open card ⑤"
    click F "#-next-screen-keeps-the-link" "Open card ⑥"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Files: [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Email link | `InvestorKycMailer#set_kyc`, `ApplicationRecord.signed_id_for_user` | Mints the 30-day token | Email send | Who and which KYC | [card ①](#-email-link) |
| ② | Link check | `SignedKycLink` (controller concern), `ApplicationController#find_by_signed_id_for_user` | Resolves the token, compares the step's KYC, refuses a locked KYC | Before each listed action, when `signed_id` is present | Proceed as link's person, or 410 | [card ②](#-link-check) |
| ⑦ | Investor check | `InvestorKycsController#compare_kyc_datas` | Refuses a new KYC without `investor_id` | Lookup form submit | Re-render form / JSON 422 | [card ⑦](#-investor-check-on-the-lookup-form) |
| ③ | Lookup steps | `InvestorKycsController` `compare_kyc_datas`, `download_kra_data`, `fetch_ckyc_data`, `assign_kyc_data`, `edit`; `KycDatasController` `compare_ckyc_kra`, `send_ckyc_otp`, `download_ckyc_with_otp`, `choose_ckyc_record`, `select_ckyc_record`, `refresh` | Run the flow, unchanged logic | Each click | Existing | [card ③](#-lookup-steps) |
| ④ | Access rules | `InvestorKycPolicy`, `KycDataPolicy` | Allow/refuse as the link's person | Each step | Existing rules | [card ④](#-access-rules) |
| ⑤ | Registry calls | `CkycKraService` | CKYC search/OTP/download, KRA fetch | Steps that call | Existing reuse/OTP rules | [card ⑤](#-registry-calls) |
| ⑥ | Next screen | `KycLinkHelper#kyc_link_params`, `#kyc_link_field`; flow views | Add `signed_id` to every flow URL/form | Render | — | [card ⑥](#-next-screen-keeps-the-link) |

### One run, end to end

```mermaid
sequenceDiagram
    actor R as Rahul
    participant L as SignedKycLink
    participant IK as InvestorKycsController
    participant KD as KycDatasController
    participant P as Policies
    participant S as CkycKraService
    R->>IK: POST compare_kyc_datas (signed_id, investor_kyc[id]=2027)
    IK->>L: resolve link, step KYC 2027
    L-->>IK: @signed_id_user = Rahul
    IK->>P: compare_kyc_datas?
    IK->>S: fetch_ckyc_data (create)
    IK-->>R: 302 fetch_ckyc_data?signed_id
    R->>IK: GET fetch_ckyc_data (signed_id)
    IK->>S: search + send OTP
    IK-->>R: OTP screen (forms carry signed_id)
    R->>KD: PUT download_ckyc_with_otp (signed_id, kyc_data 88)
    KD->>L: resolve link, kyc_data 88 → KYC 2027
    KD->>S: download
    KD-->>R: 302 compare_ckyc_kra?investor_kyc_id=2027&signed_id
    R->>KD: GET compare_ckyc_kra (signed_id)
    R->>IK: PUT assign_kyc_data (signed_id, review)
    IK-->>R: 302 edit?signed_id (KYC form)
```

### Lifecycles

N/A — no new status. The KYC's existing `submission_status` decides "locked" ([card ②](#-link-check)).

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Lookup form from the email | Next → login / home page | Next → KRA step or OTP screen | Investor contacts |
| OTP, choose record, review, KRA step | Login needed | Work on the link | Investor contacts |
| New KYC lookup form, no investor, Continue without | Error page | Form again, "Investor must be chosen" | Fund users |

The everyday journey and messages are in the [proposal's Workflow Journey](proposal.md#workflow-journey).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Lookup form, KRA step, OTP, choose record, review | existing forms | themselves (no layout change) | unchanged | none | `turbo: false` forms, as today | none | none | unchanged | unchanged | unchanged |

- No screen is added or restyled; only URLs gain `signed_id`.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Carry `signed_id` on every step | Same as the KYC form; no session state that outlives the link |
| D2 | One `SignedKycLink` concern for both controllers | One place resolves, compares and refuses |
| D3 | Step's KYC must equal the link's KYC | A link reaches one KYC only |
| D4 | The link's person wins on requests with the link | Already how `current_user` works for the KYC form |
| D5 | Locked KYC refuses link steps | Same rule as the link's KYC form |
| D6 | One helper builds flow URLs | 8–10 screens, one rule, no missed button |
| D7 | No mobile → lookup form for link visitors | The KYC data edit page is a fund page |
| D8 | Investor guard on the server, new KYC only | Covers the skip button and API callers |
| D9 | CKYC 2.0 consent/face steps stay closed to links | 2.0 is switched off |

#### D1. Carry `signed_id` on every step

- **Problem:** after the first page, each click is a new request; it must still be "Rahul for KYC 2027".
- **Decision:** every flow URL and form carries `signed_id`; each listed action skips sign-in only when it is present.
- **Why:**
  - Exactly what `edit` → `update` and `doc_first_upload` → `processing` do today.
  - Nothing outlives the link: close the tab, nothing remains.
  - Rails filters `signed_id` from request and redirect log lines (`filter_parameters`, `FilterRedirect#parameter_filtered_location`).
- **Not chosen:** a session grant ("this browser may act on KYC 2027 for 2 hours", like `UploadAccess`) — a fund user who tests an investor's link would then act as the investor on that KYC in their own session.
- **Where:** `SignedKycLink`, `KycLinkHelper`, flow views.

#### D2. One `SignedKycLink` concern

- **Problem:** the flow spans `InvestorKycsController` and `KycDatasController`; `pundit_user` and the 410 page live only in the first.
- **Decision:** a controller concern in the investor_kycs pack with: the action list per controller, the sign-in skip, the link resolution, the KYC comparison, the 410 page, and `pundit_user`.
- **Why:** one rule for both controllers; `set_investor_kyc`'s inline 410 moves here and is reused.
- **Not chosen:** copying the skip/resolve code into `KycDatasController` — two copies drift.
- **Where:** `app/packs/core/investor_kycs/controllers/concerns/signed_kyc_link.rb`.

#### D3. Step's KYC must equal the link's KYC

- **Problem:** `set_investor_kyc` takes the KYC from the token, but `compare_kyc_datas` reads `investor_kyc[id]`, `compare_ckyc_kra` reads `investor_kyc_id`, and `KycDatasController` loads a `KycData` by id.
- **Decision:** the concern derives the step's KYC per action (table in [card ②](#-link-check)) and refuses a mismatch with the 410 page before the action runs.
- **Why:** an edited URL can't reach another KYC or its OTP; one comparison instead of one per action.
- **Not chosen:** relying on Pundit alone — Rahul may legitimately own several KYCs (several funds); the link must still be for this one.
- **Where:** `SignedKycLink#link_kyc_matches_step?`.

#### D4. The link's person wins on requests with the link

- **Problem:** the staging case — a browser logged in as Priya opens Rahul's link.
- **Decision:** keep the existing override (`ApplicationController#current_user` returns `@signed_id_user`); the concern sets it for the listed actions.
- **Why:** already true for the KYC form; the lookup steps just join it.
- **Not chosen:** refusing when another user is logged in — the investor would have to find and log out a stranger's session.
- **Where:** `ApplicationController#current_user`, `SignedKycLink#pundit_user`.

#### D5. Locked KYC refuses link steps

- **Problem:** `compare_kyc_datas?` (`create?`) passes for the investor even on a submitted KYC.
- **Decision:** link requests run only while `InvestorKycPolicy#signed_id_investor?` holds (not submitted, not verified); otherwise 410-style refusal with the existing "already been submitted" message via redirect to the KYC page.
- **Why:** the link edits only an open KYC — the rule the KYC form already follows.
- **Not chosen:** adding the check to each policy method — would also change logged-in behaviour.
- **Where:** `SignedKycLink`.

#### D6. One helper builds flow URLs

- **Problem:** ~25 URLs across 9 views and 2 controllers; one missed button drops to the login page.
- **Decision:** `kyc_link_params` (hash `{ signed_id: }` or `{}`) merged into every flow path, and `kyc_link_field` (hidden input) in every flow form; `compare_path` / `back_to` built with it so `KycDatasController` redirects keep it.
- **Why:** one grep-able rule; a scenario per screen proves each.
- **Not chosen:** `default_url_options` adding `signed_id` globally — would leak the token into every link on the page (sidebar, other KYCs).
- **Where:** `KycLinkHelper` (helper + controller via `helper_method`).

#### D7. No mobile → lookup form for link visitors

- **Problem:** `fetch_ckyc_data_v1` sends a missing-mobile case to `edit_kyc_data_path`, a page outside the link's steps.
- **Decision:** for a link visitor redirect to `edit_investor_kyc_path(lookup: 1, signed_id:)` with the same message; the OTP screen's "update mobile" link does the same.
- **Why:** the investor types the mobile on the lookup form anyway.
- **Not chosen:** opening `KycDatasController#edit/update` to links — more surface for a rare case.
- **Where:** `InvestorKycsController#fetch_ckyc_data_v1`, `kyc_datas/enter_ckyc_otp`.

#### D8. Investor guard on the server, new KYC only

- **Problem:** "Continue without CKYC/KRA" has `formnovalidate`, so a new KYC without an investor reaches `InvestorKycUpserter`, whose `before_save :set_investor_name` raises on nil.
- **Decision:** in `compare_kyc_datas`, before the skip/lookup branches, a new KYC with blank `investor_id` re-renders `new` with `form: "initial_form"`, error on `investor_id` "must be chosen", 422; JSON callers get 422 `{ investor_id: ["must be chosen"] }`.
- **Why:** server-side, so the skip button and API are covered; same shape as the existing E2 input-error render.
- **Not chosen:** browser-only `required` on the skip button — bypassable; a nil-safe `set_investor_name` — would save a KYC with no investor.
- **Where:** `InvestorKycsController#compare_kyc_datas`.

#### D9. CKYC 2.0 consent/face steps stay closed to links

- **Problem:** `ckyc_consent`, `send_ckyc_consent_form`, `use_ckyc_uploaded_form`, `ckyc_face_auth` belong to CKYC 2.0, switched off.
- **Decision:** not in the action list; a link visitor reaching them gets the login page, as today.
- **Why:** no live caller; smaller surface.
- **Not chosen:** opening them now — untestable against a dark feature.
- **Where:** `SignedKycLink` action list.

**FAQ**

| Question | Answer |
|---|---|
| Why not a session grant after the first page? | D1: it would make a fund tester act as the investor later in their own session |
| Does a logged-in investor's flow change? | No: without `signed_id` nothing in ② runs |
| What if `signed_id` and the URL's KYC disagree? | D3: 410 before anything runs |

---

## 3. One card per box

### ① Email link

Reused unchanged: `InvestorKycMailer#set_kyc` mints `InvestorKyc.signed_id_for_user(kyc, user, expires_in: 30.days)` for `notify_kyc_required`, `kyc_required_reminder`, `notify_updates_requested`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Token format (record id, email, model, expiry, purpose `shared_access`) | KYC, recipient | `signed_id` in the email button URL |

**Worked examples:** H1 (link opened), X3, X8.

**FAQ**

| Question | Answer |
|---|---|
| Does the token change? | No; existing links already in inboxes work through the lookup once released |

### ② Link check

The concern that makes a lookup step accept the link.

| Owns | Reads / receives | Produces |
|---|---|---|
| Action lists, sign-in skip, KYC comparison, locked check, 410 page, `pundit_user` | `params[:signed_id]`, the step's KYC id | `@signed_id_user`, `@investor_kyc` (InvestorKycs) or refusal |

**Step's KYC per action**

| Controller#action | Step's KYC comes from |
|---|---|
| `InvestorKycs#edit`, `download_kra_data`, `fetch_ckyc_data`, `assign_kyc_data` | token (via `set_investor_kyc`); `params[:id]` must be the token's id or `shared` |
| `InvestorKycs#compare_kyc_datas` | `investor_kyc[id]` (or `individual_kyc` / `non_individual_kyc`) — required on the link |
| `KycDatas#compare_ckyc_kra` | `params[:investor_kyc_id]` |
| `KycDatas#send_ckyc_otp`, `download_ckyc_with_otp`, `choose_ckyc_record`, `select_ckyc_record`, `refresh` | the loaded `KycData#investor_kyc_id` |

```mermaid
flowchart TD
    A["Request with<br/>signed_id?"] -- "no" --> N["Normal sign-in<br/>(unchanged)"]
    A -- "yes" --> B{"Action in<br/>link list?"}
    B -- "no" --> N
    B -- "yes" --> C{"Token valid,<br/>person entitled?"}
    C -- "no" --> X["410 expired<br/>or invalid"]
    C -- "yes" --> D{"Token model<br/>InvestorKyc?"}
    D -- "no" --> X
    D -- "yes" --> E{"Step KYC =<br/>link KYC?"}
    E -- "no" --> X
    E -- "yes" --> F{"KYC open?"}
    F -- "no" --> Y["Redirect KYC page:<br/>already submitted"]
    F -- "yes" --> G["Run as link's person"]
```

- API callers (`api_request?`) still authenticate with their bearer token for these actions (H31 pattern: `authenticate_api_caller`).
- `verify_authorized` stays on; each action still calls `authorize`.

**Worked examples:** E4, E5, X1, X2, X3, X4, X5, X6, X7, X8.

**FAQ**

| Question | Answer |
|---|---|
| Why compare KYCs when Pundit already checks ownership? | An investor may own several KYCs; the link is for one |
| What does a KPI-report token get here? | 410: the token's model must be `InvestorKyc` |
| Where is the step's KYC read before `set_kyc_data`? | The concern runs after `set_kyc_data` for KycDatas actions, before the action body |

### ③ Lookup steps

The existing actions; their logic is unchanged apart from building URLs with the link and three `current_user` uses that become safe for link visitors.

| Owns | Reads / receives | Produces |
|---|---|---|
| The flow's redirects and renders | `@signed_id_user` as `current_user` | Next screen |

**Routes in the link list**

| Verb and path | Action | Responds with |
|---|---|---|
| POST `/investor_kycs/compare_kyc_datas` | lookup form submit | redirect KRA step / CKYC fetch / edit |
| GET `/investor_kycs/:id/download_kra_data` | KRA step | page |
| GET `/investor_kycs/:id/fetch_ckyc_data` | CKYC fetch | OTP page / redirect |
| PUT `/investor_kycs/:id/assign_kyc_data` | apply data | redirect edit |
| GET `/kyc_datas/compare_ckyc_kra` | review | page |
| PUT `/kyc_datas/:id/send_ckyc_otp` | resend OTP | OTP page |
| PUT `/kyc_datas/:id/download_ckyc_with_otp` | submit OTP | redirect back_to |
| GET `/kyc_datas/:id/choose_ckyc_record` | choose record | page |
| PUT `/kyc_datas/:id/select_ckyc_record` | pick record | OTP page / redirect |
| PUT `/kyc_datas/:id/refresh` | Re-fetch | redirect |

**Build notes**
- `compare_path` in `fetch_ckyc_data(_v1)` and `back_here` in `compare_ckyc_kra.html.erb` gain `kyc_link_params`.
- `edit` line using `current_user.entity_id` already works (current_user = link's person); keep.
- `assign_kyc_data` redirects (`edit_investor_kyc_path`) gain `kyc_link_params`.

**Worked examples:** H1–H6, E1–E3, E6, E8.

**FAQ**

| Question | Answer |
|---|---|
| Does any step's business logic change? | No; only URLs and the D7 redirect |

### ④ Access rules

Reused: Pundit runs with `pundit_user` = link's person.

| Owns | Reads / receives | Produces |
|---|---|---|
| Allow/refuse | link's person, KYC | true/false |

| Role of the link's person | compare_kyc_datas? | download_kra_data? / fetch_ckyc_data? | assign_kyc_data? | KycData update? / compare? |
|---|---|---|---|---|
| Investor contact of the KYC's investor | yes (`investor_owns_kyc?`) | yes if KRA/CKYC on | yes (`signed_id_investor?`) | yes |
| Fund staff sent the link | their own rights | their own rights | their own rights | their own rights |
| Anyone else | 410 before Pundit (not entitled) | — | — | — |

- `entity_id` scoping: unchanged; the KYC comes from the token, records are compared to it (D3).

**Worked examples:** H1, H2, X5.

**FAQ**

| Question | Answer |
|---|---|
| New policy rules? | None |

### ⑤ Registry calls

Reused unchanged: `CkycKraService` search/OTP/download and KRA fetch with their reuse windows and OTP throttles.

| Owns | Reads / receives | Produces |
|---|---|---|
| Paid calls, OTP state | KYC, KycData | `kyc_datas` rows |

**Worked examples:** H1, H3, E3, E8.

**FAQ**

| Question | Answer |
|---|---|
| More calls than a logged-in investor? | No; same rules, and refused steps call nothing |

### ⑥ Next screen keeps the link

| Owns | Reads / receives | Produces |
|---|---|---|
| `kyc_link_params`, `kyc_link_field` | `params[:signed_id]` (only when the request passed ②) | URLs and hidden fields |

Views touched (each URL/form inside the flow): `_initial_form`, `_kra_retry_form`, `fetch_kra_data`, `kyc_datas/compare_ckyc_kra`, `kyc_datas/_field_review`, `kyc_datas/enter_ckyc_otp`, `kyc_datas/choose_ckyc_record`, `kyc_datas/_lookup_steps` (if it links). Links that leave the flow (KYC page) also carry it, since `show` accepts the link.

- `kyc_link_params` returns `{}` unless the request was resolved by ② — so a stray `signed_id` never gets echoed.

**Worked examples:** E2, E3, H2.

**FAQ**

| Question | Answer |
|---|---|
| Why not add `signed_id` to `default_url_options`? | D6: it would leak into every link on the page |

### ⑦ Investor check on the lookup form

| Owns | Reads / receives | Produces |
|---|---|---|
| "Investor must be chosen" | `kyc_params[:investor_id]`, `@investor_kyc.new_record?` | 422 form / JSON |

- Runs after `authorize`, before `skipping` is decided; persisted KYCs are untouched (their investor is fixed).

**Worked examples:** X9, X10.

**FAQ**

| Question | Answer |
|---|---|
| Logged-in investors creating their own KYC? | Their form carries the investor (PR #2031); the guard only fires when it is blank |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace investor_kycs_controllers {
        class SignedKycLink {
            <<Concern>>
            +pundit_user()
            -resolve_signed_kyc_link()
            -link_kyc_matches_step?()
            -render_invalid_signed_link()
        }
        class InvestorKycsController {
            <<Controller>>
            +compare_kyc_datas()
            +fetch_ckyc_data()
        }
        class KycDatasController {
            <<Controller>>
            +compare_ckyc_kra()
            +download_ckyc_with_otp()
        }
    }
    namespace investor_kycs_helpers {
        class KycLinkHelper {
            <<Helper>>
            +kyc_link_params()
            +kyc_link_field()
        }
    }
    InvestorKycsController ..|> SignedKycLink
    KycDatasController ..|> SignedKycLink
    InvestorKycsController ..> KycLinkHelper
    KycDatasController ..> KycLinkHelper
```

### Data model and schema changes

N/A — no tables or columns change.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `signed_id` query/form param | Token only; never a user id |
| ② → ⑦ | `@signed_id_user` set, `current_user` = link's person | Only for listed actions |
| ⑦ → ③ | `kyc_params` with `investor_id` (new KYC) | Refuse before save |
| ③ → ④ | `authorize(record)` | Unchanged |
| ③ → ⑤ | existing `CkycKraService` calls | Unchanged |
| ③ → ⑥ | `kyc_link_params` in redirects/renders | Only when ② resolved the request |
| ⑥ → ② | next request carries `signed_id` | — |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| KYC emails with the link (required / reminder / updates requested) | Unchanged | Unchanged (`Investor#notification_users`, tag KYC) | Email | Yes (CustomNotification) | Unchanged | Unchanged |
| CKYC OTP SMS | Lookup step sends OTP (now also from the link) | The investor's registered mobile | SMS by CKYC | No | On | One per OTP request; resend throttle unchanged |
| In-app `UserAlert` progress ("Searching CKYC Data…") | Lookup steps | The acting user (now the link's person) | ActionCable | No | On | Per step |

- Internal users: nothing new or changed. Investors: no new email; the existing link simply works further.

### Cross-cutting concerns

#### Transactions and queries

- The link check adds token verify (no query), KYC find, user find, `shared_link_allowed_for?` (1–2) per request.
- No new writes; existing transactions unchanged.

#### Exception handling and monitoring

- Refusals log `Rejected signed KYC link: <reason>, kyc <id>, action <name>` at info (no token, no PII).

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `core/investor_kycs` | — | ②, ⑥ |
| 2 | Thin controllers | Concern does the link work; actions unchanged | `set_investor_kyc` | ② |
| 3 | Single responsibility | ② resolves links; ⑥ builds URLs | — | ②, ⑥ |
| 4 | Reuse before you add | Token, `find_by_signed_id_for_user`, `current_user` override, policies, 410 page | KYC form link flow | ①②④ |
| 5 | Configuration as data | not needed — no setting | — | — |
| 6 | Explicit state machines | not needed — no new status | — | — |
| 7 | Append-only audit | not needed — no new records | — | — |
| 8 | Background work | not needed — request path unchanged | — | — |
| 9 | Notifications | none added | — | — |
| 10 | UI | No new CSS/components; existing forms | — | ⑥ |
| 11 | Queries and data | ≤ 4 queries per step for the link | — | ② |
| 12 | AI | not needed | — | — |
| 13 | Rollout | No flag: fixes a broken path; ships alone | — | — |
| 14 | YAGNI / DRY | One concern, one helper, two callers each | — | ②⑥ |

#### Performance

- Request-path only; no loops over rows.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Any lookup step with the link | 1 KYC | existing + ≤ 4 | token → one KYC find, one user find | — |
| Review screen with the link | 1 KYC, ≤ 2 registry rows | existing + ≤ 4 | unchanged | — |

- E10 asserts the review screen with the link runs at most 4 queries more than without it.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every action still `authorize`s; Pundit runs as the link's person; `verify_authorized` unchanged | ②③④ | H1, X1 |
| 2 | Tenant isolation | Step's KYC must equal the token's KYC; KycData compared through `investor_kyc_id` | ② | X1, X2 |
| 3 | Mass assignment | Unchanged `permitted_attributes` (record policy) | ③ | existing |
| 4 | No code from data | Token model checked against `SIGNED_ID_ALLOWED_MODELS` and must be `InvestorKyc` | ② | X7 |
| 5 | Injection | No SQL built; ids via `find`/`find_by` | ② | — |
| 6 | Background jobs | N/A — no job | — | — |
| 7 | Files and documents | N/A — no uploads in these steps | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | Purpose-scoped, expiring token (existing); `back_to` stays relative-only (`safe_back_to`) | ①② | X3, X8 |
| 10 | Rate limiting and cost | Existing OTP resend/reuse limits; refused steps make no call | ⑤ | X1, X2 |
| 11 | Audit and logging | `signed_id` filtered in request and redirect logs; refusals logged without token | ② | E9 log check in X1 |
| 12 | Verification | Brakeman clean; `unauthenticated_actions.yml` entries for the KycDatas actions with reasons; security scenarios X1–X8 | ② | features/security drift guard |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | Redirects are path helpers; `back_to` relative only | ③ | existing |
| 16 | Enforce at the endpoint | Mismatch/locked refused in the controller, not only by hidden buttons | ② | X1, X4 |
| 17 | Impersonation | Link requests act as the link's person, never support; `impersonating?` checks unchanged | ② | — |
| 18 | Second person on money | N/A — no money fields | — | — |
| 19 | Verification flags | `verified` stays out of link permits (`may_send_verification_flag?`) | ④ | existing |
| 20 | Security events | Not a security event (no access grant change); refusals logged | ② | — |
| 21 | PII and secrets | `signed_id` already in `filter_parameters`; no new PII | — | — |
| 22 | Emails that carry access | Same 30-day KYC link; reaches only the KYC lookup steps of one open KYC | ①② | X3, X4 |
| 23 | Front end | No new JS; token only in same-origin URLs; Rails `Referrer-Policy: strict-origin-when-cross-origin` keeps it off other sites | ⑥ | — |
| 24 | Inbound and switch-on | N/A — no inbound, no flag | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Fund entity | Awesome Fund | CKYC 1.0 on (CKYC rows) / only KRA on (KRA rows) |
| Investor | SRK | investor entity "SRK", contact Rahul (approved, investor role, no session) |
| KYC 2027 | SRK's KYC | individual, `link_sent`, PAN ABCDE1234F, DOB 16/08/1985 |
| KYC 2028 | Other LP's KYC | same fund, another investor |
| Other user | Priya | investor of another firm, logged in in the same browser (E4, E5) |
| Link | Rahul's link | `InvestorKyc.signed_id_for_user(KYC 2027, Rahul, 30.days)` |
| Fakes | CKYC 1.0 / KRA | `features/support/digio_ckyc_v1.rb`, `kra_lookup_steps` fakes |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | CKYC Next from the link, logged out | CKYC on, one record | open link, PAN + mobile, Next | OTP screen; URL has signed_id | CKYC lookup from the link while logged out | kyc_signed_link_lookup |
| H2 | OTP then Use selected | H1 | right OTP, Use selected | KYC form on the link, addresses filled | OTP and review from the link | kyc_signed_link_lookup |
| H3 | KRA Next and Use selected | only KRA on, found record | open link, PAN + DOB, Next, Use selected | KRA step, then KYC form on the link | KRA lookup and retry from the link | kyc_signed_link_lookup |
| H4 | Continue without from the link | CKYC on | Continue without CKYC | KYC form (or doc upload) on the link | Continue without CKYC/KRA from the link | kyc_signed_link_lookup |
| H5 | Several CKYC records | CKYC returns 2 records | Next, choose record 2 | OTP screen for record 2 | Several CKYC records from the link | kyc_signed_link_lookup |
| H6 | Select CKYC Data | H1 + right OTP | Select CKYC Data | KYC form on the link, name and addresses filled | OTP and review from the link | kyc_signed_link_lookup |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | KRA fix and retry | only KRA on, DOB mismatch | Next, correct DOB, Try again | KRA step with the found record, on the link | KRA lookup and retry from the link | kyc_signed_link_lookup |
| E2 | Back from the KRA step | H3 KRA step | Back | lookup form for KYC 2027 on the link | Back from the KRA step | kyc_signed_link_lookup |
| E3 | Resend OTP | H1, 90 s passed | Resend OTP | new OTP sent, OTP screen on the link | Resend OTP | kyc_signed_link_lookup |
| E4 | Logged in as Priya | Priya logged in | open Rahul's link, Next | OTP screen for KYC 2027; not home page | Logged in as another investor | kyc_signed_link_lookup |
| E5 | Priya without the link | E4 done | open home page | Priya's dashboard | Same browser without the link | kyc_signed_link_lookup |
| E6 | Wrong OTP | H1 | wrong OTP | OTP screen with the error, still on the link | OTP and review from the link | kyc_signed_link_lookup |
| E7 | No mobile on file | CKYC on, fetch without mobile | open fetch step from the link | lookup form on the link with the missing-mobile message | Missing mobile | kyc_signed_link_lookup |
| E8 | Re-fetch on review | H2 review screen | Re-fetch CKYC Data | OTP screen on the link | Re-fetch from the review screen on the link | kyc_signed_link_lookup |
| E9 | Logged-in investor without link | Rahul logged in normally | full CKYC flow | unchanged (existing features pass) | Same browser without the link | ckyc_1_0_lookup (existing) |
| E10 | Query budget | review screen | open with and without link | ≤ 4 more queries with the link | (performance budget) | kyc_signed_link_lookup |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Link on another KYC's lookup submit | Rahul's link | POST compare_kyc_datas for KYC 2028 with the link | 410 "expired or invalid"; KYC 2028 unchanged; no registry call | Link used on another KYC's step | kyc_signed_link_lookup |
| X2 | Link on another KYC's OTP | KYC 2028 has a CKYC row | PUT download_ckyc_with_otp for that row with Rahul's link | 410; no CKYC call | Link used on another KYC's CKYC record | kyc_signed_link_lookup |
| X3 | Expired link | link 31 days old | Next | 410 "expired or invalid" | Expired link | kyc_signed_link_lookup |
| X4 | Submitted KYC | KYC 2027 submitted | Next with the link | KYC page "already been submitted"; KYC unchanged | Submitted KYC | kyc_signed_link_lookup |
| X5 | Contact removed | Rahul's investor access removed | Next with the link | 410 | Contact's access removed | kyc_signed_link_lookup |
| X6 | No link, logged out | — | GET compare_ckyc_kra for KYC 2027 | login page (unchanged) | Same browser without the link | kyc_signed_link_lookup |
| X7 | KPI report token on a KYC step | a KpiReport link | Next with it | 410 | Link used on another KYC's step | kyc_signed_link_lookup |
| X8 | Tampered token | link with one character changed | Next | 410 | Expired link | kyc_signed_link_lookup |
| X9 | New KYC, no investor, Continue without | fund user, blank new KYC form | Continue without KRA | form again, "Investor must be chosen"; no KYC created | Continue without and no investor | kra_lookup_screens |
| X10 | API, no investor | API caller | POST compare_kyc_datas.json without investor | 422 naming the investor; no KYC | API call without an investor | kra_lookup_screens |

### Testing

- Cucumber only. New `features/kyc/kyc_signed_link_lookup.feature` + `features/step_definitions/kyc/kyc_signed_link_steps.rb`, reusing the CKYC 1.0 fake (`digio_ckyc_v1.rb`), KRA fakes and `submit_put_directly`.
- X9, X10 go in `features/kyc/kra_lookup_screens.feature`; the security drift guard (`security_surface_drift_guard.feature`) checks the allowlist.
- Each scenario carries a `# H1 — …` comment; code comments name the IDs they implement.

### Risks and open questions

- A missed URL drops a step to the login page → one scenario per screen (H1–H6, E1–E8) walks every button.
- `signed_id` echoed into a non-flow link → `kyc_link_params` only returns it after ② resolved the request.
- Forwarded link triggers paid calls → same limits as a logged-in investor; 30-day life; locked once submitted.
- CKYC 2.0 later goes live → D9: add its four actions to the list then, with scenarios.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | — | — | — |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| link-lookup-qa | staging_in | Request updates on a CKYC-on test KYC; open the email link in a private window; run the QA checklist (qa-checklist.md) with the Digio testbed OTP | Real OTP path can't run in Cucumber | Checklist signed off |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ② (the concern) and D3; then the view diff for ⑥ |
| Any migration or flag? | No |
