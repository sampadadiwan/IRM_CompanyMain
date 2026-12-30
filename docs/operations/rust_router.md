# Running the Rust router instead of nginx (staging)

Status, 2026-12-25: **serving staging.** Staging only: production runs without it. Day-to-day note for developers: [working_with_rust.md](../engineering/working_with_rust.md). Design of the router itself: `irm-rs/docs/ROUTER.md`.

## 1. Key concepts

| Term | Meaning |
|---|---|
| ALB | Amazon's load balancer. It does https and sends plain http to port 80 of the app server |
| nginx | Today's program on port 80. It hands requests to Puma |
| Puma | The server that runs Rails |
| irm-rs (Rust) | The program in `../irm-rs`. It can take nginx's place, and can draw the list pages itself |
| Marker file | `/home/ubuntu/irm-rs/nginx_off`. While it exists, nginx does not start |

## 2. What changes

```mermaid
flowchart LR
  subgraph before["Normal"]
    A1[ALB] -->|":80"| N[nginx] -->|socket file| P1[Puma]
  end
  subgraph after["With DEPLOY_RUST=true"]
    A2[ALB] -->|":80"| R[irm-rs] -->|"127.0.0.1:3000"| P2[Puma]
    R -.->|"list pages"| D[(MySQL)]
  end
```

No infrastructure changes: the ALB, its target group and the security groups stay as they are.

### How one request is handled

```mermaid
flowchart TD
  A["Request arrives at irm-rs :80"] --> F{"A file in Rails'<br/>public folder?"}
  F -->|yes| F1["irm-rs sends it<br/>(Puma is not asked)"]
  F -->|no| C{"/cable?<br/>(live updates)"}
  C -->|yes| C1["Join the browser's connection<br/>to Puma's, both ways"]
  C -->|no| L{"A list page<br/>irm-rs can draw?"}
  L -->|yes| R["irm-rs reads MySQL<br/>and draws the page"]
  L -->|no| P["Send to Puma unchanged"]
  R --> O["On the way out: compress HTML,<br/>cache header on /assets, /css, /vendor"]
  P --> O
```

### Example: Meera opens the funds list

| Step | What happens |
|---|---|
| 1. Browser asks for `/funds` | ALB sends it to port 80 |
| 2. irm-rs receives it | It has a page for `/funds` |
| 3. Who is this? | It reads the **same** session cookie as Rails, so no second sign-in |
| 4. The page | irm-rs draws it from the same database |
| 5. Answer | irm-rs compresses it and sends it |

### The other requests her browser makes

| Request | Who answers | Note |
|---|---|---|
| The page's css and js (`/assets/...`), images, anything in `public/` | irm-rs, from the disk | The ready-made `.gz` is used, and the browser is told to keep `/assets`, `/css`, `/vendor` |
| Live updates (`/cable`) | Rails | irm-rs only carries the bytes |
| Open one fund, edit it, save | Rails | irm-rs draws list pages only |
| Download the list as `.xlsx` | Rails | Also `.pdf`, `.json`, `.csv` and API calls |
| A list filter irm-rs does not know | Rails | irm-rs hands the request over, so no wrong rows are shown |

### When something goes down

| What stops | What the visitor sees | How it recovers |
|---|---|---|
| Puma (a Rails deploy) | "Temporarily unavailable" | By itself, once Puma is back |
| irm-rs crashes | An error for about a second | systemd starts it again |
| irm-rs cannot start during a deploy | Nothing lasting | The task starts nginx again and prints the failure |

## 3. Commands

| Command | What happens |
|---|---|
| `bundle exec cap staging_in deploy` | Rails only. If irm-rs is already serving, it is restarted, not rebuilt |
| `DEPLOY_RUST=true bundle exec cap staging_in deploy` | Rails, then irm-rs is built, installed and takes port 80. It draws the list pages; Rails draws the rest |
| `bundle exec cap staging_in rust:nginx_back` | irm-rs stops, nginx serves again |

Needed on your machine: Docker, and the `irm-rs` checkout (`RUST_DIR`, default `../irm-rs`; `RUST_REF`, default `HEAD`). Only committed code is built. The first build takes about 5 minutes.

## 4. What a flagged deploy does

```mermaid
flowchart TD
  A["Build irm-rs in Docker<br/>(before anything is deployed)"] --> B[Deploy Rails as usual]
  B --> C["Add Puma's local port to shared/puma.rb<br/>(restarts Puma the first time, restores the file if Puma does not answer)"]
  C --> E["Upload to /home/ubuntu/irm-rs/releases<br/>(last 3 kept), install the service"]
  E --> F[Create the marker file, stop nginx, start irm-rs on :80]
  F --> G{Sign-in page answers?}
  G -->|yes| H[Done]
  G -->|no| I[Stop irm-rs, start nginx]
```

A failed build stops the deploy with nothing changed. A Rust failure **after** Rails is deployed does not fail the
deploy (its other steps must still run): look for `RAILS IS DEPLOYED, BUT RUST FAILED` in the output.

| Question | Answer |
|---|---|
| Why build in Docker? | The server has no `cargo`, and a build on a newer Linux does not run there |
| Why the marker file? | Every deploy ends with `service nginx restart` (`config/deploy.rb`). With port 80 taken it would fail. With the marker it does nothing and still succeeds, so no existing task changed |
| Why restart irm-rs after a plain deploy? | It reads the list of JavaScript files once, at start |

## 5. Files

| Where | File | Holds |
|---|---|---|
| IRM | `lib/capistrano/tasks/rust.rake` | The tasks and the hook after a deploy |
| IRM | `config/deploy/services/irm_rs.service.erb` | The systemd service and its settings |
| IRM | `config/deploy.rb`, `lib/tasks/nginx.rake`, `lib/capistrano/tasks/nginx_security.rake` | The `nginx:` tasks (§7) |
| irm-rs | `lib/front.rs` | Files of `public/`, HTML compression, browser caching, maintenance mode |
| irm-rs | `lib/rails_upstream.rs` | `TRUSTED_PROXIES` takes a network range |

## 6. Security

| Topic | How |
|---|---|
| Who can reach port 80 | The ALB only, as today (security group unchanged) |
| Runs as | `ubuntu`, not root; the service may only additionally bind port 80 |
| Puma's new port | Listens on `127.0.0.1`, not reachable from outside the server |
| Visitor's address | `X-Forwarded-For` is believed only from `10.0.0.0/16` |
| Lists | irm-rs reads the database with Rails' own database user. A read-only user (ROUTER.md §5) is **not set up** |

## Logs

`/home/ubuntu/IRM/shared/log/irm-rs.log`, rotated with the other logs. Each request has one id, the same as in Rails' log.

| Level | Shows | Where |
|---|---|---|
| `debug` | Date, visitor's address, route, queries, views, why it went to Rails, timings | Staging (default) |
| `info` | One line a request, warnings, errors | Default elsewhere |

Change it without a rebuild: `IRM_LOG=info bundle exec cap staging_in nginx:update`. A later `DEPLOY_RUST=true` deploy goes back to the default unless `IRM_LOG` is set again. Full description: `irm-rs/docs/LOGGING.md`.

## Refused requests

irm-rs answers scanners with 404 itself, so Rails never sees them: hidden files (`/.env`, `/.git`), `..`, other products' pages (`wp-login.php`, `phpinfo`), secret and settings files (`appsettings.json`, `server.key`), and archives asked for at the top of the site (`/admin.zip`). Files that exist in `public/` and downloads under `/rails/`, `/system/`, `/uploads/` are served as usual.

Because these no longer reach Rails, they no longer count toward its "too many 404s" IP ban. irm-rs has **no IP ban** of its own. It also ignores `Range` requests on files in `public/` (there is no video or audio there today).

## 7. The `nginx:` tasks

Each one looks for the marker file on the server, and acts on whichever is serving.

```mermaid
flowchart TD
  T["cap staging_in nginx:..."] --> M{"Marker file<br/>on the server?"}
  M -->|no| N[Acts on nginx, as before]
  M -->|yes| R[Acts on irm-rs]
```

| Task | While irm-rs serves |
|---|---|
| `nginx:switch_maintenance` | Stops Sidekiq and Puma as before; irm-rs shows the maintenance page to every request |
| `nginx:switch_app` | Ends maintenance, starts Puma and Sidekiq |
| `nginx:update` | Installs the nginx config without reloading, then reinstalls and restarts the irm-rs service |
| `nginx:security_upgrade` | Patches nginx, leaves it stopped |
| `nginx:security_audit` | No change (read only) |
| `rake "nginx:switch[...]"` on the server | Turns maintenance on or off. Works only once this code is deployed |

`rust:nginx_back` and a takeover are refused during maintenance: run `nginx:switch_app` first.

The disaster recovery checks (`dr_assess`, `dr_fix`) still look for nginx, so on a server where irm-rs serves they report it as down. **Not changed.**

## 8. What you lose while irm-rs serves

| Missing | What to do |
|---|---|
| nginx's 503 page | Rails' `500.html` is shown when Puma is down, as before |
| `nginx.access.log` | Requests are in `shared/log/irm-rs.log` |
| Protection from slow downloads | A slow reader keeps a Puma thread busy |
| A restart without dropped requests | One copy only: a few seconds of errors |

Production is refused by the flag. irm-rs sends every request for a `WEBSITE_HOSTS` name to Rails, which serves the marketing website (redirects, `www`, HSTS), so nginx's direct serving of it is lost. Production's live nginx config has not been compared (SSH was closed).

## 9. Test on staging

1. `DEPLOY_RUST=true bundle exec cap staging_in deploy` ends without errors.
2. On the server, `systemctl is-active irm-rs nginx` shows `active`, then `inactive`.
3. Sign in. Pages are styled, and a live update (a progress bar) moves.
4. Upload and download a document.
5. A plain `cap staging_in deploy` succeeds, and nginx stays `inactive`.
6. `nginx:switch_maintenance`: the site shows "Upgrade in Progress". `nginx:switch_app`: it is back.
7. `rust:nginx_back`: the site still works, now through nginx.

## 10. If something is wrong

| Symptom | Do |
|---|---|
| The site is down or odd | `bundle exec cap staging_in rust:nginx_back` |
| irm-rs does not start | Read `/home/ubuntu/IRM/shared/log/irm-rs.log` |
| Capistrano cannot reach the server | On the server: `sudo systemctl disable --now irm-rs && rm /home/ubuntu/irm-rs/nginx_off && sudo systemctl start nginx` |
