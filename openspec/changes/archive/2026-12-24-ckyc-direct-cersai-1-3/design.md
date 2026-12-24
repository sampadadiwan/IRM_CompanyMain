# CKYC Lookups Direct to CERSAI (API v1.3) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [Business rules](business-rules.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Real class, method, table and path names sit inside the diagrams and tables.

> **Zoom one picture.** Part 1 draws the picture in plain words, Part 2 redraws it with real names,
> Part 3 has one card per box, Part 4 is reference. ①–⑧ mean the same box everywhere.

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
  - [① Connection](#①-connection)
  - [② Lookup steps](#②-lookup-steps)
  - [③ Gateway](#③-gateway)
  - [④ Sealer](#④-sealer)
  - [⑤ Tunnel and ⑥ CERSAI](#⑤-tunnel-and-⑥-cersai)
  - [⑦ Opener](#⑦-opener)
  - [⑧ Translator](#⑧-translator)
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

- Every CKYC 1.0 lookup goes straight to CERSAI's v1.3 API. CapHive builds the XML request, encrypts
  and signs it with the fund's key, and sends it from the CKYC host's fixed IP. It then checks and
  decrypts CERSAI's answer. The fund's Digio service, which isn't working, is out of the path.
- There is no switch between Digio and direct. Digio's code stays in the repository, unused by
  lookups.
- It follows the existing **CKYC connection** pattern (one per fund, tested, encrypted secret,
  expiry alert). CERSAI's answers are translated into the shape the lookup reads today, so the lookup
  steps, screens and review stay as they are.

### The idea in one picture

```mermaid
flowchart LR
    C["① Connection<br/>the fund's FI code,<br/>key and certificate"]
    L["② Lookup steps<br/>search, OTP, download<br/>as today"]
    R["③ Gateway<br/>runs each step<br/>against CERSAI"]
    S["④ Sealer<br/>numbers, encrypts and<br/>signs each request"]
    T["⑤ Tunnel<br/>leaves from the<br/>fixed IP"]
    K["⑥ CERSAI<br/>checks and answers"]
    O["⑦ Opener<br/>checks CERSAI's seal,<br/>decrypts"]
    X["⑧ Translator<br/>answer in the shape<br/>the screens read"]
    L -- "ask for a record" --> R
    C -- "key + FI code" --> R
    R -- "request" --> S
    S -- "sealed request" --> T
    T -- "TLS 1.3" --> K
    K -- "sealed answer" --> O
    O -- "plain answer" --> X
    X -- "same shape<br/>as today" --> L
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SETUP["Set up once per fund"]
        FI["FI code<br/>the fund's ID at CERSAI"]
        KEY["Signing key + certificate<br/>the fund's key pair"]
        IP["Fixed IP<br/>registered on the portal"]
        CONN["CKYC connection<br/>environment, key, certificate"]
        KEY --> CONN
        FI --> CONN
    end
    subgraph CALL["Every call"]
        RN["Request number<br/>never reused by the fund"]
        ENV["Envelope<br/>investor details encrypted to CERSAI"]
        SIG["Request signature<br/>sealed with the fund's key"]
        RN --> ENV --> SIG
    end
    subgraph ANS["Every answer"]
        CSIG["CERSAI's signature<br/>checked with CERSAI's certificate"]
        REF["Refusal kinds<br/>setup vs investor"]
    end
    CONN --> CALL
    IP --> CALL
    CALL --> ANS
```

- The top box is what CERSAI already knows about the fund. It is set up on the CKYC portal by the
  fund's makers and checkers.
- The middle box is what CapHive adds to every request.
- The bottom box is how CapHive decides whether to trust an answer and what to tell the user.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| CERSAI / CKYC registry | India's central KYC registry | `testbed.ckycindia.in`, `www.ckycindia.in` | Not stored (fixed in code per environment) |
| v1.3 API | CERSAI's XML Secured Search and Secured Download APIs | `/Search/ckycverificationservice/verify` | Not stored |
| FI code | The fund's ID at CERSAI, sent in every call | `IN13819` | Entity setting (existing) |
| CKYC connection | The fund's CKYC set-up record in Admin | Acme Capital, Live, Connected | `ckyc_connections` |
| Digio fields | Service URL, API login, RE ID, branch, region from the Digio / CKYC 2.0 days | `TBRC00369` (RE ID) | `ckyc_connections` (kept, unused by lookups) |
| Signing key | The fund's RSA private key that seals requests and opens answers | 2048-bit RSA, PEM | `ckyc_connections.signing_private_key` (new, encrypted) |
| Signing certificate | The public half of the signing key, uploaded on CERSAI's portal | `.cer`, expires 07 Dec 2028 | `ckyc_connections.signing_cert_pem` (existing) |
| CERSAI's certificate | CERSAI's public key: requests are encrypted to it, answers are checked with it | CN=DS CERSAI, expires 24 Sep 2027 | `config/ckyc/cersai_{uat,live}.cer` (new) |
| Fixed IP | The CKYC host's public IP, registered on the portal | The CKYC host's Elastic IP | Not stored (infrastructure) |
| Tunnel | A forward proxy on the CKYC host that only lets calls through to CERSAI | `CKYC_EGRESS_PROXY` | Env var |
| Request number | CERSAI's REQUEST_ID: at most 8 digits, never reused by the fund on the same day | `00000042` | `ckyc_connections.request_number` (new) |
| Envelope | Investor details (PID) encrypted with a one-time key, which is itself encrypted to CERSAI | PAN `ABCDE1234F` in, base64 out | Not stored |
| Session key | The one-time AES-256 key of one envelope | 32 random bytes | Not stored, never logged |
| Request signature | An XML signature over the whole request made with the signing key | `<Signature>` element | Not stored, never logged |
| Auth factor | What CERSAI checks before a download: `03` mobile (OTP), `01` date of incorporation | `03` / `9820012345` | Call log (masked as today) |
| Pending OTP | An OTP CERSAI sent in the last 10 minutes, waiting to be entered | request `00000042`, sent 11:40 | `kyc_data` call log (existing) |
| Setup refusal | CERSAI refusing the fund's setup (IP, signature, public key, FI code, time) | "The given IP does not match…" | Not stored; alert memo `setup_alerted_on` (new) |
| Investor refusal | CERSAI refusing this investor's input (wrong OTP, mobile mismatch, no record) | "Invalid OTP entered. Remaining attempts:2" | Call log (existing) |
| Testbed / Live | CERSAI's test and live environments; UAT connections use the testbed | UAT → testbed | `ckyc_connections.environment` (existing) |
| Connected / Failed / Not tested | Connection status after Test connection | Connected, tested 16 Dec 2026 12:05 | `ckyc_connections.status` (existing) |
| Maker / checker | The fund's two CKYC portal admins: one uploads, one approves | Ankit uploads, Sunita approves | Not stored (CERSAI's portal) |

#### Envelope and request signature — how a request is sealed

- **What:** each request is built in three layers.
  1. A header with the FI code, request number and time.
  2. The investor details (PID), encrypted with a fresh AES-256 session key. The session key is
     encrypted with CERSAI's certificate (RSA-OAEP, SHA-256).
  3. A W3C XML signature over the whole document, made with the fund's signing key.
- **Why:** CERSAI requires it. The envelope means only CERSAI can read the investor's PAN or mobile.
  The signature proves the request comes from the registered fund.

| Layer | Made with | Checked by | Example failure |
|---|---|---|---|
| Header | FI code, request number, IST time | CERSAI: FI known, number unused today, time ±5 min | "Time difference should be less than 5 minutes" |
| Envelope | Session key + CERSAI's certificate | CERSAI decrypts | An answer CERSAI can't decrypt (wrong CERSAI certificate) |
| Signature | Fund's signing key: RSA-SHA256, SHA-256 digest, enveloped, inclusive C14N 1.0, no KeyInfo | CERSAI, with the certificate approved for the FI code | "Digital signature cannot be verified" |

**What it does NOT cover:**
- CERSAI's consumer key and secret: they belong to CKYCRR 2.0 only.
- mTLS: v1.3 doesn't use it.
- Encrypting the header: it travels in clear, inside TLS.

```mermaid
sequenceDiagram
    participant App as CapHive
    participant Reg as CERSAI
    App->>App: header FI IN13819, request 00000001, 16-12-2026 11:39:58
    App->>App: PID (PAN ABCDE1234F) → AES-256 with session key
    App->>App: session key → RSA-OAEP with CERSAI's certificate
    App->>App: sign whole document with the fund's key
    App->>Reg: POST /verify (TLS 1.3, from the fixed IP)
    Reg-->>App: answer signed by CERSAI, PID encrypted to the fund's key
```

**Rules**
- A new session key every request; never reused, never logged.
- Nothing may change the request after signing: the exact signed bytes are posted.
- No `KeyInfo` in the signature. CERSAI looks up the certificate by FI code.

#### Request number — CERSAI's REQUEST_ID

- **What:** a number of at most 8 digits in every request header.
- **Why:** CERSAI refuses a number the same FI code already used that day. The OTP validation must
  repeat its download request's header, so the number also ties the OTP steps together.
- **How it stays simple:** one counter per connection that only goes up, across days. A number that
  is never reused is never reused within a day either, so there is no date to track and no midnight
  reset. At 99,999,999 it wraps to 1, which is decades away at any real volume.

| Call | Number | Example |
|---|---|---|
| Search (`/verify`) | Next number | `00000041` |
| Download (`/download`) asking for the OTP | Next number | `00000042` |
| OTP validation (`/ValidateOTP`) | The download's number again | `00000042` |
| Resend (ValidateOTP with an empty OTP) | The download's number again | `00000042` |
| Company download (DOI, no OTP) | Next number | `00000043` |

**What it does NOT cover:** numbers the fund's old Digio service used. That service isn't in the
path any more, so it can't clash.

```mermaid
sequenceDiagram
    participant U as Meera
    participant App as CapHive
    participant Reg as CERSAI
    U->>App: Next (PAN, mobile)
    App->>Reg: verify #41
    App->>Reg: download #42 (03, mobile)
    Reg-->>U: OTP SMS to investor
    U->>App: OTP 111111 (wrong)
    App->>Reg: ValidateOTP #42
    U->>App: OTP 482913
    App->>Reg: ValidateOTP #42
```

**Rules**
- Numbers are taken under a row lock on the fund's connection, so two lookups at once never share one.
- The download's number is the **pending OTP**'s request id, read back as the request id is today.

#### Setup refusal vs investor refusal

- **What:** CERSAI's error texts fall into two groups. A setup refusal is about the fund's
  registration. An investor refusal is about what the user typed.
- **Why:** a setup refusal can't be fixed by the fund user. It needs CapHive support, and the user
  must not be told the PAN or mobile is wrong.

| Kind | CERSAI text (contains) | User sees | Ops alerted |
|---|---|---|---|
| Setup: IP | "Please configure your IP address", "does not match with the institution's registered IP" | Setup message (spec) | Once per fund per IST day |
| Setup: signature | "Digital signature cannot be verified", "Public key not available" | Setup message | Same |
| Setup: FI code | "Institution does not exists", "Please enter valid FI Code" | Setup message | Same |
| Setup: time | "Time difference should be less than 5 minutes" | Setup message | Same |
| Investor | "Invalid OTP entered…", "Mobile number entered does not match…", "No records found" | Today's messages | No |

**What it does NOT cover:** CERSAI not answering, or answering with something unreadable. That is
"registry not responding", as today.

```mermaid
sequenceDiagram
    participant U as Meera
    participant App as CapHive
    participant Reg as CERSAI
    participant Ops as CapHive ops
    U->>App: Next
    App->>Reg: verify #7
    Reg-->>App: "The given IP does not match…"
    App-->>U: CKYC isn't working for this fund right now…
    App->>Ops: alert (first today for Acme Capital)
    U->>App: Next again
    App->>Reg: verify #8
    Reg-->>App: same refusal
    App-->>U: same message (no second alert)
```

**Rules**
- A setup refusal does not mark the connection Failed. Only Test connection sets the status. The
  refusal may come from CERSAI's side and clear by itself.
- The Connection test uses the same classification, with a message per kind (spec).

### Walkthrough: one example, start to finish

- **Setup:** fund **Acme Capital** (FI code `IN13819`) has a CKYC connection from the Digio days,
  with no signing key yet.
  - Priya is CapHive ops, Meera is the fund manager, and Rahul Mehta is the investor (PAN
    `ABCDE1234F`, mobile `98200 12345`).
  - CERSAI has one record for him, reference `INHELN17011111`.
- **Legend:** ✓ done · **●** we are here: waiting on this, not done yet · ○ not started · ↺ repeated.

```mermaid
timeline
    title Acme Capital's connection, then Rahul's lookup
    Setup : Priya adds key, UAT : Test fails on IP : IP approved, test passes : Live tested
    Lookup : Search #41 : Download #42 asks OTP : Wrong OTP : Right OTP, review
```

**Phase A — setup**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | Mon 10:00 | Priya edits the connection: UAT, pastes the signing key, uploads the certificate | Connection (①) checks the key matches the certificate, encrypts the key, resets the status | Add&nbsp;key&nbsp;✓<br>**Test&nbsp;connection&nbsp;●**<br>Go&nbsp;live&nbsp;○ |
| 2 | Mon 10:02 | Priya clicks Test connection | Connection (①) runs a search for the test PAN through the gateway (③), sealer (④) and tunnel (⑤) to the testbed (⑥). CERSAI answers "Please configure your IP address." | Add&nbsp;key&nbsp;✓<br>**Test&nbsp;connection&nbsp;●** (Failed: IP)<br>Go&nbsp;live&nbsp;○ |
| 3 | Tue 15:00 | Ankit registers the IP on the testbed portal, Sunita approves; Priya tests again | Same path; the opener (⑦) verifies CERSAI's signature on "No records found" | Add&nbsp;key&nbsp;✓<br>Test&nbsp;connection&nbsp;✓<br>**Go&nbsp;live&nbsp;●** |
| 4 | Thu 11:00 | After the live approval, Priya switches to Live (status resets) and tests | Same path to `www.ckycindia.in` | Add&nbsp;key&nbsp;✓<br>Test&nbsp;connection&nbsp;✓<br>Go&nbsp;live&nbsp;✓ |

**Phase B — Rahul's lookup (16 Dec 2026)**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 5 | 11:39:58 | Meera enters PAN and mobile, clicks Next | Lookup steps (②) call the gateway (③); the sealer (④) takes number 41 and seals a search; the translator (⑧) turns 1 record into `search_response` | Search&nbsp;✓<br>**Send&nbsp;OTP&nbsp;●**<br>Enter&nbsp;OTP&nbsp;○<br>Review&nbsp;○ |
| 6 | 11:40:00 | CapHive asks for the OTP automatically | The sealer (④) takes number 42 and seals a download with auth factor `03` `9820012345`; CERSAI SMSes Rahul; the translator (⑧) returns `request_id` "00000042" | Search&nbsp;✓<br>Send&nbsp;OTP&nbsp;✓<br>**Enter&nbsp;OTP&nbsp;●**<br>Review&nbsp;○ |
| 7 | 11:41:10 | **Mistake:** Meera types 111111 | The sealer (④) seals ValidateOTP with number 42 again; CERSAI: "Invalid OTP entered. Remaining attempts:2" | Search&nbsp;✓<br>Send&nbsp;OTP&nbsp;✓<br>**Enter&nbsp;OTP&nbsp;●&nbsp;↺** (2 attempts left)<br>Review&nbsp;○ |
| 8 | 11:41:40 | Meera types 482913 | ValidateOTP #42; the opener (⑦) verifies CERSAI's signature, decrypts with the fund's key; the translator (⑧) maps the record to `personal_details`, state code `27` → Maharashtra | Search&nbsp;✓<br>Send&nbsp;OTP&nbsp;✓<br>Enter&nbsp;OTP&nbsp;✓<br>**Review&nbsp;●** |
| 9 | 11:42 | Meera picks fields, Use selected | Unchanged review path | Same as row 8, Review ✓ |

**Phase C — a stall (17 Dec)**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 10 | 09:15 | CERSAI drops the fund's live IP approval; Meera clicks Next for another investor | Search #43 (the counter just carries on from yesterday); CERSAI answers unsigned "The given IP does not match…"; the translator (⑧) classifies it as a setup refusal | Search&nbsp;**●**&nbsp;(stopped: setup)<br>Send&nbsp;OTP&nbsp;○<br>Enter&nbsp;OTP&nbsp;○<br>Review&nbsp;○ |
| 11 | 09:15 | Ops get one email; Meera tries again at 09:20 | Second refusal: lookup steps (②) find today's alert already claimed and send no email | Same as row 10 |

**What Meera sees at row 7**

```
KYC › Rahul Mehta › CKYC                                         Details > CKYC > Review
---------------------------------------------------------------------------------------
 That OTP is not correct (2 attempts left). Please check it with the investor and try
 again. (Registry said: Invalid OTP entered. Remaining attempts:2)

 OTP  [ _ _ _ _ _ _ ]                                  [Resend OTP] (available in 0:20)
 [Back]  [Continue without CKYC data]                                     [Download]
---------------------------------------------------------------------------------------
```

**What to notice**
- Meera's screens and messages are today's. Only the gateway (③) knows CERSAI's XML.
- The request number repeats across rows 6–8 (42) and moves on for each new search or download,
  across days too (row 10 is 43).
- Row 2 and row 10 hit the same refusal. The test names the cause for Priya, while the lookup tells
  Meera only that support has been told.
- Nothing from CERSAI is used before the opener (⑦) has checked its signature. Row 10's unsigned
  refusal only chose the message.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Same answer shape | CERSAI's answers are translated into the shape the lookup reads today, so screens don't change | [⑧](#⑧-translator) |
| 2 | Direct only | Every CKYC 1.0 call goes to CERSAI; no route field, Digio code left unused | [③](#③-gateway) |
| 3 | Seal, then never touch | Encrypt, sign, post the exact signed bytes | [④](#④-sealer) |
| 4 | Trust only what CERSAI signed | Records need a verified signature; unsigned errors only pick the message | [⑦](#⑦-opener) |
| 5 | Same fixed IP | Calls leave through a tunnel on the CKYC host, so the fund's portal registration stays | [⑤](#⑤-tunnel-and-⑥-cersai) |
| 6 | Setup refusals go to ops | Fund users are never blamed for the fund's setup; one alert a day | [②](#②-lookup-steps) |

**FAQ**

| Question | Answer |
|---|---|
| Does any screen change for fund users? | No. Only Admin › CKYC connections gains the signing-key field. |
| Why not call CERSAI from the CKYC host itself? | The host would need the app's code and secrets. A tunnel there needs neither: TLS runs end to end from the app server. |
| What happens to the Digio code? | It stays in the repository. `KycVerify`'s Digio request helpers and `DigioCkycV1Fake` are left in place, unused by CKYC 1.0 lookups. |
| What if CERSAI changes the v1.3 format? | Only the sealer (④), opener (⑦) and translator (⑧) know it, and they sit in one namespace (`Ckyc::Cersai`). |
| What if direct doesn't work for a fund? | CKYC is unavailable for that fund until it's fixed, as it is today with Digio. Users continue with KRA data or fill the KYC by hand. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    C["① CkycConnection<br/>Admin::CkycConnectionsController<br/>Ckyc::ConnectionTest<br/><i>holds key, cert, test status</i>"]:::mod
    L["② CkycKraService *_v1 flows<br/><i>runs search, OTP, download</i>"]:::mod
    R["③ KycVerify + Ckyc::Cersai::Gateway<br/><i>runs each step against CERSAI</i>"]:::mod
    S["④ Ckyc::Cersai::Request<br/>Envelope + XmlSignature<br/><i>numbers, encrypts, signs</i>"]:::new
    T["⑤ Ckyc::Cersai::Transport<br/>egress proxy on the CKYC host<br/><i>posts from the fixed IP</i>"]:::new
    K["⑥ CERSAI v1.3<br/>verify, download, ValidateOTP<br/><i>checks and answers</i>"]:::reuse
    O["⑦ Ckyc::Cersai::Response<br/><i>verifies CERSAI's signature, decrypts</i>"]:::new
    X["⑧ Ckyc::Cersai::Translator<br/>Ckyc::Cersai::Refusal<br/><i>today's hash shape or refusal</i>"]:::new
    L -- "search_ckyc(kyc_data)" --> R
    C -- "signing_key, fi_code" --> R
    R -- "operation, PID" --> S
    S -- "signed XML" --> T
    T -- "HTTPS POST" --> K
    K -- "XML body" --> O
    O -- "PID Nokogiri doc" --> X
    X -- "v1 Hash" --> L
    click C "#①-connection" "Open card ①"
    click L "#②-lookup-steps" "Open card ②"
    click R "#③-gateway" "Open card ③"
    click S "#④-sealer" "Open card ④"
    click T "#⑤-tunnel-and-⑥-cersai" "Open card ⑤"
    click K "#⑤-tunnel-and-⑥-cersai" "Open card ⑥"
    click O "#⑦-opener" "Open card ⑦"
    click X "#⑧-translator" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Connection | `CkycConnection`, `CkycConnectionDashboard`, `Admin::CkycConnectionsController#test_connection`, `Ckyc::ConnectionTest`, `CkycCertificateExpiryJob` | Stores the encrypted key and cert; tests; hands out request numbers | Admin request; nightly job; each call | Whether the connection is usable; next request number | [card ① →](#①-connection) |
| ② | Lookup steps | `CkycKraService#*_v1`, `unexpected_failure`, `CkycOpsMailer#setup_refused` | Today's flows; maps setup refusals to the setup message and one alert a day | Fund-user request | Message shown; whether ops are alerted | [card ② →](#②-lookup-steps) |
| ③ | Gateway | `KycVerify#search_ckyc`, `#send_otp`, `#download_ckyc_response`, `#resend_ckyc_otp`, `#download_business_ckyc`; `Ckyc::Cersai::Gateway` | Runs each step against CERSAI; logs it | Each CKYC 1.0 call | Which CERSAI call and number | [card ③ →](#③-gateway) |
| ④ | Sealer | `Ckyc::Cersai::Request`, `Ckyc::Cersai::Envelope`, `Ckyc::Cersai::XmlSignature`, `Ckyc::Cersai::Registry` | Builds the v1.3 XML, encrypts PID, signs | Each call | Auth factor, PID fields | [card ④ →](#④-sealer) |
| ⑤ | Tunnel | `Ckyc::Cersai::Transport`, tinyproxy on the CKYC host, `CKYC_EGRESS_PROXY` | Posts over TLS 1.3 via the proxy; times out | Each call | Reachable or "registry not responding" | [card ⑤ →](#⑤-tunnel-and-⑥-cersai) |
| ⑥ | CERSAI | testbed / live v1.3 endpoints | Checks IP, signature, FI, time; answers | — | — | [card ⑥ →](#⑤-tunnel-and-⑥-cersai) |
| ⑦ | Opener | `Ckyc::Cersai::Response` (+ `XmlSignature#verify`, `Envelope.open`) | Verifies CERSAI's signature, decrypts PID | Each answer | Trusted record, error text, or unavailable | [card ⑦ →](#⑦-opener) |
| ⑧ | Translator | `Ckyc::Cersai::Translator`, `Ckyc::Cersai::Refusal` | Maps to today's v1 hash shape; classifies refusals | Each answer | Setup refusal vs investor answer | [card ⑧ →](#⑧-translator) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Meera
    participant Svc as CkycKraService
    participant KV as KycVerify
    participant GW as Cersai::Gateway
    participant Conn as CkycConnection
    participant Req as Cersai::Request
    participant Tr as Cersai::Transport
    participant Reg as CERSAI live
    participant Resp as Cersai::Response
    participant Tl as Cersai::Translator
    Meera->>Svc: Next (PAN, mobile)
    Svc->>KV: search_ckyc(kyc_data)
    KV->>GW: search(pan)
    GW->>Conn: next_request_number! → 41
    GW->>Req: build(:search, 41, PAN)
    Req-->>GW: signed XML
    GW->>Tr: post(verify_url, xml)
    Tr->>Reg: POST via proxy (TLS 1.3)
    Reg-->>Tr: signed, encrypted answer
    GW->>Resp: read(body)
    Resp-->>GW: PID doc (signature ok)
    GW->>Tl: search(doc)
    Tl-->>KV: {success: true, search_response: …}
    KV->>KV: store_kyc_data (call log)
    KV-->>Svc: Hash
    Svc->>KV: send_otp(kyc_data)
    KV->>GW: request_otp → download #42, factor 03
    GW-->>Svc: {success: true, request_id: "00000042", message: …}
    Meera->>Svc: OTP 482913
    Svc->>KV: download_ckyc_response(otp, kyc_data, "00000042")
    KV->>GW: validate_otp → ValidateOTP #42
    GW-->>Svc: {success: true, download_response: {personal_details: …}}
    Svc-->>Meera: CKYC Data found for PAN: ABCDE1234F
```

### Lifecycles

**CKYC connection status** (stored, `ckyc_connections.status`; existing, with new reset triggers)

```mermaid
stateDiagram-v2
    [*] --> not_tested: created
    not_tested --> connected: test passes
    not_tested --> failed: test fails
    failed --> connected: test passes
    connected --> failed: test fails
    connected --> not_tested: key, cert<br/>or env changed
    failed --> not_tested: key, cert<br/>or env changed
```

- Only Test connection moves a status to Connected or Failed. A setup refusal during a lookup
  doesn't change it ([D9](#d9-setup-refusals-alert-once-a-day-and-leave-the-status-alone)).
- A connection is usable only with a signing key, so an old connection saved without one isn't
  usable until a key is added and tested (E9).

**Request number** (stored, `request_number`)

```mermaid
stateDiagram-v2
    [*] --> counting: first call,<br/>number = 1
    counting --> counting: next search or<br/>download, +1
    counting --> counting: after 99,999,999,<br/>back to 1
```

- OTP validation and resend don't take a number; they repeat the download's.

**Pending OTP** (derived from the `kyc_data` call log; existing, unchanged — `KycData#pending_otp_request_id`)

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Admin › CKYC connections › edit | Environment, service URL, API login, RE ID, branch, region, certificates | + Signing key (write-only); the Digio fields stay, optional | CapHive super users |
| Admin › CKYC connections › show | Status, certificates | + "Signing key: ••••••••", CERSAI's certificate expiry | CapHive super users |
| KYC › CKYC step | Search, OTP, review | Unchanged; the setup message is new | Fund users |
| Ops email | Certificate expiring, login refused | + "CKYC setup refused for <fund>", + "CERSAI certificate expiring" | CapHive ops (`SUPPORT_EMAIL_TO`) |

The main journey (Priya sets up a fund) uses the existing Administrate form:

```
Admin › CKYC connections › Acme Capital › Edit
+---------------------------------------------------------------+
| Environment  ① (o) UAT   ( ) Live                             |
| Signing key  ② [ ••••••••  (Replace) ]                        |
| Signing certificate ③ [ Choose .cer ]  valid until 07 Dec 2028|
| Service URL / API login / RE ID …  (optional, unused)         |
|                                  [Save]                       |
+---------------------------------------------------------------+
  Show page: Status Not tested   [Test connection] ④
```

| Step | The user… | They see |
|---|---|---|
| ① | keeps UAT | — |
| ② | pastes the PEM key | Masked after save; blank keeps the saved one |
| ③ | uploads the matching certificate | Expiry date; mismatch refused on save |
| ④ | clicks Test connection | Connected, or the cause (spec messages) |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Admin › CKYC connection form | Administrate form | `admin/application/_form` (existing) | Administrate's | None | Full page (Administrate) | None | None | Save | Field hint for the signing key ("PEM, never shown again") | Administrate layout |
| Admin › CKYC connection show | Administrate show | The existing `admin/ckyc_connections/show` | Administrate's | None | `test_connection` redirects back with flash, as today | None | None | Test connection, Download certificate (existing) | Status message already shown | Administrate layout |

- No new screen, CSS or Stimulus code: one new field in the existing dashboard.
- Fund-user screens are unchanged.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Direct only: no route field, Digio code kept but unused | Digio isn't working; the simplest thing that works |
| D2 | CERSAI's answers are translated to today's v1 hash shape | `CkycKraService`, `Ckyc::Record` and screens stay unchanged |
| D3 | Signing key encrypted on the connection, write-only | User's choice; same pattern as `api_client_secret` |
| D4 | Our own small XML signer on Nokogiri C14N + OpenSSL, proven by a golden vector | No maintained Ruby XMLDSig gem fits this profile |
| D5 | Calls leave via a CONNECT proxy on the CKYC host | Keeps the registered fixed IP; TLS stays end to end |
| D6 | CERSAI addresses and certificate fixed in code per environment | Nothing from data decides where we call or whom we trust |
| D7 | One counter per connection that only goes up, under a row lock | Never reused, so never reused within a day; no date logic |
| D8 | Records need CERSAI's verified signature; unsigned errors only pick the message | CERSAI may not sign its refusals |
| D9 | Setup refusals alert once a day and leave the status alone | Users aren't blamed; ops aren't flooded |
| D10 | The AES mode of the envelope lives in one constant, settled on the testbed | CERSAI's document doesn't state it |

#### D1. Direct only: no route field, Digio code kept but unused

- **Problem:** CKYC 1.0 lookups through the funds' Digio services aren't working. Every fund needs
  CKYC to work through CERSAI directly.
- **Decision:**
  - `KycVerify`'s five CKYC 1.0 methods always call `Ckyc::Cersai::Gateway`. There is no route
    column and no switch.
  - `CkycConnection` gains `signing_private_key`. A connection is usable only when it has one.
  - The Digio columns (`service_url`, `api_client_*`, `re_id`, `branch_code`, `region_code`) stay,
    optional, unused by lookups.
  - `KycVerify`'s Digio request helpers and `DigioCkycV1Fake` stay in the repository.
- **Why:**
  - It is the smallest change that makes lookups work.
  - No per-fund state to manage, test or explain.
  - Nothing is deleted, so CKYC 2.0 code (not live) keeps compiling and the Digio path can be read later.
- **Not chosen:**
  - A `route` field (`digio_service` | `direct`): a second path to keep working for a service that
    doesn't work.
  - Deleting the Digio code: not needed to make direct work, and it touches CKYC 2.0 code.
- **Where:** `KycVerify`, `CkycConnection`, `CkycConnectionDashboard`, migration on `ckyc_connections`.

#### D2. CERSAI's answers are translated to today's v1 hash shape

- **Problem:** `CkycKraService#*_v1`, `KycData` and `Ckyc::Record` read Digio's v1 answers, e.g.
  `search_response.ckyc_reference_id` and `download_response.personal_details.perm_address_city`.
- **Decision:** `Ckyc::Cersai::Translator` returns exactly those hashes, CERSAI's texts included
  (`error_message`, `message`), so the existing text matching (`/invalid otp/i`, `/does not match/i`,
  `/re-?sent successfully/i`) applies unchanged.
- **Why:**
  - The Digio service passed CERSAI's own texts through, so the message matching already fits them.
  - The existing lookup scenarios keep proving the screens, once they run against the CERSAI fake.
  - One mapping place, instead of changes spread over the flows.
- **Not chosen:** a new record format, which would rewrite working, tested code for no user gain.
- **Where:** `Ckyc::Cersai::Translator`, `KycVerify`.

#### D3. Signing key encrypted on the connection, write-only

- **Problem:** CERSAI calls need the fund's private key inside the app. Today it exists only in
  `private_key.jks` on the CKYC host.
- **Decision:** `encrypts :signing_private_key` (Active Record encryption). The key is entered as
  PEM in a `WriteOnlySecretField`, never rendered, downloaded, audited or returned by any action.
  Blank on edit keeps the saved key.
- **Why:**
  - The user chose this option.
  - It is the same handling as `api_client_secret`, with the same reviews and scrubber.
  - No new infrastructure (Parameter Store) or IAM permissions.
- **Not chosen:** AWS Parameter Store, which adds an IAM path and a second place to rotate. Keeping
  the key on the CKYC host was also not chosen: the app would have to sign there, which means
  running code on the host.
- **Where:** `CkycConnection`, `CkycConnectionDashboard`, `DevPiiScrubber`, `filter_parameter_logging.rb`.

#### D4. Our own small XML signer, proven by a golden vector

- **Problem:** CERSAI needs one exact XMLDSig profile: enveloped, inclusive C14N 1.0, RSA-SHA256,
  SHA-256 digest, no KeyInfo. Any byte difference gives only "Digital signature cannot be verified".
- **Decision:** `Ckyc::Cersai::XmlSignature` builds and checks that one profile. It uses Nokogiri's
  `canonicalize(XML_C14N_1_0)` and OpenSSL. It is proven three ways:
  1. A golden vector: a fixed test request and test key, with the expected `SignatureValue` produced
     once by `xmlsec1`. PKCS#1 v1.5 is deterministic.
  2. Verifying CERSAI-style signed answers made by the test fake.
  3. A testbed call.
- **Why:**
  - It covers one profile only and stays small enough to review line by line.
  - Determinism makes the golden vector a strict regression test.
- **Not chosen:**
  - The `xmldsig` gem: unmaintained, so it adds supply-chain risk.
  - `ruby-saml`'s XMLSecurity: it is SAML-shaped and pulls in a whole SAML stack.
  - Shelling out to `xmlsec1` at run time: a binary dependency on every app server.
- **Where:** `Ckyc::Cersai::XmlSignature`, `features/support/cersai_ckyc_fake.rb`.

#### D5. Calls leave via a CONNECT proxy on the CKYC host

- **Problem:** CERSAI accepts only registered IPs. The fund registered the CKYC host's Elastic IP;
  app servers have other addresses.
- **Decision:** tinyproxy on the CKYC host's private interface. It allows CONNECT only to
  `testbed.ckycindia.in:443` and `www.ckycindia.in:443`, and only from the app servers' security
  group. `Ckyc::Cersai::Transport` uses it when `CKYC_EGRESS_PROXY` is set.
- **Why:**
  - The fund's registration doesn't change.
  - TLS 1.3 runs end to end from the app server to CERSAI, so the proxy sees only host names.
  - The same tunnel can later carry direct KRA calls (`kra-direct-cvl`).
- **Not chosen:** a NAT gateway with its own Elastic IP, which needs a new IP and re-registration
  by every fund. Running the calls on the CKYC host was also not chosen: it needs the app and its
  secrets there.
- **Where:** `Ckyc::Cersai::Transport`, CKYC host, [Post-deploy steps](#post-deploy-steps).

#### D6. CERSAI addresses and certificate fixed in code per environment

- **Problem:** a connection could otherwise carry a URL or certificate that points the app at
  another server (SSRF) or makes it trust a forged answer.
- **Decision:** `Ckyc::Cersai::Registry.for(connection.environment)` returns the base URL (testbed
  or live) and CERSAI's certificate from `config/ckyc/cersai_{uat,live}.cer`. No column holds them,
  and the old `service_url` is never read by lookups.
- **Why:**
  - There are only two CERSAI environments.
  - A certificate change comes with a release, alerted 30 days ahead (`CkycCertificateExpiryJob`).
- **Not chosen:** columns on the connection, which give per-fund freedom nobody needs and add an
  SSRF surface.
- **Where:** `Ckyc::Cersai::Registry`.

#### D7. One counter per connection that only goes up, under a row lock

- **Problem:** CERSAI refuses a REQUEST_ID the fund already used that day. For example, request 42
  must not be sent twice by Acme Capital on 16 Dec, even with two users looking up at once or a
  restart in between.
- **Decision:**
  - `CkycConnection#next_request_number!` runs `with_lock`, increments `request_number` and
    returns it zero-padded to 8 digits.
  - It never resets; after 99,999,999 it goes back to 1.
  - The ValidateOTP and resend number is the pending OTP's request id (the download's number).
- **Why:**
  - A number that is never reused is never reused within a day: no date column, no time zone, no
    midnight edge.
  - The database is the only store that is durable and lockable in every environment (tests use
    SQLite; the cache is a null store there).
- **Not chosen:**
  - A counter that resets daily: it needs a date column and IST midnight logic, and gains nothing.
  - A cache `increment`: lost on cache clear, and no lock in tests.
  - A random 8-digit number: collisions are rare but possible, and CERSAI gives them no grace.
- **Where:** `CkycConnection`, `Ckyc::Cersai::Gateway`.

#### D8. Records need CERSAI's verified signature; unsigned errors only pick the message

- **Problem:** CERSAI signs its answers. Its refusals of an unregistered IP may well be unsigned,
  since it can't trust the caller. Rejecting every unsigned answer would hide the real cause.
- **Decision:** `Ckyc::Cersai::Response` works in three cases:
  - An answer with a signature must verify, or it is unavailable.
  - An answer with PID or record data and no signature is unavailable.
  - An unsigned answer with only an error text returns that text, used only to choose the message
    and kept in the call log.
- **Why:**
  - Nothing an attacker could forge reaches the KYC.
  - TLS to `ckycindia.in` already guards the error text in transit.
- **Not chosen:** trusting everything over TLS, which drops a check CERSAI's design gives us.
  Rejecting all unsigned answers was also not chosen: setup refusals would show as "not responding".
- **Where:** `Ckyc::Cersai::Response`; spec "Unsigned error answer only chooses the message".

#### D9. Setup refusals alert once a day and leave the status alone

- **Problem:** an IP or signature refusal during lookups needs ops, not the fund user. Ten lookups
  must not send ten emails.
- **Decision:**
  - `Ckyc::Cersai::Gateway` raises `KycVerify::CkycSetupRefused` with CERSAI's text.
  - `CkycKraService#unexpected_failure` shows `CKYC_SETUP_REFUSED`.
  - `CkycConnection#claim_setup_alert!` atomically sets `setup_alerted_on` to the IST date and
    returns true only for the first claim of the day, which sends `CkycOpsMailer#setup_refused`.
  - The status is untouched.
- **Why:**
  - It matches the "once per fund per day" spec in one guarded UPDATE.
  - A refusal can be CERSAI's transient issue. Marking Failed would switch CKYC off until an ops
    re-test, with a misleading "not set up" message.
- **Not chosen:** reusing `login_refused`, which marks the connection Failed. A cache key was also
  not chosen: it is a null store in tests and lost on clear.
- **Where:** `KycVerify`, `CkycKraService`, `CkycConnection`, `CkycOpsMailer`.

#### D10. The envelope's AES mode lives in one constant, settled on the testbed

- **Problem:** CERSAI's v1.3 documents say "AES 256" without a mode or padding.
- **Decision:** `Ckyc::Cersai::Envelope::CIPHER` starts as `aes-256-ecb` with PKCS#7 padding. That is
  what Java's `Cipher.getInstance("AES")` gives, and Java is CERSAI's reference stack. The first
  testbed call settles it. A wrong mode shows as CERSAI failing to read the PID, not as a signature
  error.
- **Why:** one place to change; the risk is visible and testable early.
- **Not chosen:** guessing at run time across modes, which hides the real contract and multiplies
  calls.
- **Where:** `Ckyc::Cersai::Envelope`; [Risks](#risks-and-open-questions).

**FAQ**

| Question | Answer |
|---|---|
| Why keep `KycVerify` as the entry point instead of calling the gateway from `CkycKraService`? | `KycVerify` is already where every CKYC call and its call log live. The flows above it don't change. |
| Is ECB safe for the envelope? | Each session key encrypts one PID once and is then discarded. ECB's pattern leak needs repeated blocks under one key. CERSAI chose the scheme; we follow it. |
| Who can see the signing key after saving? | Nobody through the app. Only the encrypted column exists; a database dump without the Rails master key can't read it. |
| What about the US region? | CKYC is India only (`india_region_only`). No change there. |
| Why does the counter never reset? | CERSAI only forbids a repeat within a day. Never repeating meets that with less code ([D7](#d7-one-counter-per-connection-that-only-goes-up-under-a-row-lock)). |

---

## 3. One card per box

> Same order and numbers as the picture. New to the terms? Read [Key concepts](#key-concepts) first.

### ① Connection

The fund's CKYC set-up record in Admin, extended with a write-only signing key. It also hands out
request numbers and claims the daily setup alert.

| Owns | Reads / receives | Produces |
|---|---|---|
| `ckyc_connections` row: encrypted key, cert, status, request counter, `setup_alerted_on` | Admin form params; test outcome from `Ckyc::ConnectionTest` | `usable?`, `signing_key` (OpenSSL), `next_request_number!`, `claim_setup_alert!`, status |

**Save rules (decision flow)**

```mermaid
flowchart TD
    A["Save"] --> D{"key + cert<br/>present?"}
    D -- "no" --> E["refuse: needs key<br/>and certificate"]
    D -- "yes" --> R{"key readable,<br/>cert in date?"}
    R -- "no" --> R2["refuse: could not<br/>be read / expired"]
    R -- "yes" --> F{"key's public half<br/>= cert's?"}
    F -- "no" --> G["refuse: key does<br/>not match"]
    F -- "yes" --> H["save; key encrypted"]
    H --> I{"key, cert or<br/>env changed?"}
    I -- "yes" --> J["status = not_tested;<br/>security event"]
```

**Connection test**

```mermaid
sequenceDiagram
    actor Priya
    participant Ctl as Admin::CkycConnectionsController
    participant CT as Ckyc::ConnectionTest
    participant GW as Cersai::Gateway
    participant Ref as Cersai::Refusal
    Priya->>Ctl: POST test_connection
    Ctl->>CT: call(connection)
    CT->>GW: search(test PAN), usable? check skipped
    alt record or "No records found"
        GW-->>CT: Hash
        CT->>CT: record_test!(connected)
    else CkycSetupRefused(text)
        CT->>Ref: kind(text)
        CT->>CT: record_test!(failed, message for kind + [text])
    else RegistryUnavailable
        CT->>CT: failed, "CERSAI is not responding…" or "could not be verified…"
    end
    Ctl-->>Priya: redirect + flash
```

| Component | Responsibility | Transaction | Idempotency |
|---|---|---|---|
| `CkycConnection#usable?` | Existing rules (environment allowed, Connected, India) **and** a signing key present | — | Yes |
| `CkycConnection#next_request_number!` | Lock the row, +1 (wrap after 99,999,999), return `%08d` | `with_lock` (own short transaction) | Not idempotent by design: each call is a new number |
| `CkycConnection#claim_setup_alert!` | `UPDATE … SET setup_alerted_on = today WHERE id = ? AND (setup_alerted_on IS NULL OR < today)` → rows == 1 | Single statement | Yes: the second claim the same day returns false |
| `Ckyc::ConnectionTest` | Search through the gateway with the usable check skipped (it replaces today's `Ckyc::Client` call) | None (HTTP outside any transaction) | Yes: re-running just re-tests |
| `CkycCertificateExpiryJob` | + CERSAI's certificate once per platform, naming the funds with connections | None (memo writes per row) | Yes: `expiry_alerts["cersai"]` memo on each connection ([schema](#data-model-and-schema-changes)) |

**Build notes**
- `CkycConnectionDashboard`: add `signing_private_key` as a `WriteOnlySecretField`. The Digio fields
  stay on the form, no longer required.
- No new route. `test_connection` and `certificate` exist and stay `require_super_user`.

**Access**

| Role | Open / edit connection | Test connection | See key |
|---|---|---|---|
| CapHive super user | ✓ | ✓ | ✗ (never rendered) |
| Support signed in as a client | ✗ (not super user in that session) | ✗ | ✗ |
| Fund admin / employee / investor | ✗ | ✗ | ✗ |

- `CkycConnectionPolicy` is super-user only (existing). Connections aren't tenant data a fund can
  reach, so no `entity_id` scope is involved.

**Worked examples:** H1–H5, E1–E9, X1–X13 ([business-rules § 1](business-rules.md#1-connection--phase-2)); X28 ([§ 3](business-rules.md#3-sealing-and-opening--phase-1)); H22–H24, E34–E37, X31 ([§ 4](business-rules.md#4-certificates-and-expiry--phase-4)); E41, X36–X40 ([§ 6](business-rules.md#6-access-isolation-and-budgets--phases-23)).

**FAQ**

| Question | Answer |
|---|---|
| Why accept PEM only, not the `.jks`? | Ruby can't read JKS. Ops convert it once with `keytool` + `openssl` on the CKYC host (post-deploy step). |
| A passphrase-protected PEM? | Refused on save with "The signing key could not be read". The app has nowhere to keep a passphrase. |
| What about the existing connection saved without a key? | It stops being usable after the deploy until ops add the key and test it (post-deploy `connect-fund`). |
| Why doesn't a setup refusal mark the connection Failed? | [D9](#d9-setup-refusals-alert-once-a-day-and-leave-the-status-alone). |

### ② Lookup steps

Today's `CkycKraService` v1 flows, unchanged except for one new error branch: setup refusals.

| Owns | Reads / receives | Produces |
|---|---|---|
| The user-facing message per step, OTP limits, pending OTP | v1-shaped hashes from ③; `KycVerify::CkycSetupRefused` | Screen message; `CkycOpsMailer#setup_refused` (first of the day) |

```mermaid
sequenceDiagram
    participant Svc as CkycKraService
    participant KV as KycVerify
    participant Conn as CkycConnection
    participant M as CkycOpsMailer
    Svc->>KV: search_ckyc
    KV-->>Svc: raise CkycSetupRefused(text)
    Svc->>Svc: unexpected_failure → CKYC_SETUP_REFUSED + (Registry said: text)
    Svc->>Conn: claim_setup_alert!
    alt first today
        Svc->>M: setup_refused(connection, step, text).deliver_later
    end
```

- The OTP limits (3 in 30 minutes, 90 seconds apart) and the pending-OTP rules are untouched. CERSAI's
  own "Resend OTP will be enabled after 90s" matches the existing `/after 90\s*s/i` branch.
- The mobile-mismatch wording "Mobile number entered does not match…" already matches
  `/does not match/` in `ckyc_failure_message(:send_otp)` and in `ckyc_otp_refused?`.

**Worked examples:** H6–H17, E10–E29, X14–X26 ([business-rules § 2](business-rules.md#2-lookup--phase-3)); the existing CKYC 1.0 scenarios, moved onto the CERSAI fake ([Existing CKYC 1.0 scenarios](business-rules.md#existing-ckyc-10-scenarios)).

**FAQ**

| Question | Answer |
|---|---|
| Why alert from `CkycKraService` and not the gateway? | The gateway also serves Connection test, which must not email ops. The flow that shows the user message decides. |
| Why `deliver_later`? | No email inside the user's request time, and it is retried by Sidekiq. |

### ③ Gateway

`KycVerify`'s five CKYC 1.0 methods hand each step to `Ckyc::Cersai::Gateway`, which runs it against
CERSAI and returns today's hash shape.

| Owns | Reads / receives | Produces |
|---|---|---|
| Which CERSAI call and number per step; call log entry (`store_kyc_data`) | `kyc_data`, connection | The v1 hash; `CkycNotSetUp`, `RegistryUnavailable`, `CkycSetupRefused` |

```mermaid
flowchart LR
    A["KycVerify#search_ckyc"] --> B{"connection<br/>usable?"}
    B -- "no" --> N["raise CkycNotSetUp"]
    B -- "yes" --> E["Cersai::Gateway#search"]
    E --> L["store_kyc_data"]
```

| `KycVerify` method | Gateway method | CERSAI call | Number |
|---|---|---|---|
| `search_ckyc` | `search` | `/Search/ckycverificationservice/verify` | new |
| `send_otp` | `request_otp` | `/download` with auth factor `03` mobile | new |
| `download_ckyc_response(otp, …, request_id)` | `validate_otp` | `/ValidateOTP` OTP, validate Y | `request_id` |
| `resend_ckyc_otp(…, request_id)` | `resend_otp` | `/ValidateOTP` empty OTP, validate Y | `request_id` |
| `download_business_ckyc` | `download_business` | `/download` with auth factor `01` DOI `DD-MM-YYYY` | new |

- The call log keeps the step, request number, CERSAI's plain answer (decrypted PID, minus the photo
  data as today) and the error text. It never keeps the XML sent, the session key, the signature or
  the encrypted payload (spec "No secret in the call log").
- `KycVerify`'s Digio request helpers (`api_search_ckyc`, `api_send_otp`,
  `api_download_ckyc_response`) and `ckyc_service`'s Basic-auth part stay in the file, no longer
  called by these methods.

**Worked examples:** H7, H15, H16, E27, E29 ([business-rules § 2](business-rules.md#2-lookup--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why not delete the Digio helpers? | The user asked to keep Digio's code; leaving them costs nothing and keeps the change small. |
| Why keep a separate `Gateway` instead of putting the calls in `KycVerify`? | `KycVerify` also holds KRA, PAN and bank calls. The CERSAI work stays in its own namespace. |

### ④ Sealer

Builds one CERSAI v1.3 request: header, envelope and signature.

| Owns | Reads / receives | Produces |
|---|---|---|
| v1.3 request layout; PID fields per operation; IST time format | operation, request number, PID fields, connection key, CERSAI cert | Signed XML string (exact bytes to post) |

```mermaid
flowchart LR
    P["PID fields<br/>(PAN, ref id,<br/>factor, OTP)"] --> E["Envelope.seal<br/>AES-256 + RSA-OAEP"]
    H["Header<br/>FI, number,<br/>IST time"] --> D["Request XML"]
    E --> D
    D --> S["XmlSignature.sign<br/>fund's key"]
    S --> O["bytes to post"]
```

| Operation | PID carries | Auth factor |
|---|---|---|
| search | ID type `C` (PAN), PAN | — |
| request_otp | CKYC reference id, customer type individual | `03`, 10-digit mobile |
| validate_otp | OTP, validate `Y` | — |
| resend_otp | empty OTP, validate `Y` | — |
| download_business | CKYC reference id, customer type legal entity | `01`, DOI `DD-MM-YYYY` |

- The time is `DD-MM-YYYY HH:MM:SS` in Asia/Kolkata. CERSAI allows 5 minutes of drift.
- The mobile is normalised to its last 10 digits (`+91 98200 12345` → `9820012345`), as today.

**Worked examples:** H18–H20, E30–E33 ([business-rules § 3](business-rules.md#3-sealing-and-opening--phase-1)); E10–E14, E18 ([§ 2](business-rules.md#2-lookup--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why build XML with Nokogiri's builder and not a template string? | Escaping is automatic, and the signer canonicalises the same document. |
| Why sign the whole document? | CERSAI's sample signs `Reference URI=""` (the whole document) with the enveloped transform. |

### ⑤ Tunnel and ⑥ CERSAI

`Ckyc::Cersai::Transport` posts the bytes through the egress proxy to CERSAI's fixed host for the
environment and returns the body.

| Owns | Reads / receives | Produces |
|---|---|---|
| HTTP: proxy, TLS ≥ 1.3, timeouts, status handling | URL from `Registry`, body | Body string, or `RegistryUnavailable` |

| Setting | Value |
|---|---|
| Proxy | `CKYC_EGRESS_PROXY` (e.g. `http://<ckyc-host-private-ip>:8888`); none in development and tests |
| TLS | `min_version` TLS 1.3, peer verified with the system CA bundle |
| Timeouts | open 10 s, read 30 s (as `KycVerify::TIMEOUTS`) |
| Retries | None. Retrying a download could use a new number or repeat an OTP step |
| Content type | `application/xml` |

```mermaid
sequenceDiagram
    participant App as App server
    participant Px as tinyproxy (CKYC host)
    participant Reg as ckycindia.in
    App->>Px: CONNECT www.ckycindia.in:443
    Px->>Reg: TCP from the fixed IP
    App->>Reg: TLS 1.3 handshake (through the tunnel)
    App->>Reg: POST /Search/ckycverificationservice/verify
    Reg-->>App: 200 XML
```

- Non-2xx, timeout, refused proxy, TLS failure or an HTML body all raise
  `KycVerify::RegistryUnavailable`, which leads to the existing "not responding" message.

**Worked examples:** E38–E40, X32–X35 ([business-rules § 5](business-rules.md#5-tunnel--phase-3)); X26 ([§ 2](business-rules.md#2-lookup--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Can the proxy read investor data? | No. It only relays the TLS stream after CONNECT. |
| What if the proxy is down? | Lookups show "registry not responding"; Test connection shows "CERSAI is not responding". Ops see it in the test. |

### ⑦ Opener

Checks CERSAI's signature and decrypts the PID with the fund's signing key.

| Owns | Reads / receives | Produces |
|---|---|---|
| Trust decision per answer | Body string, CERSAI cert, fund key | PID `Nokogiri::XML::Document`, or `{error: text}`, or `RegistryUnavailable` |

```mermaid
flowchart TD
    A["body"] --> B{"well-formed XML?"}
    B -- "no" --> U["RegistryUnavailable"]
    B -- "yes" --> C{"Signature<br/>element?"}
    C -- "yes" --> D{"verifies with<br/>CERSAI cert?"}
    D -- "no" --> U
    D -- "yes" --> E{"encrypted PID?"}
    E -- "yes" --> F["Envelope.open<br/>with fund key"] --> G["PID doc"]
    E -- "no" --> H["error text"]
    C -- "no" --> I{"PID or record<br/>data present?"}
    I -- "yes" --> U
    I -- "no" --> H
    F -. "decrypt fails" .-> U
```

**Worked examples:** H21, X27–X30 ([business-rules § 3](business-rules.md#3-sealing-and-opening--phase-1)); E15 ([§ 2](business-rules.md#2-lookup--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why is a decrypt failure "not responding" and not a setup refusal? | It means the answer wasn't encrypted to our key, so something is wrong in transit or at CERSAI. There is no user action, and Test connection shows the "could not be verified" message for ops. |
| Is the signature checked before decrypting? | Yes. Nothing is decrypted from an unverified answer. |

### ⑧ Translator

Maps CERSAI's plain answer into the v1 hash the flows read, and classifies refusals.

| Owns | Reads / receives | Produces |
|---|---|---|
| Tag → key mapping; code → name lookups; refusal kinds | PID doc or error text | v1 hash; `CkycSetupRefused` for setup kinds |

| CERSAI (download PID) | v1 key (`personal_details`) | Note |
|---|---|---|
| `FNAME`, `MNAME`, `LNAME`, `PREFIX` | `first_name`, `middle_name`, `last_name`, `prefix` | |
| `FATHER_FNAME` … | `father_first_name` … | `father_spouse_flag` from `FATHER_SPOUSE_FLAG` |
| `GENDER`, `DOB`, `PAN` | `gender`, `dob`, `pan` | `DD-MM-YYYY` both sides |
| `PERM_LINE1..3`, `PERM_CITY`, `PERM_DIST`, `PERM_PIN` | `perm_address_line1..3`, `_city`, `_dist`, `_pincode` | |
| `PERM_STATE` (code) | `perm_address_state` (name) | `CkycDistrict.state_name(code)`; unknown → code kept |
| `PERM_COUNTRY` (ISO code) | `perm_address_country` | `IN` → "India"; others kept as the code |
| `CORRES_*` | `curr_address_*` | `Ckyc::Record` already reads `curr_*` |
| `MOB_CODE`, `MOB_NUM`, `EMAIL` | `mobile_isd_code`, `mobile_no`, `email` | |
| `IMAGE_DETAILS/IMAGE` (`IMAGE_TYPE`, `IMAGE_DATA`) | `image_details[]` (`type`, `data`, `extension`) | Photo type → `PHOTO` |

| CERSAI (search) | v1 key |
|---|---|
| each record | `search_response` (first), `search_results` (all when > 1) |
| `CKYC_NO` (masked), `CKYC_REFERENCE_ID`, `NAME`, `FATHERS_NAME`, `AGE`, `KYC_DATE`, `PHOTO`, `IMAGE_TYPE` | `masked_ckyc_no`, `ckyc_reference_id`, `name`, `fathers_name`, `age`, `kyc_date`, `photo`, `image_type` |
| (no mobile in v1.3) | `mobile_number` absent → no mobile line (spec) |
| "No records found" | `{success: false, error_message: text}` |

| Answer | Hash |
|---|---|
| download asking for an OTP, accepted | `{success: true, request_id: "%08d", message: CERSAI text}` |
| ValidateOTP with a record | `{success: true, download_response: {personal_details: …, image_details: …}}` |
| any investor refusal | `{success: false, error_message: CERSAI text}` |
| setup refusal (`Ckyc::Cersai::Refusal.kind` ≠ nil) | raise `KycVerify::CkycSetupRefused.new(text, kind:)` |

**Worked examples:** H8–H11, H13, E15–E19, E28, X14–X25 ([business-rules § 2](business-rules.md#2-lookup--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why keep CERSAI's text in `error_message`? | The existing message mapping and "(Registry said: …)" use it. |
| Why not a countries gem for other country codes? | Indian KYC addresses are almost always `IN`. The review shows the code, and a user can edit it (YAGNI). |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Connection {
        class CkycConnection {
            <<Model>>
            +usable?() bool
            +signing_key() OpenSSL_PKey_RSA
            +next_request_number!() String
            +claim_setup_alert!() bool
        }
        class ConnectionTest {
            <<Service>>
            +call(connection)
        }
        class CkycCertificateExpiryJob {
            <<Job>>
            +perform()
        }
        class CkycOpsMailer {
            <<Mailer>>
            +setup_refused()
            +cersai_certificate_expiring()
        }
    }
    namespace Lookup {
        class CkycKraService {
            <<Service>>
            -unexpected_failure()
        }
        class KycVerify {
            <<Service>>
            +search_ckyc()
            +send_otp()
            +download_ckyc_response()
            +resend_ckyc_otp()
            +download_business_ckyc()
        }
        class CkycSetupRefused {
            <<Error>>
            +kind
        }
    }
    namespace Cersai {
        class Gateway {
            <<Service>>
            +search(pan)
            +request_otp(reference_id, mobile)
            +validate_otp(request_id, otp)
            +resend_otp(request_id)
            +download_business(reference_id, incorporated_on)
        }
        class Registry {
            <<Value>>
            +for(environment)
            +url(operation)
            +certificate()
        }
        class Request {
            <<Service>>
            +build(operation, number, pid)
        }
        class Envelope {
            <<Service>>
            +seal(xml, cert)
            +open(session_key, pid, key)
        }
        class XmlSignature {
            <<Service>>
            +sign(doc, key)
            +verify(doc, cert) bool
        }
        class Transport {
            <<Service>>
            +post(url, body) String
        }
        class Response {
            <<Service>>
            +read(body) Result
        }
        class Translator {
            <<Service>>
            +search(doc)
            +otp(doc, number)
            +download(doc)
        }
        class Refusal {
            <<Value>>
            +kind(text) Symbol
        }
    }
    CkycKraService --> KycVerify
    KycVerify --> Gateway
    ConnectionTest --> Gateway
    Gateway --> CkycConnection
    Gateway --> Registry
    Gateway --> Request
    Gateway --> Transport
    Gateway --> Response
    Gateway --> Translator
    Request --> Envelope
    Request --> XmlSignature
    Response --> XmlSignature
    Response --> Envelope
    Translator --> Refusal
    CkycKraService --> CkycOpsMailer
    CkycCertificateExpiryJob --> Registry
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o| ckyc_connections : "has at most one"
    ckyc_connections {
        bigint id PK
        bigint entity_id FK "UK"
        string environment "uat | live"
        string service_url "CHANGED now nullable, unused"
        string api_client_id "CHANGED now nullable, unused"
        text api_client_secret "encrypted, unused"
        text signing_private_key "NEW encrypted"
        text signing_cert_pem
        date signing_cert_expires_on
        string status "not_tested | connected | failed"
        json expiry_alerts "+ cersai memo"
        integer request_number "NEW default 0"
        date setup_alerted_on "NEW"
    }
```

**Indexes:** unchanged (unique `entity_id`). No query filters on the new columns.

**Schema changes**

**`ckyc_connections`** (existing): a connection must hold the fund's key, the request counter and
the alert memo, and no longer needs the Digio service's address and login.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `signing_private_key` | Added: text, null, Active Record encrypted | The fund's key for signing and decrypting ([D3](#d3-signing-key-encrypted-on-the-connection-write-only)) |
| `request_number` | Added: integer, not null, default 0 | Last request number used ([D7](#d7-one-counter-per-connection-that-only-goes-up-under-a-row-lock)) |
| `setup_alerted_on` | Added: date, null | Day of the last setup-refusal alert ([D9](#d9-setup-refusals-alert-once-a-day-and-leave-the-status-alone)) |
| `service_url` | Changed: NOT NULL → NULL | New connections don't have a Digio service |
| `api_client_id` | Changed: NOT NULL → NULL | Same |

**Changes to existing models** (flagged for approval)
- `CkycConnection`:
  - Add `encrypts :signing_private_key`, `signing_key`, `next_request_number!` and
    `claim_setup_alert!`; `usable?` also requires a signing key.
  - Validations:
    - Drop the presence of `service_url`, `api_client_id` and `api_client_secret`. `service_url_allowed`
      still runs when a URL is present.
    - Add key and cert presence, readability, certificate in date, and key/cert match.
  - `audited except:` gains `signing_private_key`, `request_number` and `setup_alerted_on`.
  - `reset_status_when_login_changes` also watches `signing_private_key` and the signing cert.
- CERSAI's certificate alert reuses the per-connection `expiry_alerts` json. The memo
  `"cersai" => <expiry date>` is written to every connection. The job sends one email when any
  connection lacks the memo for the current expiry, then writes it to all of them. No new table.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ② → ③ | `KycVerify#search_ckyc(kyc_data)` etc.; returns a v1 `Hash`, raises `CkycNotSetUp` / `RegistryUnavailable` / `CkycSetupRefused` | ② never sees XML |
| ① → ③ | `connection.usable?`, `signing_key`, `fi_code`, `next_request_number!` | ③ reads; only ① writes the connection |
| ③ → ④ | `Request.build(connection:, operation:, number:, pid:)` → `String` | ④ has no I/O |
| ④ → ⑤ | `Transport.post(url, body)` → `String` | URL only from `Registry` |
| ⑤ → ⑥ | HTTPS POST via CONNECT proxy, TLS 1.3 | No retries |
| ⑥ → ⑦ | XML body | ⑦ trusts nothing before verifying |
| ⑦ → ⑧ | `Response::Result` (`pid_doc` or `error_text`) | ⑧ never sees unverified PID |
| ⑧ → ② | v1 hash or `CkycSetupRefused` | Same keys as `features/support/digio_ckyc_v1.rb` |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| `CkycOpsMailer#setup_refused` (new) | A lookup gets a setup refusal | CapHive ops (`SUPPORT_EMAIL_TO`) | Email | No (internal) | On | Once per fund per IST day: `claim_setup_alert!` |
| `CkycOpsMailer#cersai_certificate_expiring` (new) | Nightly job: CERSAI's certificate expires within 30 days and a connection exists | CapHive ops | Email | No | On | Once per expiry date: `expiry_alerts["cersai"]` memo |
| `CkycOpsMailer#certificate_expiring` (existing) | Fund's signing certificate within 30 days | CapHive ops | Email | No | On | Existing memo |
| `CkycOpsMailer#login_refused` (existing) | Digio service refused CapHive's login | CapHive ops | Email | No | — | No longer triggered by 1.0 lookups (Digio path unused); code kept |
| OTP SMS to the investor | Download with auth factor `03` | Investor's registered mobile | SMS by CERSAI | No | — | CERSAI's own rules; CapHive sends nothing |
| Investor emails | — | — | — | — | — | None added or changed: the lookup's investor-facing emails are untouched |

- Fund users get no new email. Their message is on screen; the setup problem is ops' to fix.

### Cross-cutting concerns

#### Transactions and queries

- `next_request_number!`: one short `with_lock` transaction (SELECT … FOR UPDATE, UPDATE). It is
  taken **before** the HTTP call and committed; the HTTP call is never inside it.
- `claim_setup_alert!`: one conditional UPDATE, with no transaction needed.
- Lookups add at most 3 queries per step: connection load (memoised), lock+update, and the alert
  claim on refusal only.

#### Exception handling and monitoring

| Failure | Raised in | Who is alerted | Channel | Detail |
|---|---|---|---|---|
| Setup refusal in a lookup | ⑧ → ② | CapHive ops | `CkycOpsMailer#setup_refused` | Fund, step, kind, CERSAI text; no PAN |
| Setup refusal in a test | ⑧ → ① | Priya (on screen) | Connection status message | Kind message + CERSAI text |
| CERSAI / proxy unreachable | ⑤ | User on screen; warn log | `Rails.logger.warn` with KycData id | No email (as today) |
| Answer fails verification | ⑦ | User on screen; warn log | log line `ckyc_direct.unverified` | Connection id, step |
| Signer / translator bug | ④ ⑧ | Error log | `Rails.logger.error` + backtrace (existing `unexpected_failure`) | — |

- Alerts go through the existing mailer (as `certificate_expiring` does), not `Noticed`: they are
  internal ops emails to one address.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `app/packs/core/investor_kycs/services/ckyc/cersai/`; no new cross-pack calls | `Ckyc::Client`, `Ckyc::ConnectionTest` | ③–⑧ |
| 2 | Thin controllers, skinny models | No controller change beyond the dashboard field; HTTP and crypto in services | `Admin::CkycConnectionsController` | ① |
| 3 | Single responsibility | One class per layer: Request, Envelope, XmlSignature, Transport, Response, Translator, Refusal; Gateway composes | `Ckyc::Record` | ④–⑧ |
| 4 | Reuse before you add | `CkycConnection`, `WriteOnlySecretField`, `CkycOpsMailer`, `CkycCertificateExpiryJob`, `CkycDistrict`, the v1 flows and message mapping, `store_kyc_data`. **Flag:** `CkycConnection` changes | Same | ① ② |
| 5 | Configuration as data | Not needed: one path for everyone; CERSAI addresses are code, not data ([D6](#d6-cersai-addresses-and-certificate-fixed-in-code-per-environment)) | — | — |
| 6 | Explicit state machines | Connection status unchanged, new reset triggers drawn in [Lifecycles](#lifecycles); audited | `reset_status_when_login_changes` | ① |
| 7 | Append-only audit records | Call log entries per step (existing); connection audit (existing) | `kyc_data` call log | ③ |
| 8 | Background work | Lookups stay synchronous, as today (user waits for the OTP); ops email `deliver_later`; nightly job extended | `CkycCertificateExpiryJob` | ② ① |
| 9 | Notifications | Existing ops mailer; no investor notifications | `CkycOpsMailer` | ② |
| 10 | UI | One Administrate field; no new screens or CSS | `CkycConnectionDashboard` | ① |
| 11 | Queries and data | Single-row lock; no list queries added | — | ① |
| 12 | AI | Not needed: no AI involved | — | — |
| 13 | Rollout | Phased build (signer first); every fund goes direct with the release; each existing connection needs its key added (post-deploy) | `CkycConnection` per entity | all |
| 14 | YAGNI / DRY | No route field or switch, no Digio deletion, no country gem, no retries, no daily reset | — | ③ ⑧ ① |

#### Performance

- Volume: tens of lookups per fund per day; each call is one HTTPS round trip (CERSAI ~1–3 s).
- Crypto per call: one RSA-OAEP wrap and one RSA sign (2048-bit, < 5 ms); one verify and one unwrap
  on the answer.
- Synchronous in the request, as today.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Admin › CKYC connection show / edit | 1 connection | ≤ 8 | `includes(:entity)` (existing) | — |
| Admin › Test connection | 1 | ≤ 8 | Connection loaded once; counter lock 2 | — |
| CKYC search step | 1–3 records | Baseline on main + 3 | Connection memoised per `KycVerify` | Per-record nothing: records come from the answer |
| CKYC OTP / validate / resend / business download | 1 | Baseline on main + 3 | Same | — |
| `CkycCertificateExpiryJob` | ≤ 50 connections | ≤ 6 + 1 per alert sent | `includes(:entity)` once | Entity names from the preload |

- Budgets are asserted by "runs at most N database queries" steps in the phase features
  (business-rules E41–E42).

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Existing `CkycConnectionPolicy` (super user only) guards every dashboard action and `test_connection`; no new action | ① | X36 |
| 2 | Tenant isolation | Lookups load the connection through `kyc_data.entity_id`, never a param; counters and alerts per connection | ③ ① | X37 |
| 3 | Mass assignment | Dashboard `permitted_attributes` add `signing_private_key` only; never `status`, counter, `setup_alerted_on`, `entity_id` on update | ① | X38 |
| 4 | No code from data | Operations are a fixed symbol list in `Request`; refusal kinds by regex on text; no `send` / `constantize` | ④ ⑧ | Code review (no data-driven dispatch) |
| 5 | Injection | XML built with Nokogiri builder (escaped); counter UPDATE via Arel / bound values | ④ ① | E32 |
| 6 | Background jobs | Mailer `deliver_later` takes the connection id and reloads it; nightly job unchanged in shape | ② ① | H22 |
| 7 | Files and documents | The certificate upload is parsed by OpenSSL and rejected unless valid X.509 (existing `certificates_readable`); key paste parsed by OpenSSL; nothing written to disk | ① | X4, X5 |
| 8 | AI / LLM | N/A — no AI involved | — | — |
| 9 | Webhooks, tokens, links | N/A — no webhooks; CERSAI answers are authenticated by their XML signature ([D8](#d8-records-need-cersais-verified-signature-unsigned-errors-only-pick-the-message)) | ⑦ | X27, X29 |
| 10 | Rate limiting and cost | Existing OTP limits (3 per 30 min, 90 s) apply before any call; no retries | ② ⑤ | E20, E21 |
| 11 | Audit and logging | Connection changes audited without secrets; `filter_parameters` gains `signing_private_key`; the call log never holds XML, keys or signatures | ① ③ | H16, X39 |
| 12 | Verification | Brakeman + bundler-audit clean; new `features/security/ckyc_connection_access.feature` (other role refused, super user allowed, direct request refused) | — | X36–X40 |
| 13 | Stored paths and merge fields | N/A — no stored paths or merge fields | — | — |
| 14 | File names from data | N/A — CERSAI certificates are fixed repo files, not data-named | — | — |
| 15 | Hosts and URLs | CERSAI URL only from `Ckyc::Cersai::Registry` per environment; never from the connection or params (no SSRF) | ④ ⑤ | H7, E3 |
| 16 | Enforce at the endpoint, not the button | Key replacement only via the policy-guarded update; model validations decide | ① | X38 |
| 17 | Impersonation | Super-user checks run on the real user; support signed in as a client is not a super user, so it can't open connections | ① | X40 |
| 18 | Second person on money | N/A — no money figures or payout details | — | — |
| 19 | Verification flags | `status`, `last_tested_at` written only by `Ckyc::ConnectionTest`, never permitted from params | ① | X38 |
| 20 | Security events | `ckyc_connection.changed` (existing kind) with `change: "signing_key"`; alert as for that kind today | ① | H4 |
| 21 | PII and secrets | `signing_private_key` encrypted, masked, filtered, scrubbed by `DevPiiScrubber` (`:empty`); session keys and signatures never logged | ① ③ | X39, E7 |
| 22 | Emails that carry access | The ops emails carry no links to data and no PAN; fund name, step and CERSAI text only | ② | H13 |
| 23 | Front end | Administrate escapes all values; no `innerHTML` | ① | E8 |
| 24 | Inbound and switch-on | N/A for inbound. Switch-on: no flag; each fund works once ops add its key and test (post-deploy `connect-fund`) | — | Post-deploy `connect-fund` |

### Worked examples

Every H/E/X row lives in [business-rules.md](business-rules.md): shared setup, happy path, edge and
error cases, each with its spec scenario and feature. The ranges are:
- § 1 connection: H1–H5, E1–E9, X1–X13
- § 2 lookup: H6–H17, E10–E29, X14–X26
- § 3 sealing and opening: H18–H21, E30–E33, X27–X30
- § 4 certificates: H22–H24, E34–E37, X31
- § 5 tunnel: E38–E40, X32–X35
- § 6 access, isolation and budgets: E41–E42, X36–X40

The cards above cite these IDs; the QA checklist and tasks reuse them.

### Testing

- Cucumber only. A new `features/support/cersai_ckyc_fake.rb` (WebMock) plays CERSAI. It holds a
  test CERSAI key pair and verifies our signature with it, decrypts our PID, then signs and encrypts
  answers to the fund's test key.
- New step file `features/step_definitions/kyc/ckyc_direct_steps.rb`.
- The existing CKYC 1.0 features (`ckyc_1_0_lookup`, `ckyc_1_0_robustness`, the CKYC rows of
  `ckyc_kra_errors`) fake Digio's HTTP calls today, so they move onto `CersaiCkycFake` in phase 3.
  Their 4 Digio-wire scenarios are replaced
  ([business-rules › Existing CKYC 1.0 scenarios](business-rules.md#existing-ckyc-10-scenarios)).
- Traceability: every scenario carries `# <ID> — <path>`; code comments name the IDs they implement.

### Risks and open questions

- **CERSAI refuses a self-generated certificate** (proposal prerequisite 3) → the first testbed
  call answers it. If refused, the fund buys a Class II/III certificate and the design is unchanged.
- **Signature byte mismatch** → golden vector from `xmlsec1` (D4), verify-own-signature in tests,
  and the testbed.
- **AES mode wrong** ([D10](#d10-the-envelopes-aes-mode-lives-in-one-constant-settled-on-the-testbed))
  → settled by the first testbed search. The mode is one constant.
- **CERSAI's exact tag names differ from the PDF samples** → the translator's mapping table is one
  file; the testbed answer (test data only) becomes the fake's fixture.
- **No fallback path** → if CERSAI direct fails for a fund, CKYC is unavailable for it, as it is
  today with Digio. Users continue with KRA data or by hand. The setup alert tells ops at once.
- **Existing CKYC 1.0 tests break on the switch** → moving them onto `CersaiCkycFake` is a task in
  phase 3, budgeted in the proposal (prerequisite 13).
- **Clock drift > 5 minutes** → a post-deploy check of chrony on the app servers; a "time" setup
  refusal alerts ops.
- **The key travels through ops' browser once** when pasted → HTTPS admin, super user, the paste
  isn't logged; the temporary PEM on the CKYC host is shredded (runbook).

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Does CERSAI accept a self-generated certificate? | Answered by the first testbed call | Deferred to testbed |
| 2 | AES mode for PID | ECB/PKCS#7 first (D10) | Deferred to testbed |
| 3 | Does CERSAI sign its error answers? | Either way works (D8) | Deferred to testbed |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| proxy-install | production_in | On the CKYC host: `sudo apt install tinyproxy`; set `Listen <private-ip>`, `Port 8888`, `Allow <app-subnet>`, `ConnectPort 443`, `FilterDefaultDeny Yes`, `Filter /etc/tinyproxy/filter` with `^testbed\.ckycindia\.in$` and `^www\.ckycindia\.in$`; `sudo systemctl restart tinyproxy` | Calls must leave from the registered fixed IP (D5) | `systemctl is-active tinyproxy` = active |
| proxy-sg | production_in | Security group of the CKYC host: inbound TCP 8888 from the app servers' security group only | Nobody else can use the tunnel | Rule present; no 0.0.0.0/0 |
| proxy-check | production_in | From an app server: `curl -sI -x http://<private-ip>:8888 https://testbed.ckycindia.in` gets an HTTP answer; `curl -sI -x … https://example.com` is refused (403) | Allow-list works | Both results as stated |
| egress-env | production_in | Add `CKYC_EGRESS_PROXY=http://<private-ip>:8888` to the region's env file; restart Puma and Sidekiq | Transport uses the tunnel | `bin/rails runner 'puts ENV["CKYC_EGRESS_PROXY"].present?'` → true |
| clock-tls | production_in | On each app server: `chronyc tracking` (offset < 1 s); `openssl s_client -connect testbed.ckycindia.in:443 -proxy <private-ip>:8888 -tls1_3 </dev/null` succeeds | CERSAI's 5-minute rule; TLS 1.3 only | Both OK |
| connect-fund | production_in | For each fund with a CKYC connection, done by ops: on the CKYC host `keytool -importkeystore -srckeystore private_key.jks -destkeystore k.p12 -deststoretype PKCS12` then `openssl pkcs12 -in k.p12 -nocerts -nodes -out k.pem`; paste `k.pem` into Admin › CKYC connection (UAT); `shred -u k.p12 k.pem`; Test connection; after live approval switch to Live and test; run one real lookup | Connections saved before this release have no key and aren't usable until then | Connection Connected on Live; one lookup downloaded |
| staging-same | staging_in | Repeat proxy-install … connect-fund on the staging CKYC host, if staging has a testbed-approved IP; otherwise record "staging CKYC not available" | Staging tests the CERSAI path | Done or recorded |
| us-none | production_us | None — CKYC is India only | — | Answered "none" |
| cersai-cert | all | None now — the nightly job alerts 30 days before CERSAI's certificate (24 Sep 2027) expires | — | — |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D4 (signer), D8 (trust), D7 (numbers), then card ⑦'s decision flow. |
| Can we ship phase 1 alone? | Yes. The signer and envelope ship unused; nothing calls them until phase 3 wires `KycVerify` to the gateway. |
| What proves the screens are unchanged? | The existing CKYC 1.0 lookup and robustness scenarios, run against the CERSAI fake from phase 3 on. |
| Why no feature flag? | Digio doesn't work, so there is nothing to fall back to. A fund's lookups work once its key is added and tested. |
