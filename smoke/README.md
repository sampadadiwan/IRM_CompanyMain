# Read-only smoke tests

Opens the main pages of a **live** site as a demo user and checks they load. About a minute.

It sends no writes of its own. A few things still write on the server, in the demo firm only: signing in, and
opening a capital call, distribution, KYC, document or Documents tab (see "What it can write").

```bash
bundle exec rake "smoke:run[production.in]"
bundle exec rake "smoke:run[production.us]"
bundle exec rake "smoke:run[staging.in]"
bundle exec rake "smoke:run[development]"     # needs the dev server on :3001
```

Add `BROWSER=true` in front to watch it run in a visible window. Don't click in that window: only the
read-only guard stands between your clicks and the live site.

## After a deploy

`cap <env> deploy` ends by asking whether to run these. Enter means no. DR deploys are never asked (`config/deploy/deploy.md`).

## In a DR drill

`aws:dr_drill` runs these as its last step, after the recovery is verified and before teardown. A failed page fails the
drill and keeps the stack. The time is not counted in the recovery time.

DNS still names the live site then, so the run is pinned to the new load balancer (`SMOKE_VIA=<its DNS name>`). Every page
opened must have been answered by that address, checked first on the sign-in page before the password is typed.
To run it alone on a rebuilt stack: `rake "aws:dr_smoke[in, ap-south-2, staging.in, staging]"`.

## In a real recovery: also upload a document

`aws:dr_recover` runs this test twice, before and after users move, with one more check: the demo user uploads a small
text file ("Recovery check <time>"), opens it again and compares it. It fails if the file goes to any bucket but the
recovery region's. Nobody is emailed about it. This is the only write the test allows, and drills do not do it.
Alone: `UPLOAD=true bundle exec rake "aws:dr_smoke[in, ap-south-2, production.in, production]"`.

## Setup (once)

Add each site's demo user to `.env.secrets` (gitignored), or export them in the shell. Use single quotes, so characters
like `#` and `$` are read correctly:

```
SMOKE_EMAIL_PRODUCTION_IN='...'
SMOKE_PASSWORD_PRODUCTION_IN='...'
```

| Site | Address | Names end in |
|---|---|---|
| `production.in` | app.caphive.com | `_PRODUCTION_IN` |
| `production.us` | app.caphive.us | `_PRODUCTION_US` |
| `staging.in` | dev.altconnects.com | `_STAGING_IN` |
| `development` | localhost:3001 | `_DEVELOPMENT` |

Two-factor must stay off for these users. If it is switched on, the run fails and says so.

## Twice a day, with a notification

`bin/check_smoke_tests run` tests IN and US together and shows one desktop notification, pass or fail. Install the cron
lines it prints with `bin/check_smoke_tests cron` (08:30 and 18:30 IST: India morning and US East morning). Logs are kept
for 14 days in `log/smoke_tests/`. Cron runs whatever branch this checkout is on.

## What it checks

```mermaid
flowchart LR
  A["Health checks<br/>db, elastic, xirr, replication, disk"] --> B["Signed out:<br/>/funds asks for sign-in"]
  B --> F["A stylesheet and a sample zip load;<br/>/.env and /wp-login.php are not found,<br/>or refused by AWS"]
  F --> G["Guard self-test"] --> C["Sign in once"] --> D["Open each list"] --> E["Open the first record<br/>(where listed)"] --> T["Click every tab<br/>funds, investors, KYCs, calls, distributions, documents"]
  D -->|fails| S["Screenshot in tmp/smoke"]
  E -->|fails| S
  T -->|fails| S
  D --> L["Funds, commitments, calls, investors:<br/>search, sort, page 2"]
  E --> W["/cable connects;<br/>investors download as Excel"]
```

| List check | Passes when |
|---|---|
| Search for a value from the first row | Every row shown contains it |
| Search for nonsense | No rows (an ignored search would show them all) |
| Sort up, then down | The order changes |
| Page 2 | It shows rows page 1 did not |

A page **passes** only if all of these hold:

- it answers 200, at the address asked for (Access Denied redirects to the dashboard with a 200)
- the app layout rendered
- every tab on screen finished loading, with no error card
- there were no JavaScript errors, and no 5xx from any request the page made
- it did not try to write anything

A tab passes when its content arrives without a 4xx/5xx and is not blank. Tabs are read from the page, so each site is
tested on the tabs its demo user really has.

`SKIP` means it was **not** tested: the demo firm has no such record.

It does not check that figures are right, that a list has the rows it should, or that each user sees only their own.

## Why it is safe on production

| Layer | What it does |
|---|---|
| Browser guard | Only GET and HEAD leave the browser, plus one sign-in POST. It covers every window; service workers are refused. |
| Guard self-test | Each run first tries a write to an address that cannot exist, and stops if the guard did not block it. |
| Rails | `DatabaseSelector` runs GETs with database writes prevented. |
| Page list | Fixed list in `smoke_runner.rb`, not a crawler: some GETs start jobs or write on purpose. |

## What it can write

| Action | Writes |
|---|---|
| Signing in | The user's sign-in fields and session token, and one `sign_in.succeeded` security event |
| Opening a call, distribution or KYC | Re-checks its journey. If it has moved on since the last check: saves the new step, and may email that step's owner or approvers. Otherwise nothing. Accepted for the demo firms (2026-12-24). The KYC page's paid CKYC / KRA lookups are behind buttons, which are never pressed. |
| Opening a document | Records that the demo user viewed it (Viewed By). The PDF viewer's reading-time post is blocked. |
| Opening a Documents tab | Creates the record's document folder (and any missing parent folders) if it has none yet. Happens once per record. Accepted for the demo firms (2026-12-24). |

## Adding a page

1. Add it to `PAGES` in `smoke_runner.rb`.
2. Before using `detail: true`, check the `show` action and its views for `connected_to(role: :writing)` and `perform_later`.
   Deals and KPI reports write when opened, so only their lists are here.
3. Run it against development and look in `log/development.log` for `INSERT` / `UPDATE` beyond the sign-in ones.

Never point the Cucumber suite at a live site: `features/support/env.rb` truncates tables.
