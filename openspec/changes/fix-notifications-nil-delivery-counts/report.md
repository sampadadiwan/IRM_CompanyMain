# Notifications list 500s on a wildcard Accept header — Report

<!-- STYLE: bullets and diagrams, not prose. -->

> **Audience:** The developer fixing this, and the reviewer checking the fix.
> **Companion documents:** [QA checklist](qa-checklist.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document diagnoses the bug and plans the fix.
> Implementation happens later, in the tasks phase.

> **Evidence, not guesses.** Line numbers are **as of `a7d5fe407e`** (branch `fix-fund-units-nil-pagy`,
> 2026-12-18), read with `git show a7d5fe407e:<path>`. The fix changes one of these lines.
> The two files in question are identical at `fe61f6e4d7`; `a7d5fe407e` only ticks tasks in another change.

---

## Summary

- `GET /notifications` answers **500** (`undefined method '[]' for nil` at `index.html.erb:68`) when the request carries `Accept: */*`.
- The controller computes the delivery-card totals only `if request.format.html?`, but Rails renders the HTML template for a wildcard Accept, so the view runs with `@delivery_counts` unset.

---

## The Feature — how it is meant to work

### The idea

- The Notifications page lists what the app sent (email, WhatsApp, in-app) and shows six **delivery cards** above the grid: Total, Unread, Email sent, Bounced, Skipped, WhatsApp.
- Cards were added in a7b1c06f0c (10 Dec 2026) so a firm can see at a glance which notifications bounced or were blocked.
- Each card is also a **quick filter**: a click adds that card's condition to the current search; a second click removes it.
- The numbers total **the same list the grid pages through**, not just the visible page, so the controller counts the whole filtered relation in one aggregate query.
- The mobile app reads the same URL as JSON (`/notifications.json`) and has no cards, so the totals are skipped for JSON.

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Delivery cards | Six count tiles above the grid that double as filters | "Bounced 3" | `index.html.erb:63-108` |
| `@delivery_counts` | Hash of the six totals for the current list | `{total: 12, unread: 4, ...}` | Controller ivar, per request |
| `delivery_counts(scope)` | One `SELECT COUNT(*), SUM(CASE ...)` over the filtered relation | — | `notifications_controller.rb:101-114` |
| Received view | The list of notifications sent **to me** (no `entity_id` param) | `/notifications?all=true` | Same action |
| Sent view | The list sent **by my firm** (`entity_id` param) | `/notifications?all=true&entity_id=7869` | Same action |
| `q[event_record_*_eq]` | Ransack filter: notifications about one record | The bell link on a KYC page | `layouts/_breadcrumbs.html.erb:141` |
| Request format | What the caller says it accepts (`Accept` header or `.ext`) | `text/html`, `*/*`, `.json` | `request.format` |
| Wildcard Accept | `Accept: */*`, sent by a bare `fetch()`, curl or a script | Claude desktop fetch | Request header |

- A browser navigation sends `text/html,...,*/*;q=0.8`; a bare `fetch()` or curl sends only `*/*`.
- Rails picks the **template** from the format list and falls back to HTML for `*/*`.
- "Which template renders" and "what does the controller compute" are two separate decisions; the page works only while they agree.

### How it fits together

```mermaid
sequenceDiagram
    actor U as Browser
    participant C as NotificationsController
    participant D as delivery_counts
    participant V as notifications/index

    U->>C: GET /notifications?all=true (Accept text/html)
    C->>C: authorize, policy_scope, filter
    C->>D: delivery_counts(filtered list)
    D-->>C: total, unread, email sent, bounced, skipped, WhatsApp
    C->>C: pagy(listed) gives @pagy and one page
    C-->>V: render index.html.erb
    V-->>U: six cards, grid, pager
```

| Part | Responsibility | Talks to |
|---|---|---|
| `NotificationsController#index` | Authorises, scopes, filters, counts, pages | Pundit, Ransack, Pagy |
| `NotificationsController#delivery_counts` | One aggregate query over the filtered list | `Noticed::Notification` |
| `notifications/index.html.erb` | Cards, grid, pager | `@delivery_counts`, `@pagy`, `@notifications` |
| `notifications/index.json.jbuilder` | Rows only, for the mobile app | `@notifications` |

### What it rests on

- **If the HTML list renders, `@delivery_counts` exists.** The view reads it unguarded at `:68-73`.
- The totals are computed from the **same scoped relation** as the grid, so a user never counts rows they cannot list.
- JSON callers never need the totals.

---

## Symptom

| | |
|---|---|
| **What the user sees** | HTTP 500; exception report `ActionView::Template::Error: undefined method '[]' for nil` at `notifications/index.html.erb:68` |
| **Reproduce** | 1. Sign in. 2. In the browser console run `fetch('/notifications?all=true')`. 3. Status is 500. Or `curl` with a session cookie and no `Accept` header |
| **Who is affected** | Any role, any tenant, but only callers that send a bare `*/*`; a normal page load is unaffected |
| **How often** | Every such request |
| **Since when** | a7b1c06f0c (10 Dec 2026) added the cards and the unguarded view reads |

- The report that raised this: `GET /notifications?all=true&entity_id=7869&q[event_record_id_eq]=8325&q[event_record_type_eq]=InvestorKyc`, `Accept: */*`, `Sec-Fetch-Dest: empty`, user agent `Claude/19.x` (the Claude desktop app), referer `/investor_kycs/8325`, user #3549, 17 Dec 2026 18:14 IST.
- The referer page has a normal link for exactly this URL: the bell "Notifications sent for this record" (`app/packs/core/base/views/layouts/_breadcrumbs.html.erb:141-153`). Why the desktop app requested it with `fetch()` rather than navigating is not known; the cause does not depend on it.
- **Not intermittent.** What varies is the caller: a browser page load (`text/html`) works, a wildcard `fetch()` does not.

---

## Root Cause

- **The controller equates "HTML" with "render the cards"** — `app/packs/core/notifications/controllers/notifications_controller.rb:31`:
  `@delivery_counts = delivery_counts(@notifications) if request.format.html?`.
- **A wildcard Accept is not `html?`.** Rails builds a plain `Mime::Type` (`symbol` nil, string `*/*`) whose `html?` is `symbol == :html || string.include?("html")` (`actionpack-8.1.4.1/lib/action_dispatch/http/mime_type.rb:323-325`). `AllType#html?` is true (`:357`), but the parsed header is not an `AllType`. Confirmed with `ActionDispatch::Request` on this repo:

  | Accept | `format` | `html?` |
  |---|---|---|
  | `*/*` | `*/*` | **false** |
  | `text/html,*/*;q=0.8` | `text/html` | true |
  | `application/json` | `application/json` | false |

- **Rails still renders HTML.** With no better match, `*/*` resolves to `index.html.erb`.
- **`@pagy` is not affected.** It is assigned unconditionally at `notifications_controller.rb:37`, so only the cards fail.
- **The view assumes the hash exists** — `app/packs/core/notifications/views/notifications/index.html.erb:68` (`@delivery_counts[:total]`), then `:69-73`. Line 68 is the first read, so it is the line named in the report.
- **The comment at `:29-30` states the wrong rule.** It says "HTML only", but the real rule needed is "whenever the HTML template renders".

**Why it was hard to see:**

- Browsers and Turbo always send `text/html`, so any browser-driven test passes.
- There is **no feature at all** for the notifications list page: `grep` over `features/` finds only the mobile JSON requests (`mobile_data.feature:54`) and none for the HTML list or its cards.
- The exception report names only the view line, not that the controller skipped the totals; cause and failure are in different files.
- The same mistake was just fixed for the fund units list (`fe61f6e4d7`); nothing flagged this sibling because each controller makes its own `format.html?` decision.

---

## Blast Radius

| Also touches this code | Does this fix change it? | Needs checking |
|---|---|---|
| `GET /notifications.json` (mobile app: `mobile_data.feature:54`, `mobile_multi_site.feature:164`) | **No** — still skips the totals | Yes: H3 |
| `GET /notifications?mark_as_read=1&user_id=...` (mobile "mark all" as JSON, `mobile_data_steps.rb:339`) | No — the mark-as-read block at `:20-27` is untouched | `mobile_data.feature` |
| `NotificationsController#delivery_counts` itself | No | H1, H2 |
| Sent view: `entity_id` filter uses `JSON_UNQUOTE(JSON_EXTRACT(...))` at `:11` | No | Not testable in the sqlite test env (see Risks) |
| `FoldersController#index` (`@pagy ... if request.format.html?`, `:20`) | No — its view guards `if @pagy` (`folders/_index.html.erb:50`) | None |
| `CapitalCallsController#index` (`@stats_scope ... if @fund && request.format.html?`, `:20`) | No — its view guards `if @stats_scope` (`_index.html.erb:35`) | None |
| `FundUnitsController#paginate?` | No — already fixed in `fe61f6e4d7` | None |
| Other `request.format.html?` uses (`valuations`, `capital_calls#show`, `capital_distributions#show`, `capital_commitments#show`) | No — they gate a POST path or a redirect, not a variable the view reads | None |

- Checked by `grep -rn "format.html?" app/packs`: notifications is the only caller whose **view reads the variable unguarded**.

---

## Fix

### How it works today

```mermaid
sequenceDiagram
    actor S as Script fetch()
    participant C as NotificationsController
    participant R as Rails renderer
    participant V as notifications/index

    S->>C: GET /notifications?all=true (Accept */*)
    C->>C: format.html? is false, so no delivery_counts
    C->>C: pagy(listed) sets @pagy
    C->>R: render index
    R->>V: index.html.erb (wildcard falls back to HTML)
    rect rgb(253,236,234)
        V->>V: @delivery_counts[:total] with @delivery_counts nil
        V-->>S: 500 NoMethodError
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    actor S as Script fetch()
    participant C as NotificationsController
    participant R as Rails renderer
    participant V as notifications/index

    S->>C: GET /notifications?all=true (Accept */*)
    rect rgb(232,245,233)
        C->>C: format.json? is false, so delivery_counts runs
    end
    C->>C: pagy(listed) sets @pagy
    C->>R: render index
    R->>V: index.html.erb (wildcard falls back to HTML)
    rect rgb(232,245,233)
        V->>V: @delivery_counts[:total] with the hash set
        V-->>S: 200 six cards, grid, pager
    end
```

The rule after the fix:

```mermaid
flowchart TD
    A[index request] --> B{format.json?}
    B -->|yes| C[no totals, rows only, unchanged]
    B -->|no: html, wildcard, anything else| D[compute @delivery_counts]
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| 1 | `... if request.format.html?` | `... unless request.format.json?` — totals for every request that is not JSON | `app/packs/core/notifications/controllers/notifications_controller.rb:31` — `#index` |
| 2 | Comment says "HTML only" | Comment states the invariant (whenever the HTML template can render, the totals exist) and why the test is "not JSON" | same, `:29-30` |
| 3 | `index.html.erb` reads `@delivery_counts` unguarded | **No change.** The invariant makes a guard unnecessary; a guard would hide the cards on a page that does render, and hide a future recurrence | `notifications/index.html.erb` (untouched) |
| 4 | No scenario covers the notifications list page | New feature, steps for Accept header and card text (see Verification) | `features/core/notifications_list_formats.feature`, `features/step_definitions/core/notifications_list_steps.rb` |

- **Rejected: guard the view (`if @delivery_counts`).** It stops the 500 but shows a page with no cards for a wildcard caller, and H2 (cards present) would fail.
- **Rejected: treat `*/*` as HTML in the controller (`html? || format == Mime::ALL`).** Longer, and wrong for other wildcard forms such as `image/*`; "not JSON" matches the one thing the controller means.
- **Other formats** (`.xlsx`, `.xml`) have no `index` template, so they fail on the missing template exactly as before; the aggregate query that now runs first changes nothing visible.
- **Out of scope, not touched:** the uncommitted scratch Ruby appended after the final `end` of `notifications_controller.rb` in the working tree. It is not valid Ruby and must not be committed with this change.

---

## Verification

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.
The test env is sqlite and the Sent view's `JSON_UNQUOTE` SQL (`:11`) is MySQL-only, so every scenario uses the Received view (no `entity_id`). The reported URL's `q[event_record_*]` filter is kept.

### Happy Path

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H1 | Browser Accept shows the cards | user with 3 received notifications: 1 unread, 1 email sent | `GET /notifications?all=true`, `Accept: text/html` | 200; cards read Total 3, Unread 1, Email sent 1, Bounced 0, Skipped 0, WhatsApp 0 | `features/core/notifications_list_formats.feature` |
| H2 | Wildcard Accept shows the same cards | same data | same URL, `Accept: */*` | 200; the same six card values and the grid rows | same |
| H3 | JSON stays rows only | same data | `GET /notifications.json?all=1` | 200; a JSON array of 3 rows; no HTML | same |

### Edge Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E1 | Record filter with a wildcard Accept | 3 notifications: 2 about InvestorKyc #8325, 1 about another record | `GET /notifications?all=true&q[event_record_type_eq]=InvestorKyc&q[event_record_id_eq]=8325`, `Accept: */*` | 200; Total 2 | same |
| E2 | Unread-only default with a wildcard Accept | 3 notifications, 1 unread | `GET /notifications` (no `all`), `Accept: */*` | 200; Total 1, Unread 1 | same |
| E3 | Empty list with a wildcard Accept | user with no notifications | `GET /notifications?all=true`, `Accept: */*` | 200; every card reads 0; no error | same |

### Error Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X1 | Totals never count another user's notifications | user A with 2, user B with 5 | A requests `?all=true`, `Accept: */*` | 200; Total 2, not 7 | same |
| X2 | Signed-out wildcard request is sent to sign in, not a 500 | no session | `GET /notifications`, `Accept: */*` | redirect or 401 to sign in; no 500 | same |

**Fails against current code:** **H2, E1, E2, E3 and X1** (each raises `undefined method '[]' for nil`).
**H1, H3 and X2 pass before and after the fix, on purpose:** they pin what must not move (browser page, JSON for the mobile app, authentication ahead of the totals).

**Mutation check (planned, to run in the tasks phase):** swap the fix for each wrong alternative and run the nine scenarios, then restore the fix:
- *View guard only* (`if @delivery_counts`, controller unchanged): **H2 should fail** (no cards), proving H2 tells the two fixes apart.
- *Compute totals for every request including JSON*: **H3 should still pass**, so it cannot tell; the JSON path is guarded by the unchanged `index.json.jbuilder` instead. Recorded so nobody expects H3 to catch it.

---

## Security

| # | Item | How the fix meets it | Test |
|---|---|---|---|
| 1 | Authorization (Pundit) | `authorize Noticed::Notification` (`:6`) and `policy_scope(@q.result)` (`:8`) still run before any count; the fix moves no authorisation | X2 |
| 2 | Tenant isolation | `delivery_counts` runs on the already scoped relation (`:31` reads `@notifications` after the scope and recipient/entity filter), so wildcard callers get totals only for rows they can list | X1 |

- All other items: **None — no new action, param, upload, token, PII or markup.** The cards print integers from a hash with fixed keys.
- Not a security bug; the 500 leaks nothing beyond a generic error page.

---

## Risks and Rollout

- **Extra aggregate query for wildcard callers.** They previously 500ed, so no working client gets slower. → One `COUNT/SUM` over the same filtered relation a browser load already counts; no extra cost for them.
- **Sent view cannot be run in the sqlite test env** (`JSON_UNQUOTE`/`JSON_EXTRACT`, `:11`). → The reported URL's Sent form is covered by the same code path through E1 on the Received view; a manual check on staging is listed in the QA checklist.
- **API callers that sent `*/*` to the bare URL** got a 500 before and now get the HTML page. → No client can depend on the 500.
- **Same family elsewhere** (a `format.html?` variable read unguarded by its view): the grep in Blast Radius finds none left. → No follow-up needed.

| | |
|---|---|
| **Safe to deploy alone?** | Yes |
| **Data backfill needed?** | No |
| **Both regions together?** | No — IN and US are independent and nothing is shared |
| **Rollback** | Revert the commit; nothing persists |

### Post-deploy steps

**None — no flag, migration, backfill or notification.** The fix takes effect on deploy.

---

## Spec Impact

**None.** `skip_specs: true` is set in `.openspec.yaml`.

- No live spec in `openspec/specs/` describes the notifications list or its delivery cards (`investor-kyc-notification-delivery` covers KYC emails, not this page).
- The intended behaviour is the one the cards' own comment states (`index.html.erb:59-62`): each card counts the list below it. The code simply did not honour that for a wildcard Accept.
