# Audit trail shows other clients' changes and hides the client's own — Report

> **Audience:** The developer fixing this, and the reviewer checking the fix.
> **Companion document:** [Tasks](tasks.md)

> **Planning phase — no code changes.** This document diagnoses the bug and plans the fix.
> Implementation happens later, in the tasks phase.

> **Evidence, not guesses.** Every claim in Root Cause carries a `file.rb:LINE` you have opened.
> Those line numbers are **as of `16db996955`**. The fix deletes the lines they point at, so read
> them with `git show 16db996955:<path>`.

---

## Summary

- The Audits screen, its Excel download and the admin audit list choose rows by **who made the
  change** (the user's current colleagues), not by **which client owns the changed record**.
- Users who switch entity (advisors) carry their history with them. So client A's admins see changes
  to **client B's records, with B's values**, and A's own records are missing every change made by
  LPs, CapHive support or background jobs: 49% of commitment history on the prod copy.

---

## The Feature — how it is meant to work

### The idea

- Every change to an audited record (53 models today) is written as one `audits` row by the `audited`
  gem. The row holds who did it, what changed (before → after) and when.
- A client's people review that history in two places:
  - **On a record's page:** the `AuditTrail` panel shows that one record's history.
  - **Audit Trail menu:** `/audits` lists the history of the client's records, with filters,
    one-record mode (`?auditable_type=&auditable_id=`) and an Excel download emailed by a job.
- CapHive staff see the same rows under **Admin → Audits** (`/admin/audited/audits`).
- The promise behind it: **a client sees the full history of its own records, and nothing of any
  other client's.**

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Audit | One recorded change to one record | "Commitment 9001: units 100 → 120" | `audits` row |
| Auditable | The record that changed (polymorphic) | `CapitalCommitment` 9001 | `audits.auditable_type`, `auditable_id` |
| Actor | Who made the change | Meera, an LP, a support user, or none (a job) | `audits.user_id` (nil for jobs) |
| Owning entity | The client the auditable belongs to | Golden Angels (18) | the auditable's `entity_id` |
| Company admin | A client user who may see the whole client's audit list | Golden Angels' admin | role `company_admin` |
| Advisor switch | An advisor user moves between client entities | Asha: Golden Angels ↔ Blue Peak | `users.entity_id` (saved on each switch) |
| Support user | CapHive staff, recorded as the actor when acting for a client | support@… | `Audited.current_user_method` |
| Group Company | An entity whose users see their child entities | a holding group | `entities` parent/child |

- **Actor and owning entity are different things.** An LP changes the GP's KYC record; a job changes a
  commitment; an advisor from another firm edits a commitment. The owner is always the record's entity.
- **`users.entity_id` is the user's entity *now*.** It changes every time an advisor switches.
- **Auditables almost all carry `entity_id`.** 48 of the 53 audited types do; `Entity` audits are owned
  by the entity itself; `FaqEntry` is CapHive-wide.

### How it fits together

```mermaid
sequenceDiagram
    actor U as GP admin
    participant C as AuditsController
    participant P as AuditPolicy::Scope
    participant DB as audits
    participant J as AuditDownloadJob

    U->>C: GET /audits (filters)
    C->>P: policy_scope(Audit)
    P->>DB: rows owned by my client
    DB-->>C: audits
    C-->>U: list / one-record history
    U->>C: Download
    C->>J: perform_later(params, user)
    J->>P: same scope
    J-->>U: Excel by email
```

| Part | Responsibility | Talks to |
|---|---|---|
| `Audited` gem (`write_audit`) | Writes one row per change | every audited model |
| `AuditPolicy::Scope` | Decides which rows a client user may see | `AuditsController`, `AuditDownloadJob` |
| `AuditsController#index` | List, filters, one-record mode, download trigger | the scope, `audits/index` views |
| `AuditDownloadJob` | Builds and emails the Excel | the same scope |
| `Audited::AuditPolicy` | Admin list and show for CapHive staff | `Admin::Audited::AuditsController` |
| `AuditTrail` component | One record's history on its own page | `record.own_and_associated_audits` |

### What it rests on

- The scope must **filter by owning entity**, the same tenant rule as every other screen (`BaseScope#resolve`).
- The owning entity must be **knowable from the audit row** without a polymorphic join per type.
- Support staff see only clients **mapped to them with support enabled** (`BaseScope#resolve_admin`).

---

## Symptom

| | |
|---|---|
| **What the user sees** | Audit Trail lists changes to records of another client; changes by LPs, support or jobs to the client's own records are missing |
| **Reproduce** | 1. Advisor Asha switches into Blue Peak and edits a Blue Peak commitment. 2. She switches back to Golden Angels. 3. Golden Angels' admin opens **Audit Trail**: Asha's Blue Peak edit is listed, with its values. |
| **Who is affected** | Any client with a switching advisor (leak); every client (missing history); support users see every client in Admin → Audits |
| **How often** | Every time; deterministic |
| **Since when** | Since `AuditPolicy::Scope` was written; no error is ever raised |

**Measured on the prod copy (2026-12-05, read-only):**
- 192 users have switched entity at least once.
- Their audits on **other clients'** records: **527** on `CapitalCommitment` (12 users, 6 clients) and
  **328** on `Investor` (17 users, 10 clients). Each is visible to the current client's admins.
- Commitment history: 26,281 audits. 4,659 have no actor (jobs) and 8,181 have an actor from another
  entity, so **12,840 (49%) never reach the owning client's Audit Trail**.

---

## Root Cause

- **The scope is by actor, not owner.** `app/packs/core/base/policies/audit_policy.rb:3-8`:
  - company admin: `where(user_id: user.entity.employees.pluck(:id))`;
  - everyone else: `where(user_id: user.id)`.
- **Nothing on the row says who owns the record.** `audits` has no `entity_id` (`db/schema.rb:780-800`),
  so the scope had nothing better to filter on.
- **"Employees" are the users in the entity *now*.** `entity.rb:149` `has_many :employees` (by
  `users.entity_id`), and an advisor switch saves `entity_id`: `investor_advisor.rb:155` and `:161`
  (switch), `:173` and `:177` (revert). Every audit the advisor ever made follows them to whichever
  client they are in. → **A2 leak**
- **Non-actor changes never match.** Jobs write `user_id` nil; LPs and support users are not employees
  (`config/initializers/audited.rb:1` records the support user via
  `with_authentication.rb:263-265`). → **A3 missing history**
- **Both entry points share the scope.** `audits_controller.rb:6` (`policy_scope`) and the
  one-record filters at `:8-9` run *inside* it. `audit_download_job.rb:6` uses
  `AuditPolicy::Scope` directly.
- **Admin is unscoped for support.** `base_scope.rb:16-17` returns the whole table for
  `Audited::AuditPolicy::Scope`. `audited/audit_policy.rb:10-11` allows `index?` to any support user,
  and `:14` makes `show?` `true` for any audit. Support users get past
  `admin/application_controller.rb:21`, so any support user sees every client's audits, mapped or
  not. → **A4**

**Why it was hard to see:**
- The **per-record panel is correct.** `AuditTrail` reads `record.own_and_associated_audits`
  (`audit_trail.rb:37-38`), so record pages show complete history and nobody suspected the list.
- The leak needs a **switched advisor**, and the leaked rows look like normal colleague edits.
- Missing rows raise nothing; an empty list looks like "no changes".
- The test fixture repeats the assumption: "The audit trail lists audits by the firm's employees"
  (`features/security/step_definitions/stored_and_reflected_xss_steps.rb:157`).

---

## Blast Radius

| Also touches this code | Does this fix change it? | Needs checking |
|---|---|---|
| `AuditsController#index` (list, one-record mode, filters) | Yes: rows by owner | H1–H3, E1, X1–X3 |
| `AuditDownloadJob` (Excel email) | Yes: same scope | H4, X4 |
| `audits/index.html.erb`, `index.xlsx.axlsx` | No | H1, H4 |
| Audit Trail menu link (`modernize/_company_menus.html.erb:139`) | No (more rows now) | H2 |
| "Audit Trail" on deleted records (`layouts/deleted_index.html.erb:102`) | No (now full history) | E3 |
| Ledger journal audit link (`fund_ledger_journals/show.html.erb:133`) | No | H1 pattern |
| `AuditTrail` component on record pages | No | regression run |
| `Admin::Audited::AuditsController` + `Audited::AuditPolicy` | Yes: support limited to mapped clients | X5, X6 |
| `BaseScope#resolve_admin` (other unscoped admin scopes) | Yes: audits removed from its special list; Report/QuickLink unchanged | admin regression |
| Every audit write (53 models, `Audited.audit_class.as_user` in jobs) | Yes: `entity_id` stamped on create | H1, E2 |
| Readers of `.audits` (workflow checks, `with_approval_makers`, incremental allocation, `DevPiiScrubber`) | No | regression run |
| XSS-9 (`Audit.create!` for a colleague) | No (stamp sets entity from the fund) | `stored_and_reflected_xss.feature` |
| Support Assistant `list_record_history` (design only) | No: already record-based | — |

---

## Fix

### How it works today

```mermaid
sequenceDiagram
    actor U as A's admin
    participant C as AuditsController
    participant P as AuditPolicy::Scope
    participant DB as audits

    Note over U: Asha edited B's commitment, then switched to A
    U->>C: GET /audits
    C->>P: policy_scope(Audit)
    rect rgb(253,236,234)
        P->>DB: user_id IN A's current employees
        DB-->>C: Asha's edit of B's record
        DB-->>C: (LP / job / support edits of A: none)
        C-->>U: B's data shown, A's history incomplete
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    actor U as A's admin
    participant C as AuditsController
    participant P as AuditPolicy::Scope
    participant DB as audits

    Note over U: Asha edited B's commitment, then switched to A
    U->>C: GET /audits
    C->>P: policy_scope(Audit)
    rect rgb(232,245,233)
        P->>DB: entity_id = A (stamped from the record)
        DB-->>C: every change to A's records, by anyone
        C-->>U: A's full history, nothing of B
    end
```

**New rows get their owner at write time:**

```mermaid
sequenceDiagram
    participant R as CapitalCommitment 9001
    participant G as Audited write_audit
    participant S as Audit stamp (before_create)
    participant DB as audits

    R->>G: update units 100 → 120
    G->>S: audits.create(attrs)
    S->>S: entity_id = record.entity_id (Entity → its own id)
    S->>DB: insert row with entity_id 18
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| 1 | `audits` has no owner column | **Schema migration:** `entity_id` (bigint, nullable) + index `[entity_id, id]` | `db/migrate/…_add_entity_id_to_audits.rb`; `db/schema.rb`, `db/schema_test.rb` |
| 2 | Owner never recorded | `before_create` stamps `entity_id` from the auditable (`Entity` → own id; none → nil + warn log) | `Audited::Audit` callback, `config/initializers/audited.rb` |
| 3 | Company admin: `user_id IN employees` | `entity_id IN` the user's entity (or child ids for a Group Company) | `AuditPolicy::Scope#resolve` |
| 4 | Others: `user_id = me` (any client) | `user_id = me AND entity_id = my entity` | `AuditPolicy::Scope#resolve` |
| 5 | Admin scope: whole table for support | super → all; support → mapped, support-enabled clients only; others → none | `Audited::AuditPolicy::Scope#resolve_admin`; drop it from `BaseScope#resolve_admin` |
| 6 | Admin `show?` → `true` | super, or the audit's entity is mapped to this support user | `Audited::AuditPolicy#show?` |
| 7 | Old rows have no owner | **One-off rake, run by hand after the deploy** (`EXECUTE=1`): `AuditEntityBackfill` (three passes, below), idempotent (`WHERE entity_id IS NULL`), id-range slices. Not a data migration: ~14 min on the prod copy (task 2.5) | `AuditEntityBackfill` service |
| 8 | No way to check coverage | The same rake without `EXECUTE=1` reports what is left per type | `lib/tasks/audits.rake` `audits:backfill_entity_id` |
| 9 | Fixture comment says "by employees" | Says "owned by the firm" | `stored_and_reflected_xss_steps.rb:157` |
| 11 | Download job applied only `q[]`: a one-record download emailed the firm's whole history, uncapped (now far larger: every job row) | Screen and job share `AuditTrailFilter` (record, user, dates) and the 1000-row cap | `AuditTrailFilter`, `AuditsController`, `AuditDownloadJob` |
| 12 | Backfill pass 1 gave an advisor's old `User` rows the firm they are in today | `User` rows of advisor users skip passes 1 and 3; they stay NULL (E8). ~8k rows on the prod copy | `AuditEntityBackfill::MOVING_OWNER_SCOPES` |
| 13 | A Group Company's own rows (stamped with its id) listed nowhere | Group admins see the group's own id plus its children (E1) | `AuditPolicy::Scope#owner_entity_ids` |
| 10 | `audit.auditable` raises `NameError` for a model removed from the code (Holding, FundingRound, OptionPool, AggregateInvestment: 1,884 rows get an owner from the backfill) | `Audit#auditable` returns nil when the class is gone, like a deleted record | `app/packs/core/base/models/audit.rb` |

- `entity_id` is **not** added to `Audit.ransackable_attributes`. Clients can't filter by it; the scope alone sets it.
- Rows with `entity_id` nil (`FaqEntry`, tables dropped long ago, unrecoverable deletes) **fail
  closed**: visible to super users only.

### Backfill: checked against the prod copy (port 33066, 2026-12-05, read-only)

```mermaid
flowchart LR
    A["audit row<br/>entity_id NULL"] --> P1{"Pass 1<br/>live record?"}
    P1 -- yes --> S1["entity_id = record.entity_id<br/>(Entity → auditable_id)"]
    P1 -- no --> P2{"Pass 2<br/>own YAML has<br/>top-level entity_id?"}
    P2 -- yes --> S2["entity_id = N"]
    P2 -- no --> P3{"Pass 3<br/>a create/destroy row<br/>of the same record has it?"}
    P3 -- yes --> S3["entity_id = N"]
    P3 -- no --> S4["stays NULL<br/>hidden from clients"]
```

- **Pass 1, live record:** per `audits.id` slice, the owner of each ownerless row is looked up through its
  type's model (`unscoped.where(id:).pluck(:id, :entity_id)`, so soft-deleted records count); `Entity` rows
  take `auditable_id`.
- **Pass 2, own YAML:** `audited_changes` is YAML text. Create and destroy rows hold a top-level line
  `entity_id: 6919`. The raw text of the rows pass 1 couldn't resolve is matched with `^entity_id: (\d+)$`;
  nested `  entity_id:` inside `json_fields` is indented and doesn't match. (Planned as MySQL
  `UPDATE … JOIN` / `REGEXP_SUBSTR`; built portably because the test DB is SQLite. See tasks 2.3.)
- **Pass 3, sibling row:** update rows only hold changed fields, so take the owner from a create or
  destroy row of the same `auditable_type` + `auditable_id`.

| Measured | Rows |
|---|---|
| Audit rows (MySQL 8.4.11; ids 1–2,369,094) | 2,336,840 |
| Types whose record still exists for (almost) every row | 48 of 53 |
| `AccountEntry` rows whose entry is gone (allocation reruns) | 490,349 of 500,487 |
| → recovered by pass 2 (own YAML) | 484,667 |
| Other orphan rows recovered by passes 2–3 | ~5,500 (Kpi reports, ratios, documents, KYC, Holding, …) |
| **Unrecoverable → stay NULL** | **~14,100 (0.6%)**: 7,909 deleted `Kpi` (Kpi audits don't record `entity_id`), 5,681 orphan `AccountEntry` updates, 500 `Holding` (model removed), 2 `FundFormula` |

- Read-only timings: the largest per-type join (`AccountEntry`, 500k rows) took 13 s; most types are under 1 s.
  Writes will be slower, and **the update time must be measured on a scratch copy** before merge (task 2.5).
- Unrecoverable rows belong to records that no longer exist (deleted KPIs, rerun ledger entries, a
  removed model). Hiding them costs the client no live record's history.

---

## Verification

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case

All rows land in `features/security/audit_trail_client_scope.feature`. Every When-step drives the
real screen (Audit Trail menu, one-record link, Download button, admin list) through the browser.

### Happy Path

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H1 | Full history of an own record | A's commitment changed by an A user, an LP user and a job | A's admin opens the commitment's Audit Trail | all three changes listed | audit_trail_client_scope |
| H2 | Audit Trail menu lists own records | changes on A's fund and investor | A's admin opens Audit Trail from the menu | both listed, newest first | audit_trail_client_scope |
| H3 | Non-admin sees own changes | A's non-admin user edited A's fund | they open Audit Trail | their change listed; a colleague's is not | audit_trail_client_scope |
| H4 | Download matches the screen | H2's data | A's admin presses Download | emailed Excel has exactly H2's rows | audit_trail_client_scope |

### Edge Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E1 | Group Company | group admin; changes in child C1 and C2 | opens Audit Trail | both children's changes listed | audit_trail_client_scope |
| E2 | Entity's own settings | CapHive support, working for A, renamed A (its `Entity` row) | A's admin opens Audit Trail | the `Entity` change listed (owner = A itself) | audit_trail_client_scope |
| E3 | Deleted record's history | A's investor created by an import job, then deleted by A's admin | admin opens Deleted → Audit Trail for it | create and destroy rows listed | audit_trail_client_scope |
| E4 | Data migration fills all three passes | old audits: one on a live commitment, one create audit of a deleted ledger entry, one update audit whose create sibling holds the owner | run the backfill migration, then the rake dry run | all three get `entity_id`; dry run writes nothing and prints `0 left` for those types | audit_trail_client_scope |
| E6 | Unrecoverable row stays hidden | an update audit of a deleted record with no create/destroy sibling | backfill runs; A's admin opens Audit Trail | row keeps `entity_id` NULL and isn't listed; dry run counts it under its type | audit_trail_client_scope |
| E7 | Removed model's history | an old create row of `Holding` (class no longer in the code) naming A; backfill run | A's admin opens Audit Trail and downloads | listed and in the Excel, no error (record shown as gone) | audit_trail_client_scope |
| E8 | Advisor's old profile change | an old `User` update of an advisor (works in A now, home firm B), no owner | backfill runs; A's admin opens Audit Trail | not listed; dry run counts it under `User` | audit_trail_client_scope |
| H5 | Download from one record's trail | A's commitment and A's fund both changed | A's admin opens the commitment's Audit Trail and presses Download | the Excel holds only the commitment's changes | audit_trail_client_scope |
| E5 | CapHive-wide rows | a `FaqEntry` audit (nil `entity_id`) | A's admin opens Audit Trail | not listed | audit_trail_client_scope |

### Error Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X1 | Advisor leak (admin) | Asha edited B's commitment while in B, then switched to A | A's admin opens Audit Trail | B's change **not** listed | audit_trail_client_scope |
| X2 | Advisor leak (self) | same, Asha non-admin in A | Asha opens Audit Trail in A | her B change **not** listed | audit_trail_client_scope |
| X3 | Crafted one-record URL | B's commitment id known | A's admin opens `/audits?auditable_type=CapitalCommitment&auditable_id=<B's>` | empty list | audit_trail_client_scope |
| X4 | Crafted download filter | B's ids in `q[auditable_id_eq]` | A's admin downloads | Excel has no B rows | audit_trail_client_scope |
| X5 | Support not mapped to B | support user mapped to A only | opens Admin → Audits | A's rows listed, B's not | audit_trail_client_scope |
| X6 | Support opens an unmapped audit | B's audit id | support user opens `/admin/audited/audits/<id>` | refused | audit_trail_client_scope |

**Fails against current code:** H1 (LP and job changes missing), X1, X2, X3 (Asha's B edit is
listed), X4, X5 and X6 (support sees every client). E1 (a Group Company admin's "employees" are the
group's own users, so the children's changes never show), E2 (support's change) and E3 (the import
job's create row) also fail today. E4 and E6 fail until the backfill exists. Confirmed by the phase 1
run (tasks.md 1.1).

---

## Security

| # | Item | How the fix meets it | Test |
|---|---|---|---|
| 1 | Authorization (Pundit) | Admin `show?` no longer `true`; list and download go through the owner scope | X6 |
| 2 | Tenant isolation | Rows chosen by owning `entity_id`, never by the actor's current entity | X1–X5 |
| 11 | Audit and logging | Owner stamped on every new audit; history complete regardless of actor | H1, E2, E3 |
| 17 | Support signed in as a client | Support changes now show on the client's own trail (real person recorded); support sees only mapped clients | H1, X5 |

- **Same mistake elsewhere:** `grep -rn "employees.pluck(:id)" app`. The only hit is
  `audit_policy.rb:5`. No other scope filters by the actor's current entity.

---

## Risks and Rollout

- **Old rows have nil `entity_id` until the backfill is run.** → Older changes are missing from the
  Audit Trail *list* from the deploy until the operator's `EXECUTE=1` run finishes (~14 min on the prod
  copy); the per-record panel (`AuditTrail`) is unaffected throughout. The post-deploy step says to run it
  straight away.
- **Deploy time.** → Measured on the prod copy (task 2.5): the backfill took 830 s, too long to hold every
  deploy, so it was moved out of the migrations into the one-off rake (user's decision, 2026-12-05). The
  deploy's migration only adds the column and index (6.7 s).
- **Large table** (2.34M rows, 2.1 GB on the prod copy). → MySQL 8.4 `ADD COLUMN` is instant and
  `ADD INDEX` is online. The backfill updates in **`audits.id` range slices** per type, never
  `in_batches` over the whole table.
- **Auditables without `entity_id`** added later would be stamped nil and hidden. → The stamp logs a
  warning naming the model; the backfill dry run lists every type left with nils.
- **Checked on the 33066 copy after the backfill (2026-12-05, read-only):**
  - 2,318,399 rows got an owner; 18,441 stay NULL (exactly the expected types); 0 owners point at a missing
    entity; for every live record the stamped owner equals the record's `entity_id`; 2,000 sampled
    orphan `AccountEntry` rows: owner matches the fund in their own YAML, 0 mismatches.
  - Per client: 168 rows a client listed before are now hidden (NULL: deleted KPIs, old ledger rows, 2
    formulas); 289,380 rows leave a client's list because another client owns the record: 272k of them are
    changes by 11 CapHive support/super users acting for clients (they used to appear under the support user's
    own firm), the rest by advisors and LP users; 951,002 rows are newly listed for their owners.
  - **Found and fixed:** 1,884 rows of models removed from the code would have raised `NameError` on the
    list and in the Excel (278 were already listable before). Fix row 10, test E7. With it, the row partial
    rendered 1,445 real rows (every type, every action, the busiest client's first page) and the Excel
    template one row of each of the 52 types, without an error.
- **Admins now see more rows** (LP, support and job changes). → That's the intended history; Download
  keeps its 1000-row cap without dates.
- **Local migration drift.** → Restore `schema.rb`/`schema_test.rb` after `db:migrate`, hand-insert the
  column and index, run `db:clean_schema`; remove `/dev/shm/test_[1-4].sqlite3*` templates.

| | |
|---|---|
| **Safe to deploy alone?** | Yes (history list is short until the backfill finishes) |
| **Data backfill needed?** | Yes, a one-off rake run by hand after the deploy (`EXECUTE=1 rake audits:backfill_entity_id`). Idempotent; to undo, revert the code (old code ignores the column) |
| **Both regions together?** | No. IN and US are independent; each runs its own backfill |
| **Rollback** | Revert the code; the extra column is ignored by old code |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Done when |
|---|---|---|---|
| backfill-run | staging_in, production_in, production_us | `EXECUTE=1 bundle exec rake audits:backfill_entity_id`, straight after the deploy | "Backfill done." |
| backfill-check | staging_in, production_in, production_us | `bundle exec rake audits:backfill_entity_id` (dry run) | left-over counts only for `Kpi`, `AccountEntry` updates, `Holding`, `FundFormula`, `FaqEntry`, close to the prod-copy figures above |
| check-support-admin | production_in, production_us | sign in as a support user mapped to one client; open Admin → Audits | only that client's rows |

---

## Spec Impact

**None.** Clients were always meant to see their own records' history and nothing of other
clients' (tenant isolation). The code didn't match. `skip_specs: true` is set in `.openspec.yaml`.
