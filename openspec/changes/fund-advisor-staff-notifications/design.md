# Fund Advisors Count as Staff — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Tasks](tasks.md). No spec, LLD or QA checklist for
> this small change (`skip_specs: true`, agreed with the user); the worked examples in Part 4 are the contract.

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture) · [What each box does](#what-each-box-does) · [One run, end to end](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Grants](#-grants) · [② Staff of a company](#-staff-of-a-company) · [③ Pickers and checks](#-pickers-and-checks) · [④ Recipient lists](#-recipient-lists) · [⑤ Delivery gate](#-delivery-gate) · [⑥ Inbox and the link](#-inbox-and-the-link)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram) · [Data model](#data-model-and-schema-changes) · [Component contracts](#component-contracts) · [Cross-cutting concerns](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks](#risks-and-open-questions) · [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- One answer to "who is staff of this company": its employees **plus** users holding a Fund Advisor grant on
  it with a staff role. Every internal picker, check and recipient list asks it, instead of reading the
  user's *current* `entity_id`.
- Delivery treats a staff advisor of the record's firm **like an employee of it** (an employee passes the
  delivery gate on the firm match alone), except that a named contact's own opt-out on the folio still wins
  (*changed during the build, B4 — was "judged as if switched in"*)
  (`fix-advisor-own-investor-access`).
- No tables, settings or screens.

### The idea in one picture

```mermaid
flowchart LR
    G["① Grants<br/>advisor · company · roles"]
    S["② Staff of a company<br/>employees + staff-role advisors"]
    P["③ Pickers and checks<br/>assignee, actor, owner"]
    R["④ Recipient lists<br/>approvals, digest"]
    D["⑤ Delivery gate<br/>could they open it<br/>once switched in?"]
    I["⑥ Inbox and the link<br/>email, bell, Switch to"]
    G -- "staff roles" --> S
    S -- "who may be<br/>picked" --> P
    S -- "who is told" --> R
    P -- "task / step<br/>for them" --> D
    R -- "notice for them" --> D
    D -- "send" --> I
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph WHO["Who"]
        EMP["Employee<br/>home = this company"]
        ADV["Fund Advisor<br/>home = advisor firm"]
    end
    subgraph GRANT["The grant"]
        GR["Grant on this company<br/>allowed roles + fund access"]
    end
    subgraph RULE["The rule"]
        ST["Staff of this company"]
        PE["Delivery gate<br/>staff = emailed like employees"]
    end
    EMP --> ST
    ADV --> GR
    GR -- "has a staff role" --> ST
    GR --> PE
    PE -- "judges delivery" --> ST
```

- **Who:** employees belong to one company; advisors belong to their own firm and work in others through grants.
- **The grant:** per company, what the advisor may do there.
- **The rule:** staff = employees ∪ staff-role advisors; staff advisors pass the delivery gate as employees do.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Employee | User whose home is this company | Priya at Acme | `users.entity_id` (never switches) |
| Fund Advisor | User of another firm with a grant on this company | Frank (MAG) on Acme | `investor_advisors` (entity = Acme) |
| Grant | The advisor's permission record on one company | Acme → Frank: employee, approver | `investor_advisors.allowed_roles`, `permissions` |
| Switched into | Where the advisor works right now | Frank in Birch | `users.entity_id`, `users.investor_advisor_id` |
| At home | Advisor not switched into any grant | Frank in MAG | `users.entity_id = advisor_entity_id` |
| Staff role | A grant role that makes the advisor team: `employee`, `approver`, `company_admin` | Frank's Acme grant | `investor_advisors.allowed_roles` |
| Staff of a company | Employees ∪ advisors with an active staff-role grant there | Acme: Priya, Raj, Bob, Frank, Maggie | Not stored (② works it out) |
| Role in a company | Employee: their roles; advisor: their grant's allowed roles there | Frank: approver in Acme, company admin in Birch | `roles` / `allowed_roles` |
| Switched persona | Read-only in-memory copy of the advisor as if switched into a grant | Frank-as-Acme | Not stored (`User#switched_persona`) |
| Active grant | Grant not deleted, on an active company, for an active user | — | `investor_advisors`, `entities.active`, `users.active` |

#### Staff of a company

- **What:** the people a company's internal screens and emails treat as its team.
- **Why:** today "team" means "`entity_id` is this company right now", which drops every advisor switched elsewhere.

| Kind | Staff? | Example |
|---|---|---|
| Employee | Yes, as today | Priya, Raj |
| Advisor, grant with employee / approver / company_admin | **Yes, new**, wherever switched | Bob, Frank, Maggie |
| Advisor, grant with rm only | No | Rita |
| Advisor, grant with investor only (acts for an LP) | No | Dana |
| Advisor whose grant is deleted, company inactive, or user deactivated | No | Ian (deactivated) |
| User of an unrelated firm | No | Carl (Cedar) |

**What it does NOT cover:** access. Opening, editing and approving are still decided by the policies against the
user's current persona. An advisor must switch in to act.

```mermaid
sequenceDiagram
    actor B as Bob (preparer)
    participant App as CapHive (Acme)
    actor F as Frank (in Birch)
    B->>App: Request approval on Call #7
    App->>App: approvers = staff of Acme with role approver in Acme and fund edit
    App-->>F: email + bell (Frank is staff of Acme)
    F->>App: opens link (still in Birch)
    App-->>F: Access Denied + Switch to Acme Ventures
    F->>App: switches, approves
```

**Rules**
- Role in a company is read from that company only: employee roles for employees, the grant's `allowed_roles` for advisors.
- A user is listed once, even when switched into the company (then both the employee and grant paths match).
- Deleting a grant removes the advisor from ② immediately; past tasks keep their assignee.

### Walkthrough: one example, start to finish

Frank (MAG) holds grants on Acme (employee, approver; Acme Fund I edit) and Birch (employee, company_admin). He
spends the morning switched into Birch. Bob (MAG, Acme employee grant) prepares Acme Call #7.

Legend: ✓ done · ● we are here: waiting on this, not done yet · ○ not started.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mon 09:00 | Priya opens Workflow Templates and picks Frank as "Manager review" actor | the pickers (③) ask staff of a company (②), which reads grants (①); Frank is listed "(Fund Advisor)" | ✓&nbsp;Template&nbsp;saved |
| 2 | Mon 10:00 | Bob creates Call #7 and a task "Review Call #7" for Frank | the task check (③) accepts Frank as staff (②) | ✓&nbsp;Create&nbsp;call<br>**●&nbsp;Request&nbsp;approval** |
| 3 | Mon 10:00 | Task email queued for Frank | the delivery gate (⑤) builds Frank-as-Acme and asks TaskPolicy#show?: true | ✓&nbsp;Task&nbsp;email&nbsp;sent |
| 4 | Mon 10:05 | Bob presses Request approval | recipient lists (④): Acme approvers with Acme Fund I edit = Priya, Frank | Flash "Approval requested from Priya Shah and Frank Stevens." |
| 5 | Mon 10:06 | Raj edits the call's due date by mistake, then undoes it | no approval existed yet, so nothing is withdrawn | Same as row 4 |
| 6 | Mon 10:30 | Frank opens the email link while in Birch | inbox and the link (⑥): Access Denied with **Switch to Acme Ventures** | ●&nbsp;Approve&nbsp;call |
| 7 | Mon 10:31 | Frank switches and approves | CapitalCallPolicy#approve? with his Acme roles | ✓&nbsp;Request&nbsp;approval<br>✓&nbsp;**Approve&nbsp;call** |
| 8 | Fri 07:00 | Weekly digest | recipient lists (④): Acme staff tagged "Tasks" includes Maggie (in Birch) | Maggie gets Acme's digest |
| 9 | Fri 07:00 | Ian (deactivated) would have been tagged too | staff of a company (②) drops inactive users | Ian gets nothing (stall avoided: no bounce) |

```
Frank's inbox (Mon 10:05, switched into Birch)
 ✉ Acme Capital Call #7 (Acme Fund I) needs your approval      Acme Ventures
 ✉ New task: Review Call #7                                     Acme Ventures
 ✉ Action required: Manager review – Acme Capital Call #7       Acme Ventures
```

**What to notice**
- One rule (②) feeds both the pickers (③) and the recipient lists (④).
- Delivery (⑤) treats Frank as Acme staff, not by where he is now.
- Access never moved: Frank still switches to act (row 6).

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One staff rule | Employees ∪ active staff-role advisors, asked by every internal list | [②](#-staff-of-a-company) |
| 2 | Roles per company | An advisor's role in a company is its grant's, never their current persona's | [②](#-staff-of-a-company) |
| 3 | Deliver like employees | Staff advisors pass the gate as employees do; named-contact opt-out still wins | [⑤](#-delivery-gate) |
| 4 | Access unchanged | Pickers and emails widen; opening still needs a switch | [⑥](#-inbox-and-the-link) |

**FAQ**

| Question | Answer |
|---|---|
| Why not make advisors employees? | A user has one home `entity_id`; MAG people work for many companies |
| Does this widen access? | No. Emails go only to staff the notifier chose, as for employees; opening still needs the switch (⑥) |
| Why is rm not a staff role? | An rm-only grant is a relationship-manager view, not a member of the team. Proposal decision 1 |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    G["① InvestorAdvisor<br/><i>grant: entity, user, allowed_roles</i>"]:::reuse
    S["② EntityStaff<br/><i>staff of a company, role in it</i>"]:::new
    P["③ Task, WorkflowStep,<br/>tasks/_form, TaskFiltersHelper,<br/>WorkflowTemplatesHelper, ImportTask<br/><i>who may be picked</i>"]:::mod
    R["④ MakerCheckerNotices,<br/>WeeklyTaskDigestJob<br/><i>who is told</i>"]:::mod
    D["⑤ NotificationExtensions#email_enabled,<br/>DeliveryMethods::EmployeeWhatsApp<br/><i>send or skip</i>"]:::mod
    I["⑥ Noticed mailers + bell,<br/>WithAuthentication Access Denied<br/><i>email, Switch to</i>"]:::reuse
    G -- "grants for entity" --> S
    S -- "users(entity)<br/>picker_options" --> P
    S -- "with_role(entity, r)<br/>member?" --> R
    P -- "TaskNotifier /<br/>WorkflowNotifier" --> D
    R -- "MakerChecker /<br/>Digest notifiers" --> D
    D -- "deliver" --> I
    click G "#-grants" "Open card ①"
    click S "#-staff-of-a-company" "Open card ②"
    click P "#-pickers-and-checks" "Open card ③"
    click R "#-recipient-lists" "Open card ④"
    click D "#-delivery-gate" "Open card ⑤"
    click I "#-inbox-and-the-link" "Open card ⑥"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged.

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Grants | `InvestorAdvisor` | Holds advisor, company, `allowed_roles` | — | — | [card ①](#-grants) |
| ② | Staff of a company | `EntityStaff` (new service, `core/investors`) | Employees ∪ active staff-role grant holders; role per company | Request / job | Who is staff; does X hold role R here | [card ②](#-staff-of-a-company) |
| ③ | Pickers and checks | `tasks/_form`, `TaskFiltersHelper`, `ImportTask`, `Task` validation, `WorkflowTemplatesHelper#entity_users_for_select`, `WorkflowStep` owner/actor validations | Lists and accepts staff | Request / import job / nightly recurrence | May X be assignee / actor / owner | [card ③](#-pickers-and-checks) |
| ④ | Recipient lists | `MakerCheckerNotices` (`approvers_with_access`, `preparers_with_access`, `switched_off`, `deliver`), `WeeklyTaskDigestJob#recipients` | Picks staff recipients | Request / Friday cron | Who is told | [card ④](#-recipient-lists) |
| ⑤ | Delivery gate | `NotificationExtensions#investor_advisor_show_enabled` (noticed.rb), `EmployeeWhatsApp#deliver` | For an advisor: policy on the switched persona | Delivery job | Send or skip this recipient | [card ⑤](#-delivery-gate) |
| ⑥ | Inbox and the link | Mailers, bell, `WithAuthentication#access_denied_message` | Shows and opens | — | — (unchanged) | [card ⑥](#-inbox-and-the-link) |

### One run, end to end

```mermaid
sequenceDiagram
    actor B as Bob
    participant MC as MakerCheckerNotices
    participant ES as EntityStaff
    participant N as MakerCheckerNotifier
    participant TK as Task after_commit
    participant G as email_enabled
    actor F as Frank (in Birch)
    B->>MC: request(call_7, bob)
    MC->>ES: with_role(acme, :approver)
    ES-->>MC: Priya, Frank
    MC->>MC: with_edit_access, minus preparers
    MC->>N: deliver(Frank), record = Frank
    N->>G: model is the recipient user
    G-->>F: send (unchanged path)
    B->>TK: task for Frank saved
    TK->>G: TaskNotifier, model = task
    G->>G: Frank holds a staff grant on Acme
    G->>G: TaskPolicy(Frank-as-Acme).show? = true
    G-->>F: send
```

### Lifecycles

N/A — no stored or derived status is added; grants, tasks and workflow instances keep their lifecycles.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Tasks › New/Edit › Assigned to | Employees + advisors switched in now | Staff, advisors marked "(Fund Advisor)" | Company users |
| Tasks › filters › Assignee | Same as above | Same as above | Company users |
| Workflow Templates › step › Actors / Owner | Same | Same | Company admins |
| Request approval flash | Names switched-in approvers | Names staff approvers | Preparer |
| Advisor's inbox | Staff emails only while switched in | Wherever switched | Fund Advisors |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Task form | form (existing) | tasks/_form as is | unchanged | — | unchanged | — | — | unchanged | field tooltip on Assigned to: "Includes Fund Advisors of this company" | unchanged |
| Workflow step form | form (existing) | workflow_steps/_form as is | unchanged | — | unchanged | — | — | unchanged | helper text "Only employees…" → tooltip "Employees and Fund Advisors of this organisation" | unchanged |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One `EntityStaff` service answers "staff" and "role here" | Six call sites, one rule |
| D2 | Staff roles = employee, approver, company_admin | Matches what makes a switched advisor team |
| D3 | Advisor's role in a company comes from that grant | Never from the persona they are in |
| D4 | Staff advisors are delivered to like employees | Same rule as employees; a policy-based check refused every company-owned task |
| D5 | No per-company switch | A staff-role grant already means "team" |
| D6 | Leave `entity.employees` alone | It is `dependent: :destroy` and used widely |

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| B1 | `EntityStaff#as_staff(user)` added; `WeeklyTaskDigest` builds its rows for it | The digest's `TaskPolicy::Scope`, `FundDeadlines` and Event scope read the recipient's current `entity_id`, so Acme's digest for an advisor in Birch would have shown Birch's view (H10) |
| B2 | `WeeklyTaskDigest#scope` narrowed to `entity_id = :id OR for_entity_id = :id` | `TaskPolicy::Scope`'s employee arm matches `assigned_to_id` in any firm; an advisor assigned in two firms would see both firms' tasks in each digest (E14) |
| B6 | Magic links re-check the actor: active and `EntityStaff.member?` of the instance's entity (`WorkflowMagicLinkController#verify_magic_link_token`) | Security review: links never expire and submit did not re-check the actor, so a removed advisor (or deactivated employee) could still vote; X6 added |
| B5 | The employee-style pass is limited to staff notices (`BaseNotifier#staff_notice?`, true for TaskNotifier and WorkflowNotifier) | Regression run: investor_kyc_notification_delivery.feature showed KYC emails would reach advisors without KYC access; E16 added |
| B4 | Delivery: staff advisors pass like employees (D4) instead of a `show?` check on the switched persona | `EntityPolicy#update?` refuses every advisor, so company-owned tasks never reached one; user chose "same as employees" |
| B3 | Employees in `EntityStaff.users` keep today's set (inactive employees included in pickers, as `entity.employees`); only advisors are filtered on `active` | Changing who appears for employees was out of scope; recipient lists already filter `active` |

#### D1. One service for "staff"

- **Problem:** six places (task form, filters, import, workflow helper and validations, maker–checker, digest) each read `entity_id` today.
- **Decision:** `EntityStaff.users(entity)` (relation), `.picker_options(entity)`, `.member?(entity, user)`, `.with_role(entity, role)`, `.role?(entity, user, role)`, `.grant_for(entity, user)`.
- **Why:** one rule, one test surface; callers stay one-liners.
- **Not chosen:** a scope on `User` — the rule needs the grant's serialized roles, filtered in Ruby.
- **Where:** `app/packs/core/investors/services/entity_staff.rb`.

#### D2. Which grant roles make staff

- **Problem:** grants may carry `employee`, `approver`, `company_admin`, `rm`, `investor`, `investor_advisor`.
- **Decision:** `EntityStaff::STAFF_ROLES = %w[employee approver company_admin]`.
- **Why:** these are the roles that make a switched-in advisor act as team; `investor` is the LP-advisor kind; rm-only is a relationship view.
- **Not chosen:** any grant at all — would make LP advisors (kind ③) staff of investor entities.
- **Where:** `EntityStaff`.

#### D3. Role per company

- **Problem:** Frank switched into Birch carries Birch's `company_admin`; `has_cached_role?` on him would make him Acme's admin in `with_edit_access`.
- **Decision:** employees → `has_cached_role?`; advisors → `grant.allowed_roles` for that entity.
- **Why:** roles are global in rolify; the grant is the only per-company truth.
- **Not chosen:** a persona per recipient for role checks — ~3 queries each.
- **Where:** `EntityStaff.role?` / `.with_role`; used in `MakerCheckerNotices`.

#### D4. Staff advisors are delivered to like employees

*Changed during the build (B4, decided with the user on 2026-11-23).*

- **Problem:** `email_enabled` lets an employee through on `model.entity_id == recipient.entity_id`; an advisor's `entity_id` is wherever they last switched, so staff emails addressed to them were dropped.
- **Decision:** a new branch `fund_advisor_staff?` = the event is a staff notice (`BaseNotifier#staff_notice?`, true for `TaskNotifier` and `WorkflowNotifier`) and `EntityStaff.member?(model.entity, recipient)`, evaluated after the named-contact guard (`!named_contact_on_folio? && (fund_advisor_staff? || investor_advisor_show_enabled)`).
- **Why:** the same rule employees have; recipients are still chosen by each notifier; one branch, no policy calls.
- **Not chosen:** judging `show?` on `User#switched_persona(grant)` (the first build). `EntityPolicy#update?` refuses every advisor (`!user.investor_advisor?`), so `TaskPolicy#show?` on a company-owned task is false for any advisor persona; the first run showed H5 and E2 failing for that reason.
- **Where:** `NotificationExtensions#email_enabled` / `#fund_advisor_staff?` in `config/initializers/noticed.rb`.

#### D5. No setting

- **Problem:** should a company opt in?
- **Decision:** no. Removing staff roles or deleting the grant is the control.
- **Why:** behaviour matches what the grant already says.
- **Not chosen:** an entity setting — one more thing CS must remember per client.
- **Where:** —

#### D6. `entity.employees` unchanged

- **Problem:** widening the association would be the smallest diff.
- **Decision:** new service; the association keeps meaning "home here".
- **Why:** `has_many :employees, dependent: :destroy` — widening it would make deleting a company destroy advisors' users.
- **Not chosen:** redefining `employees`.
- **Where:** `Entity`.

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse `Investor#notification_users`? | That is the investor-contact path; staff are not contacts |
| Does `as_staff` (the digest's persona) write anything? | No — `User#switched_persona` is `readonly!`, never saved |
| What about the bell while switched elsewhere? | Bell rows are created as today; showing them across companies is G30 |

---

## 3. One card per box

### ① Grants

Unchanged `InvestorAdvisor`. ② reads `entity_id`, `user_id`, `allowed_roles`, and the user's `active` and the entity's `active`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Grant rows | — | Grants per entity |

**Worked examples:** E8, E9, E10.

**FAQ**

| Question | Answer |
|---|---|
| Are deleted grants excluded? | Yes — the same set the persona dropdown offers; a deleted grant is gone from ② |

### ② Staff of a company

New service. Works out staff and roles once per call; callers never read `entity_id` for "team".

| Owns | Reads / receives | Produces |
|---|---|---|
| `STAFF_ROLES`, the staff rule, the role-in-company rule | `entity`, grants for it (1 query), users (1 query) | `users` relation, `picker_options` `[label, id]`, `member?`, `with_role`, `role?`, `grant_for` |

```mermaid
flowchart TD
    U["user, entity"] --> H{"user.entity_id ==<br/>entity.id and<br/>not an advisor here?"}
    H -- "yes" --> EMP["employee:<br/>roles = has_cached_role?"]
    H -- "no" --> GR{"active grant on<br/>entity with a<br/>staff role?"}
    GR -- "yes" --> ADV["advisor staff:<br/>roles = allowed_roles"]
    GR -- "no" --> NO["not staff"]
```

- A switched-in advisor has `entity_id == entity.id`; ② still answers roles from the **grant** (same values a switch gives), so both paths agree and the user is returned once.
- Inactive users excluded; an inactive entity yields employees only (as today) — no advisor staff.

**Worked examples:** H4, H7, E1, E2, E3, E6, E7, E8, E10.

**FAQ**

| Question | Answer |
|---|---|
| Why filter roles in Ruby? | `allowed_roles` is a serialized Array; grants per entity are a handful of rows |
| Group Company parents? | Unchanged: `users_firm?` paths are not touched; ② is per entity |

### ③ Pickers and checks

| Owns | Reads / receives | Produces |
|---|---|---|
| Which users appear and are accepted | ② `picker_options`, `member?` | Options; validation errors |

| Call site | Today | After |
|---|---|---|
| `tasks/_form.html.erb` Assigned to | `task.entity.employees` | `EntityStaff.picker_options(task.entity)` |
| `TaskFiltersHelper` assignees | `entity.employees` | `EntityStaff.picker_options(entity)` |
| `ImportTask` Assignee Email | `entity.employees.find_by(email:)` per row | one `EntityStaff.users(entity)` lookup memoised per import, by email |
| `Task` validation on `assigned_to` | `validate_parent_in_own_firm(:assigned_to)` | `EntityStaff.member?(entity, assigned_to)`, same message "must be in this record's firm"; support exemption kept |
| `WorkflowTemplatesHelper#entity_users_for_select` | `User.where(entity_id: current_user.entity_id)` | `EntityStaff.users(current_user.entity)` (labels via `picker_options`) |
| `WorkflowStep#owner_must_belong_to_entity` | `owner_user.entity_id == template.entity_id` | `EntityStaff.member?`; message "must be staff of this organisation (employees or Fund Advisors)" |
| `WorkflowStep#actors_must_belong_to_entity` | each actor's `entity_id` | `EntityStaff.member?` per actor (one `users` load); "All actors must be staff of this organisation (employees or Fund Advisors)" |

- Recurring task occurrences (nightly) run the same `Task` validation, so they no longer fail for a switched-out advisor (E15).

**Worked examples:** H4, H6, H7, E15, X1, X2, X3, X4.

**FAQ**

| Question | Answer |
|---|---|
| Why keep the task message? | It is the generic parent-firm message used everywhere; staff is still "this firm" |
| Existing steps with actors who switched away? | They now validate, so editing such templates stops failing |

### ④ Recipient lists

| Owns | Reads / receives | Produces |
|---|---|---|
| Who is told | ② `with_role`, `role?`, `member?`, `users` | Recipient arrays |

| Call site | Today | After |
|---|---|---|
| `approvers_with_access` | `User.where(entity_id:)` + `has_cached_role?(:approver)` | `EntityStaff.with_role(entity, :approver)` |
| `preparers_with_access` | `where(id:, entity_id:)` | `EntityStaff.users(entity).where(id: preparer_ids)` |
| `with_edit_access` admin partition | `has_cached_role?(:company_admin)` | `EntityStaff.role?(entity, user, :company_admin)`; others need fund `AccessRight` with update (advisors hold personal rights in the fund company) |
| `switched_off` recipients | `User.where(entity_id:)` admins/approvers | `EntityStaff.with_role` for both roles, minus actor |
| `deliver` guard | `user.entity_id == record.entity_id` | `EntityStaff.member?(record.entity, user)` |
| `WeeklyTaskDigestJob#recipients` | `entity.employees.active.with_tag` | `EntityStaff.users(entity).with_tag`; `user_id` override scoped the same |

- Maker–checker header comment "never investors, advisors…" becomes "never investors, investor-only advisors, another firm or support" (D2).

**Worked examples:** H1, H2, H3, H10, E3, E4, E5, E6, E14, X5.

**FAQ**

| Question | Answer |
|---|---|
| Two digests for a two-company advisor? | Yes, one per company with items (E14 shows the scoping) |
| Throttle per record unchanged? | Yes — D11 throttle reads events, not recipients |

### ⑤ Delivery gate

| Owns | Reads / receives | Produces |
|---|---|---|
| Send/skip per recipient | notification model, recipient, ② `grant_for` | boolean |

```mermaid
flowchart TD
    A["email_enabled"] --> B{"model.entity_id ==<br/>recipient.entity_id?"}
    B -- "yes" --> Y["send"]
    B -- "no" --> C{"folio email<br/>switch on?"}
    C -- "yes" --> Y
    C -- "no" --> D{"named contact<br/>on folio?"}
    D -- "yes" --> N["skip"]
    D -- "no" --> S{"staff notice and<br/>staff of entity? (new)"}
    S -- "yes" --> Y
    S -- "no" --> E{"grant on model<br/>entity?"}
    E -- "no" --> N
    E -- "yes" --> F{"policy(recipient)<br/>.show?"}
    F -- "yes" --> Y
    F -- "no" --> N
```

- New branch only after the entity match and folio switch fail, and never for a named contact; employee and investor paths unchanged.
- `EmployeeWhatsApp#deliver`: `employee = recipient.entity_id == entity.id` → `EntityStaff.member?(entity, recipient)`.
- No policy call in the new branch; the existing advisor branch keeps its error handling.

**Worked examples:** H5, H8, H9, E1, E11, E12, E13, E16.

**FAQ**

| Question | Answer |
|---|---|
| Cost? | Persona ≈ 3 queries + 1 grant read, only for advisor recipients the first checks rejected, in the delivery job |
| Could the persona see more than a real switch? | No — it is built by the same code as the Access Denied hint, mirroring `InvestorAdvisor#switch` |

### ⑥ Inbox and the link

Unchanged. Links open with the current persona; Access Denied offers **Switch to …** (`WithAuthentication#access_denied_message`).

**Worked examples:** H11, X5.

**FAQ**

| Question | Answer |
|---|---|
| Should the link switch automatically? | Out of scope (G30); switching is POST-only by design |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace core_investors {
        class EntityStaff {
            <<Service>>
            +STAFF_ROLES
            +users(entity) Relation
            +picker_options(entity) Array
            +member?(entity, user) bool
            +with_role(entity, role) Array
            +role?(entity, user, role) bool
            +grant_for(entity, user) InvestorAdvisor
        }
        class InvestorAdvisor {
            <<Model>>
        }
    }
    namespace core_tasks {
        class Task {
            <<Model>>
            -validate assigned_to staff
        }
        class ImportTask {
            <<Service>>
        }
        class WeeklyTaskDigestJob {
            <<Job>>
        }
    }
    namespace core_workflow_templates {
        class WorkflowStep {
            <<Model>>
            -owner_must_belong_to_entity
            -actors_must_belong_to_entity
        }
    }
    namespace funds_maker_checker {
        class MakerCheckerNotices {
            <<Service>>
        }
    }
    namespace core_notifications {
        class NotificationExtensions {
            <<Concern>>
            +email_enabled
        }
        class EmployeeWhatsApp {
            <<DeliveryMethod>>
        }
    }
    EntityStaff --> InvestorAdvisor
    Task --> EntityStaff
    ImportTask --> EntityStaff
    WeeklyTaskDigestJob --> EntityStaff
    WorkflowStep --> EntityStaff
    MakerCheckerNotices --> EntityStaff
    NotificationExtensions --> EntityStaff
    EmployeeWhatsApp --> EntityStaff
```

### Data model and schema changes

N/A — no tables, columns or indexes change. Reads `investor_advisors (entity_id)` (indexed) and `users.id`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | grants where `entity_id = entity.id`, user active, entity active | ② reads only |
| ② → ③ | `users(entity)`, `picker_options(entity)`, `member?(entity, user)` | ③ never reads `entity_id` for "team" |
| ② → ④ | `with_role(entity, role)`, `role?(entity, user, role)`, `member?` | roles per company only |
| ③ → ⑤ | `TaskNotifier` / `WorkflowNotifier` `deliver_later(user)` | unchanged |
| ④ → ⑤ | `MakerCheckerNotifier` / `WeeklyTaskDigestNotifier` with `record: user` | unchanged |
| ⑤ → ⑥ | send / skip | ⑤ never changes what ⑥ authorizes |

### Cross-cutting concerns

#### Transactions and queries

N/A — read-only lookups; no new writes or transactions.

#### Exception handling and monitoring

| Failure | Who is alerted | Detail |
|---|---|---|
| Policy raises on the persona check | Developers via `ExceptionNotifier` (existing `investor_advisor_show_failure_report`) | Recipient's email skipped; others unaffected |
| `switched_persona` returns nil in the digest (entity gone) | Nobody | Digest built for the user as is |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | `EntityStaff` in `core/investors`; tasks, workflow, maker_checker already depend on core | `InvestorAdvisor` in the same pack | ② |
| 2 | Thin controllers | No controller changes | — | — |
| 3 | Single responsibility | ② answers one question | — | ② |
| 4 | Reuse before you add | `User#switched_persona` (digest), existing `email_enabled` branches | fix-advisor-own-investor-access | ④⑤ |
| 5 | Configuration as data | Not needed — the grant is the configuration (D5) | — | — |
| 6 | State machines | Not needed — no status | — | — |
| 7 | Append-only audit | Not needed — no records written | — | — |
| 8 | Background work | Digest and deliveries already jobs | WeeklyTaskDigestJob | ④⑤ |
| 9 | Notifications | Same notifiers; one place decides staff | MakerCheckerNotices | ④ |
| 10 | UI | Label "(Fund Advisor)" in existing selects; tooltips | tasks/_form | ③ |
| 11 | Queries and data | 2 queries per lookup, memoised per call; no large tables | — | ② |
| 12 | AI | Not needed — no AI | — | — |
| 13 | Rollout | Everywhere at release; behaviour follows existing grants | — | — |
| 14 | YAGNI / DRY | One service, six callers | — | ② |

#### Performance

- Grants per entity: tens of rows; users: one `IN` query. No per-row lookups in pickers.
- The import was already per-row `find_by`; now one load per import, then a Hash by lowercase email.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Task form (Assigned to) | 5–200 staff | today's + 2 | grants + users once | role per option |
| Task index filters | 5–200 | today's + 2 | same | same |
| Workflow step form | 5–200 | today's + 2 | memo per request | same |
| Task import | 1–2,000 rows | today's − (rows − 2) | one staff load + email Hash | `find_by` per row |
| Request approval | 1–50 approvers | today's + 1 | grants once | role per user (Ruby) |
| Weekly digest, per entity | 1–200 recipients | today's + 2 | `users(entity).with_tag` | — |
| Delivery job, per advisor recipient | 1 | today's + ≤ 4 | grant + persona | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new actions; policies unchanged. Magic links (no login) now re-check that the actor is still active staff | ⑤⑥ | H11, X5, X6 |
| 2 | Tenant isolation | Staff only via a grant on *that* entity; roles per company | ② | E3, X1, X2, X3 |
| 3 | Mass assignment | No new params | — | N/A — no form fields added |
| 4 | No code from data | Roles compared to `STAFF_ROLES` allowlist | ② | E6, E7 |
| 5 | Injection | Bound `where` only | ② | N/A — no interpolation |
| 6 | Background jobs | Digest and deliveries re-read grants at run time | ④⑤ | E9 |
| 7 | Files and documents | No uploads | — | N/A — no files |
| 8 | AI / LLM | No AI | — | N/A — no AI |
| 9 | Webhooks, tokens, links | Email links unchanged | ⑥ | H11 |
| 10 | Rate limiting and cost | Maker–checker throttle unchanged | ④ | N/A — no new endpoint |
| 11 | Audit and logging | No new records; existing skip logs keep ids only | ⑤ | N/A — nothing audited changes |
| 12 | Verification | Brakeman + bundler-audit; direct requests in X1–X3, X5 | — | X1–X5 |
| 13 | Stored paths | — | — | N/A — none |
| 14 | File names | — | — | N/A — none |
| 15 | Hosts and URLs | Links built as today | ⑥ | N/A — unchanged |
| 16 | Enforce at the endpoint | Same `EntityStaff.member?` in the form list, model validation and import | ③ | X1, X2, X3, X4 |
| 17 | Impersonation | Support exemption on task assignee kept as is | ③ | N/A — unchanged |
| 18 | Second person on money | Preparer exclusion unchanged for advisors | ④ | E5 |
| 19 | Verification flags | None touched | — | N/A — none |
| 20 | Security events | No role grants change here | — | N/A — grants are edited elsewhere |
| 21 | PII and secrets | None added | — | N/A — none |
| 22 | Emails that carry access | Same emails and links employees get; only staff pass the gate; links still need the switch | ⑤ | E11, X5 |
| 23 | Front end | Labels rendered with `options_for_select` (escaped) | ③ | X1 (name with HTML shown as text) |
| 24 | Inbound and switch-on | No inbound; no flag | — | N/A — none |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| GP entity | Acme Ventures | Investment Fund; maker–checker on; workflow templates on; weekly digest on; WhatsApp on |
| Funds | Acme Fund I, Acme Fund II | — |
| GP entity | Birch Capital | Investment Fund; digest on |
| Other firm | Cedar Partners | Carl, employee |
| Advisor firm | Meritage Accounting Group | Investor Advisor type |
| Employees | Priya (Acme company_admin, approver), Raj (Acme employee) | — |
| Advisors | Bob: Acme [employee], Fund I edit | switched into Birch |
| | Frank: Acme [employee, approver], Fund I edit; Birch [employee, company_admin] | switched into Birch; phone, WhatsApp on |
| | Maggie: Acme [employee], Birch [employee]; tagged "Tasks" | switched into Birch |
| | Rita: Acme [rm] · Dana: Acme [investor] · Ian: Acme [employee, approver], user inactive | — |
| Call | Acme Capital Call #7, Acme Fund I | prepared by Bob |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Request approval asks a switched-out advisor approver | Frank in Birch | Bob requests approval on Call #7 | Flash "Approval requested from Priya Shah and Frank Stevens."; Frank gets email + bell | — | fund_advisor_staff_notifications |
| H2 | Approval withdrawn reaches advisors | Priya approved Call #7; Frank, Bob in Birch | Raj changes the call amount | Frank (checker) and Bob (preparer) get "Approval of … was withdrawn…" | — | fund_advisor_staff_notifications |
| H3 | Maker–checker turned off reaches advisor approver | Frank in Birch | Priya turns maker–checker off | Frank gets the notice; Bob (employee only) doesn't | — | fund_advisor_staff_notifications |
| H4 | Task picker lists and accepts an advisor | Frank in Birch | Priya opens New Task at Acme, picks "Frank Stevens (Fund Advisor)", saves | Task saved, assigned to Frank | — | fund_advisor_staff |
| H5 | Task email reaches a switched-out advisor | Frank in Birch | H4's task is saved | TaskNotifier email delivered to Frank | — | fund_advisor_staff_notifications |
| H6 | Task import assigns an advisor | — | Acme imports a task row with Assignee Email = Frank's | Task assigned to Frank; no error | — | fund_advisor_staff |
| H7 | Workflow actor and owner lists include advisors | Frank, Bob in Birch | Priya edits a step: owner Frank, actors Frank + Bob; saves | Step saved | — | fund_advisor_staff |
| H8 | Workflow step email and reminder reach the advisor | H7 template on Call #7; Frank in Birch | The step becomes active; 2 days pass, reminder job runs | Frank gets "Action required: …" then "Reminder: …" | — | fund_advisor_staff_notifications |
| H9 | Workflow WhatsApp reaches the advisor | Template "Send WhatsApp" on | The step becomes active | Employee WhatsApp sent to Frank | — | fund_advisor_staff_notifications |
| H10 | Digest reaches a switched-out advisor | Maggie in Birch; 2 delayed Acme tasks for her | Friday digest runs | Maggie gets Acme's digest counting 2 delayed | — | fund_advisor_staff_notifications |
| H11 | Email link → switch → approve | H1 done; Frank in Birch | Frank opens the link, clicks **Switch to Acme Ventures**, approves | Call #7 approved by Frank | — | fund_advisor_staff_notifications |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Switched-in advisor counted once | Frank switched into Acme | Picker opened; request approval; task saved | Frank listed once; one approval email; one task email | — | fund_advisor_staff_notifications |
| E2 | Advisor at home | Frank at home (MAG) | Request approval; task saved | Frank asked and emailed as in H1/H5 | — | fund_advisor_staff_notifications |
| E3 | Roles per company, not persona | Frank in Birch (company_admin there); his Acme Fund I access removed | Request approval on Call #7 | Frank not asked (not treated as Acme admin); Priya asked | — | fund_advisor_staff_notifications |
| E4 | Employee-only grant isn't a checker | Bob [employee] on Acme | Raj requests approval on a call Raj prepared | Bob not asked | — | fund_advisor_staff_notifications |
| E5 | Advisor preparer not asked | Frank prepared Call #8 | Frank requests approval | Only Priya asked | — | fund_advisor_staff_notifications |
| E6 | rm-only grant is not staff | Rita [rm] | Task picker; digest (Rita tagged Tasks) | Rita absent; no digest | — | fund_advisor_staff |
| E7 | Investor-only grant is not staff | Dana [investor] | Task picker; workflow actor list | Dana absent from both | — | fund_advisor_staff |
| E8 | Inactive user excluded | Ian inactive | Picker; request approval | Ian absent; not asked | — | fund_advisor_staff |
| E9 | Grant deleted after assignment | Task assigned to Frank; Priya deletes Frank's Acme grant | Task details edited and saved; picker opened | Saves (assignee unchanged); no email to Frank; Frank not in picker | — | fund_advisor_staff_notifications |
| E10 | Inactive company | Acme set inactive | Staff of Acme worked out | Employees only; no advisors | — | fund_advisor_staff |
| E11 | Only staff advisors pass the delivery gate | Dana has an investor-only grant on Acme | A task notice is addressed to Dana | Not emailed | — | fund_advisor_staff_notifications |
| E12 | Named-contact opt-out still wins | MAG is an LP in Acme Fund I; Frank its contact with email off | A document for MAG's folio is sent | Frank not emailed (unchanged) | — | fund_advisor_staff_notifications |
| E13 | Template "Send email" off | Template email off | Step activates | No email to Frank (bell row only) | — | fund_advisor_staff_notifications |
| E14 | Two companies, two scoped digests | Maggie tagged; Acme 2 delayed, Birch 1 delayed | Friday digest | Two digests: Acme (2), Birch (1) | — | fund_advisor_staff_notifications |
| E15 | Recurring task occurrences for an advisor | Weekly recurring task assigned to Frank; Frank in Birch | Nightly recurrence job runs | Occurrences created for Frank | — | fund_advisor_staff |
| E16 | Staff advisors keep the KYC access check | Bob is staff of Acme with no KYC access or fund access | A KYC updated notice is addressed to Bob | Not emailed (the employee-style pass covers task and workflow notices only) | — | fund_advisor_staff_notifications |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Unrelated firm user refused as assignee | Carl (Cedar); a staff name containing `<b>` | Picker opened; direct POST task with `assigned_to_id` = Carl | Carl absent; HTML name shown as text; "Assigned to must be in this record's firm" | — | fund_advisor_staff |
| X2 | Investor-only advisor refused as actor | — | Direct POST step with actor Dana | "All actors must be staff of this organisation (employees or Fund Advisors)" | — | fund_advisor_staff |
| X3 | Non-staff owner refused | — | Direct POST step with owner Carl | "Owner user must be staff of this organisation (employees or Fund Advisors)" | — | fund_advisor_staff |
| X4 | Import with a non-staff assignee | — | Task import row with Carl's email | Row fails "Assignee not found: carl@cedar.example" | — | fund_advisor_staff |
| X5 | Access unchanged from another persona | Frank in Birch | Direct POST approve on Call #7 | Access Denied; call stays unapproved | — | fund_advisor_staff_notifications |
| X6 | A workflow link stops working when the advisor is no longer staff | Frank and Bob are actors; Frank's Acme grant is deleted after the step started | Each answers with the emailed link | Bob's vote is recorded from Birch; Frank's link is refused (invalid page) and nothing is recorded | — | fund_advisor_staff_notifications |

### Testing

- Cucumber only: `features/advisor/fund_advisor_staff.feature` (② ③, phase 1) and
  `features/advisor/fund_advisor_staff_notifications.feature` (④ ⑤ ⑥, phase 2).
- Reuse advisor setup and switch steps from `features/step_definitions/investor_advisor_own_investor_access_steps.rb`
  and maker–checker steps; mail assertions via the existing email steps. Delivery jobs run inline.
- Every scenario carries `# <ID> — <path>`; code comments name the IDs they implement.

### Risks and open questions

- Advisors start receiving many more emails after release → mitigation: release note to firms with advisors; the grant is the control (D5).
- A policy's `show?` assumes the user's own entity in an unexpected way and raises on the persona → existing `ExceptionNotifier` report, email skipped.
- Picker lists grow for administrators with many people → labels mark advisors; volume is tens.

No open questions.

### Post-deploy steps

None — no flags, data changes or migrations; behaviour follows existing grants from release.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | `EntityStaff` (②), then the `email_enabled` branch (⑤) |
| Why no LLD? | Agreed with the user for this small change; file-level detail is in tasks.md |
