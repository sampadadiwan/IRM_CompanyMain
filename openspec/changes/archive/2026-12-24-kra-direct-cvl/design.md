# KRA Lookups Direct to CVL — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [Setup doc](../../../docs/operations/kra_direct_setup.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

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
  - [① KRA connection](#-kra-connection)
  - [② Route](#-route)
  - [③ CVL session](#-cvl-session)
  - [④ Sealed call](#-sealed-call)
  - [⑤ Find and fetch](#-find-and-fetch)
  - [⑥ Translator](#-translator)
  - [⑦ Existing KRA lookup](#-existing-kra-lookup)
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

- A second way to answer the KRA call that exists today: straight to CVL's JSON API, with the fund's own login.
- Same pattern as direct CKYC (`ckyc-direct-cersai-1-3`): per-fund connection in Admin, calls through tinyproxy on the
  CKYC host, a translator into the answer shape the app already reads.
- No KRA screen, message or reuse rule is rebuilt.

### The idea in one picture

```mermaid
flowchart LR
    A["① Fund's CVL login<br/>saved by support"]
    B["② Route<br/>CVL or Digio?"]
    C["③ Session<br/>one login a day"]
    D["④ Sealed call<br/>encrypt, send,<br/>decrypt"]
    E["⑤ Find and fetch<br/>who holds the PAN?<br/>get the record"]
    F["⑥ Translate<br/>CVL's answer into<br/>today's answer"]
    G["⑦ KRA screens<br/>as they are today"]
    A -- "is it<br/>connected?" --> B
    B -- "yes: CVL" --> E
    E -- "needs a token" --> C
    C -- "login" --> D
    E -- "each call" --> D
    E -- "record<br/>or refusal" --> F
    F -- "same shape<br/>as Digio" --> G
    B -- "no: Digio,<br/>as today" --> G
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph ONCE["Once per fund"]
        K["KRA connection<br/>the fund's CVL login"] --> S["Status<br/>Not tested / Connected / Failed"]
    end
    subgraph DAY["Once per day"]
        T["Token<br/>CVL's proof we logged in"]
    end
    subgraph EACH["Every lookup"]
        H["Holding KRA<br/>who has the record"] --> R["Record<br/>the investor's KYC data"]
    end
    S --> T
    T --> H
```

- Top: set up once by support. Only **Connected** changes anything.
- Middle: fetched when first needed, kept until it expires.
- Bottom: two calls per lookup, one to find the holder and one to fetch.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| KRA connection | A fund's CVL login and keys | Example Growth Fund I | `kra_connections` |
| POS code | The fund's ID at CVL | `POS0001` | `kra_connections.pos_code` |
| Token | CVL's JWT, valid 1 day by default | `eyJ…` until 17 Dec 11:40 | `kra_connections.token` (encrypted) |
| Holding KRA | The agency that has the investor's record | NDML | In the stored answer |
| Status code | 3 digits: holder, then state | `107` = NDML, Validated | In the stored answer |
| Validated | The only state whose data may pre-fill | `007`, `107`, `307`, `407`, `607` | Not stored separately |
| Account refusal | CVL refusing the fund's login, not the investor | `WEBERR-029` | Answer status "Not Configured" |

#### Status code

- **What:** `APP_STATUS` from CVL's PAN inquiry.
- **Why it matters:** the first digit picks the KRA to fetch from, the last two decide whether data may be used.

| First digit | Holding KRA | `APP_KRA_CODE` sent |
|---|---|---|
| 0 | CVL | `CVLKRA` |
| 1 | NDML | `NDML` |
| 3 | CAMS | `CAMS` |
| 4 | Karvy | `KARVY` |
| 6 | KFin | `KFIN` |

**What it does NOT cover:** modification status (`APP_UPDT_STATUS`). It is kept in the answer and decides nothing.

```mermaid
sequenceDiagram
    participant App as CapHive
    participant CVL
    App->>CVL: which KRA has ABCDE1234F?
    CVL-->>App: 107
    App->>CVL: fetch from NDML, born 16/08/1985
    CVL-->>App: the record
```

**Rules**
- `x07` is usable. `022` (registered with CVLMF) and every other state are shown but not copied.
- `x05` and `000` are "no record": no fetch call.
- `999` is an invalid PAN. `888` (several KRAs unchecked) is treated as the registry not responding.

### Walkthrough: one example, start to finish

Meera runs a KRA lookup for Rahul. Her fund's connection was added and tested on Monday.
Marks: ✓ done · ● **we are here: waiting on this, not done yet** · ○ not started.

| # | When | What happens | Behind the scenes | Result &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | 11:40:00 | Meera enters PAN and date of birth, clicks Next | route (②) sees a Connected login (①) | ✓&nbsp;Enter&nbsp;details<br>**●&nbsp;Fetch&nbsp;from&nbsp;KRA**<br>○&nbsp;Review |
| 2 | 11:40:00 | First lookup of the day | session (③) logs in through the sealed call (④) | Same as row 1 |
| 3 | 11:40:01 | CVL says NDML has it | find and fetch (⑤) gets `107` | Same as row 1 |
| 4 | 11:40:02 | NDML's record comes back | find and fetch (⑤) fetches with `APP_KRA_CODE` NDML | Same as row 1 |
| 5 | 11:40:02 | Meera sees the review | translator (⑥) hands the KRA screens (⑦) a normal answer | ✓&nbsp;Enter&nbsp;details<br>✓&nbsp;Fetch&nbsp;from&nbsp;KRA<br>**●&nbsp;Review** |

A mistake and a failure:

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 6 | Next day | Meera typed 1958 for 1985 | find and fetch (⑤) gets `WEBERR-012` | "the date of birth doesn't match"; she corrects it and tries again |
| 7 | A month later | The fund's CVL password expired | session (③) gets `WEBERR-001` | "KRA isn't working for this fund right now…"; support is emailed once |
| 8 | That afternoon | Priya enters the new password, Test connection | connection (①) resets, tests, is Connected | Same as row 5 on the next lookup |

```
KYC › Rahul Mehta › KRA                              Details > KRA > Review
--------------------------------------------------------------------------
 KRA record for PAN ABCDE1234F            Status: Validated (held by NDML)
                     Your KYC           KRA
 Name                (o) Rahul Mehta    ( ) RAHUL K MEHTA
 Permanent address   ( ) (empty)        (o) 12 Lake View, Andheri, Mumbai ...
 [Back]  [Continue without KRA data]                        [Use selected]
--------------------------------------------------------------------------
```

**What to notice**
- The review screen is today's screen.
- CVL is asked for a token once a day, not once a lookup.
- A problem with the fund's login never tells Meera to check Rahul's PAN.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Switch by connection | Connected goes to CVL, anything else to Digio | [②](#-route) |
| 2 | Token in the database | Two app servers share one login | [③](#-cvl-session) |
| 3 | TLS 1.2 or higher | CVL's live host takes 1.2 and 1.3, its UAT host takes only 1.3 | [④](#-sealed-call) |
| 4 | Always fetch with the DOB | The inquiry checks no DOB, so its answer alone is never shown | [⑤](#-find-and-fetch) |
| 5 | Translate, don't rebuild | `x07` becomes today's `007` | [⑥](#-translator) |

**FAQ**

| Question | Answer |
|---|---|
| Does any fund change behaviour on deploy? | No. No connection exists until support adds and tests one. |
| Can we switch a fund back? | Yes. Delete the connection, or edit a credential so it is Not tested. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① KraConnection<br/><i>holds the fund's login</i>"]:::new
    B["② KycVerify<br/><i>picks CVL or Digio</i>"]:::mod
    C["③ Kra::Cvl::Session<br/><i>gets and keeps the token</i>"]:::new
    D["④ Kra::Cvl::Transport + Cipher<br/><i>AES, proxy, TLS 1.2+</i>"]:::new
    E["⑤ Kra::Cvl::Gateway<br/><i>inquiry, then fetch</i>"]:::new
    F["⑥ Kra::Cvl::Translator<br/><i>builds the Digio-shaped hash</i>"]:::new
    G["⑦ CkycKraService + KycData<br/><i>messages, reuse, review</i>"]:::mod
    A -- "usable?" --> B
    B -- "Gateway#lookup" --> E
    E -- "Session#token" --> C
    C -- "GetToken" --> D
    E -- "Transport.post" --> D
    E -- "status +<br/>KYC_DATA" --> F
    F -- "kyc_information<br/>hash" --> G
    B -- "download_pan<br/>as today" --> G
    click A "#-kra-connection" "Open card ①"
    click B "#-route" "Open card ②"
    click C "#-cvl-session" "Open card ③"
    click D "#-sealed-call" "Open card ④"
    click E "#-find-and-fetch" "Open card ⑤"
    click F "#-translator" "Open card ⑥"
    click G "#-existing-kra-lookup" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Connection | `KraConnection`, Admin controller + dashboard | Stores and tests a login | Support action | Status | [card ① →](#-kra-connection) |
| ② | Route | `KycVerify#get_kra_pan_response` | Picks the registry call | Every KRA lookup | CVL or Digio | [card ② →](#-route) |
| ③ | Session | `Kra::Cvl::Session` | Returns a valid token | Before each call | Reuse or log in | [card ③ →](#-cvl-session) |
| ④ | Sealed call | `Kra::Cvl::Cipher`, `Kra::Cvl::Transport` | One encrypted HTTPS POST | Each CVL call | Nothing | [card ④ →](#-sealed-call) |
| ⑤ | Find and fetch | `Kra::Cvl::Gateway` | Inquiry, then fetch | Each direct lookup | Which KRA, whether to fetch | [card ⑤ →](#-find-and-fetch) |
| ⑥ | Translator | `Kra::Cvl::Translator` | Shapes answer or refusal | After ⑤ | Field and code mapping | [card ⑥ →](#-translator) |
| ⑦ | Lookup | `CkycKraService`, `KycData` | Saves and explains | As today | Message, reuse | [card ⑦ →](#-existing-kra-lookup) |

### One run, end to end

```mermaid
sequenceDiagram
    participant S as CkycKraService ⑦
    participant V as KycVerify ②
    participant G as Gateway ⑤
    participant T as Session ③
    participant X as Transport ④
    participant CVL
    participant F as Translator ⑥
    S->>V: get_kra_pan_response(kyc_data)
    V->>G: lookup(pan, dob)
    G->>T: token
    T->>X: GetToken (only if none or expired)
    X->>CVL: encrypted login, via tinyproxy
    CVL-->>T: token + validity
    G->>X: GetPanStatus(pan)
    X->>CVL: encrypted
    CVL-->>G: APP_STATUS 107
    G->>X: SolicitPANDetailsFetchALLKRA(pan, dob, NDML, E)
    X->>CVL: encrypted
    CVL-->>G: KYC_DATA
    G->>F: status + KYC_DATA
    F-->>V: kyc_information, personal_information, contact_information
    V-->>S: same hash as a Digio answer
```

### Lifecycles

Connection status, stored in `kra_connections.status`:

```mermaid
stateDiagram-v2
    [*] --> untested: created
    untested --> connected: test passes
    untested --> failed: test fails
    failed --> connected: test passes
    connected --> failed: test fails
    connected --> untested: credential<br/>edited
    failed --> untested: credential<br/>edited
```

- A refused lookup does not change the status: support decides by testing again.
- The answer statuses on `kyc_data` (Success, Failed, Not Configured) are unchanged.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Admin › KRA connections | Doesn't exist | List, form, Test connection | Super users |
| KRA step and review | Digio answer | Same screens; status line may say "held by NDML" | Fund users, investors |
| Email | None for KRA | "KRA account problem" for a fund, once a day | CapHive support |

```
Admin › KRA connections › Example Growth Fund I                [③ Test connection]
---------------------------------------------------------------------------------
 ① Environment   Live            Username   webuser          POS code   POS0001
    Password, API key, encryption key: saved, not shown
 ② Status        Connected       tested 16 Dec 2026 11:42
---------------------------------------------------------------------------------
```

| Step | The user… | They see |
|---|---|---|
| ① | saves the fund's login | Status "Not tested" |
| ③ | clicks Test connection | "Connected", or the cause |
| ② | comes back later | Status and when it was last tested |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| KRA connections index | index | Admin › CKYC connections index | As that screen | None | As that screen | None | Administrate search | New | As that screen | As that screen |
| KRA connection show | show | Admin › CKYC connections show | As that screen | None | Test = redirect with flash, as that screen | None | None | Test connection, Edit, Delete | Field hints | As that screen |
| KRA connection form | form | Admin › CKYC connections form | As that screen | None | None | None | None | Save | Field hints | As that screen |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Route on the fund's connection | A fund moves over only after a passing test |
| D2 | Return Digio's answer shape | Screens, messages and reuse rules don't change |
| D3 | Same proxy, same env var | One whitelisted IP, nothing new to run |
| D4 | Token cached on the connection row | Shared by both app servers |
| D5 | Inquiry then fetch, never inquiry alone | Only the fetch checks the date of birth |

#### D1. Route on the fund's connection

- **Problem:** some funds have their own CVL user, most don't.
- **Decision:** `KycVerify` calls `Kra::Cvl::Gateway` when `entity.kra_connection&.usable?`, else Digio.
- **Why:** no flag to set; deploy changes nothing; rollback is deleting a row.
- **Not chosen:** an env switch for everyone, because funds without a CVL user would break.
- **Where:** `KycVerify`, `KraConnection#usable?`.

#### D2. Return Digio's answer shape

- **Problem:** `KycData` readers, messages and ~6 feature files read Digio's hash.
- **Decision:** `Kra::Cvl::Translator` returns that hash; `x07` is written as `status_code` `007`, CVL's own code is kept beside it.
- **Why:** one mapping to test; stored Digio answers keep reading as before.
- **Not chosen:** teaching every reader a second shape.
- **Where:** `Kra::Cvl::Translator`.

#### D3. Same proxy, same env var

- **Problem:** CVL whitelists by IP; we have two app servers.
- **Decision:** `CKYC_EGRESS_PROXY`, with CVL's two hosts added to tinyproxy's filter.
- **Why:** the host, the Elastic IP and the monitoring already exist.
- **Not chosen:** whitelisting both app servers, because their IPs can change.
- **Where:** `config/ckyc/tinyproxy_setup.sh`, `Kra::Cvl::Transport`.

#### D4. Token cached on the connection row

- **Problem:** a token lasts a day; logging in per lookup doubles the calls.
- **Decision:** `token` (encrypted) and `token_expires_at` on `kra_connections`; renewed once on `WEBERR-019` / `WEBERR-020`.
- **Why:** survives restarts; both servers see it.
- **Not chosen:** `Rails.cache`, because a secret would sit there unencrypted.
- **Where:** `Kra::Cvl::Session`.

#### D5. Inquiry then fetch, never inquiry alone

- **Problem:** `GetPanStatus` takes only a PAN and returns the holder's name and status.
- **Decision:** whenever a record exists, fetch with PAN + date of birth and take name and status only from the fetch.
- **Why:** otherwise anyone with a KYC link could read the name behind any PAN.
- **Not chosen:** skipping the fetch for non-Validated codes to save a call.
- **Where:** `Kra::Cvl::Gateway`.

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse `Ckyc::Cersai::Transport`? | It is pinned to TLS 1.3 and posts XML; CVL needs 1.2 allowed too and takes JSON. The proxy handling is ten lines. |
| Is CVL's UAT usable? | The host is supported. Whether we get UAT credentials is up to the fund and CVL. |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① KRA connection

One row per fund with its CVL login, plus the Admin screens to manage and test it. Modelled on `CkycConnection`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Credentials, status | Support's input | `usable?`, a tested status |

- `usable?` = connected, and (Live, or UAT allowed outside production), and India region.
- Test connection = one `GetToken` with no cached token. No PAN is involved.

**Worked examples:** H1, E1, E2, E3, X1, X2, X3, X4

**FAQ**

| Question | Answer |
|---|---|
| Why super users only? | The row holds a fund's registry credentials. Same rule as CKYC connections. |

### ② Route

The one branch added to the existing KRA call.

| Owns | Reads / receives | Produces |
|---|---|---|
| The choice of registry call | `KycData`, the fund's connection | A stored answer, as today |

- The "KRA service provider isn't set" check is skipped for a fund routed to CVL.
- The entity rule that requires a provider to enable KRA is skipped when the fund has a usable connection.

**Worked examples:** H2, E4, E5, E6

**FAQ**

| Question | Answer |
|---|---|
| Does a CVL failure fall back to Digio? | No. It would hide the real error and could bill a second lookup. |

### ③ CVL session

Returns a token for a connection, logging in only when it has none.

| Owns | Reads / receives | Produces |
|---|---|---|
| `token`, `token_expires_at` | The connection's credentials | A token string |

```mermaid
flowchart TD
    A["token wanted"] --> B{"saved and<br/>not expiring?"}
    B -- "yes" --> C["use it"]
    B -- "no" --> D["GetToken"]
    D --> E{"success = 1?"}
    E -- "yes" --> F["save token<br/>and validity"]
    E -- "no" --> G["raise<br/>account refusal"]
```

- "Not expiring" = more than 5 minutes left on CVL's `validity`.
- Two requests logging in at once both get a valid token; the last write wins. No lock.

**Worked examples:** H5, E7

**FAQ**

| Question | Answer |
|---|---|
| What if CVL revokes a token early? | The call answers `WEBERR-020`; we log in again and repeat that call once. |

### ④ Sealed call

Encrypts a hash, posts it, decrypts the answer.

| Owns | Reads / receives | Produces |
|---|---|---|
| AES framing, TLS and proxy settings | A hash, the connection's key | A decrypted hash |

- AES-CBC with PKCS5 padding, random 16-byte IV, sent as `iv:ciphertext`, both URL-safe base64. Cipher size follows the key length.
- TLS minimum 1.2 with no maximum (CVL's doc says 1.2; on 16 Dec 2026 live accepted 1.2 and 1.3, UAT refused 1.2), certificate verified, no retries, 10 s open / 30 s read.
- Only two hosts can be called: `api.kracvl.com` (Live) and `krapancheck.cvlindia.com` (UAT).

**Worked examples:** E8, X8

**FAQ**

| Question | Answer |
|---|---|
| Can the proxy read the PAN? | No. TLS runs from the app to CVL. |

### ⑤ Find and fetch

The two-call lookup.

| Owns | Reads / receives | Produces |
|---|---|---|
| The call sequence | PAN, date of birth, POS code | Holder + `KYC_DATA`, or a refusal |

```mermaid
flowchart TD
    A["GetPanStatus"] --> B{"status?"}
    B -- "x05 or 000" --> C["no record"]
    B -- "999" --> D["invalid PAN"]
    B -- "888 or<br/>unknown" --> E["not responding"]
    B -- "any other" --> F["fetch from the<br/>holder, with DOB"]
    F --> G{"answer?"}
    G -- "WEBERR-012" --> H["DOB mismatch"]
    G -- "record, PAN<br/>matches" --> I["to translator"]
    G -- "record, PAN<br/>differs" --> E
```

**Worked examples:** H2, H3, H4, E9, X5, X6

**FAQ**

| Question | Answer |
|---|---|
| Two calls per lookup? | Yes. CVL needs the holder's code on the fetch. |

### ⑥ Translator

Turns CVL's `KYC_DATA`, or its error, into what `CkycKraService` and `KycData` already read.

| Owns | Reads / receives | Produces |
|---|---|---|
| Field and code mapping | `KYC_DATA`, status code, error code | The Digio-shaped hash |

| Today's key | From CVL |
|---|---|
| `personal_information.name` / `pan_number` | `APP_NAME` / `APP_PAN_NO` |
| `contact_information.mobile_number` / `email_address` | `APP_MOB_NO` / `APP_EMAIL` |
| `contact_information.permanent_address.*` | `APP_PER_ADD1..3`, `_CITY`, `_STATE`, `_CTRY`, `_PINCD` |
| `contact_information.correspondence_address.*` | `APP_COR_*`, same fields |
| `kyc_information.status_code` | `007` for any `x07`, else `x` + state: `x` is the holder's digit from the inquiry, the state is from the fetch |
| `kyc_information.status` | State name, plus "(held by NDML)" when not CVL |
| `kyc_information.cvl_status_code` | The holder's digit + the fetched state, also for `x07` |
| `other_details` | Every other non-empty field of `KYC_DATA` |

- State and country codes become names from a list kept with the app; an unknown code is passed through.

**Worked examples:** H3, E9, E10

**FAQ**

| Question | Answer |
|---|---|
| Why keep `other_details`? | Same lesson as CKYC: getting a dropped field back later means another lookup. |

### ⑦ Existing KRA lookup

`CkycKraService` and `KycData`, with one new failure branch.

| Owns | Reads / receives | Produces |
|---|---|---|
| Messages, reuse, review | The answer from ② | Screens, as today |

- New: `KycVerify::KraSetupRefused` → answer saved as "Not Configured", fund-account message, ops email once per fund per day.
- CVL error codes for date of birth and invalid PAN are already in `KRA_DOB_ERRORS` and `KRA_PAN_ERRORS`.
- `WEBERR-013` is "not shareable" on a Digio answer and an account refusal on a direct one; the direct route raises before the shared list is read.

**Worked examples:** H4, E11, X5, X6, X7, X8

**FAQ**

| Question | Answer |
|---|---|
| Do existing KRA tests change? | No. They run funds with no connection, which is the Digio route. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Connection {
        class KraConnection {
            <<Model>>
            +usable?() bool
            +record_test!(ok, message)
            +claim_setup_alert!() bool
        }
        class KraConnectionsController {
            <<Controller>>
            +test_connection()
        }
        class KraConnectionPolicy {
            <<Policy>>
            +test_connection?() bool
        }
    }
    namespace Cvl {
        class Gateway {
            <<Service>>
            +lookup(pan, date) Hash
        }
        class Session {
            <<Service>>
            +token() String
            +renew!() String
        }
        class Transport {
            <<Service>>
            +post(path, payload, headers) Hash
        }
        class Cipher {
            <<Service>>
            +seal(hash) String
            +open(text) Hash
        }
        class Translator {
            <<Service>>
            +answer(status, data) Hash
        }
        class ConnectionTest {
            <<Service>>
            +call(connection) Array
        }
    }
    namespace Existing {
        class KycVerify {
            <<Service>>
            +get_kra_pan_response(kyc_data) Hash
        }
        class CkycKraService {
            <<Service>>
            +get_kra_data(kyc_data, force) Array
        }
    }
    CkycKraService --> KycVerify
    KycVerify --> KraConnection
    KycVerify --> Gateway
    Gateway --> Session
    Gateway --> Transport
    Gateway --> Translator
    Session --> Transport
    Transport --> Cipher
    KraConnectionsController --> ConnectionTest
    ConnectionTest --> Session
    KraConnectionsController --> KraConnectionPolicy
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o| kra_connections : "has"
    kra_connections {
        bigint id PK
        bigint entity_id FK,UK
        string environment "uat | live"
        string status "untested | connected | failed"
        string username
        string pos_code
        text password "encrypted"
        text api_key "encrypted"
        text aes_key "encrypted"
        text token "encrypted"
        datetime token_expires_at
        datetime last_tested_at
        string last_test_message
        date setup_alerted_on
    }
```

**Indexes:** unique on `entity_id`.

**Schema changes**

**`kra_connections`** (new): a fund's own CVL login has nowhere to live today.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` + unique index | Added | One connection per fund |
| `environment` | Added, default `live` | CVL has separate UAT and live hosts |
| `status` | Added, default `untested` | Only `connected` is routed to CVL |
| `username`, `pos_code` | Added | Sent in the login; POS code is also sent in lookups |
| `password`, `api_key`, `aes_key` | Added, encrypted | CVL's login and payload secrets |
| `token`, `token_expires_at` | Added, token encrypted | Reuse the day's login |
| `last_tested_at`, `last_test_message` | Added | Shown on the Admin page |
| `setup_alerted_on` | Added | One ops email per fund per day |

**Changes to existing models:** `Entity has_one :kra_connection`; `EntityEnabled` skips the provider rule for a fund with a usable connection.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `KraConnection#usable?` | ② never changes status |
| ② → ⑤ | `Gateway.new(connection).lookup(pan:, date:)` | ⑤ knows nothing of `KycData` |
| ⑤ → ③ | `Session#token`, `#renew!` | Only ③ writes the token columns |
| ③ → ④ | `Transport.post("GetToken", …)` | ④ knows nothing of the database |
| ⑤ → ④ | `Transport.post(path, payload, token)` | One call, no retries inside ④ |
| ⑤ → ⑥ | `Translator.answer(status:, data:)` | ⑥ is pure: no I/O |
| ⑥ → ⑦ | Hash with `kyc_information`, `personal_information`, `contact_information` | ⑦ cannot tell which route answered, except `cvl_status_code` |
| ② → ⑦ | Digio `download_pan`, unchanged | Untouched |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| KRA account problem | Lookup refused for the fund's CVL account | CapHive support (`SUPPORT_EMAIL_TO`), as for CKYC | Email, ops mailer | No (internal) | On | Once per fund per day, claimed on `setup_alerted_on` |

- Investors and fund users receive nothing new.

### Cross-cutting concerns

#### Transactions and queries

- One extra indexed read per lookup (`kra_connections` by `entity_id`).
- Token save and alert claim are single-row updates. No external call runs inside a transaction.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Fund's login, key, IP or privilege refused | Support | Email, once a day | Fund name and CVL code; no PAN |
| CVL slow or down, proxy down | Nobody new | Warn log | User sees "not responding"; proxy outage is already alerted by the CKYC proxy check |
| Answer can't be decrypted or parsed | Nobody new | Warn log with step and fund id | Treated as not responding |

- While this beds in, each call's decrypted request and answer is logged, as for CKYC, with password, API key and token masked. `KRA_LOG_EXCHANGES=false` turns it off; removal is a task.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All in `core/investor_kycs`, admin pages in `core/base` | CKYC connections | ①–⑥ |
| 2 | Thin controllers, skinny models | Controller authorizes and calls a service | `Admin::CkycConnectionsController` | ① |
| 3 | Single responsibility | Session, transport, gateway, translator are separate | `Ckyc::Cersai::*` | ③–⑥ |
| 4 | Reuse before you add | Existing KRA messages, reuse rule, review, proxy, ops mailer pattern | `CkycKraService`, `CkycOpsMailer` | ⑦ |
| 5 | Configuration as data | Per-fund connection row | `ckyc_connections` | ① |
| 6 | Explicit state machine | Three statuses, transitions above, audited | `CkycConnection` | ① |
| 7 | Append-only audit records | Calls keep going into the KRA answer's existing call log | `KycData` | ⑦ |
| 8 | Background work | Not needed — a lookup is interactive, as today; email via `deliver_later` | — | — |
| 9 | Notifications | One ops email | CKYC setup-refused mail | ⑦ |
| 10 | UI | Administrate screens copied from CKYC connections; no new CSS | Admin › CKYC connections | ① |
| 11 | Queries and data | One row by unique index | — | ② |
| 12 | AI | Not needed — no AI | — | — |
| 13 | Rollout | Per fund, by testing its connection | Direct CKYC | ② |
| 14 | YAGNI / DRY | No provider framework for NDML; no shared base class with CERSAI | — | ② |

#### Performance

- One lookup is 2 CVL calls (3 on the day's first), run in the request as the Digio call is today.
- No lists, loops or computed badges are added.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Admin › KRA connections index | ≤ 1 per fund, paged 20 | ≤ 15 | `includes(:entity)` | Entity name per row |
| Admin › KRA connection show / form | 1 | ≤ 15 | None needed | — |
| KRA lookup request | 1 KYC | Today's count + 3 | None needed | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Super-user policy on every action | `KraConnectionPolicy` | X1 |
| 2 | Tenant isolation | Connection is read only through the KYC's own entity | ② | E4 |
| 3 | Mass assignment | Permits credentials, environment, `entity_id` on create only; never status or token | ① | E3 |
| 4 | No code from data | Hosts, paths and KRA codes come from constants | ④ ⑤ | E9 |
| 5 | Injection | No SQL from input; JSON built from hashes | ④ | H2 |
| 6 | Background jobs | N/A — no new jobs; the mailer takes ids | — | X7 |
| 7 | Files and documents | N/A — data only, `FETCH_TYPE` E, no files | ⑤ | H2 |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | No webhooks or links; CVL token is encrypted and expires | ③ | H5 |
| 10 | Rate limiting and cost | Existing KRA reuse windows apply before any call | ⑦ | E11 |
| 11 | Audit and logging | Connection edits audited without secrets; logs mask password, key, token | ① ④ | E2 |
| 12 | Verification | Brakeman, bundler-audit, `features/kyc/kra_direct_*.feature` | — | X1 |
| 13 | Stored paths and merge fields | N/A — no stored paths | — | — |
| 14 | File names from data | N/A — no files | — | — |
| 15 | Hosts and URLs | Two hard-coded CVL hosts; nothing from the row or request picks a URL | ④ | E5 |
| 16 | Enforce at the endpoint | Test and edit refused by policy on direct requests | ① | X1 |
| 17 | Impersonation | Admin pages need the super role, which a client session does not have | ① | X1 |
| 18 | Second person on money | N/A — no money | — | — |
| 19 | Verification flags | `status` is set only by a test run, never from params | ① | E3 |
| 20 | Security events | Credential create, change and delete recorded with a catalogue entry | ① | H1 |
| 21 | PII and secrets | Secrets `encrypts`, in `filter_parameters`, scrubbed by `DevPiiScrubber`. The KYC call log, which holds the inquiry's holder name, goes to support users only, on the page and in the KYC data's JSON | ① ⑦ | E2, H2 |
| 22 | Emails that carry access | Ops email carries fund name and error code only | ⑦ | X7 |
| 23 | Front end | Server-rendered, escaped; no new scripts | ① ⑦ | E10 |
| 24 | Inbound and switch-on | N/A — nothing inbound; nothing ships behind a log-only flag | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Fund | Example Growth Fund I | KRA on, India region |
| Connection | Its KRA connection | Live, Connected, POS `POS0001`, made-up keys |
| KYC | Rahul Mehta | PAN `ABCDE1234F`, born 16 Aug 1985 |
| CVL | Fake server in the test support code | Decrypts with the made-up key, answers per scenario |

`C` = `features/kyc/kra_direct_connection.feature`, `L` = `features/kyc/kra_direct_lookup.feature`.

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Add and test | No connection | Support saves one and clicks Test | Not tested, then Connected | Support adds a connection; Login accepted | C |
| H2 | CVL-held record | Connected | Lookup, status `007` | Fetched from `CVLKRA` with `16/08/1985`; Digio not called | Record held by CVL; Connected fund | L |
| H3 | NDML-held record | Connected | Lookup, status `107` | Fetched from `NDML`; "Validated (held by NDML)" | Record held by another KRA | L |
| H4 | Review and apply | Validated CVL answer | Meera clicks Use selected | Addresses filled from CVL | Fields mapped | L |
| H5 | One login a day | Connected | Two lookups for two PANs | One `GetToken` | Login reused and renewed | L |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Second connection | Fund has one | Support saves another | Refused | Second connection refused | C |
| E2 | Secrets stay hidden | Saved connection | Support opens edit, changes POS code only | No secret in the page; saved password unchanged | Secrets not shown back; Blank keeps the saved secret | C |
| E3 | Credential edit resets | Connected, with a token | Support changes the password | Not tested, token gone | Editing a credential resets the status | C |
| E4 | Not tested or failed | Connection not Connected; another fund's is Connected | Lookup | Digio called, CVL not | Untested or failed connection | L |
| E5 | UAT in production | Connected UAT, production env | Lookup | Digio called, CVL not | UAT connection in production | L |
| E6 | No service provider | Connected, provider blank | Lookup | Runs at CVL | No service provider set | L |
| E7 | Token revoked | Saved token CVL rejects | Lookup answers `WEBERR-020` | One new login, call repeated once, record shown | Login reused and renewed | L |
| E8 | Bad encryption key | New form | Support enters a 10-byte key | Error on the field, nothing saved | Unusable encryption key refused | C |
| E9 | Company | Non-individual, incorporated 14 Jun 2011, status `307` | Lookup | Fetched from `CAMS` with `14/06/2011` | Company KYC | L |
| E10 | Unknown state code | Record with state `099` | Lookup | Address shows `099` in place of a name | Unknown state code | L |
| E11 | Reuse | Validated CVL answer 5 min old | Re-open the KRA step | No CVL call | Reuse unchanged | L |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Not a super user | Fund admin signed in | Opens or posts to KRA connections | Refused, nothing changed | Fund user refused | C |
| X2 | IP not whitelisted | Saved connection | Test answers `WEBERR-029` | Failed; message names the IP whitelist | IP not whitelisted | C |
| X3 | Login refused | Saved connection | Test answers `WEBERR-001` | Failed; message names username, POS code, password | Login refused | C |
| X4 | CVL down at test | Saved connection | Test times out | Failed; "CVL is not responding. Please try again later." | CVL unreachable | C |
| X5 | Nothing usable | Connected | Status `005`; then `999`; then `WEBERR-012`; then a `103` record | Not found; invalid PAN; DOB doesn't match; On Hold, code 103 | No record at any KRA; Invalid PAN; Date of birth does not match; Record not Validated | L |
| X6 | Wrong person's record | Connected | Fetch returns PAN `ZZZZZ9999Z` | Nothing stored; "not responding" | Answer for another PAN | L |
| X7 | Account refused twice | Connected | Two lookups answer `WEBERR-013` the same day | Fund-account message both times, "Not Configured"; one email to support | Fund's CVL account refused; Second refusal the same day | L |
| X8 | Garbage or silence | Connected | Answer can't be decrypted; then a timeout | "The KRA registry isn't responding right now…" both times | CVL not responding | L |

### Testing

- Cucumber only. A fake CVL in `features/support/` seals and opens payloads with a made-up key, like `cersai_ckyc_fake.rb`; no network.
- New steps in `features/step_definitions/kyc/kra_direct_*_steps.rb`; existing KYC and KRA-screen steps are reused.
- Every scenario carries its H/E/X ID in a comment, and code comments name the IDs they implement.

### Risks and open questions

- [CVL's doc leaves small things loose: how the sealed string is wrapped in the body, `16/08/1985` vs `16-08-1985`] → one real Test connection and one real lookup at the end of each phase, before building on top.
- [State and country come back as numeric codes] → names come from CVL's file structure document V3.1 (June 2021); unknown codes pass through.
- [CVL passwords expire] → account-refusal message and ops email name it; ask CVL how long they last.
- [Both CKYC and KRA now depend on one proxy host] → it is already monitored every 5 minutes.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | CVL's state and country code list | Taken from CVL's file structure document V3.1 (June 2021), in `config/kra/cvl_codes.yml` | Closed |
| 2 | Whether CVL charges per inquiry as well as per fetch | Between the fund and CVL; design is unchanged either way | Deferred |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| staging-proxy-allow-cvl | staging_in | On the staging CKYC host run `config/ckyc/tinyproxy_setup.sh` again (see `docs/operations/kra_direct_setup.md` step 2) | tinyproxy allows only named hosts | `curl -x http://127.0.0.1:8888 https://api.kracvl.com/int/api/` answers 404 |
| proxy-allow-cvl | production_in | Same, on the production CKYC host | Same | Same |
| whitelist-ip | production_in | The fund's CVL admin edits the API user on CVL's site and adds `13.207.139.133` | CVL answers only whitelisted IPs | Test connection doesn't say the IP is refused |
| connect-fund | production_in | Admin › KRA connections › New, then Test connection, then one real lookup | Only a Connected fund is routed to CVL | Status Connected and the lookup shows a record |
| none | production_us | None — KRA is India only | — | — |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | [The picture](#the-idea-in-one-picture), then [D5](#d5-inquiry-then-fetch-never-inquiry-alone), then X5–X8. |
