# A server per client for CKYC and KRA — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/kyc/registry-server/spec.md) · [LLD](lld.md) · [Production Elastic IP limit](prod-eip-limit.md)

> This document explains HOW the proposal is built. Where the build differs from the plan: [Changed during the build](#changed-during-the-build).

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
  - [① Connection form](#-connection-form)
  - [② Checks on save](#-checks-on-save)
  - [③ Saved server IP](#-saved-server-ip)
  - [④ Lookup or test](#-lookup-or-test)
  - [⑤ Client's server and ⑥ Registry](#-clients-server-and--registry)
  - [⑦ Down check](#-down-check)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- One column, `server_ip`, on `ckyc_connections` and `kra_connections`.
- The two existing transports take their proxy address from that column instead of `ENV["CKYC_EGRESS_PROXY"]`.
- It follows the existing pattern: everything that differs per client for CKYC and KRA already lives on the connection record.

### The idea in one picture

```mermaid
flowchart LR
    F["① Connection form<br/>admin types the server IP"]
    V["② Checks on save<br/>private, and this client's own"]
    S["③ Saved server IP<br/>on the client's connection"]
    L["④ Lookup or test<br/>whose request is this?"]
    P["⑤ Client's server<br/>passes the request on"]
    R["⑥ Registry<br/>CERSAI or CVL"]
    D["⑦ Down check<br/>is each server up?"]
    F -- "typed IP" --> V
    V -- "valid IP" --> S
    S -- "which server" --> L
    L -- "request" --> P
    P -- "from its IP" --> R
    S -- "all servers" --> D
    D -- "probe" --> P
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph RULES["One client"]
        A["Entity<br/>Acme Capital"] --> B["CKYC connection"]
        A --> C["KRA connection"]
    end
    subgraph REC["One server"]
        D["Server IP<br/>private, 10.0.1.150"] --> E["tinyproxy<br/>port 8888"]
        E --> F["Elastic IP<br/>whitelisted"]
    end
    B --> D
    C --> D
```

- The top box is what CapHive already has: a client and up to two connection records.
- The middle is the AWS machine that already exists per client.
- The only new thing is the two arrows between them.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Client | An entity with a CKYC and/or KRA connection | Acme Capital | `entities` |
| Connection | A client's CKYC or KRA setup, super admin only | Acme · LIVE | `ckyc_connections`, `kra_connections` |
| Server IP | Private IPv4 of the client's server | `10.0.1.150` | `server_ip` on both |
| Elastic IP | Public IP the server goes out as | `13.233.10.20` | Not stored (AWS) |
| tinyproxy | CONNECT proxy on the server; TLS stays app-to-registry | port `8888` | Not stored |
| Registry | CERSAI for CKYC, CVL for KRA | `www.ckycindia.in` | Not stored |
| Not tested | Status of a connection whose test no longer proves anything | After a server move | `status` |
| Super admin | CapHive user with the `super` role | Meera | roles |

#### Server ownership — one client, one server

- **What:** a server IP may appear on connections of one client only.
- **Why:** two clients on one IP is exactly what this change exists to prevent, and a typo is the easy way to get there.

| Kind / trigger | What it does | Example |
|---|---|---|
| New connection, first for the client | Any free private IP is accepted | Acme CKYC, `10.0.1.150` |
| New connection, client has the other one | Must equal the other one's IP | Acme KRA must be `10.0.1.150` |
| Edit that changes the IP | Accepted if free; the other connection follows | Both move to `10.0.1.162` |
| Another client's IP | Refused | Beta enters `10.0.1.150` |

**What it does NOT cover:** rows that already share an IP at deploy time (staging test funds, for example). The rule runs when the IP is set or changed, so those rows keep saving.

```mermaid
sequenceDiagram
    actor M as Meera
    participant App as CapHive
    M->>App: Acme CKYC, server 10.0.1.150
    App-->>M: saved
    M->>App: Beta CKYC, server 10.0.1.150
    App-->>M: refused, this server belongs to another client
    M->>App: Acme CKYC, change to 10.0.1.162
    App-->>M: saved, Acme KRA moved too, both Not tested
```

**Rules**
- Compared across both tables.
- "Another client" means a different `entity_id`.
- On a refused save nothing changes, including the other connection.

### Walkthrough: one example, start to finish

- Setup: Exponentia is live on `10.0.1.111`. Acme is new, its server is `10.0.1.150`.
- Legend: **Connected** and **Not tested** are the connection's status.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Deploy | Nobody types anything | the saved server IP (③) is filled from today's env var | Exponentia CKYC: 10.0.1.111, Connected |
| 2 | Mon 10:00 | Meera saves Acme CKYC with `13.233.10.20` | checks on save (②) refuse a public IP | No Acme connection |
| 3 | Mon 10:01 | She saves it with `10.0.1.150` | checks on save (②) pass | Acme CKYC: 10.0.1.150, **Not tested** |
| 4 | Mon 10:02 | She clicks Test connection | the test (④) sends through Acme's server (⑤) | Acme CKYC: **Connected** |
| 5 | Tue 15:00 | Priya fetches an investor's CKYC | the lookup (④) reads the saved IP (③) | Same as row 4 |
| 6 | Wed 03:10 | Acme's server hangs | the down check (⑦) fails at 03:10 and 03:15 and emails ops | Acme: lookups fail<br>Exponentia: **unaffected** |
| 7 | Wed 09:00 | Ops replace the server, Meera changes the IP to `10.0.1.162` | checks on save (②) move both Acme connections | Acme CKYC: **Not tested**<br>Acme KRA: **Not tested** |

```
Row 6, ops inbox
+-------------------------------------------------+
| CKYC and KRA are unreachable for Acme Capital   |
| Server 10.0.1.150. The last two checks failed.  |
+-------------------------------------------------+
```

**What to notice**
- Nothing in any lookup asks "which environment am I in" to pick a server.
- The mistake in row 2 cost one form submit, not a failed investor lookup.
- The outage in row 6 is one client wide.
- The server move in row 7 is one edit, although Acme has two connections.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | The connection decides the server | Column read at send time | [④](#-lookup-or-test) |
| 2 | Fail closed | Blank IP means no request | [④](#-lookup-or-test) |
| 3 | Own server only | Validated across both tables | [②](#-checks-on-save) |
| 4 | Backfill from today's value | Deploy changes nothing for Exponentia | [③](#-saved-server-ip) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block users? | Only a client whose connection has no server IP, which after the backfill is nobody. |
| Do servers need reconfiguring? | No. tinyproxy and its allowlist are unchanged. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    F["① Ckyc/KraConnectionDashboard<br/><i>adds the Server IP field</i>"]:::mod
    V["② WithServerIp concern<br/><i>validates, keeps siblings in step</i>"]:::new
    S["③ server_ip column<br/><i>one value per connection</i>"]:::new
    L["④ Cersai::Transport, Cvl::Transport<br/><i>open the connection via the IP</i>"]:::mod
    P["⑤ tinyproxy on the host<br/><i>forwards to allowlisted hosts</i>"]:::reuse
    R["⑥ CERSAI, CVL<br/><i>check the source IP</i>"]:::reuse
    D["⑦ CkycProxyCheckJob<br/><i>probes each distinct IP</i>"]:::mod
    F -- "server_ip param" --> V
    V -- "validated value" --> S
    S -- "connection.server_ip" --> L
    L -- "CONNECT :8888" --> P
    P -- "TLS, unopened" --> R
    S -- "distinct IPs" --> D
    D -- "ProxyCheck.failure(ip)" --> P
    click F "#-connection-form" "Open card 1"
    click V "#-checks-on-save" "Open card 2"
    click S "#-saved-server-ip" "Open card 3"
    click L "#-lookup-or-test" "Open card 4"
    click D "#-down-check" "Open card 7"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Form | Both Administrate dashboards | Shows and submits the field | Request | Nothing | [card ①](#-connection-form) |
| ② | Checks | `WithServerIp` | Validates and syncs | Model save | Accept or refuse | [card ②](#-checks-on-save) |
| ③ | Saved IP | `server_ip`, one migration | Holds the value | Deploy backfill | Nothing | [card ③](#-saved-server-ip) |
| ④ | Lookup/test | Both `Transport` modules, `usable?` | Builds the HTTP client | Every call | Send or refuse | [card ④](#-lookup-or-test) |
| ⑤ | Server | tinyproxy | Forwards | Every call | Allowed host | [card ⑤](#-clients-server-and--registry) |
| ⑥ | Registry | CERSAI, CVL | Answers | Every call | IP accepted | [card ⑥](#-clients-server-and--registry) |
| ⑦ | Down check | `CkycProxyCheckJob`, `ProxyCheck`, `CkycOpsMailer` | Probes and emails | Cron, 5 min | Who to report | [card ⑦](#-down-check) |

### One run, end to end

```mermaid
sequenceDiagram
    participant U as Fund staff
    participant C as CkycConnection
    participant G as Cersai Gateway
    participant T as Cersai Transport
    participant P as tinyproxy 10.0.1.150
    participant R as CERSAI
    U->>C: fetch CKYC for Acme
    C-->>G: usable, server_ip 10.0.1.150
    G->>T: post(url, xml, server_ip)
    T->>P: CONNECT www.ckycindia.in:443
    P->>R: TCP from Acme's Elastic IP
    T->>R: TLS 1.3 and signed request
    R-->>T: signed answer
    T-->>G: body
    G-->>U: CKYC record
```

### Lifecycles

- No new status. The existing stored `status` gains one trigger for going back to Not tested.

```mermaid
stateDiagram-v2
    NotTested --> Connected: test passes
    NotTested --> Failed: test fails
    Failed --> Connected: test passes
    Connected --> Failed: test fails
    Connected --> NotTested: server IP or<br/>login changes
    Failed --> NotTested: server IP or<br/>login changes
```

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Admin › CKYC connections | No server field | Required Server IP | Super admins |
| Admin › KRA connections | No server field | Required Server IP | Super admins |
| Ops outage email | "the proxy to CERSAI is failing" | Names client and IP | Ops |

**Main journey**

```
+---------------------------------------------+
| New CKYC connection                         |
|  Entity       [ Acme Capital             v] |
|  Signing key  [ ...                       ] |
|  Server IP *  [ 10.0.1.150                ] | (1)
|                              [ Create ] (2) |
+---------------------------------------------+
```

| Step | The user | They see |
|---|---|---|
| 1 | Types the private IP at (1) | Field tooltip: "The private IP of this client's CKYC server, like 10.0.1.111" |
| 2 | Clicks Create at (2) | The connection's page, or the refusal at the top of the form |
| 3 | Clicks Test connection | Connected, or the existing failure message |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| CKYC connection form and show | Administrate form, show | The same screens as they are today | Unchanged | None | Unchanged | None | Unchanged | Unchanged | Field tooltip | Unchanged |
| KRA connection form and show | Administrate form, show | CKYC connection form and show | Unchanged | None | Unchanged | None | Unchanged | Unchanged | Field tooltip | Unchanged |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Column on each connection | It is where the admin enters it |
| D2 | Fail closed, no env fallback | A fallback shares a server at the moment someone makes a mistake |
| D3 | Sync siblings on edit, refuse mismatch on create | Otherwise a server move deadlocks |
| D4 | Backfill in the migration | The column doesn't exist before the deploy, so nobody can fill it first |
| D5 | Probe per distinct IP, in the existing job | One cron entry, any number of clients |

#### D1. Column on each connection

- **Problem:** CKYC and KRA are separate records but share one server per client.
- **Decision:** `server_ip` on both tables, shared rules in one `WithServerIp` concern.
- **Why:**
  - The person adding a connection enters everything on one form.
  - Both transports already have their connection, or its gateway does.
- **Not chosen:** a `ckyc_servers` table with its own admin screen. A third record and a second place to visit, for one string.
- **Where:** `CkycConnection`, `KraConnection`, `WithServerIp`.

#### D2. Fail closed

- **Problem:** what to do when the column is blank.
- **Decision:** `usable?` is false without `server_ip`, and both transports refuse to open a connection without one.
- **Why:**
  - CKYC already has a message for an unusable connection.
  - KRA already falls through to Digio for an unusable connection.
- **Not chosen:** fall back to `CKYC_EGRESS_PROXY`. It would send a new client's requests from Exponentia's IP.
- **Where:** both models' `usable?`, both `Transport.http_for`.

#### D3. Siblings

- **Problem:** Acme has both connections on `.150` and its server is replaced by `.162`. If each record refuses to differ from the other, neither can be edited.
- **Decision:** a mismatch is refused on create. On an edit that changes the IP, the other connection is updated in the same transaction and reset to Not tested.
- **Why:**
  - One edit moves a client.
  - The two values can't drift.
- **Not chosen:** refuse on edit too (deadlock), or warn only (drift).
- **Where:** `WithServerIp`.

#### D4. Backfill

- **Problem:** on deploy, D2 would stop Exponentia until someone typed an IP.
- **Decision:** the migration that adds the column sets it, on rows where it is blank, to the host part of `CKYC_EGRESS_PROXY`. With the variable unset (US, a laptop) it does nothing.
- **Why:**
  - Every existing direct connection uses that server today, so this changes no behaviour.
  - No window where lookups are refused.
- **Not chosen:** a post-deploy rake task. CKYC would be down between the deploy and the task.
- **Where:** the migration. Verified by [post-deploy step](#post-deploy-steps) `check-server-ips`.

#### D5. One job, many servers

- **Problem:** the job probes one env var address and keeps one failure counter.
- **Decision:** `CkycProxyCheckJob` loops over the distinct `server_ip`s of both tables and keys its failure state by IP.
- **Why:**
  - A new client is monitored as soon as its connection is saved.
  - The cron entry doesn't change.
- **Not chosen:** a job or cron entry per client.
- **Where:** `CkycProxyCheckJob`, `Ckyc::Cersai::ProxyCheck`, `CkycOpsMailer`.

**FAQ**

| Question | Answer |
|---|---|
| Why not a unique index on `server_ip`? | One client's two rows share a value across tables, and existing rows may already share one. |
| Is the port configurable? | No. 8888, as `tinyproxy_setup.sh` and the security groups already assume. |
| Does CKYC 2.0 change? | No. The field is required only for direct CKYC; 2.0 calls a service URL. |

---

## 3. One card per box

### ① Connection form

The two existing Administrate forms and show pages, with one more attribute.

| Owns | Reads / receives | Produces |
|---|---|---|
| Field, label, tooltip | Super admin input | `server_ip` param |

- Added to form and show attributes of both dashboards.
- For CKYC it is hidden when the stack runs 2.0, like the other version-specific fields.
- Access is unchanged: both admin controllers already require the `super` role.

**Worked examples:** H1, H2, X6

**FAQ**

| Question | Answer |
|---|---|
| Is it masked like the secrets? | No. A private IP is not a secret, and ops need to read it. |

### ② Checks on save

A concern shared by the two connection models, holding every rule about the value.

| Owns | Reads / receives | Produces |
|---|---|---|
| Format, ownership, sibling sync | Both tables, scoped by `entity_id` for the sibling | Errors, or a saved pair |

```mermaid
flowchart TD
    A["save"] --> B{"blank?"}
    B -- "yes" --> X1["refuse: enter it"]
    B -- "no" --> C{"IP changed?"}
    C -- "no" --> OK["save"]
    C -- "yes" --> D{"private IPv4?"}
    D -- "no" --> X2["refuse: public<br/>or not an IP"]
    D -- "yes" --> E{"another client<br/>has it?"}
    E -- "yes" --> X3["refuse"]
    E -- "no" --> F{"new record and<br/>sibling differs?"}
    F -- "yes" --> X4["refuse: name<br/>sibling's IP"]
    F -- "no" --> G["save, move sibling,<br/>both Not tested"]
```

- Private means RFC 1918. Loopback is also accepted outside production.
- The sibling is written without re-running its own sync.

**Worked examples:** E1, E2, E3, X1, X2, X3, X4, X5

**FAQ**

| Question | Answer |
|---|---|
| Two admins save the same IP for two clients at once? | Both could pass. Super admin only and rare; the post-deploy check and the connections list show it. |

### ③ Saved server IP

The column itself and its one-time fill.

| Owns | Reads / receives | Produces |
|---|---|---|
| `server_ip` on two tables | `CKYC_EGRESS_PROXY`, once, in the migration | Backfilled rows |

- The fill touches only rows where the column is blank, and no other column. Status stays as it was.

**Worked examples:** E4

**FAQ**

| Question | Answer |
|---|---|
| What if the env var isn't loaded when migrations run? | Rows stay blank and `check-server-ips` catches it straight after the deploy. The step gives the fix. |

### ④ Lookup or test

The two transport modules, which today read the env var in `http_for`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Proxy choice | `connection.server_ip` | An HTTP client bound to that proxy, or a refusal |

- CKYC: `Gateway#exchange` passes `connection.server_ip` to `Transport.post`.
- KRA: `Transport` already receives the connection.
- Both Test connection actions go through these same paths, so they need no code of their own.
- A blank IP raises the existing "registry unavailable" error with a new reason, before any socket is opened.

**Worked examples:** H3, H4, H5, H6, E5, X7, X8, X9

**FAQ**

| Question | Answer |
|---|---|
| Is TLS affected? | No. TLS still runs from the app to the registry with the same minimum versions. |
| Are requests retried on another server? | No. Requests are never retried, as today. |

### ⑤ Client's server and ⑥ Registry

Unchanged. A t3.small running tinyproxy, made by `ckyc:host:create`, and the two registries behind it.

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing new | CONNECT on 8888 from the app servers | A connection from the client's Elastic IP |

- The only edit nearby: `ckyc:host:create` prints "Server IP for the client's connections: x" instead of an env var line.

**Worked examples:** X9

**FAQ**

| Question | Answer |
|---|---|
| Can the app reach a new client's server without infra work? | Yes. `ckyc:host:create` already opens 8888 to the app servers' security group. |

### ⑦ Down check

The existing 5-minute job, looping over servers.

| Owns | Reads / receives | Produces |
|---|---|---|
| Per-IP failure count in the cache | Distinct `server_ip` with their clients' names | Down and recovered emails |

| Responsibility | Decision |
|---|---|
| Queue | `low`, as today |
| Retries | None of its own; the next tick is the retry |
| Idempotency | `alerted` flag per IP |
| Transaction | None |

- `bin/rails ckyc:proxy:check` prints one line per server: client, IP, OK or the error.

**Worked examples:** H7, E6, E7, E8, E9, X10

**FAQ**

| Question | Answer |
|---|---|
| Does a KRA-only client's server get the CERSAI probe? | Yes. Every server has the same allowlist, so reaching CERSAI proves the server is up. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Models {
        class WithServerIp {
            <<Concern>>
            +clients_by_server() Hash
        }
        class CkycConnection {
            <<Model>>
            +usable?() bool
        }
        class KraConnection {
            <<Model>>
            +usable?() bool
        }
    }
    namespace Transports {
        class CersaiTransport {
            <<Service>>
            +post(url, body, server_ip) String
            +http_for(url, server_ip) HTTP
        }
        class CvlTransport {
            <<Service>>
            +post(connection, path, payload) Hash
            +http_for(url, server_ip) HTTP
        }
    }
    namespace Monitoring {
        class ProxyCheck {
            <<Service>>
            +failure(server_ip) String
        }
        class CkycProxyCheckJob {
            <<Job>>
            +perform()
        }
        class CkycOpsMailer {
            <<Mailer>>
            +proxy_down()
            +proxy_recovered()
        }
    }
    CkycConnection ..> WithServerIp
    KraConnection ..> WithServerIp
    CersaiTransport ..> CkycConnection
    CvlTransport ..> KraConnection
    CkycProxyCheckJob --> ProxyCheck
    CkycProxyCheckJob --> WithServerIp
    CkycProxyCheckJob --> CkycOpsMailer
    ProxyCheck --> CersaiTransport
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o| ckyc_connections : "has"
    entities ||--o| kra_connections : "has"
    ckyc_connections {
        bigint id PK
        bigint entity_id FK
        string status
        string server_ip "NEW"
    }
    kra_connections {
        bigint id PK
        bigint entity_id FK
        string status
        string server_ip "NEW"
    }
```

**Indexes:** none added. Both tables hold one row per client.

**Schema changes**

**`ckyc_connections`** (existing): needs to know which server its requests leave from.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `server_ip` | Added: string(45), null allowed | The private IP used as the proxy. Null only for CKYC 2.0 rows and environments with nothing to backfill |

**`kra_connections`** (existing): the same, for direct KRA.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `server_ip` | Added: string(45), null allowed | The private IP used as the proxy. Null only in environments with nothing to backfill |

**Changes to existing models:**
- Both include `WithServerIp`, and both `usable?` require `server_ip`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `server_ip` form param | Form holds no rules |
| ② → ③ | Valid private IPv4 string | Only the concern writes a sibling |
| ③ → ④ | `connection.server_ip` | Transports read, never write |
| ④ → ⑤ | HTTP CONNECT to `server_ip:8888` | Never to any other proxy |
| ⑤ → ⑥ | Forwarded TCP | Proxy never sees plaintext |
| ③ → ⑦ | `{ ip => [client names] }` | One grouped read per tick |
| ⑦ → ⑤ | `ProxyCheck.failure(ip)`: nil or error text | No registry request is sent |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Server unreachable (changed) | Two failed checks in a row for one IP | `SUPPORT_EMAIL_TO` | Email | No | On | Once per outage per IP |
| Server reachable again (changed) | First passing check after that email | `SUPPORT_EMAIL_TO` | Email | No | On | Once per recovery |

- Investors and client users receive nothing new.

### Cross-cutting concerns

#### Transactions and queries

- An IP change writes two rows (the connection and its sibling) in the save's transaction.
- The ownership check is one `exists?` per table, on tables with one row per client.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Server unreachable | Ops | Email (⑦) | Client name, IP, error |
| Blank `server_ip` reaches a transport | Nobody | Warn log with connection id | Should be unreachable behind `usable?` |
| Registry refuses the IP | As today | Existing setup-refused email / test message | Unchanged |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All code stays in `core/investor_kycs` and `core/base` admin | Existing connection code | ①-⑦ |
| 2 | Thin controllers, skinny models | No controller logic; rules in a concern | Existing model validations | ② |
| 3 | Single responsibility | Concern owns the value, transport owns the socket | Existing transports | ②, ④ |
| 4 | Reuse before you add | Existing models, transports, job, mailer extended | `reset_status_when_login_changes` | ②, ⑦ |
| 5 | Configuration as data | Moves an env var into per-client data | `fi_code` per entity | ③ |
| 6 | Explicit state machines | One new trigger for an existing transition | Existing `status` | ② |
| 7 | Append-only audit records | not needed — `audited` already records the change | `audited` on both models | ③ |
| 8 | Background work | Same idempotent job, state keyed per IP | `CkycProxyCheckJob` | ⑦ |
| 9 | Notifications | Existing ops mailer, two templates edited | `CkycOpsMailer` | ⑦ |
| 10 | UI | One Administrate attribute, no new CSS | Existing dashboards | ① |
| 11 | Queries and data | One grouped read per tick | n/a | ⑦ |
| 12 | AI | not needed — no AI | n/a | n/a |
| 13 | Rollout | Ships in one phase; backfill keeps behaviour identical | Post-deploy steps | ③ |
| 14 | YAGNI / DRY | No servers table, no configurable port | n/a | D1 |

#### Performance

- At most one row per client in each table: tens of rows.
- Lookups add no query: the connection is already loaded.
- The job probes servers one after another with the existing open timeout. Past roughly 20 clients this should fan out; not now.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Connection save | 1 | ≤ 6 beyond today | Sibling by `entity_id`; one `exists?` per table | n/a |
| CKYC or KRA lookup | 1 | 0 beyond today | Uses the loaded connection | n/a |
| `CkycProxyCheckJob` | 1-20 servers | ≤ 3 | One read per table with `entity` preloaded | Client names |
| Connection index pages | 1-20 | 0 beyond today | Column is on the row | n/a |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Existing policies and super-role guard cover the field | Admin controllers | X6 |
| 2 | Tenant isolation | Sibling is loaded by the record's own `entity_id`; ownership check refuses another client's IP | ② | X4 |
| 3 | Mass assignment | Only `server_ip` is added; status is never permitted | ① | X6 |
| 4 | No code from data | The value is parsed with `IPAddr`, nothing evaluated | ② | X3 |
| 5 | Injection | Bound parameters only; a non-IP can't be saved, so it can't inject into a URL | ② | X3 |
| 6 | Background jobs | Job takes no ids and reads current rows each tick | ⑦ | E9 |
| 7 | Files and documents | N/A — no uploads | n/a | n/a |
| 8 | AI / LLM | N/A — no AI | n/a | n/a |
| 9 | Webhooks, tokens, links | N/A — none | n/a | n/a |
| 10 | Rate limiting and cost | N/A — no new endpoint | n/a | n/a |
| 11 | Audit and logging | `audited` records who changed `server_ip` and from what | Models | E2 |
| 12 | Verification | Brakeman, bundler-audit, super-only scenario | Features | X6 |
| 13 | Stored paths and merge fields | N/A — no stored paths | n/a | n/a |
| 14 | File names from data | N/A — no files | n/a | n/a |
| 15 | Hosts and URLs | A stored value decides where the server connects (SSRF): private IPv4 only, fixed port, tinyproxy allowlists the destination, TLS certificate of the registry is still verified | ②, ④ | X3, H3 |
| 16 | Enforce at the endpoint, not the button | Rules are model validations, so a direct request meets them | ② | X6 |
| 17 | Impersonation | Screens already require the signed-in user to hold `super` | Admin controllers | X6 |
| 18 | Second person on money | N/A — no money figures | n/a | n/a |
| 19 | Verification flags | An IP change resets `status`; `status` is not permitted from a request | ② | E1 |
| 20 | Security events | The existing `ckyc_connection.changed` / `kra_connection.changed` events gain a server change | Models | E2 |
| 21 | PII and secrets | N/A — a private IP is neither | n/a | n/a |
| 22 | Emails that carry access | N/A — ops email has no links or attachments | n/a | n/a |
| 23 | Front end | Standard escaped Administrate field | ① | H1 |
| 24 | Inbound and switch-on | N/A — nothing behind a flag, nothing inbound | n/a | n/a |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Acme Capital | India, FI code set, server `10.0.1.150` |
| Entity | Exponentia | India, FI code set, server `10.0.1.111` |
| User | Meera | `super` role |
| Feature A | `features/kyc/ckyc_server_per_client.feature` | New |
| Feature B | `features/kyc/ckyc_proxy_check.feature` | Existing, extended |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | CKYC connection saved | Acme, no connections | Meera saves it with `10.0.1.150` | Saved, page shows the IP | CKYC connection saved with a private IP | A |
| H2 | KRA connection saved | Acme CKYC on `.150` | Meera saves Acme KRA with `.150` | Saved | KRA connection saved with the client's server IP | A |
| H3 | CKYC lookup routed | Acme Connected on `.150` | A search runs | CERSAI connection opened through `.150:8888` | CKYC lookup | A |
| H4 | KRA lookup routed | Acme KRA Connected on `.150` | A lookup runs | CVL connection opened through `.150:8888` | KRA lookup | A |
| H5 | CKYC test routed | Acme on `.150` | Meera clicks Test connection | Test request opened through `.150:8888` | CKYC test connection | A |
| H6 | KRA test routed | Acme KRA on `.150` | Meera clicks Test connection | Test request opened through `.150:8888` | KRA test connection | A |
| H7 | All servers up | Acme and Exponentia, both reachable | The check runs 3 times | No emails | All servers reachable | B |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Move resets the test | Acme CKYC Connected on `.150` | Meera changes it to `.162` | Not tested | Tested connection moved to a new server | A |
| E2 | Move takes both | Acme CKYC and KRA Connected on `.150` | Meera changes CKYC to `.162` | Both on `.162`, both Not tested | Client with both connections moves server | A |
| E3 | Unrelated edit | Acme CKYC Connected on `.150` | Meera saves it unchanged | Still Connected | Unrelated edit | A |
| E4 | Backfill | Two connections with no IP, env var `http://10.0.1.111:8888` | The backfill runs | Both hold `10.0.1.111`, statuses unchanged | Deploy with existing connections | A |
| E5 | Env var ignored | Env var names `10.9.9.9`, Acme on `.150` | A search runs | Opened through `.150` | Environment-wide proxy setting is ignored | A |
| E6 | One failed check | Acme's server failing | The check runs once | No emails | One failed check | B |
| E7 | Long outage | Acme's server failing | The check runs 6 times | One email | Long outage | B |
| E8 | Recovery | Acme reported down | Its server answers, the check runs twice | One "reachable again" email naming Acme | Server back | B |
| E9 | Probed once | Acme CKYC and KRA both on `.150` | The check runs once | One probe of `.150` | Server shared by a client's two connections | B |
| E10 | Failures not in a row | Acme's server failing, then up, then failing | The check runs at each of the three | No emails | One failed check | B |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | CKYC, blank IP | Acme | Meera saves with no IP | "Enter the client's server IP" | CKYC connection without a server IP | A |
| X2 | KRA, blank IP | Acme | Meera saves with no IP | "Enter the client's server IP" | KRA connection without a server IP | A |
| X3 | Not a private IP | Acme | Meera enters `13.207.139.133`, `169.254.169.254`, `acme-server` (outline) | Public-IP message, or "Enter an IP address, like 10.0.1.111"; nothing saved | Value that is not a private IP | A |
| X4 | Another client's IP | Exponentia on `.111` in CKYC, or in KRA only (outline) | Meera saves Acme with `.111` | "This server belongs to another client" | Another client's server | A |
| X5 | Mismatch on create | Acme CKYC on `.150` | Meera creates Acme KRA with `.151` | "This client's CKYC connection uses 10.0.1.150" | New connection that disagrees with the client's other one | A |
| X6 | Not a super admin | A fund admin of Acme | They POST a connection with a server IP | Refused, nothing saved | Non-super user submits a server IP | A |
| X7 | CKYC, no IP at lookup | Acme CKYC row with a blank IP | Staff fetch CKYC | "CKYC isn't set up for this fund yet.", no call to CERSAI | CKYC connection with no server IP | A |
| X8 | KRA, no IP at lookup | Acme KRA row with a blank IP | Staff fetch KRA | No call to CVL; the Digio path is used | KRA connection with no server IP | A |
| X9 | One server down | `.150` refuses, `.111` works | Each client runs a search | Acme: registry isn't responding. Exponentia: result | One client's server is down | A |
| X10 | Outage email | `.150` failing, `.111` passing | The check runs twice | One email naming Acme Capital and `.150` | Server down | B |

### Testing

- Cucumber only. Feature A is new and reuses the faked CERSAI and CVL steps from the existing direct CKYC and KRA features; Feature B extends the existing proxy-check feature and steps.
- Existing scenarios that create a connection get a server IP in their setup; `spec/factories/kra_connections.rb` gets a default.
- Every scenario carries a comment naming its ID, and code comments name the IDs they implement.

### Risks and open questions

- Env var not loaded when the migration runs → rows stay blank and lookups refuse. Mitigation: post-deploy step `check-server-ips` straight after the deploy, with the fix written out.
- More than one existing client on a stack → the backfill puts them all on today's server. Mitigation: the same step lists clients per server, so ops see it.
- Production Elastic IP limit → a second client's server can't be created. Mitigation: [prod-eip-limit.md](prod-eip-limit.md), independent of this code.
- A KRA connection that becomes Not tested after a server move → its lookups go through Digio until retested. Mitigation: called out in the QA checklist (E2).
- Open questions: none.

### Changed during the build

- **The other connection is saved with its callbacks** (`save!(validate: false)`), not written with `update_columns`. Its status reset, token reset, audit row and security event come from the code that already does them.
- **The CKYC certificate is compared without line endings.** The edit form sends it back with CRLF, so before this every save of a CKYC connection counted as a new certificate and reset it to Not tested, which E3 forbids.
- **`ckyc:proxy:check` also lists connections with no server IP**, and exits non-zero for them, so the post-deploy check catches a backfill that didn't run.
- **E10** was added for the existing "failures that are not in a row" scenario, which the plan's table had left out.
- **`check-server-ips` is two steps**, `-staging` and `-production`: step ids are unique within a post-deploy file.

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| `check-server-ips-staging`, `check-server-ips-production` | staging_in, production_in | On an app server: `bin/rails ckyc:proxy:check` | Confirms the backfill ran and each server answers | Every client with a connection is listed with its server IP and `OK`. If a client shows no IP, open its connection in Admin, enter the IP and click Test connection |
| `second-server-test` | staging_in | Create a second server, give it to a test client, run Test connection for both clients and read `/var/log/tinyproxy/tinyproxy.log` on both servers | Proves routing on real machines; unit of proof is which log the request appears in | Each client's test appears only in its own server's log. Delete the test server and release its Elastic IP afterwards |
| `eip-limit` | production_in | Follow `openspec/changes/archive/2026-12-24-ckyc-server-per-client/prod-eip-limit.md` | A second client's server needs a free Elastic IP | Applied quota is 20 or more |
| `us-none` | production_us | Nothing | CKYC and KRA are India only | Read |

- `CKYC_EGRESS_PROXY` stays in the env files for this release, because the migration reads it. It is removed in a later change.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | [Design decisions](#design-decisions), then D3 and D4. |
| Is it safe to roll back? | Yes. The old code ignores the column and reads the env var, which is still set. |
