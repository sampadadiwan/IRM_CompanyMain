# Working with the Rust app (irm-rs): a note to developers

**Two rules**

| Where | Rule |
|---|---|
| **Staging** | **Always deploy with Rust**, so it is tested every day: `DEPLOY_RUST=true` |
| **Production** | **Always runs without Rust.** Rails must keep doing everything by itself |

So every change has to work both ways: with Rust in front, and with Rails alone.

## 1. What it is

| Term | Meaning |
|---|---|
| Rails | The IRM app, this repo. The master copy of every page and rule |
| irm-rs ("Rust") | A second repo, checked out beside this one. It sits in front of Rails, draws the **list pages** (funds, commitments, investors, ...) and passes everything else to Rails |
| Hand-over | Rust gets a request it cannot draw and gives it to Rails. The user notices nothing |

```mermaid
flowchart LR
  subgraph S["Staging: with Rust"]
    U1[Browser] --> R[irm-rs]
    R -->|"list pages"| D1[(Database)]
    R -->|"everything else"| P1[Rails] --> D1
  end
  subgraph P["Production: without Rust"]
    U2[Browser] --> N[nginx] --> P2[Rails] --> D2[(Database)]
  end
```

Example: Meera opens `/funds` on staging and Rust draws the list. She clicks a fund: Rails draws that page.
On production Rails draws both.

- Rust only reads the database. Saving is always Rails.
- Investors, advisors and RMs get every page from Rails, on staging too.
- **Who drew this page?** Rust's list pages have a small orange-red badge at the bottom left.

## 2. Set up (once)

You need [rustup](https://rustup.rs) (stable), a C compiler, and Docker (for deploys only). From the IRM folder:

```bash
git clone https://github.com/ausangshukla/IRM-rs.git ../irm-rs    # the folder name matters: irm-rs, beside IRM
cd ../irm-rs
mkdir -p tmp                                                       # the test log goes here; git does not carry it
ln -s ../IRM/.env .env
ln -s ../IRM/.env.development .env.development
(cd config && for f in database.yml credentials master.key locales; do ln -s ../../IRM/config/$f $f; done)
```

The links reuse Rails' own settings and keys. They are git-ignored: never commit them.

## 3. Pull, build and run

Pull **both** repos together. The main branch is `main` in IRM and `master` in irm-rs.

```bash
git pull                              # in IRM
cd ../irm-rs && git pull && cargo build
```

To use it, start Rails on 3001 as usual, then:

```bash
cd ../irm-rs && RAILS_UPSTREAM=http://localhost:3001 ROCKET_PORT=8001 cargo run
```

| Address | What you see |
|---|---|
| http://localhost:8001 | With Rust, as on staging |
| http://localhost:3001 | Without Rust, as on production |

Start Rails first: Rust reads the list of JavaScript files from it once, at start. Restart Rust after adding a JavaScript file.

## 4. Test with and without Rust

The same feature files run both ways. Only `RUST=true` differs. Run these from the IRM folder, with Redis up on 6379.

| | Command |
|---|---|
| **Without Rust** | `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/rust_lists/funds.feature` |
| **With Rust** | `RUST=true TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/rust_lists/funds.feature` |
| All lists, without | `pcuc -n 4 features/rust_lists` |
| All lists, with | `RUST=true pcuc -n 4 features/rust_lists` |

- `RUST=true` builds and starts Rust by itself. The first build takes a few minutes. It uses the irm-rs code **on your disk**, so pull first.
- Add `BROWSER=true` in front to watch. Never run two `pcuc` at once ([pcuc.md](testing/pcuc.md)).
- Do not edit either repo during a run.

**A green run is not enough.** Rust may have handed the page to Rails. Read the "Answered by" table printed at the end of a Rust run:

| Without Rust | With Rust | Meaning |
|---|---|---|
| pass | pass, and the list says `rust` | Good |
| pass | pass, but the list says `rails` | Rust was not tested. The reason is after `why:` in `../irm-rs/tmp/cucumber-rust-<n>.log` |
| pass | fail | Usually Rust is behind Rails: fix it in irm-rs |
| fail | either | Fix Rails first |

## 5. What to do when you change something

| You change | Test without | Test with | Also change irm-rs? |
|---|---|---|---|
| A list page: columns, search, filters, sorting, buttons | Yes | Yes | **Yes** |
| A policy, or who may see which rows of a list | Yes | Yes | **Yes, and never leave it for later**: staging would show the wrong rows |
| A column or table that a list reads (rename, remove) | Yes | Yes | **Yes** |
| The sidebar, top bar or page layout | Yes | Yes | **Yes**: Rust draws its own copy around the lists |
| A record page, form, job, email, report | Yes | Not needed | No |

Order: **Rails first, then Rust copies it.** Never put a feature or a rule in Rust only, because production would not have it.
If you cannot write the Rust half, say so in your pull request, so that someone picks it up before the staging deploy.

## 6. Deploy

**Staging, always like this:**

```bash
git -C ../irm-rs fetch origin
DEPLOY_RUST=true RUST_REF=origin/master bundle exec cap staging_in deploy
```

| Part | Why |
|---|---|
| `DEPLOY_RUST=true` | Without it, the **old** Rust keeps running in front of your **new** Rails |
| `RUST_REF=origin/master` | The deploy builds from **your** irm-rs folder. Without this it ships whatever commit you happen to be on, perhaps an old one |

Merge your irm-rs change to `master` first. The build runs in Docker on your machine (about 5 minutes the first time).

**Then check:** the output must not contain `RAILS IS DEPLOYED, BUT RUST FAILED` (the deploy itself still ends normally).
Open a list on staging and look for the badge.

**Production, as always, no flag:**

```bash
bundle exec cap production_in deploy
bundle exec cap production_us deploy
```

Do not `export DEPLOY_RUST` or put it in your shell profile. A production deploy with the flag stops at the start, with nothing changed.

**Staging is broken and you suspect Rust?** `bundle exec cap staging_in rust:nginx_back` puts nginx back.
Report what failed, and deploy with Rust again once it is fixed. More: [rust_router.md](../operations/rust_router.md).

## 7. For your AI assistant

The instructions for AI assistants are in [`AGENTS.md`](../../AGENTS.md), section 5. If yours does not read that file by itself, tell it to.
Claude Code: add the line `@AGENTS.md` to your own `CLAUDE.md` (that file is git-ignored here, so everyone has their own).

## 8. Read more

| Topic | Where |
|---|---|
| What happens on the server, logs, when something is wrong | [rust_router.md](../operations/rust_router.md) |
| How the tests run against Rust, and what cannot work | `../irm-rs/docs/CUCUMBER.md` |
| The irm-rs code and its rules | `../irm-rs/README.md`, `../irm-rs/CLAUDE.md` |
