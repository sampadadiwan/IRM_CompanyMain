# CKYC & KRA — how it works in CapHive (plain-English guide)

> Branch: `ckyc-kra-review` · Written 2026-11-27 · Scope: read-through + review notes, no code changed yet.

> **Out of date on CKYC (21 December 2026).** This guide was written before CKYC 1.0 was restored. Where it says CKYC
> goes through Digio, either its cloud or a service CapHive hosts per fund, that is no longer so: CKYC 1.0 calls
> CERSAI directly, signed with the fund's key, from the fund's own CKYC host through tinyproxy, and KRA calls CVL
> the same way. Current setup: [CKYC 1.0](../../operations/ckyc_1_3_setup.md),
> [CKYC infrastructure](../../operations/ckyc_direct_infra_setup.md), [KRA](../../operations/kra_direct_setup.md).

---

## 1. What are CKYC and KRA? (30-second version)

In India, an investor's KYC (name, address, PAN, photo…) has often **already been done
somewhere else**. Two government-backed registries keep a copy:

| | **KRA** (KYC Registration Agency) | **CKYC** (Central KYC Registry) |
|---|---|---|
| Who uses it | SEBI world (mutual funds, brokers, AIFs) | All financial sectors (banks, insurance, SEBI) |
| What we send | **PAN + Date of Birth** | **PAN**, then an **OTP** to the investor's mobile |
| Investor involvement | None — one call, instant answer | Investor must read out / type the OTP |
| What we get back | Name, addresses, email, phone, KYC status ("Validated" / code `007`) | Name, addresses, email, phone, CKYC number, **images** (PAN card, photo…) |

**Why we use them:** instead of the investor typing everything, we *pull* their details and
**pre-fill** the KYC form. Less typing, fewer typos, and the data comes from an official source.

KRA lookups go straight to **CVL KRA** with the fund's own login ([kra.md](kra.md)); Digio is not involved. The Digio
KRA calls described in the dated sections below were removed in Dec 2026. Every lookup is **paid**.

```mermaid
flowchart LR
    U[User / Investor] -->|PAN, DOB, mobile| APP[CapHive]
    APP -->|HTTPS + Basic auth| DIGIO[Digio API]
    DIGIO --> KRA[(KRA registry)]
    DIGIO --> CKYC[(CKYC registry)]
    CKYC -. OTP SMS .-> PHONE[Investor's mobile]
```

---

## 2. Switching it on

Per entity (fund manager), in **Entity → Permissions**:

- `enable_kra` and/or `enable_ckyc` — flags in `app/packs/core/entities/models/concerns/entity_enabled.rb:28`
- An **FI code** (`entity_setting.fi_code`) is **required for CKYC only** (validation at line 46). It's the fund's ID
  with the registry, sent on every CKYC call (search, OTP, download). KRA never sends it, so KRA can be on without one.
- KRA lookups also need the fund's **KRA connection** to be tested (Admin › KRA connections). Without one, KRA can
  still be switched on, but a lookup says KRA isn't set up for the fund and makes no call.
- `Entity#ckyc_or_kra_enabled?` (`entity.rb:220`) is the "is either on?" shortcut used everywhere.

If both are off, the KYC form behaves exactly as it did before — no extra steps.

---

## 3. The pieces (who does what)

```mermaid
flowchart TB
    subgraph Screens
      F1[Initial form<br/>PAN · DOB · Mobile]
      F2[KRA result screen<br/>fetch_kra_data.html.erb]
      F3[Enter OTP screen<br/>enter_ckyc_otp.html.erb]
      F4[Compare CKYC vs KRA<br/>compare_ckyc_kra.html.erb]
      F5[Normal KYC edit form]
    end

    subgraph Controllers
      C1[InvestorKycsController<br/>compare_kyc_datas · download_kra_data<br/>fetch_ckyc_data · assign_kyc_data]
      C2[KycDatasController<br/>send_ckyc_otp · download_ckyc_with_otp<br/>refresh · compare_ckyc_kra · CRUD]
    end

    subgraph Logic
      S[CkycKraService<br/>the 'what to do next' brain]
      V[KycVerify<br/>thin HTTP client for Digio]
    end

    M[(KycData table<br/>one row per source per KYC)]

    F1 --> C1
    C1 --> S
    C2 --> S
    S --> V
    V --> DIGIO[Digio]
    S --> M
    V -. logs request/response .-> M
```

| File | Job, in one line |
|---|---|
| `app/packs/core/investor_kycs/services/kyc_verify.rb` | Makes the raw HTTP calls to Digio. Also does PAN-card OCR and bank verification (not CKYC/KRA). |
| `app/packs/core/investor_kycs/services/ckyc_kra_service.rb` | Finds/creates the `KycData` row, calls `KycVerify`, decides success/failure, sets `status`. |
| `app/packs/core/investor_kycs/models/kyc_data.rb` | Stores the answer and knows how to **read** it (name, addresses, "does it match the KYC?"). |
| `app/packs/core/investor_kycs/controllers/investor_kycs_controller.rb` | The *guided* flow during KYC creation (lines ~326–500). |
| `app/packs/core/investor_kycs/controllers/kyc_datas_controller.rb` | The OTP steps, refresh, the compare screen, plus plain CRUD on `KycData`. |
| `app/packs/core/investor_kycs/policies/kyc_data_policy.rb` | Who may see / fetch / delete. Always defers to the parent KYC's policy. |
| `app/packs/core/investor_kycs/services/CKYC_KRA_Workflow_Design.md` | The original design doc (longer, more formal). |
| `features/kyc/ckyc_kra.feature` | Happy paths + validations (Digio is stubbed). |
| `features/security/kyc_data_access.feature` | Cross-firm / permission checks (C7-*). |

---

## 4. The `KycData` table — what one row means

One row = **"what one registry said about one KYC"**. A KYC can have a KRA row and a CKYC row.

```mermaid
erDiagram
    INVESTOR_KYC ||--o{ KYC_DATA : "has_many (dependent: destroy)"
    ENTITY ||--o{ KYC_DATA : owns
    KYC_DATA {
      string source "kra | ckyc"
      string PAN "10 chars, validated format"
      datetime birth_date "required for KRA"
      string phone "10 digits, required for CKYC"
      string external_identifier "CKYC number (filled after search)"
      string status "OTP Sent / Success / Failed / Not Found ..."
      json response "the FINAL good answer - what screens read"
      json request_data "log: every request, keyed by timestamp"
      json response_data "log: every response, keyed by timestamp"
      int otp_resend_count "(not used yet - see review)"
      datetime otp_sent_at "(not used yet - see review)"
    }
```

Rules on the row:
- `PAN` must be unique **per source per KYC** → at most one KRA row and one CKYC row per KYC.
- `response` vs `response_data`: `response` holds only the **final successful** payload;
  `response_data` is the full **history** of every call (good or bad).
- A row with `status = "Success"` **cannot be deleted** (`KycDataPolicy#destroy?`) — it's our audit
  proof of what the registry said.

The model's reader methods (`full_name`, `perm_address`, `corr_address`, `email`, `ckyc_number`,
`kra_status`…) all hide the fact that KRA and CKYC JSON look completely different:

```
KRA  → response["personal_information"]["name"]
CKYC → response["download_response"]["personal_details"]["full_name"]
```

---

## 5. The main journey — creating a KYC

### 5a. The big picture

```mermaid
flowchart TD
    A[Click 'New KYC'] --> B{CKYC or KRA<br/>enabled?}
    B -- no --> EDIT[Normal KYC edit form]
    B -- yes --> IF[Initial form:<br/>PAN always,<br/>DOB if KRA on,<br/>Mobile if CKYC on]
    IF -->|'Continue without CKYC/KRA'<br/>or no PAN| EDIT
    IF -->|Submit| SAVE[compare_kyc_datas:<br/>save the KYC first]
    SAVE --> K{KRA on?}
    K -- yes --> KRA[download_kra_data<br/>one call, instant]
    K -- no --> C{CKYC on?}
    KRA --> KR[KRA result screen]
    KR -->|CKYC off:<br/>'Select KRA Data'| ASSIGN
    KR -->|'Continue to CKYC'| CK
    KR -->|'Continue to Edit'| EDIT
    C -- yes --> CK[fetch_ckyc_data:<br/>search + send OTP]
    C -- no --> EDIT
    CK -->|OTP sent| OTP[Enter OTP screen]
    CK -->|failed| CMP
    OTP -->|submit OTP| DL[download_ckyc_with_otp]
    DL --> CMP[Compare CKYC vs KRA screen]
    CMP -->|'Select CKYC' or 'Select KRA'| ASSIGN[assign_kyc_data:<br/>copy name + addresses<br/>+ PAN image into the KYC]
    CMP -->|skip| EDIT
    ASSIGN --> EDIT
```

Key idea: **the KYC is saved first**, then we fetch. The fetched data only lands in the KYC
when someone clicks **Select** (`assign_kyc_data`). Nothing is copied automatically.

### 5b. KRA — one call

```mermaid
sequenceDiagram
    participant U as User
    participant C as InvestorKycsController
    participant S as CkycKraService
    participant V as KycVerify
    participant D as Digio/KRA

    U->>C: GET download_kra_data
    alt no DOB on the KYC
        C-->>U: KRA step with an empty DOB field to fill in
    else
        C->>S: fetch_kra_data(create: true)
        S-->>C: KycData row (found or new)
        C->>S: get_kra_data(row)
        alt same PAN + DOB, answer inside its reuse window
            S-->>C: stored answer, no call
        else
            S->>V: get_kra_pan_response
            V->>D: POST download_pan {pan_no, dob DD/MM/YYYY, fetch_type E}
            D-->>V: JSON (state/country as names)
            V-->>S: JSON (also logged in response_data)
            alt kyc_information.status_code 007 (Validated)
                S->>S: row.status = Success, row.response = JSON
            else
                S->>S: row.status = Failed, row.response = JSON
            end
        end
        C-->>U: KRA step (field review, or fix and try again)
    end
```

Only status code **007 (Validated)** can pre-fill a KYC. See §11 for the reuse windows and the screens.

### 5c. CKYC — three calls with the investor in the loop

```mermaid
sequenceDiagram
    participant U as User
    participant P as Investor's phone
    participant S as CkycKraService
    participant D as Digio/CKYC

    Note over U,D: Step 1 — Search
    U->>S: fetch_ckyc_data (PAN + mobile)
    S->>D: POST /ckyc/search {PAN, fi_code}
    D-->>S: ckyc_number
    S->>S: save as external_identifier

    Note over U,D: Step 2 — Send OTP
    S->>D: POST /ckyc/get_otp {ckyc_number, mobile}
    D-->>P: SMS with OTP
    D-->>S: request_id
    S-->>U: Enter OTP screen (request_id in the form)

    Note over U,D: Step 3 — Download
    U->>S: PUT download_ckyc_with_otp {otp, request_id}
    S->>D: POST /ckyc/download {otp, request_id, fi_code}
    D-->>S: full record + images
    S->>S: status = Success, response = JSON
    S-->>U: Compare screen
```

If we already have the CKYC number (e.g. on a retry), step 1 is skipped (`send_ckyc_otp`
checks `external_identifier`).

### 5d. What "Select" actually copies — `InvestorKyc#assign_kyc_data` (`investor_kyc.rb:461`)

Only these:
- `full_name`
- `address` ← permanent address
- `corr_address` ← correspondence address
- For CKYC: the **PAN image** is saved as an "Upload Pan Card" document. Other images are skipped.

Email, phone and DOB are **shown** on the compare screen but **not copied**.

---

## 6. Other ways in

| Path | What happens |
|---|---|
| **Investor fills their own KYC** (sent a blank KYC by email) | On first `edit`, if CKYC/KRA is on and no data exists yet, they see the initial form instead of the full one (`investor_kycs_controller.rb:240`). Same flow as above. |
| **KycData screens directly** (`/kyc_datas/new`, `edit`) | Create/edit a row with PAN/DOB/phone. KRA fetches straight away; CKYC goes to the OTP step. Used to re-try with a corrected DOB or phone. |
| **Refresh** button | KRA: fetch again. CKYC: restart the OTP flow. |
| **API** (bearer token) | `create`/`update` answer with JSON (`kra_fetched`, `kra_failed`, `otp_required` + `next` URL) instead of redirects. |

---

## 7. Who can do what (security)

```mermaid
flowchart LR
    R[Any KycData action] --> P[KycDataPolicy]
    P -->|show / compare| S1[InvestorKycPolicy#show?<br/>of the parent KYC]
    P -->|create / edit / refresh /<br/>send OTP / download| S2[InvestorKycPolicy#create?<br/>of the parent KYC]
    P -->|destroy| S3[create? AND status != Success]
```

Everything is checked against the **parent KYC**, so another firm (or an employee limited to a
different fund) can't read or trigger paid calls on someone else's KYC by guessing an id. These
were tightened in the Oct-2026 security review (C7-*). Dev DB scrubbing empties `response` /
`response_data` and fakes the PAN (`dev_pii_scrubber.rb:35`).

---

## 8. Review notes — things I noticed while reading

These are **observations to verify on the branch**, not confirmed bugs. Ordered roughly by how
much they matter.

### Likely broken
1. **"Resend OTP" button probably 404s.** The form in `enter_ckyc_otp.html.erb` submits with
   `method: :put`, but the route is `get 'send_ckyc_otp'` only (`config/routes/core.rb:242`).
   No feature covers resend.
2. **OTP resend limits aren't enforced on the server.** `KycData#can_resend_otp?` (max 3, 90 s
   apart) and the `otp_resend_count` / `otp_sent_at` columns exist, but **nothing writes or checks
   them**. Only the JS timer limits resends, so anyone can call the endpoint repeatedly (each call is
   paid, and each sends an SMS to the investor).
3. **Changing DOB or phone in the guided flow can make a "ghost" row.** `fetch_kra_data` looks up by
   PAN **+ DOB** (and `fetch_ckyc_data` by PAN **+ phone**), but uniqueness is PAN per source per KYC.
   If a KRA row exists with the old DOB, the lookup misses, `KycData.create` fails validation and
   returns an **unsaved** record. It's still `present?`, so we go on and make the **paid** API call,
   then `update` silently fails. Worth reproducing.
4. **Editing the PAN on a CKYC row keeps the old CKYC number.** `external_identifier` isn't cleared
   on update, so `send_ckyc_otp` skips the search and sends an OTP for the **old** person's CKYC number.

### Worth a look
5. **Non-production uses PRODUCTION Digio credentials for CKYC** (`KycVerify#digio_credentials`),
   but KRA uses the normal env credentials. So staging/dev CKYC calls are real, paid, and
   reach real registries. That may be on purpose (Digio's sandbox may not support CKYC), but it should
   be written down. KRA and CKYC behaving differently here is surprising.
6. ✅ *Fixed in §11.* **KRA DOB is sent as `%m/%d/%Y`** (US order). Check this against Digio's spec. If they expect
   `dd/mm/yyyy`, KRA would fail for any date where day ≤ 12 means something different.
7. **Success is decided by matching English text** (`"KYC details have been successfully verified"`)
   rather than the status code (`007`). If Digio changes the wording, every KRA fetch turns into "Failed".
   The service and `KycData#kra_success` also match slightly different strings.
8. **`request_id` travels in the URL** of the OTP form (`download_ckyc_with_otp_kyc_data_path(request_id: …)`).
   It isn't secret, but it would be cleaner stored on the row.
9. **The request/response log is only saved by a later `update`.** `store_kyc_data` changes the
   object in memory. If an exception happens before the next `update`, that call's log is lost.
10. **`debug_output $stdout` on `KycVerify`** looks like it would print PAN, OTP and auth headers.
    It probably does nothing, because the calls use `HTTParty.post` and not `self.class.post`. Either
    way it should go.
11. Small things: the error text "Failed to send OTP for CKYC number #{phone}" shows the phone, not
    the CKYC number. `KycData#address_match` compares both addresses while `corr_address_match` compares
    one, which looks redundant. Several `.blank?`/`present?` calls are on single records (fine, not relations).
12. **Only the PAN image is kept from CKYC.** Photo, signature and address-proof images are
    dropped. Could be a product decision, so confirm before changing.

### Test coverage gaps
- No scenario for **Resend OTP**, **wrong OTP**, **CKYC search not found**, or the **DOB/phone
  change** case in (3).
- Digio is stubbed with `allow_any_instance_of(KycVerify)` (`features/step_definitions/kyc/kyc_data.rb:12`),
  so the HTTP layer (`digio_credentials`, date format, headers) is never exercised.

---

## 9. Suggested order for the review/update work

1. Reproduce (1), (3) and (4) on dev; they're the most likely real bugs.
2. Server-side OTP throttling (2), using the columns that already exist.
3. Decide on (5) and (6) with whoever owns the Digio contract.
4. Use status codes instead of text for success (7), and tidy up (9–11).
5. Add the missing Cucumber scenarios alongside each fix.

---

## 10. Improvement plan — UX, edge cases, error cases

Tick the items you want; ✅ = done on this branch.

### 10.1 Main (happy) path — UX

| # | Today | Proposal |
|---|---|---|
| U1 ✅ | User can't see how many steps there are (initial form → KRA → OTP → compare → edit). | A **stepper** on each screen: `Details → KRA → CKYC (OTP) → Review → Complete KYC`, hiding steps the entity hasn't enabled. |
| U2 ✅ | OTP screen is a bare text box. | "OTP sent to ••••••1234", numeric input with `autocomplete="one-time-code"`, "Wrong number? Change mobile", attempts left. |
| U3 ✅ | **Wrong OTP** bounces to compare screen; retrying needs a new OTP (another paid call + SMS). | Stay on the OTP screen with "Incorrect OTP, try again", same `request_id`. |
| U4 ✅ | Compare = two raw tables + "Select CKYC/KRA" which **silently overwrites** name/addresses. | A **review screen**: one row per field, columns *Current / KRA / CKYC*, differences highlighted, pick per field, one "Use selected" button. |
| U5 ✅ | PAN "Match" badge is always green — `pan_match` compares the KYC's PAN with the PAN *we sent*. | Compare with `response_pan`; add a real **name match** (case/space-insensitive). |
| U6 ✅ | Errors are raw Digio text. | Plain-English message + next action; raw detail in a collapsible box for staff. |
| U7 ✅ (email/phone) | Only name + addresses copied; email/phone shown but dropped; CKYC keeps only the PAN image. | Offer email/phone in the review screen; confirm with product whether photo/address-proof images should be saved. |
| U8 ✅ | Non-individual KYC still says "Date of birth". | "Date of incorporation" for non-individuals. |

### 10.2 Edge cases

| # | Case | Today | Fix |
|---|---|---|---|
| E1 ✅ | Investor clicks "Continue without CKYC/KRA" | `edit` shows the initial form whenever no KycData exists → they may see it every time (verify). | Remember "skipped" on the KYC; don't show the initial form again. |
| E2 ✅ | Invalid/missing mobile on initial form | KYC saved, KRA runs, then "Continue to CKYC" is disabled with no way to fix the mobile. | Validate PAN/mobile/DOB on the initial form before saving; editable mobile next to "Continue to CKYC". |
| E3 ✅ | PAN in lowercase / with spaces | KYC accepts it; KycData requires uppercase → unsaved record, yet we still make the **paid call**. | Normalise PAN; never call Digio for an unsaved KycData. |
| E4 ✅ | DOB or mobile changed on retry | Lookup includes DOB/phone → misses → create fails uniqueness → paid call on unsaved record (verify). | Look up by PAN + source only, then update DOB/phone on that row. |
| E5 ✅ | PAN edited on a CKYC row | Old `external_identifier` kept → OTP for the **old** CKYC number. | Clear `external_identifier` + status when PAN changes. |
| E6 ✅ | Browser refresh/back on KRA result | `download_kra_data` is a GET → refresh repeats the paid call. | Fetch on POST, redirect to a GET result page (or reuse a recent success). |
| E7 ✅ | Resend OTP | Form PUTs, route is GET-only → likely broken; 3-resend/90 s limits exist but unused. | Fix the route; enforce `can_resend_otp?` server-side, update `otp_resend_count` / `otp_sent_at`. |
| E8 ✅ | CKYC search returns several matches | We take the last silently. | Show a choice or at least log it. |
| E9 ✅ | Later KYC saves rewrite KycData's DOB | `InvestorKycUpdate#update_kyc_data` overwrites what was actually queried (+ `.blank?` on a relation). | Leave fetched rows untouched; mark them "stale" when PAN/DOB changes. |

### 10.3 Error cases — what the user should see

| Failure | Message / action |
|---|---|
| Digio down / timeout / 5xx | "The KYC registry isn't responding right now." → **Try again** · **Continue without**. Add explicit HTTP timeouts (none set today). |
| KRA: PAN not found | "No KRA record for this PAN." → **Try CKYC** · **Continue manually**. |
| KRA: found but not "Validated" (On Hold / Rejected / Under process) | "KRA has a record but its status is *On Hold* — the investor needs to update their KYC with the KRA." Still show the data to staff. |
| KRA: DOB mismatch | "PAN found but the date of birth doesn't match." → inline DOB field + retry. |
| CKYC: not found | "No CKYC record for this PAN." → **Continue with KRA data** (if any) · **Continue manually**. |
| CKYC: mobile not registered | "This mobile isn't the one registered with CKYC — ask the investor which number they gave their bank/registry." → editable mobile. |
| OTP wrong / expired | Stay on OTP screen (U3); offer **Resend** when expired. |
| Resend limit reached | "Too many OTP attempts. Try again in X minutes or continue manually." |

### 10.4 Order of work

1. **Correctness:** E3, E4, E5, E7, U5 — plus nicer icons/tooltips/info messages on the screens touched.
2. **Errors:** §10.3 messages, HTTP timeouts, U3.
3. **UX:** E1, E2, E6, U2.
4. **Redesign:** U4, U1, U7.

Every item gets a Cucumber scenario (none exist today for resend, wrong OTP, CKYC not found, DOB/phone change).

### 10.5 Progress log

**Step 1 — correctness (done):** E3, E4, E5, E7, E9, U5, plus icons/tooltips/info messages on the
initial form, KRA result, OTP, compare and KycData screens.
Also found while testing: **"Select CKYC/KRA Data" on a *verified* KYC** wrote the data and then hit
"access denied" on the edit page. `InvestorKycPolicy#assign_kyc_data?` now requires `update?` (verified
KYCs are read-only); the screens show a 🔒 notice instead of the Select buttons.

**Step 2 — errors (done):**
- `KycVerify`: 10 s connect / 30 s read timeouts; timeouts, connection errors, 5xx and non-JSON bodies
  raise `KycVerify::RegistryUnavailable` → "The KRA/CKYC registry isn't responding right now…" and
  status **Unavailable**. Removed the dead `debug_output $stdout`.
- Plain-English messages for every failure in §10.3, with Digio's own text kept in brackets.
  Unexpected exceptions no longer show their text to the user (logged with backtrace instead).
- KRA success = status code `007` **or** the "successfully verified" text (one shared check,
  `KycData.kra_verified?`); a KRA record in another state (On Hold, …) is explained with its status.
- Wrong / blank OTP keeps the user on the OTP screen with the same `request_id` (U3).
- Several CKYC search results are logged (E8, logging only).

**To verify against real Digio responses** (their docs are JS-rendered and dev's response history is
scrubbed): the error *wording* the matchers look for (`mobile|auth factor`, `expir`, `otp|invalid`,
`dob|date of birth`), that `007` is the only "validated" KRA code we care about, and the KRA DOB format
(`%m/%d/%Y` today — item 6 in §8).

**Step 3 — flow (done):**
- E1: "Continue without CKYC/KRA" is remembered for the KYC in the browser session, so an investor goes
  straight to the full form on later edits instead of the lookup form every time. (Session, not a DB
  column: on another device they see the lookup form once more and can skip again.)
- E2: the initial form checks PAN format, a 10-digit mobile (when CKYC is on and one is given) and a
  non-future DOB **before saving**, with errors next to each field. Blank DOB / mobile still allowed.
- E6: refreshing the KRA step reuses a verified answer from the last hour instead of calling KRA again;
  refreshing / going back to the OTP step re-shows the pending OTP (up to 10 min, request_id read from
  `response_data`) instead of sending a new one. Only the **Resend OTP** button asks for a new OTP.
- U2: masked mobile, attempts left, numeric one-time-code input, "Change it" / "Skip for now" (step 1).

**Tests:** `features/kyc/ckyc_kra_errors.feature` (22 scenarios) covers §10.2/§10.3: registry down
(timeout, 5xx, non-JSON), KRA on hold / DOB mismatch / not found / code 007, CKYC mobile mismatch, wrong
and expired OTP, OTP limits and reset, DOB/PAN changes, lower-case PAN, invalid rows never sent, wrong OTP
staying on screen, verified-KYC lock, mobile validation, KRA/OTP refresh, investor skip. Digio is faked
at the HTTP layer (`KycVerify#api_*`) so `KycVerify`'s parsing and timeouts run for real.

**Remaining (step 4):** U4 per-field review screen, U1 stepper, U7 email/phone + other CKYC images,
U8 "Date of incorporation" for non-individuals, item 6 (KRA DOB format) and the Digio wording checks.

**Step 4 — UX (partly done):**
- U4: **Choose each field** table on the compare screen — Current KYC / KRA / CKYC per field (name, both
  addresses), differences highlighted, defaults keep the current value or take CKYC for empty fields,
  optional PAN image; **Use selected** copies only the picks. Select KRA/CKYC Data still copy a whole source.
- U1: step indicator (Details → KRA → CKYC (OTP) → Review → Complete KYC) on all lookup screens, which now sit
  in NewCard/FormCard columns.
- U8: "Date of incorporation" for non-individual KYCs on the lookup and KRA data forms.
- U7: the KYC has no email/phone column, so the registries' email/phone are saved in custom fields named by
  source (`kra_email`, `kra_phone`, `ckyc_email`, `ckyc_phone`; labels "KRA Email" …), created on the KYC's form
  type on first use. Use selected saves every shown source's; Select KRA/CKYC Data only that source's.
  Other CKYC images still need a product decision; E8 (choose between several CKYC search results) not started.
- Tests: `features/kyc/ckyc_kra_review.feature` (7 scenarios).

**Follow-ups (branch `ckyc-kra-followups`):**
- E8: when CKYC's search returns several records, status becomes **Multiple Found** and the user picks one on
  **Choose the investor's CKYC record** (kyc_datas#choose_ckyc_record / #select_ckyc_record); only numbers from
  that search are accepted, and no OTP is sent until then.
- The OTP request id no longer travels in the OTP form's address: download_ckyc_with_otp reads it from the
  record's call log (`pending_otp_request_id`), which the service guarantees after sending an OTP.
- An unexpected error after a registry call keeps the call log (request/response plus the error) via
  `KycData#persist_call_log!`.
- The investor "can't replace filled-in name/addresses" rule is enforced in investor_kycs#assign_kyc_data
  (`InvestorKyc#registry_fill_locked_for?`), not just by the greyed-out buttons.
- KycData page: **Edit** shows only with edit rights (Delete was already hidden for successful fetches).
- Tests: `features/kyc/ckyc_kra_followups.feature` (4 scenarios).



---

## 11. KRA phase 1 (branch `kra-lookup-phase-1`, Nov 2026)

Checked against Digio's published KRA spec (`documentation.digio.in/swagger/post_downloadPanDetails.json`).
Planning: `openspec/changes/kra-lookup-phase-1/`.
Screen-by-screen walkthrough (flow, Back, repeats): [kra_lookup_screens.md](kra_lookup_screens.md).
Setting KRA up for a client, testing it and reading its failures: [kra.md](kra.md).

**What KRA receives and returns**
- Date of birth (or date of incorporation for a company) is sent **day-first, DD/MM/YYYY**. Before this, it went
  month-first, so most investors got "date of birth doesn't match".
- Data only (`fetch_type: "E"`), and state/country come back as names (`deserialize_codes=true`).
- Addresses include line 3 and the pincode (Digio names it `pin_code`; older stored answers are read the same way).
- Endpoint: `download_pan`, Digio's documented one. `get_pan_details`, used until now, answers "API discontinued".
- Which Digio account: staging carries the live account's keys, so its KRA lookups go to live Digio (paid, real
  records; use a consenting team member's PAN). Production uses its own live account. Locally, without the live keys,
  KRA uses Digio's sandbox, which has no real records. (CKYC 2.0 calls each fund manager's own connection.)
- Only **Validated (007)** pre-fills. Other statuses (On Hold, Rejected…) are explained with their code.
- Failures say what to fix: date of birth mismatch, invalid PAN, record not shareable, request rejected, KRA down.

**Paid calls are not repeated**

| Last answer for the same PAN + DOB | Asked again? |
|---|---|
| Found (Validated), under 10 minutes old | No — the stored answer is shown |
| Failed, under 6 hours old | No — "Change the PAN or date of birth to try again" |
| KRA was down | Yes, straight away |
| Past its window, or PAN/DOB changed | Yes |

- **Support override:** a support user opening the KRA step or the KRA data page with `?debug=true` sees
  **Force re-fetch**, which always asks KRA and is logged in the record's call history. Nobody else sees it, and a
  forced request from anyone else follows the normal rule.

**Screens**
- Lookup form: date of birth is **required** when KRA is on (skipping the lookup still works without it).
- KRA off CKYC: the KRA step *is* the review — choose per field between the KYC's value and KRA's; nothing mentions CKYC.
- A failed lookup shows PAN and date of birth on the same screen; **Try again** waits until one of them changes.
- **Back** goes to the lookup form for the same KYC. Browser Back + Next continues the KYC this session started
  (the form says so, with **Start a separate KYC instead**), so no duplicate KYC is created.
- Buttons disable themselves while a request runs, so a double-click sends one request.
- KRA data page: one row of actions with **Review & use**; the KRA data form's button says **Fetch KRA data**.

**Who may apply KRA data to a filled-in KYC**
- Fund users with KYC edit rights may, choosing field by field (default keeps the KYC's current value).
- Investors may not once their name and addresses are filled — the review is shown read-only and a direct
  request is refused.
- Nobody may change a verified KYC this way (unchanged).

Tests: `features/kyc/kra_lookup_*.feature`, `features/kyc/kra_lookup_screens.feature`.

---

## 12. CKYC — phase 2 plan, and running it for several clients

**Why CKYC needs a phase of its own.** The CKYC registry (CERSAI) moved to **CKYC 2.0** (go-live planned
late Aug–Sep 2026; the old API kept search and download for only 30 days after). Our CKYC code targets an
older hosted Digio API that Digio no longer documents. Digio's CKYC 2.0 guide:
`docs.google.com/document/d/1ohEX7TYS2uKGpEHButUYW6MR4sDG3ojtU4FpGdxJwD4`.

**Phase 2 scope (agreed)**
- Individuals, OTP only; FaceAuth, physical consent and company KYCs later.
- Flow: search by PAN → `download/initiate` (OTP goes to the mobile **and** email CKYC has on file — we no longer
  ask for a mobile) → `download` with the OTP. If the investor already consented to this client
  (`consent_check: true`), no OTP is needed.
- One client for now.

**How Digio runs CKYC 2.0.** CERSAI requires each reporting entity (our client, the fund manager) to keep its
CKYC credentials and keys on its own premises. Digio ships CKYC as a **Docker service the client runs**
(`digiotech/digio-ckyc` + dashboard, PostgreSQL, port 1423); Digio installs it on the client's server. Our app
calls that service's URL with credentials the service issues. Digio's `dev.digio.in:444` instance is for testing.

**Per client (mostly on the client's side)**
1. CERSAI registration as a reporting entity, test-environment activities completed (CERSAI then issues the
   production FI code and credentials).
2. Three key pairs (mTLS, signing, encryption); certificates uploaded to the CERSAI portal, private keys on the server.
3. A Linux server (2 CPU / 4 GB is enough for search and download) with a dedicated public IP whitelisted by
   CERSAI, PostgreSQL, outbound access to CERSAI and `api.digio.in`. A second server/IP only for SFTP bulk uploads.
4. Digio installs the Docker service; the institution is set up in its dashboard and API credentials created there.
5. A funded CERSAI wallet (downloads are charged), plus Digio's billing.
6. The client's firewall lets our servers' IP reach the service.

**On our side, per client (configuration only once phase 2 is built)**
- Entity settings: `fi_code`, `ckyc_base_url`, `ckyc_client_id`, `ckyc_client_secret` (encrypted, like
  `digio_client_secret`); switch on `enable_ckyc`; add the service's health URL (`/digio-ckyc/actuator/health`)
  to monitoring.
- Settings are per client so one client can never make CKYC calls under another client's registration.

**KRA for several clients.** Each fund's KRA lookups use its own CVL login, from its KRA connection. See [kra.md](kra.md).
