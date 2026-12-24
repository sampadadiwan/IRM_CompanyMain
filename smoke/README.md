# Read-only smoke tests

Opens the main pages of a **live** site as a demo user and checks they load. About 45 seconds. Changes no business data.

```bash
bundle exec rake "smoke:run[production.in]"
bundle exec rake "smoke:run[production.us]"
bundle exec rake "smoke:run[development]"     # needs the dev server on :3001
```

## Setup (once)

Add the demo users' passwords to `.env.secrets` (gitignored), or export them in the shell:

```
SMOKE_PASSWORD_PRODUCTION_IN=...
SMOKE_PASSWORD_PRODUCTION_US=...
```

| Site | User |
|---|---|
| `production.in` | `demo.fund.caphive@gmail.com` |
| `production.us` | `fm1@demoalternatives.com` |

Two-factor must stay off for both users. If it is switched on, the run fails and says so.

## What it checks

```mermaid
flowchart LR
  A["Health checks<br/>db, elastic, xirr, replication, disk"] --> B["Signed out:<br/>/funds asks for sign-in"]
  B --> G["Guard self-test"] --> C["Sign in once"] --> D["Open each list"] --> E["Open the first record<br/>(safe pages only)"]
  D -->|fails| S["Screenshot in tmp/smoke"]
  E -->|fails| S
```

A page **passes** only if all of these hold:

- it answers 200, at the address asked for (Access Denied redirects to the dashboard with a 200)
- the app layout rendered
- every tab on screen finished loading, with no error card
- there were no JavaScript errors, and no 5xx from any request the page made
- it did not try to write anything

`SKIP` means the demo firm has no record to open, so that page was **not** tested.

## Why it is safe on production

| Layer | What it does |
|---|---|
| Browser guard | Only GET and HEAD leave the browser, plus one sign-in POST. New windows and service workers are refused. |
| Guard self-test | Each run first tries a write to an address that cannot exist, and stops if the guard did not block it. |
| Rails | `DatabaseSelector` runs GETs with database writes prevented. |
| Page list | Fixed list in `smoke_runner.rb`, not a crawler: some GETs start jobs or write on purpose. |

**What signing in does write:** the user's sign-in fields and session token, and one `sign_in.succeeded` security event.

## Adding a page

1. Add it to `PAGES` in `smoke_runner.rb`.
2. Before using `detail: true`, check the `show` action and its views for `connected_to(role: :writing)` and `perform_later`.
   Documents, deals, KYCs, KPI reports, capital calls and distributions write when opened, so only their lists are here.
3. Run it against development and look in `log/development.log` for `INSERT` / `UPDATE` beyond the sign-in ones.

Never point the Cucumber suite at a live site: `features/support/env.rb` truncates tables.
