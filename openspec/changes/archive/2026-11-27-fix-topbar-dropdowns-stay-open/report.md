# Topbar dropdowns stay open and overlap — Report

> **Audience:** The developer fixing this, and the reviewer checking the fix.
> **Companion document:** [Tasks](tasks.md)

> **Planning phase — no code changes.** This document diagnoses the bug and plans the fix.
> Implementation happens later, in the tasks phase.

> **Evidence, not guesses.** Every claim in Root Cause carries a `file:LINE` that was opened.
> Those line numbers are **as of `d56e61d8aa`** — read them with `git show d56e61d8aa:<path>`.
> Bootstrap is vendored minified only (`public/modernize/libs/bootstrap/dist/js/bootstrap.esm.min.js`,
> v5.3.2), so Bootstrap claims cite the upstream v5.3.2 source file and quote the code.

---

## Summary

- Opening a topbar menu (Notifications, Help, Company, Profile) leaves the previously open one on screen, so two menus overlap; clicking the page doesn't close them either.
- Each toggle also carries a Bootstrap Tooltip. Bootstrap allows one component instance per element, so the Dropdown instance is never stored, and Bootstrap's "close other menus" pass can't find it.

---

## The Feature — how it is meant to work

### The idea

- The topbar has four icon buttons. Each one opens a Bootstrap **dropdown** menu.
- At most **one** dropdown is open at a time. Clicking another toggle, or anywhere outside, closes the open one.
- Each icon also shows a hover **tooltip** with its name ("Profile menu", "Company menu", ...), because the icons have no visible label.
- Bootstrap's data-API does all of this. No app code opens or closes menus; the markup opts in with `data-bs-toggle="dropdown"`.
- The app's `tooltip` Stimulus controller is mounted on `<body>`. It turns every element carrying `data-bs-title` into a Bootstrap Tooltip, so a view opts into a tooltip with one attribute.

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Dropdown toggle | Element that opens a menu on click | `<a id="profile_menu" data-bs-toggle="dropdown">` | View markup |
| Component instance | JS object Bootstrap attaches to an element | `Dropdown`, `Tooltip` | Bootstrap's `Data` map, keyed by element |
| `Data` map | Bootstrap's element → instance registry; **one instance per element** | `Data.get(el, "bs.dropdown")` | In-memory `Map` inside `bootstrap.esm.min.js` |
| `clearMenus` | Bootstrap's document click handler that closes every *other* open dropdown | runs on every click | `Dropdown` static method |
| Tooltip opt-in | `data-bs-title` on any element → Tooltip created by the `tooltip` controller | `data-bs-title="Profile menu"` | View markup |

- **Data map rules**
  - `Data.set(el, key, instance)` refuses a second key on an element that already has one, logs `Bootstrap doesn't allow more than one instance per element`, and **returns without storing it**.
  - `getInstance(el)` reads only from this map.
  - `getOrCreateInstance(el)` returns the stored instance, or builds a new one. The new instance still works, but if `set` refused it, it isn't stored.
- **clearMenus rules**
  - Finds every open toggle (`[data-bs-toggle="dropdown"].show`).
  - Looks each one up with `Dropdown.getInstance(toggle)`. **No instance → skip.**
  - Closes it, unless the click landed on that same toggle.

### How it fits together

```mermaid
sequenceDiagram
    actor U as User
    participant TC as tooltip controller
    participant D as Bootstrap Data map
    participant DD as Dropdown (data-API)

    TC->>D: page load: Tooltip on tooltip host
    U->>DD: click Profile toggle
    DD->>D: getOrCreateInstance(profile) stored
    DD-->>U: Profile menu opens
    U->>DD: click Company toggle
    DD->>D: clearMenus: getInstance(profile)
    D-->>DD: Profile instance
    DD-->>U: Profile closes, Company opens
```

| Part | Responsibility | Talks to |
|---|---|---|
| `_notifications`, `_company_menus`, `_profile_menus` partials | Toggle + menu markup; cached inside `_topbar` | Bootstrap data-API |
| `tooltip_controller.js` | Creates a Tooltip for every `[data-bs-title]` | `window.bootstrap.Tooltip` |
| `tooltip_cleanup.js` | Hides any shown tooltip on every click (capture phase) | Tooltip instances |
| Bootstrap 5.3.2 (importmap ESM) | Dropdown open/close, `clearMenus`, `Data` map | DOM |

### What it rests on

- A dropdown toggle carries **only** the Dropdown component, so its instance is stored and `clearMenus` can find it.
- Anything else on the toggle (tooltip, popover) lives on a **separate element**. Bootstrap documents this for tooltips on dropdown toggles: wrap them.

---

## Symptom

| | |
|---|---|
| **What the user sees** | Profile menu stays open; Company menu opens on top of it (screenshot in the bug: Notifications, Help, Company and Profile all stacked) |
| **Reproduce** | 1. Log in. 2. Click the Profile icon. 3. Click the Company icon. 4. Both menus are open. 5. Click the page: neither closes |
| **Who is affected** | Every user, every role, on every page using the `modernize` layout |
| **How often** | Every time (not intermittent) |
| **Since when** | `435a259bf5` (2026-11-20, "Command palette, keyboard shortcuts, sidebar icons, sections and tooltips"), which added `data-bs-title` to the topbar toggles |

- Clicking the **same** toggle again still closes its menu, because `toggle()` reads the menu's `.show` class rather than the stored instance. That is why the menu looks "mostly working".

---

## Root Cause

- **Tooltip and dropdown on the same element.** The four topbar toggles carry both `data-bs-toggle="dropdown"` and `data-bs-title`:
  - `app/packs/core/base/views/layouts/modernize/_profile_menus.html.erb:5,7`
  - `app/packs/core/base/views/layouts/modernize/_company_menus.html.erb:6,8`
  - `app/packs/core/base/views/layouts/modernize/_notifications.html.erb:8,10` (Notifications)
  - `app/packs/core/base/views/layouts/modernize/_notifications.html.erb:70,72` (Help)
- **The tooltip is created first and claims the element.** `<body data-controller="... tooltip ...">` (`app/packs/core/base/views/layouts/modernize.html.erb:97`). On connect, the controller selects `[data-bs-title]` (`app/javascript/controllers/tooltip_controller.js:95`) and calls `Tooltip.getOrCreateInstance(el)` (`:103`), so a Tooltip is stored on each toggle at page load.
- **The Dropdown instance is then refused.** On click, the dropdown data-API calls `Dropdown.getOrCreateInstance(toggle)`. `Data.set` sees an existing key and returns without storing it (upstream `js/src/dom/data.js`, `set()`: `if (!instanceMap.has(key) && instanceMap.size !== 0) { console.error("Bootstrap doesn't allow more than one instance per element. ...") return }`). The unsaved instance still opens the menu.
- **`clearMenus` skips it.** Upstream `js/src/dropdown.js`, `clearMenus()`: `const context = Dropdown.getInstance(toggle); if (!context || context._config.autoClose === false) continue`. With no stored instance, the open menu is never closed.
- **Same defect, two more screens:**
  - "Send Document": `app/packs/core/documents/views/documents/show.html.erb:70-71`
  - "Preview Notifications": `app/packs/misc/approvals/views/approval_responses/show.html.erb:26-27`

**Why it was hard to see:**

- The only signal is a `console.error` from Bootstrap. The menu still opens and still toggles closed on its own icon, so it looks like a styling or z-index problem.
- The tooltip controller opts in **any** `[data-bs-title]` element (`tooltip_controller.js:88-95`, deliberately, so tooltips can sit on modal triggers). For modals that works, because the modal instance lives on the target. Dropdown is the one component whose instance lives on the toggle itself. Nothing warns when a view combines the two. The fix closes this gap too (Fix row 3, Verification X1/X2).

---

## Blast Radius

| Also touches this code | Does this fix change it? | Needs checking |
|---|---|---|
| Every page using the `modernize` layout (topbar) | Yes — toggle markup | `features/misc/topbar_menus.feature` |
| `tooltip_controller.js` — all tooltips app-wide | Yes — skips dropdown toggles; hides a tooltip while its menu is open | Features using tooltips: `features/fund/capital_remittance_verify.feature`, `features/compliance/compliance_guidance.feature`, `features/core/bank_detail_change_second_person.feature` |
| Logout step clicks `#profile_menu` (`features/step_definitions/login.rb:200`) | No — id unchanged | Any feature that logs out, e.g. `features/login/` |
| Topbar fragment cache (`_topbar.html.erb:1`, 5 days) | No — partials are in its template digest, so the edit invalidates it | Confirmed: `ActionView::Digestor.tree` lists all three partials |
| Admin layout renders the same topbar (`layouts/admin/application.html.erb:96`) | Markup only | Not affected by the bug: `<body data-controller="confirm">` (`:84`) has no tooltip controller |
| Document page "Send Document" | Yes — tooltip moves to inner span | `features/misc/dropdown_tooltips.feature` (E3) |
| Approval response "Preview Notifications" | Yes — same | `features/misc/dropdown_tooltips.feature` (E4) |
| `tooltip_cleanup.js` | No | Covered by H3 |

- **Out of scope, noted:** the admin layout loads Bootstrap twice (importmap ESM `:15` plus `bootstrap.bundle.min.js` `:25`). Two data-APIs would each toggle the same click. This was seen in the code but not verified in a browser. File it separately.

---

## Fix

### How it works today

```mermaid
sequenceDiagram
    actor U as User
    participant TC as tooltip ctrl
    participant D as Data map
    participant DD as Dropdown

    TC->>D: load: Tooltip on a#profile_menu
    U->>DD: click Profile
    rect rgb(253,236,234)
        DD->>D: set(profile, Dropdown)
        D-->>DD: refused: one instance per element
    end
    DD-->>U: Profile opens (unsaved instance)
    U->>DD: click Company
    rect rgb(253,236,234)
        DD->>D: clearMenus: getInstance(profile)
        D-->>DD: null, skip
        DD-->>U: Profile stays, Company overlaps
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    actor U as User
    participant TC as tooltip ctrl
    participant D as Data map
    participant DD as Dropdown

    TC->>D: load: Tooltip on inner span
    U->>DD: click Profile
    rect rgb(232,245,233)
        DD->>D: set(profile, Dropdown)
        D-->>DD: stored
    end
    DD-->>U: Profile opens, its tooltip hidden
    U->>DD: click Company
    rect rgb(232,245,233)
        DD->>D: clearMenus: getInstance(profile)
        D-->>DD: Profile instance
        DD-->>U: Profile closes, Company opens
    end
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| 1 | `data-bs-title` on the toggle `<a>` | On an inner `<span>` that fills the button (`position-absolute`, full size, inside the already `position: relative` `.nav-icon-hover`), so the hover area is unchanged | `_profile_menus`, `_company_menus`, `_notifications` (×2) |
| 2 | `data-bs-title` on the toggle `<button>` | On an inner `<span>` wrapping icon + label | `documents/show.html.erb`, `approval_responses/show.html.erb` |
| 3 | Controller tooltips any `[data-bs-title]`, dropdown toggles included | Skips `[data-bs-toggle="dropdown"]` and logs `console.error` naming the element | `tooltip_controller.js` — `initTooltips` |
| 4 | A tooltip can show over its own open menu | On `show.bs.dropdown`, hide and disable tooltips inside that toggle, and again after the `shown.bs.dropdown` scan (which can create them); re-enable on `hidden.bs.dropdown` | `tooltip_controller.js` — `connect` / `disconnect` |
| 5 | No check that stops the pattern returning | Static scan scenario: no view tag carries both `data-bs-toggle="dropdown"` and `data-bs-title` | `features/misc/dropdown_tooltips.feature` (X1) |

- `.nav-icon-hover` is already `position: relative` (`public/modernize/css/styles.css:16920`), so row 1 needs no new CSS.
- Row 3 is the runtime safety net, and row 5 catches the mistake before merge. Both are needed: the scan can't see markup built in JS or in Ruby helpers.

---

## Verification

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case

### Happy Path

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H1 | Next menu closes the previous | Logged in, Profile menu open | Click Company icon | Company open; Profile closed | `features/misc/topbar_menus.feature` |
| H2 | Outside click closes | Help menu open | Click page body | Help closed | `features/misc/topbar_menus.feature` |
| H3 | Tooltip still shows | Logged in, no menu open | Hover Profile icon | Tooltip "Profile menu" visible | `features/misc/topbar_menus.feature` |

### Edge Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E1 | Cycle all four | Logged in | Open Notifications → Help → Company → Profile | Only the last-clicked is open at each step | `features/misc/topbar_menus.feature` |
| E2 | No tooltip over own open menu | Profile menu open | Hover Profile icon again | No tooltip shown; menu still open | `features/misc/topbar_menus.feature` |
| E3 | Send Document closes on outside click | Document page, Send Document open | Click page body | Menu closed; tooltip still shows on hover | `features/misc/dropdown_tooltips.feature` |
| E4 | Preview Notifications closes on outside click | Approval response page, menu open | Click page body | Menu closed; tooltip still shows on hover | `features/misc/dropdown_tooltips.feature` |
| E5 | Same icon toggles | Company menu open | Click Company icon | Company closed | `features/misc/topbar_menus.feature` |
| E6 | Tooltip first set up when its menu opens | A toggle added without a rescan, its tooltip not yet created | Open it, hover its label | No tooltip; menu still open | `features/misc/dropdown_tooltips.feature` |

### Error Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X1 | Pattern can't return (static) | Every `*.erb` under `app/` | Scan tags | No tag has both `data-bs-toggle="dropdown"` and `data-bs-title` | `features/misc/dropdown_tooltips.feature` |
| X2 | Pattern added at runtime | A toggle with `data-bs-title` injected into the page | Controller re-inits (`tooltip:reinit`), open it, click page | No Tooltip on the toggle; menu closes | `features/misc/dropdown_tooltips.feature` |

**Fails against current code:** H1, H2, E1, E2, E3, E4, X1, X2 (confirmed by task 1.4); E6 fails against the first version of Fix row 4 (PR review, task 2.6). H3 and E5 pass today: they are guards against regressions.

---

## Security

| # | Item | How the fix meets it | Test |
|---|---|---|---|
| 23 | Front end: no injected markup | Tooltip text stays in `data-bs-title` (Bootstrap sets it as text, `html: false` default); no new `innerHTML`. The X2 scenario injects fixed test markup only | H3, X2 |

- No other items apply: there are no controllers, queries, params, jobs or data changes.

---

## Risks and Rollout

- The span covers the icon and swallows a click? → It sits inside the `<a>`, so clicks bubble to the toggle. H1 and E1 click the icon.
- A tooltip somewhere vanishes because the guard now skips it? → Only dropdown toggles are skipped, X1 proves none are left in views, and the `console.error` names any found at runtime.
- Stale cached topbar after deploy? → The template digest changes, so the cache key changes. No flush needed.

| | |
|---|---|
| **Safe to deploy alone?** | Yes |
| **Data backfill needed?** | No |
| **Both regions together?** | No — front-end only, independent per region |
| **Rollback** | Revert the commit; nothing persisted |

### Post-deploy steps

None — front-end markup and JS only; the topbar fragment cache key changes with the template digest.

---

## Spec Impact

**None.** This restores Bootstrap's standard dropdown behaviour, which the app always relied on. No capability or contract changes. Set `skip_specs: true` in this change's `.openspec.yaml`.
