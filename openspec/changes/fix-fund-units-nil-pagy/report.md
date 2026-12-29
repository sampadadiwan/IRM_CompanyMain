# Fund Units list 500s on a wildcard Accept header or `?all=true` — Report

<!-- STYLE: bullets and diagrams, not prose. -->

> **Audience:** The developer fixing this, and the reviewer checking the fix.
> **Companion documents:** [QA checklist](qa-checklist.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document diagnoses the bug and plans the fix.
> Implementation happens later, in the tasks phase.

> **Evidence, not guesses.** Line numbers are **as of `625102b8c9`** (main, 2026-12-18), read with
> `git show 625102b8c9:<path>`. The fix deletes some of these lines.

---

## Summary

- `GET /fund_units` answers **500** (`undefined method 'count' for nil`) when the request carries `Accept: */*` or `?all=true`.
- The controller decides "page the list?" from `request.format.html?`, but Rails renders the HTML template for both, so the view runs with `@pagy` unset.

---

## The Feature — how it is meant to work

### The idea

- Fund units are listed one page at a time (25 by default, `per_page` capped at 500), newest issue date first.
- Paging was added in #1787 because the list used to load every unit and page in the browser, which was slow for large funds and investors.
- The **download (xlsx)** and **JSON** still return every matching unit, so exports and API callers see the whole list.
- The same list is embedded as a lazy Turbo frame (`fund_units_frame`) on the investor, commitment, remittance, distribution-payment, import-upload and LP fund pages.
- **Bulk Delete** acts on "the search results, including other pages" by asking the same controller for the filtered rows (`fetch_rows`).

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| `@pagy` | Pagy's page object: count, page, pages | `@pagy.count` = 62 | Controller ivar, per request |
| `paginate?` | Controller's yes/no: "page this request?" | `true` for a browser load | `fund_units_controller.rb` |
| `fetch_rows` | Builds the filtered relation, pages it when `paginate?` | Used by `index` **and** `bulk_actions` | `fund_units_controller.rb` |
| Request format | What the caller says it accepts (`Accept` header or `.ext`) | `text/html`, `*/*`, `.xlsx` | `request.format` |
| Wildcard Accept | `Accept: */*`, sent by a plain `fetch()`, curl or a script | Claude desktop fetch, curl | Request header |
| `all` param | "no paging": used by the xlsx link and the bulk Delete button | `?all=true` | Query string |

- A browser navigation or a Turbo frame sends `Accept: text/html`; a bare `fetch()` or curl sends `*/*`.
- Rails picks the **template** from the format list and falls back to HTML for `*/*`, so a wildcard request still renders `index.html.erb`.
- `bulk_actions` is a POST to a different action that reuses `fetch_rows` to learn which ids to act on.

### How it fits together

```mermaid
sequenceDiagram
    actor U as Browser
    participant C as FundUnitsController
    participant L as FundUnitList
    participant V as fund_units/_index
    participant J as FundUnitsBulkActionJob

    U->>C: GET /fund_units (Accept text/html)
    C->>L: call(user, params) - filtered relation
    C->>C: paginate? true, so @pagy and one page
    C-->>V: render index.html.erb
    V-->>U: 25 rows plus pager
    U->>C: POST /fund_units/bulk_actions (all=true)
    C->>L: fetch_rows - paginate? false (all given)
    C->>J: perform_later(every matching id)
```

| Part | Responsibility | Talks to |
|---|---|---|
| `FundUnitsController#index` | Authorises, builds rows, sets breadcrumbs | `fetch_rows`, view |
| `FundUnitsController#fetch_rows` | Filtered relation, paged when `paginate?` | `FundUnitList`, Pagy |
| `WithBulkActions#bulk_actions` | Class-level authorisation, then ids to the job | `fetch_rows`, `FundUnitsBulkActionJob` |
| `fund_units/_index.html.erb` | Table, empty state, pager | `@pagy` |

### What it rests on

- **If the HTML list renders, `@pagy` exists.** The view reads `@pagy.count` and `@pagy.pages` unguarded, since the browser-side fallback was removed in #1787.
- JSON and xlsx are never paged; bulk Delete must keep acting on every matching unit when the button asks for it (`all=true`).

---

## Symptom

| | |
|---|---|
| **What the user sees** | HTTP 500; exception report `ActionView::Template::Error: undefined method 'count' for nil` at `_index.html.erb:90` |
| **Reproduce** | 1. Sign in. 2. In the browser console run `fetch('/fund_units?fund_id=<id>')`. 3. Status is 500. Or open `/fund_units?fund_id=<id>&all=true` in the address bar |
| **Who is affected** | Any role, any tenant, but only callers that send `*/*` or add `all` to an HTML URL; normal UI use is unaffected |
| **How often** | Every such request |
| **Since when** | #1787 (`e7f195d7ca`, 9 Oct 2026) made the view depend on `@pagy`; #1815 (`0c46d546f9`, 14 Oct) added the line that now fails first |

- The report that raised this: `GET /fund_units?fund_id=402&per_page=300`, `Accept: */*`, `Sec-Fetch-Dest: empty`, user agent `Claude/19.x` (the Claude desktop app's browser calling `fetch()`), referer a portfolio investments page, 17 Dec 2026 16:45 IST.
- **Not intermittent.** What varies is the caller: a browser page load (`text/html`) works, a wildcard `fetch()` does not.

---

## Root Cause

- **`paginate?` equates "HTML" with "the page"** — `app/packs/funds/funds/controllers/fund_units_controller.rb:100-101`:
  `params[:all].blank? && request.format.html?`.
- **A wildcard Accept is not `html?`.** Rails builds a plain `Mime::Type` (`symbol` nil, string `*/*`) for `Accept: */*`, and `Mime::Type#html?` is `symbol == :html || string.include?("html")` (`actionpack-8.1.4.1/lib/action_dispatch/http/mime_type.rb:323-325`).
  `AllType#html?` is true (`:357`), but the parsed header is not an `AllType`. Confirmed with `ActionDispatch::Request` on this repo: `Accept: */*` gives `format=*/*  html?=false`.
- **Rails still renders HTML.** With no better match, `*/*` resolves to `index.html.erb`, so the view runs.
- **`fetch_rows` skips paging, so `@pagy` is nil** — `fund_units_controller.rb:24` (`paginate_fund_units if paginate?`); `@pagy` is only assigned at `:115`.
- **The view assumes it is set** — `app/packs/funds/funds/views/fund_units/_index.html.erb:90` (`@pagy.count.zero?`), then `:94`, `:96`, `:97`, `:98`.
- **`?all=true` on an HTML URL reaches the same state** through the other half of the condition (`params[:all].blank?` false). Nothing in the UI links to it (the xlsx link adds `all: true` but with `format: "xlsx"`), so it is reachable only by hand.

**Why it was hard to see:**

- Browsers and Turbo always send `text/html`, so every scenario in `features/funds/fund_unit_pagination.feature` passes.
- No test sends `*/*` or `all` on an HTML request.
- The exception report names only the view line, not that the controller skipped paging; the cause is in a different file from the failure.
- `paginate?` and "which template renders" are two separate decisions that agree for every request the tests make.
- The original design left the gap in writing: its pager table (`design.md:239`, archived `2026-10-10-fund-units-pagination`) lists "`all` present: `@pagy` is nil" without saying that the HTML view cannot render that.

---

## Blast Radius

| Also touches this code | Does this fix change it? | Needs checking |
|---|---|---|
| `WithBulkActions#bulk_actions` calls `fetch_rows` (`with_bulk_actions.rb:13`); ids come from the relation, bounded by page size when paged (`:33-37`) | **No — by design.** `bulk_actions` keeps today's rule | Yes: X2, X3 |
| Bulk Delete button sends `all: true` (`_bulk_actions.html.erb`) | No | Yes: X2 |
| xlsx download link (`all: true`, `format: "xlsx"`) | No | `fund_unit_pagination.feature` H4 |
| `GET /fund_units.json` (bearer API and the website) | No | Yes: H10 |
| Embedded frames: investor, commitment, remittance, distribution payment, import upload, LP fund page | No — they send `text/html` | `fund_unit_pagination.feature` H5, E8, E9 |
| Other lists that skip `pagy` on `params[:all]` with an unguarded `@pagy` in the view (e.g. `InvestorAccessesController#index` at `:21`, view `index.html.erb:6`) | **No — out of scope**, same family | Follow-up, see Risks |

---

## Fix

### How it works today

```mermaid
sequenceDiagram
    actor S as Script fetch()
    participant C as FundUnitsController
    participant R as Rails renderer
    participant V as fund_units/_index

    S->>C: GET /fund_units (Accept */*)
    C->>C: paginate? is format.html? false
    C->>C: fetch_rows skips paginate_fund_units
    C->>R: render index
    R->>V: index.html.erb (wildcard falls back to HTML)
    rect rgb(253,236,234)
        V->>V: @pagy.count with @pagy nil
        V-->>S: 500 NoMethodError
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    actor S as Script fetch()
    participant C as FundUnitsController
    participant R as Rails renderer
    participant V as fund_units/_index

    S->>C: GET /fund_units (Accept */*)
    rect rgb(232,245,233)
        C->>C: paginate? index pages unless json or xlsx
        C->>C: fetch_rows runs paginate_fund_units
    end
    C->>R: render index
    R->>V: index.html.erb (wildcard falls back to HTML)
    rect rgb(232,245,233)
        V->>V: @pagy.count with @pagy set
        V-->>S: 200 first 25 units and pager
    end
```

The rule after the fix, per action:

```mermaid
flowchart TD
    A[paginate?] --> B{action}
    B -->|index| C{json or xlsx?}
    C -->|yes| D[all rows, unchanged]
    C -->|no| E[page it, ignore all]
    B -->|bulk_actions| F[all blank and html?, exactly as today]
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| 1 | One rule for both actions: `params[:all].blank? && request.format.html?` | `index`: page unless the request is JSON or xlsx, and ignore `all`. Any other action (bulk_actions): the old rule, unchanged | `app/packs/funds/funds/controllers/fund_units_controller.rb` — `#paginate?` |
| 2 | Comment says only "xlsx and json return every unit" | Comment states the invariant (HTML list always has `@pagy`) and why `bulk_actions` keeps its own rule | same method |
| 3 | `_index.html.erb` reads `@pagy` unguarded | **No change.** The invariant makes a guard unnecessary, and a guard would hide a future recurrence as an unpaged list | `fund_units/_index.html.erb` (untouched) |
| 4 | No scenario sends `*/*`, `?all=true` on HTML, JSON, or bulk Delete | Six scenarios and four steps (see Verification) | `features/funds/fund_unit_pagination.feature`, `features/step_definitions/funds/fund_unit.rb` |

---

## Verification

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.
Existing scenarios in `fund_unit_pagination.feature` use H1-H8, E1-E9, X1; new rows continue the numbering so each ID stays unique in the file.

### Happy Path

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H9 | Wildcard Accept gets the paged list | 30 units of type A | the list is requested with `Accept: */*` | page 200 with 25 unit rows and pager text "1-25" | `features/funds/fund_unit_pagination.feature` |
| H10 | JSON still returns every unit | 30 units of type A | `GET /fund_units.json` | all 30 units are in the body | same |

### Edge Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E10 | `all=true` on an HTML list is paged | 30 units of type A | the list is opened with `all=true` | 25 unit rows, pager text "1-25" | same |
| E11 | LP with no units sees the empty state on a wildcard request | investor-role user, no units | the list is requested with `Accept: */*` | page 200 showing "No units have been allotted to your folios yet." | same |

### Error Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X2 | Bulk Delete from the button path deletes every match | 30 units, filter matching all | `POST bulk_actions` with `all=true`, `Accept: text/html` | the job runs for all 30 and no unit remains | same |
| X3 | Bulk Delete with a wildcard Accept and no `all` is not cut to 25 | 30 units, filter matching all | `POST bulk_actions` with `Accept: */*`, no `all` | the job runs for all 30 and no unit remains | same |

**Fails against current code:** **H9, E10 and E11** (each raises `undefined method 'count' for nil`).
**H10, X2 and X3 pass before and after the fix, on purpose:** they pin the behaviour the obvious one-line fix (page every non-JSON request in `paginate?`) would silently change. X3 is the one that would turn red under that fix: it would delete 25 units and report success.

**Mutation check (run, 2026-12-18):** with the fix swapped for each wrong alternative and the six scenarios run, then the fix restored:
- *Fix B* (`all.blank? && (html? || */*)`, every action): H9 and X2 pass, **E10 still 500s, X3 fails** (expected 0 units left, got 5).
- *Page every non-JSON request in every action*: **X2 and X3 both fail** (got 5 left), so even the button path would break.
- Logs: `tmp/fix_fund_units_nil_pagy/fix_b_mutation.log`, `naive_fix_mutation.log`.

---

## Security

| # | Item | How the fix meets it | Test |
|---|---|---|---|
| 16 | A hidden button is not a rule: enforce at the endpoint | `bulk_actions` still calls `authorize(FundUnit, :bulk_actions?)` before `fetch_rows`, rows still come through `policy_scope`, and the job still re-checks each unit; the fix does not touch any of it. It only keeps the set of rows `bulk_actions` selects exactly as it is | X2, X3 |

- All other items: **None — no new action, param, upload, token, PII or markup; `index` authorisation and `policy_scope` are unchanged.**
- Not a security bug; the same-family lists (Blast Radius, last row) are a robustness follow-up, not a leak.

---

## Risks and Rollout

- **Fix B trap (the reason this is per-action):** widening `paginate?` for everyone would cut a bulk Delete without `all` to one page, with no error. → Mitigation: `bulk_actions` keeps the old rule; X3 guards it.
- **Bulk Delete's scope already depends on the `Accept` header** when `all` is absent (`text/html` gives one page, `*/*` gives everything). Odd, but changing it is a contract change. → Left as is; noted for a follow-up.
- **API callers that sent `*/*` to the bare URL** got a 500 before and now get the first page as HTML. → No client can depend on the 500.
- **Same family elsewhere** (`all` skips `pagy`, view reads `@pagy` unguarded): `InvestorAccessesController` and likely offers/interests card views. → Not touched here; separate change if wanted.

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

- No live spec in `openspec/specs/` covers the fund units list. The contract is the archived design `changes/archive/2026-10-10-fund-units-pagination/design.md`: HTML index requests are paged (`:196`, `:231`), and JSON and xlsx return every unit (`:196`).
- **The fix matches that design, with one recorded deviation.** The design's table (`:239`) says "`params[:all]` present, or format json/xlsx: no paging; `@pagy` is nil" for *any* format.
  - For an HTML list, that row has never rendered: the view reads `@pagy` unguarded, so `?all=true` has been a 500 since #1787 and nothing can depend on it.
  - **Decision:** an HTML list is always paged; `all` is honoured only for JSON, xlsx and bulk actions.
  - **Rejected alternative:** let `?all=true` render the whole list unpaged and guard the view. That brings back the unbounded page #1787 removed (the cap is 500 per page), and it needs `@pagy` nil-handling in a view that otherwise always has one.
