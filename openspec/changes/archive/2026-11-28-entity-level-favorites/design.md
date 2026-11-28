# Favorites: report pages, editing, and favorites for everyone — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Diagrams and tables only; real names inside them.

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
  - [① Heart button](#-heart-button)
  - [② Favorites actions](#-favorites-actions)
  - [③ Report match](#-report-match)
  - [④ Favorite record](#-favorite-record)
  - [⑤ Access rules](#-access-rules)
  - [⑥ Menu and list](#-menu-and-list)
  - [⑦ Open](#-open)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Extends the existing `Favorite` model (per-user `title` + `url`, heart in `layouts/_breadcrumbs`, menu in
  `layouts/modernize/_favs`):
  - adds `entity_id` + `level` (user / entity) for firm-wide pins, and `report_id` so a favorite can follow a report;
  - stores `url` as text with a digest for uniqueness;
  - drops six columns nothing uses.
- The heart becomes one partial, rendered in the Filter bar's header (beside the collapse button) on pages with a
  Filter bar, and in the breadcrumbs (as today) on every other page.
- Menu links go through `GET /favorites/:id/open`, so a cached menu never holds a stale report link.

### The idea in one picture

```mermaid
flowchart LR
    H["① Heart button<br/>on the page"]
    A["② Favorites actions<br/>add, edit, remove"]
    M["③ Report match<br/>are filters unchanged?"]
    F["④ Favorite record<br/>firm, level, link or report"]
    P["⑤ Access rules<br/>who sees, who edits"]
    L["⑥ Menu and list<br/>top bar, View All"]
    O["⑦ Open<br/>go to report or link"]
    H -- "title, link,<br/>report id" --> A
    A -- "report + link" --> M
    M -- "follow or not" --> A
    A -- "save" --> F
    P -- "allow / filter" --> A
    P -- "visible set" --> L
    F --> L
    L -- "click" --> O
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph FIRM["One firm"]
        U["Only me<br/>creator sees"]
        E["Everyone<br/>all employees see"]
    end
    subgraph TARGET["What it opens"]
        R["Report favorite<br/>report's current link"]
        S["Saved link<br/>the page as saved"]
    end
    U --> R
    U --> S
    E --> R
    E --> S
```

- Every favorite belongs to one firm (`entity_id`) and has one level.
- Independently, a favorite either follows a report or holds a fixed link.
- The access rules read only firm, level, creator and the viewer's role.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Favorite | A shortcut in the top bar menu | "Big tickets" | `favorites` |
| Firm | The entity the favorite was made in | Horizon Capital | `favorites.entity_id` |
| Level | Only me (`user`) or Everyone (`entity`) | "Big tickets": entity | `favorites.level` |
| Pin | Changing level to entity | Meera ticks "Pin for everyone" | `favorites.level` |
| Report favorite | Favorite with a report; opens `report.url` | favorite of report #41 | `favorites.report_id` |
| Saved link | Favorite without a report; opens `url` | Sam's Farah-only list | `favorites.url` |
| Target | What makes two favorites "the same": the report, or the link | `report:41` | `favorites.target_digest` |
| Employee viewer | A user whose `curr_role` is employee in that firm | Sam | `users.curr_role` |

#### Pin — firm-wide favorites

- **What:** level `entity`; every employee viewer of the firm sees it.
- **Why:** admins share the team's standard reports.

| Action | Who | Example |
|---|---|---|
| Pin own favorite | company admin who created it | Meera pins "Big tickets" |
| Unpin | same | Meera unticks |
| Rename / delete a pinned one | any company admin of the firm | Priya deletes "Big tickets" |
| See / open | every employee viewer | Sam |

**What it does NOT cover:** investors, advisors, other firms, per-user hiding.

```mermaid
sequenceDiagram
    actor M as Meera (admin)
    participant App as CapHive
    actor S as Sam
    M->>App: Edit "Big tickets", tick pin, Save
    App->>App: level = entity, touch Horizon Capital
    S->>App: next page load
    App-->>S: menu: Pinned for everyone > Big tickets
```

**Rules**
- Only the creator can pin or unpin (it's their favorite), and only if they are a company admin.
- Pinning a report favorite of an AI draft report is refused.
- One pinned favorite per target per firm.

#### Report favorite — follows the report

- **What:** saved only when the page's filters equal the report's saved filters (page, per-page count and sort ignored).
- **Why:** report edits should reach every favorite.

| Page state when favorited | Result | Example |
|---|---|---|
| Report opened, untouched | Report favorite | "Big tickets — Fund II" |
| Report opened, page 2 | Report favorite | same |
| Report opened, filter added | Saved link | + Investor = Farah Ali |
| No report on the page | Saved link | Fund II dashboard |

**What it does NOT cover:** reports opened via `reports/:id/dynamic` with substituted params. Those pages differ
from `report.url`, so they become saved links.

**Rules**
- Deleting the report deletes its favorites (`dependent: :destroy`).
- Opening checks the viewer can still see the report (`ReportPolicy#show?`).

### Walkthrough: one example, start to finish

Setup: Horizon Capital. Meera and Priya are company admins; Sam is an employee; Farah is an investor. Report #41
"Big tickets — Fund II" = `/capital_commitments?filter=true&q[c][0]…committed_amount_cents gt 10000000000&report_id=41`.

Legend: **bold** = the row that changed.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mon | Meera opens report #41 | heart button (①) asks the access rules (⑤) whether this target is her favorite | Heart ♡ |
| 2 | Mon | Meera clicks ♡ | favorites actions (②) ask report match (③): unchanged; favorite record (④) saved | **Meera: "Big tickets — Fund II" (only me, report #41)** |
| 3 | Mon | Meera renames it to "Big tickets" and ticks Pin | favorites actions (②) check access rules (⑤): admin + creator; record (④) level entity, firm touched | **"Big tickets" (everyone, report #41)** |
| 4 | Mon | Sam loads any page | menu (⑥) cache key changed with the firm; re-rendered | Sam's menu: **Pinned for everyone: Big tickets** |
| 5 | Tue | Mistake: Sam tries to delete it with a direct request | access rules (⑤) refuse | Same as row 3 |
| 6 | Tue | Meera edits report #41: > ₹2 Cr | — | Same as row 3 |
| 7 | Tue | Sam clicks "Big tickets" | open (⑦) redirects to report #41's current url | Sam sees only > ₹2 Cr |
| 8 | Wed | Stall: Sam switches role to investor, opens the menu | access rules (⑤) hide entity-level for non-employees | Sam's menu: no pinned section |
| 9 | Thu | Priya deletes report #41 | `Report` `dependent: :destroy` | **No "Big tickets" anywhere** |

Snapshot at row 4:

```
 Favorites v
  Pinned for everyone
    [*] Big tickets
  Mine
    [*] Fund II Dashboard
                    [View All]
```

What to notice:
- The same record serves "only me" and "everyone"; only `level` changes.
- The menu link is `/favorites/:id/open`, so row 6's edit needs no cache refresh.
- Every refusal comes from one policy.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One heart partial | Filter header or breadcrumbs, never both | [①](#-heart-button) |
| 2 | Follow only when unchanged | `Report#same_view?` decides | [③](#-report-match) |
| 3 | Firm + level on the record | Replaces the unused polymorphic columns | [④](#-favorite-record) |
| 4 | One policy | Scope, buttons and actions agree | [⑤](#-access-rules) |
| 5 | Stable open link | Cache-safe, relative-only redirect | [⑦](#-open) |

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse Reports for pinning? | Reports are a list page; the need is the top bar menu, with any page, not only reports |
| Why not the polymorphic `favoritor`? | `entity_id` + `level` is explicit and matches the codebase's tenant scoping; user's choice |
| Do pinned favorites cost a query per page? | No; the menu is cached and keyed on the firm |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    H["① favorites/_button<br/>layouts/_breadcrumbs, layouts/_filter<br/><i>shows the heart</i>"]:::new
    A["② FavoritesController<br/>create, edit, update, destroy<br/><i>changes favorites</i>"]:::mod
    M["③ Report#same_view?<br/><i>filters unchanged?</i>"]:::new
    F["④ Favorite<br/>entity_id, level, report_id, target_digest<br/><i>the shortcut</i>"]:::mod
    P["⑤ FavoritePolicy<br/><i>who sees, who edits</i>"]:::mod
    L["⑥ layouts/modernize/_favs<br/>favorites/index, edit<br/><i>menu and list</i>"]:::mod
    O["⑦ FavoritesController#open<br/><i>redirect to destination</i>"]:::new
    H -- "POST favorite[title,url]<br/>report_id" --> A
    A -- "same_view?(url)" --> M
    M -- "true / false" --> A
    A -- "save" --> F
    P -- "authorize /<br/>policy_scope" --> A
    P -- "Scope#resolve" --> L
    F --> L
    L -- "GET open" --> O
    click H "#-heart-button" "Open card ①"
    click A "#-favorites-actions" "Open card ②"
    click M "#-report-match" "Open card ③"
    click F "#-favorite-record" "Open card ④"
    click P "#-access-rules" "Open card ⑤"
    click L "#-menu-and-list" "Open card ⑥"
    click O "#-open" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Heart button | `favorites/_button`, `layouts/_breadcrumbs`, `layouts/_filter`, `FavoritesHelper` | Renders ♡ / ♥ and posts | Page render | Empty, filled, or pinned | [card ①](#-heart-button) |
| ② | Favorites actions | `FavoritesController#create/edit/update/destroy` | Saves changes | Request | Report link or saved link | [card ②](#-favorites-actions) |
| ③ | Report match | `Report#same_view?(path)` | Compares a path with `url` | During create | Follow or not | [card ③](#-report-match) |
| ④ | Favorite record | `Favorite` | Stores and validates | Save | Uniqueness, relative link | [card ④](#-favorite-record) |
| ⑤ | Access rules | `FavoritePolicy`, `FavoritePolicy::Scope` | Visibility and edit rights | Every action / list | Allow or refuse | [card ⑤](#-access-rules) |
| ⑥ | Menu and list | `layouts/modernize/_favs`, `favorites/index`, `favorites/edit` | Shows what the viewer sees | Page render | Grouping, row actions | [card ⑥](#-menu-and-list) |
| ⑦ | Open | `FavoritesController#open` | Redirects | Menu click | Report url or saved url | [card ⑦](#-open) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Meera
    participant B as favorites/_button
    participant C as FavoritesController
    participant R as Report
    participant F as Favorite
    participant P as FavoritePolicy
    U->>B: click heart on report 41
    B->>C: POST /favorites (title, url, report_id=41)
    C->>R: policy_scope(Report).find_by(id: 41)
    C->>R: same_view?(url)
    R-->>C: true
    C->>F: new(report: r, entity: current, level: user)
    C->>P: authorize create?
    C->>F: save (digest "report:41")
    F->>F: after_commit touch user
    C-->>U: "Favorited!" (turbo_stream)
    U->>C: GET /favorites/7/open
    C->>P: policy_scope(Favorite).find(7), open?
    C-->>U: redirect report.url
```

### Lifecycles

```mermaid
stateDiagram-v2
    [*] --> OnlyMe: heart clicked
    OnlyMe --> Everyone: admin creator<br/>ticks pin
    Everyone --> OnlyMe: admin creator<br/>unticks
    OnlyMe --> [*]: deleted, or<br/>report deleted
    Everyone --> [*]: admin deletes,<br/>or report deleted
```

- `level` is stored. "Follows the report" is derived from `report_id` being present.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Filter bar | No heart | ♡ / ♥ in the header, beside the collapse button | Everyone who sees the Filter bar |
| Page header heart | Always ♡, adds | ♡ adds, ♥ removes; left out on pages with a Filter bar | Same |
| Top bar › Favorites | Last 10 of mine | "Pinned for everyone" then "Mine" | Employees; investors see only theirs |
| Favorites › View All | Title, By, Created, Delete | + Shown to, Edit; actions per row | Same |
| Edit favorite | — | Title, Pin for everyone (admins, own) | Same |

Main journey: [proposal Workflow Journey](proposal.md#workflow-journey).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Favorites › View All | index | itself (datatable kept: `favorite.feature` relies on it) | Favorites | — | delete = redirect (as today) | — | datatable search | Edit, Delete per row | title ⓘ "Your favorites and those pinned for everyone" | mw-100 |
| Edit favorite | form | `FormCard` | Favorites › Edit | — | HTML redirect | — | — | Save | tooltip on pin | — |
| Filter bar heart | component | collapse button (`btn btn-outline-*`), in the `ToggleCard` header slot | — | — | create/destroy answer turbo_stream replacing `#favorite_button` | — | — | — | tooltip "Add to Favorites" / "Remove from favorites" / "Pinned for everyone" | — |
| Top bar menu | menu | itself | — | — | — | — | — | View All | — | — |

- Create and destroy from the heart answer `format.turbo_stream` (replace the button, flash). HTML falls back to a redirect, as today.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | `entity_id` + `level` on favorites; drop the six unused columns | Explicit tenant scoping; user's choice |
| D2 | `report_id` FK with `dependent: :destroy` | Follow the report; vanish with it |
| D3 | `url` → text, `target_digest` for uniqueness | Long links; MySQL can't uniquely index text |
| D4 | Unique index per creator; model validation per firm for pins | DB guards double clicks; admins rarely race |
| D5 | `Report#same_view?` ignores page, per-page, sort, report_id | "Unchanged filters" in one place |
| D6 | Menu links to `/favorites/:id/open` | Cached menu stays correct; one redirect guard |
| D7 | Pin via the edit form; creator must be company admin | No new UI on the heart |
| D8 | Touch entity for pinned changes, user for personal | Existing topbar cache key already holds both |
| D9 | One `favorites/_button` partial; the Filter bar's header renders it, the breadcrumbs only when there is no Filter bar | One heart per page |
| D10 | Personal favorites scoped to the current firm | Links are firm-specific |

#### D1. Firm and level

- **Problem:** pinned favorites need an owner wider than a user.
- **Decision:** `favorites.entity_id` (not null, backfilled from `users.entity_id`) and `level` (Enumerize
  `user` / `entity`, default `user`). Remove `favoritable_type`, `favoritable_id`, `favoritor_type`,
  `favoritor_id`, `scope` and `blocked`, each with `if_exists: true`.
- **Why:**
  - Every tenant query in the app filters on `entity_id`.
  - The six columns are unread leftovers of an `acts_as_favoritor` setup.
- **Not chosen:** `favoritor` polymorphic = Entity. It's generic and unindexed, and there's no `entity_id` to scope by.
- **Where:** `favorites`, `Favorite`.

#### D2. Report link

- **Problem:** a favorite must follow later edits to a report.
- **Decision:** `favorites.report_id` (nullable FK). `Report has_many :favorites, dependent: :destroy`. `url` is
  still stored as the page seen, for display and as the digest source of saved links.
- **Why:** an explicit FK beats parsing `report_id` out of a URL.
- **Not chosen:** reusing `favoritable` — removed in D1.
- **Where:** `favorites`, `Report`.

#### D3. Long links

- **Problem:** `url` is `varchar(255)` on MySQL; ransack links run past 1,000 characters. A unique index on a text
  column isn't possible.
- **Decision:** `url` → `text`; `target_digest` = SHA-256 hex (64 chars) of `"report:<id>"` for report favorites,
  or of `url` otherwise, set `before_validation`.
- **Why:** fixed-length key, indexable, and the same rule for both kinds of favorite.
- **Not chosen:** a prefix index on `url(255)`. Two links sharing a 255-character prefix would collide.
- **Where:** `Favorite`.

#### D4. Uniqueness

- **Problem:** "one per page per person" and "one pinned per page per firm".
- **Decision:** unique index `[user_id, entity_id, level, target_digest]`, plus `validates :target_digest,
  uniqueness: { scope: %i[entity_id level] }, if: :entity_level?`.
- **Why:** MySQL has no partial indexes. Pinning is a rare admin action, so a validation-only race is acceptable.
- **Not chosen:** a generated column for the entity-level key. That's more schema for a near-zero risk.
- **Where:** `favorites`, `Favorite`.

#### D5. Unchanged filters

- **Problem:** the filter form carries `report_id` even after edits, so presence proves nothing.
- **Decision:** `Report#same_view?(path)`: same path, and `Rack::Utils.parse_nested_query` of both queries equal
  after removing `page`, `items`, `q[s]`, `report_id`, `custom_xls_report`.
- **Why:** one comparison, testable, owned by the model that owns `url`.
- **Not chosen:** comparing raw strings. Parameter order and encoding differ between `report.url` and
  `request.fullpath`.
- **Where:** `Report`.

#### D6. Open link

- **Problem:** the topbar is cached up to 5 days. A direct `report.url` link would go stale when a report is edited.
- **Decision:** member route `GET /favorites/:id/open`, which redirects to `report.url` or `url` after checking that
  the link starts with `/` and not `//`.
- **Why:** the menu HTML holds only stable ids, and there's one place to guard redirects.
- **Not chosen:** `reports/:id/dynamic`. It appends `controller/action/id` params via `url_from(params)`.
- **Where:** `FavoritesController`, `config/routes/core.rb`.

#### D7. Pinning UI

- **Problem:** where does an admin pin?
- **Decision:** a "Pin for everyone in <firm>" toggle on the edit form, shown and permitted only when
  `FavoritePolicy#pin?` holds (company admin, creator, not an AI-draft report).
- **Why:** the heart stays one click, and the edit form already exists for renaming.
- **Not chosen:** a second "pin" button beside the heart, which adds clutter on 55 screens.
- **Where:** `favorites/edit`, `FavoritePolicy#permitted_attributes`.

#### D8. Cache refresh

- **Problem:** `cache_key("topbar")` = user, entity, curr_role, page, units.
- **Decision:** `after_commit`: entity-level (or a level change) → `entity.touch`; else `user.touch` (today's behaviour).
- **Why:** no new cache key and no query per page.
- **Not chosen:** adding `Favorite.where(entity).maximum(:updated_at)` to the key, which costs a query on every page.
- **Where:** `Favorite`.

#### D9. One heart

- **Problem:** pages have breadcrumbs, the Filter bar, or both.
- **Decision:** `favorites/_button` (locals: title, url, report, style). `_filter` renders it in the `ToggleCard`
  header beside the collapse button and sets `@favorite_heart_in_filter`; `_breadcrumbs` renders it only when that
  is unset. Rails renders the view before the layout, so the flag is set by the time the breadcrumbs draw. A Filter
  inside a Turbo frame (a tab on another page) gets no heart: the page around it has one. The id
  `add-to-favorites-button` is kept.
- **Why:** one partial, one id, and the existing feature steps keep working. In the header the heart stays visible
  when the Filter panel is collapsed.
- **Not chosen:** always rendering in both places, which gives two hearts.
- **Where:** `layouts/_breadcrumbs`, `layouts/_filter`.

#### D10. Personal favorites per firm

- **Problem:** support users switch firms, and links point to one firm's records.
- **Decision:** the scope requires `entity_id = user.entity_id` for both levels.
- **Why:** it avoids menu links that open "not authorized".
- **Not chosen:** showing every personal favorite regardless of firm (today's behaviour).
- **Where:** `FavoritePolicy::Scope`.

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | The heart is a link with `data-turbo-method`, not `button_to` | The Filter bar is itself a `<form>`; a nested form would submit the search instead |
| 2 | Adding a favorite does not swap the heart to ♥ until the next page load; removing swaps it back to ♡ (turbo stream) | `features/misc/favorite.feature` clicks twice and expects "Already in favorites." (E2); swapping on add would make the second click remove |
| 3 | The migration deletes favorites whose creator has no firm before `entity_id` becomes NOT NULL | `users.entity_id` is nullable; such favorites could never be listed under the firm scope (D10) |
| 4 | `open` also checks `policy_scope(Report)` (curr_role), not only `ReportPolicy#show?` | `show?` doesn't check the role the report is saved for, which is what X1 is about |
| 5 | On a report page whose filters were changed, the favorite takes the page title ("Capital commitments"), not the report name (E4) | It is a saved link, not the report |
| 6 | Menu groups carry `data-favorites-group` | Lets the features find a group without depending on CSS upper-casing |
| 7 | On a page with a Filter bar the heart sits in the Filter's header beside the collapse button, and the breadcrumbs leave theirs out (D9); it was after Save Report, only on pages without breadcrumbs | Product review: filtered lists with breadcrumbs (e.g. KYCs) showed the heart only in the page header, away from the filters it saves |

**FAQ**

| Question | Answer |
|---|---|
| Why keep `url` on report favorites? | Display in View All, and a fallback for nothing; open always uses `report.url` |
| What if `report.url` is not relative? | `open` refuses it like any outside link (X5) |
| Group Company users? | Strict `entity_id` match; child firms do not share pins |

---

## 3. One card per box

### ① Heart button

`favorites/_button`: the heart in either place.

| Owns | Reads / receives | Produces |
|---|---|---|
| ♡ / ♥ / pinned state | `favorite_title`, `favorite_url`, `params[:report_id]` | POST create or DELETE destroy |

```mermaid
flowchart TD
    A{"my favorite of<br/>this target?"} -- "yes" --> F["filled: DELETE"]
    A -- "no" --> B{"pinned one in<br/>my firm?"}
    B -- "yes" --> P["filled, disabled:<br/>Pinned for everyone"]
    B -- "no" --> E["empty: POST"]
```

- The target is worked out by `FavoritesHelper#favorite_target(url, report)`, the same digest rule as ④, so the
  button and the record agree.
- Report: `policy_scope(Report).find_by(id: params[:report_id])` once per render, only when the param is present.

**Worked examples:** H1, H5, E1.

**FAQ**

| Question | Answer |
|---|---|
| Does an admin see "disabled" on a pinned target? | Yes; admins manage pins from View All |

### ② Favorites actions

| Owns | Reads / receives | Produces |
|---|---|---|
| create / edit / update / destroy | `favorite[title,url]`, `report_id`, `favorite[level]` (when permitted) | Favorite changes, flashes |

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| POST `/favorites` | create | build with `user`, `entity = current_user.entity`, `level: user`; link report when `same_view?` | turbo_stream (button + flash) / redirect |
| GET `/favorites/:id/edit` | edit | form | HTML |
| PATCH `/favorites/:id` | update | `permitted_attributes(@favorite)` | redirect `favorites_path`, "Favorite updated." / 422 |
| DELETE `/favorites/:id` | destroy | delete | turbo_stream / redirect, "Removed from favorites." |
| GET `/favorites/:id/open` | open | see ⑦ | redirect |

- `set_favorite` loads via `policy_scope(Favorite).find(params[:id])`, not `Favorite.find`.
- The duplicate message checks `errors.of_kind?(:target_digest, :taken)` → "Already in favorites."

**Worked examples:** H1, H3, H4, E2, E7, E9, X2, X3.

**FAQ**

| Question | Answer |
|---|---|
| Can create set `level: entity`? | No. Create always saves `user`; pin is an update (D7) |

### ③ Report match

`Report#same_view?(path)`: a pure method with no query.

| Owns | Reads / receives | Produces |
|---|---|---|
| the comparison | `report.url`, the page path | bool |

**Worked examples:** H2, E4, E5.

**FAQ**

| Question | Answer |
|---|---|
| Why ignore `q[s]` (sort)? | Re-sorting a report is still the report; spec says sort doesn't count |

### ④ Favorite record

| Owns | Reads / receives | Produces |
|---|---|---|
| `favorites` row | user, entity, report, title, url | `target_digest`, touches |

- Validations: `title` presence; `url` presence and format `\A\/(?!\/)`; digest uniqueness (D4); `report` must belong
  to `entity_id` when present; `level` entity refused when `report&.category == "AI draft"`.
- `#destination` = `report ? report.url : url`.

**Worked examples:** E3, E6, E10, E12, X5.

**FAQ**

| Question | Answer |
|---|---|
| Is `entity_id` changeable? | No: `attr_readonly :entity_id` |

### ⑤ Access rules

| Owns | Reads / receives | Produces |
|---|---|---|
| visibility and edit rights | user, curr_role, company_admin role, record | Scope, predicates, permitted attributes |

| Rule | Only me (`user`) | Everyone (`entity`) |
|---|---|---|
| Scope (see) | `user_id = me AND entity_id = my firm` | `entity_id = my firm AND my curr_role = employee` |
| `open?` / `show?` | in scope | in scope |
| `create?` | `record.user == me`, same firm, level user | — (create never pins) |
| `update?` / `destroy?` | creator | company admin of the firm |
| `pin?` | creator && company admin && not AI draft | same (to unpin) |
| `permitted_attributes` | `[:title]` (+ `:level` when `pin?`) | same |

```mermaid
flowchart TD
    A{"same firm?"} -- "no" --> N["refuse"]
    A -- "yes" --> B{"level"}
    B -- "user" --> C{"creator?"} -- "yes" --> Y["allow"]
    C -- "no" --> N
    B -- "entity" --> D{"action"}
    D -- "see/open" --> E{"employee?"} -- "yes" --> Y
    E -- "no" --> N
    D -- "change" --> G{"company admin?"} -- "yes" --> Y
    G -- "no" --> N
```

**Worked examples:** H4, E8, E11, X2, X3, X4, X6.

**FAQ**

| Question | Answer |
|---|---|
| Support signed in as a client? | They are a user of that firm while switched; same rules |

### ⑥ Menu and list

- `_favs`: `policy_scope(Favorite).order(level: :asc, id: :desc).limit(10)`, grouped "Pinned for everyone" /
  "Mine". Links use `open_favorite_path`. `.dropdown-menu-nav h6` titles are kept.
- `favorites/index`: adds "Shown to" and Edit; Delete keeps the `confirm#popup` flow; `includes(:user)`.
- `favorites/edit`: `FormCard` with title + pin toggle.

**Worked examples:** H3, H4, E8.

**FAQ**

| Question | Answer |
|---|---|
| Why "level asc"? | `entity` sorts before `user`, so pins come first |

### ⑦ Open

- `policy_scope(Favorite).find`, then `authorize :open?`.
- When there's a report: if `ReportPolicy#show?` is false → redirect `favorites_path`, alert "This report is no
  longer available.".
- When the destination doesn't match `\A\/(?!\/)` → same redirect with the same alert. Otherwise `redirect_to destination`.

**Worked examples:** H2, X1, X4, X5.

**FAQ**

| Question | Answer |
|---|---|
| Brakeman redirect warning? | The relative-path check is the guard; note it in the Brakeman ignore with the reason if raised |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace core_base {
        class Favorite {
            <<Model>>
            +entity_id
            +level : user|entity
            +report_id
            +target_digest
            +destination() String
        }
        class FavoritePolicy {
            <<Policy>>
            +open?()
            +create?()
            +update?()
            +destroy?()
            +pin?()
            +permitted_attributes()
        }
        class FavoritesController {
            <<Controller>>
            +index()
            +create()
            +edit()
            +update()
            +destroy()
            +open()
        }
        class Report {
            <<Model>>
            +same_view?(path) bool
        }
        class FavoritesHelper {
            <<Helper>>
            +favorite_target(url, report) String
        }
    }
    FavoritesController ..> FavoritePolicy
    FavoritesController ..> Report : same_view?
    Favorite --> Report : belongs_to optional
    FavoritesHelper ..> Favorite : digest rule
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o{ favorites : "has"
    users ||--o{ favorites : "creates"
    reports ||--o{ favorites : "followed by"
    favorites {
        bigint id PK
        bigint user_id FK
        bigint entity_id FK "NEW not null"
        string level "NEW user | entity"
        bigint report_id FK "NEW nullable"
        string title
        text url "CHANGED from string"
        string target_digest "NEW 64 not null"
    }
```

**Indexes:** NEW unique `[user_id, entity_id, level, target_digest]`; NEW `[entity_id, level]`; NEW `[report_id]`;
REMOVED unique `[user_id, url]`; kept `[user_id]`.

**Schema changes**

**`favorites`** (existing): gains firm, level and report, and loses unused columns.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added, not null, FK, backfilled from `users.entity_id` | Firm scoping (D1, D10) |
| `level` | Added, string(10), not null, default "user" | Only me / Everyone (D1) |
| `report_id` | Added, nullable FK | Follow the report (D2) |
| `url` | Changed string → text | Long links (D3) |
| `target_digest` | Added, string(64), not null, backfilled | Uniqueness (D3, D4) |
| `favoritable_type`, `favoritable_id`, `favoritor_type`, `favoritor_id`, `scope`, `blocked` | Removed (`if_exists: true`) | Unused (D1) |
| unique `[user_id, url]` | Removed | Replaced; text can't be uniquely indexed |
| unique `[user_id, entity_id, level, target_digest]` | Added | Double-click guard (D4) |
| `[entity_id, level]` | Added | Scope query |
| `[report_id]` | Added | FK + `dependent: :destroy` |

**Changes to existing models:**
- `Report has_many :favorites, dependent: :destroy`; `Report#same_view?`.
- `Entity has_many :favorites, dependent: :destroy`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `POST /favorites favorite[title,url], report_id` / `DELETE /favorites/:id` | button never writes directly |
| ② → ③ | `report.same_view?(url)` → bool | read only |
| ② → ④ | `Favorite#save` | only ② writes |
| ⑤ → ② | `authorize`, `policy_scope`, `permitted_attributes` | every action |
| ⑤ → ⑥ | `FavoritePolicy::Scope#resolve` | menu and list use only the scope |
| ⑥ → ⑦ | `GET /favorites/:id/open` | menu links never hold destinations |

### Cross-cutting concerns

#### Transactions and queries

- Single-row writes. `entity.touch` / `user.touch` run in `after_commit`, outside the transaction.

#### Exception handling and monitoring

N/A — validation errors return to the form; no background work.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All in core/base, where Favorite and Report live | — | all |
| 2 | Thin controllers | Controller authorizes and saves; rules in policy and models | `ReportsController` | ② |
| 3 | Single responsibility | `same_view?`, digest and destination each one method | — | ③④ |
| 4 | Reuse before you add | Existing Favorite, menu, index, `FormCard`, datatable; changes `Report` and `Entity` (flagged) | `favorites/index` | ④⑥ |
| 5 | Configuration as data | Level is data on the record | — | ④ |
| 6 | Explicit state machines | `level` transitions in `pin?` only | — | ⑤ |
| 7 | Append-only audit | not needed — shortcuts, not results | — | — |
| 8 | Background work | not needed | — | — |
| 9 | Notifications | not needed — no notification | — | — |
| 10 | UI | Turbo stream for the heart; no new CSS | Save Report button style | ① |
| 11 | Queries and data | One OR query for the scope; `includes(:user)` | — | ⑤⑥ |
| 12 | AI | not needed | — | — |
| 13 | Rollout | No flag; existing favorites migrate as "Only me" | — | ④ |
| 14 | YAGNI / DRY | No "hide pinned for me", no reorder | — | — |

#### Performance

- `favorites` is small (per-user shortcuts); the migration's Ruby backfill of digests is fine.
- The heart adds ≤ 2 queries per page; the menu is cached.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Any page: heart | 1 | ≤ 2 (report lookup when `report_id`; one favorite lookup by digest for mine-or-pinned) | — | — |
| Top bar menu (cache miss) | ≤ 10 | 1 | — | — |
| Favorites › View All | 10–200 | ≤ 3 | `includes(:user)`; policy predicates read loaded columns + memoised role | per-row policy query |
| Edit / update | 1 | ≤ 4 | — | — |
| Open | 1 | ≤ 2 (favorite + report) | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every action `authorize`; `set_favorite` via `policy_scope` | ②⑤⑦ | X2, X6 |
| 2 | Tenant isolation | Scope on `entity_id`; `entity_id` `attr_readonly`; report must be in the same firm | ④⑤ | X4, X6 |
| 3 | Mass assignment | `permitted_attributes`: title (+ level only when `pin?`); never entity/user/report ids | ⑤ | X3 |
| 4 | No code from data | N/A — no dynamic dispatch | — | — |
| 5 | Injection | `parse_nested_query`, no SQL from params | ③ | — |
| 6 | Background jobs | N/A — none | — | — |
| 7 | Files and documents | N/A — none | — | — |
| 8 | AI / LLM | N/A — none; AI draft reports refused for pins | ④ | E10 |
| 9 | Webhooks, tokens, links | Open redirect: relative-only check on save and open | ④⑦ | X5 |
| 10 | Rate limiting and cost | N/A — cheap actions | — | — |
| 11 | Audit and logging | Not audited (shortcuts); pin is visible as "Shown to" with "By" | ⑥ | — |
| 12 | Verification | Brakeman clean; `features/security/favorites_access.feature` | all | X2–X6 |
| 13 | Stored paths and merge fields | N/A | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | Destination never absolute; no host from request | ⑦ | X5 |
| 16 | Enforce at the endpoint | Hidden Edit/Delete backed by `update?`/`destroy?` | ⑤ | X2 |
| 17 | Impersonation | N/A — not a credential or privileged account action | — | — |
| 18 | Second person on money | N/A — no money | — | — |
| 19 | Verification flags | `level` permitted only when `pin?` holds | ⑤ | X3 |
| 20 | Security events | N/A — not a role/credential/export change | — | — |
| 21 | PII and secrets | N/A — no PII column (URLs hold ids and filters) | — | — |
| 22 | Emails that carry access | N/A — no email | — | — |
| 23 | Front end | Titles rendered escaped (ERB); no `innerHTML` | ⑥ | C11 in QA |
| 24 | Inbound and switch-on | N/A | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Horizon Capital | Investment Fund |
| Users | Meera, Priya | company_admin |
| User | Sam | employee |
| User | Farah | investor (her own investor entity) |
| Entity | Acme Ventures | user Kai, employee |
| Report | #41 "Big tickets — Fund II" | Commitments, committed > ₹1 Cr |
| Report | #42 "Draft: idle KYCs" | category "AI draft", Meera's |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Heart on a report page | report #41 | Meera opens it, clicks ♡ | "Favorited!"; menu lists "Big tickets — Fund II" | Heart on a report page | features/misc/favorites.feature |
| H2 | Follows report edits | H1 | report #41 changes to > ₹2 Cr; Meera opens the favorite | only > ₹2 Cr commitments | Report edited after favoriting | same |
| H3 | Rename | H1 | Edit, title "Big tickets", Save | "Favorite updated."; menu "Big tickets" | Rename | same |
| H4 | Pin for everyone | H3 | Meera ticks pin, saves; Sam loads a page | Sam's menu: "Pinned for everyone" › "Big tickets" | Admin pins a favorite | same |
| H5 | Filled heart removes | H1 | Meera reopens report #41, clicks ♥ | "Removed from favorites."; ♡ | Filled heart removes | same |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | One heart | fund page (breadcrumbs, no filter); filtered KYC list (breadcrumbs + filter) | open | exactly one `#add-to-favorites-button` | Only one heart on a page | features/misc/favorites.feature |
| E2 | Duplicate from stale page | H1, page not reloaded | POST again | "Already in favorites."; 1 row | Already a favorite | same |
| E3 | 1,500-char link | filtered list with many conditions | ♡, then open | saved; opens same list | Long filtered link | same |
| E4 | Changed filters | report #41 + Investor = Farah | Sam ♡; report edited | Sam's favorite keeps his filters | Changed filters saved as a link | same |
| E5 | Page 2 | report #41, page=2 | ♡ | favorite has report #41 | Page two is still the report | same |
| E6 | Report deleted | H1 | delete report #41 | no favorite of #41 remains | Report deleted | same |
| E7 | Blank title | H1 | Edit, clear title, Save | "Title can't be blank"; title unchanged | Blank title refused | same |
| E8 | Another admin deletes pin | H4 | Priya deletes "Big tickets" | gone from Sam's menu | Another admin removes a pinned favorite | same |
| E9 | Pin same target twice | H4; Priya has own favorite of #41 | Priya pins hers | "Already in favorites."; one pinned | Same page pinned twice | same |
| E10 | AI draft | Meera's favorite of #42 | tick pin, save | stays "Only me" | AI draft report not pinnable | same |
| E11 | Switch firms | Sam's favorites in Horizon; Sam switched to Acme | open menu | Horizon favorites not listed | Switching firms | same |
| E12 | Existing favorites kept | favorite created before migration | migrate; open View All | listed, "Only me" | Existing favorites kept | same |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Report not visible | Meera's favorite of #41; Meera's curr_role changed so ReportPolicy hides it | open favorite | "This report is no longer available." on favorites list | Report no longer visible | features/security/favorites_access.feature |
| X2 | Employee deletes pinned | H4 | Sam sends DELETE | refused; still pinned | Employee cannot change a pinned favorite | same |
| X3 | Employee sends level | Sam's favorite | PATCH with `favorite[level]=entity` | stays "Only me" | Option hidden from employees | same |
| X4 | Investor / other firm | H4 | Farah and Kai open menu; GET open | not listed; open refused | Investors and other firms never see it | same |
| X5 | Outside link | — | POST url "https://example.com/x" and "//example.com/x" | not saved | Outside link refused | same |
| X6 | Another user's personal favorite | Meera's personal favorite | Sam GET open / edit | refused | Investors and other firms never see it (tenant guard) | same |

### Testing

- Cucumber only. `features/misc/favorite.feature` must stay green unchanged. New: `features/misc/favorites.feature`
  (H, E) and `features/security/favorites_access.feature` (X), with steps in `features/step_definitions/favorites_steps.rb`
  (the existing `favorite.rb` keeps its steps).
- Every scenario carries `# <ID> — …`; code branches name their IDs.

### Risks and open questions

- `entity.touch` also triggers Entity's Chewy `update_index` and busts other entity-keyed caches → only on pin
  changes (rare); acceptable.
- Support users lose sight of favorites made in other firms (D10) → stated in the proposal FAQ.
- Ignoring `q[s]` may treat a deliberately re-sorted report as "the report" → matches the spec; the user can rename it.

No open questions.

### Post-deploy steps

None — the migration backfills `entity_id` and `target_digest` itself; no flag or task.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | ⑤ Access rules table and D3/D4 (uniqueness) |
| Is the migration safe? | `favorites` is small; see lld.md for order |
