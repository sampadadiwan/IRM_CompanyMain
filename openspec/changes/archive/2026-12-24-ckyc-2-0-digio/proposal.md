# CKYC 2.0 (via Digio) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Status: built.** This is the original proposal: the *why* and the scope still hold. Some details changed while
> building; where they differ, [design.md](design.md) and the code win. The main differences:
> - The search shows the name and KYC date only; the CKYC number appears after the download (A19).
> - The service attaches CERSAI's undertaking itself; CapHive sends the documents and, if uploaded, the signed
>   declaration (A36). The size limit CapHive checks is 440 KB, keeping room for the undertaking (A37).
> - An update sends the full record from the most recently changed KYC, not only the changed fields (A45). One
>   decision covers all the possible duplicates: "This one" on a record, or "None of these" (Digio's API).
> - Not built (later): a "Registry out of date" badge, live panel updates without reload, CERSAI wallet and IP
>   messages, a "Fund default" KYC mode, and the CapHive IP on the connection screen.
> - Each fund tests against CERSAI's UAT on CapHive's staging site; production uses only Live (A53, A54).
> - Open items before go-live: see the [feature README](README.md#open-items-before-go-live).

---

## Why

- **The registry changed and our lookup stopped working.** CERSAI moved the Central KYC registry to
  CKYC 2.0 (go-live around September 2026). Version 1.0 kept only Search and Download, and only for
  30 days after go-live. CapHive's "Fetch CKYC data" is built on 1.0, so it no longer works (and
  nobody uses it today).
- **2.0 adds registration over an API.** Before, a fund could only upload a KYC to the registry by
  file (SFTP) or on CERSAI's portal, with a second person approving each upload. 2.0 accepts new
  records and changes straight away over an API. That means CapHive can register a fund's investor
  in the registry from the KYC page, which it never could before.
- **Funds have to do this anyway.** A fund manager is a *reporting entity*. It must download an
  existing CKYC record when it can, and register investors who don't have one. Today that happens
  outside CapHive, as a second, manual workflow.
- **The plumbing is heavy, so CapHive carries it.** 2.0 needs per-fund security keys, mutual TLS,
  encrypted and signed messages, a whitelisted server and a prepaid CERSAI wallet. Digio supplies a
  ready-made service for this. **CapHive hosts that service for each fund**, so a fund never runs a
  server.

```mermaid
flowchart LR
    A["Investor KYC<br/>in CapHive"] -.->|"1.0 lookup<br/>(broken)"| R[("CKYC registry")]
    A -->|"registration done<br/>outside CapHive by hand"| X["Fund's ops team<br/>CERSAI portal / SFTP"] --> R
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class X manual
```

## What Changes

- **Look up an investor in the registry again:** search by PAN, then fetch the full record with the
  investor's consent, and pre-fill the KYC from it. This reuses today's Compare and "Select CKYC
  data" screens.
- **No more typing the investor's phone number.** The registry sends the OTP to the mobile *and*
  email it already holds, and CapHive shows them masked ("95••••75").
- **Consent is remembered.** Once an investor has consented to *this fund*, later lookups fetch the
  record straight away, with no OTP.
- **Alternatives when OTP isn't possible:**
  - **Face check:** the investor takes a live photo. This works only when the investor is filling
    in their own KYC.
  - **Signed consent form:** CapHive generates the form and the investor e-signs it.
- **Register an investor in the registry** from a verified KYC: **Register with CKYC**. The investor
  receives a 14-digit CKYC number, and CapHive saves it on the KYC.
- **Update the registry** when a registered investor's KYC changes: **Update CKYC record**. CapHive
  sends the person's current record (built: the full record, A45).
- **Resolve "possible duplicates".** When the registry thinks the investor may already exist, the
  fund compares the records side by side and picks one or none (built: one decision for the whole set).
- **One registry identity per PAN in a fund.** Several KYCs with the same PAN (say an investor's own KYC
  and a joint KYC where they are first holder) share one CKYC number, one consent and one
  registration.
- **A CKYC connection per fund,** set up once by CapHive operations together with the fund's
  compliance officer. CKYC stays off for a fund until its connection passes a test.
- **BREAKING (internal only):** the old 1.0 lookup is removed. It doesn't work any more and has no
  users, so nothing visible to users is lost.

### Key concepts

```mermaid
flowchart LR
    F["Fund manager<br/>(reporting entity)"] -->|"owns one"| C["CKYC connection<br/>(hosted by CapHive)"]
    C -->|"talks to"| R[("CKYC registry<br/>CERSAI")]
    F -->|"has many"| K["Investor KYC"]
    K -->|"first holder's PAN"| I["CKYC identity<br/>(one per fund + PAN)"]
    I -->|"Look up"| S["Search → Consent → Download"]
    I -->|"Register / Update"| U["Registration request"]
    U -->|"may stop at"| P["Possible duplicate<br/>(fund decides)"]
    U -->|"ends with"| N["CKYC number"]
    S -->|"finds"| N
```

| Concept | What it means for you | Example |
|---|---|---|
| CKYC registry | India's central KYC database, run by CERSAI | — |
| Reporting entity (RE) | The fund manager, registered with CERSAI and responsible for its investors' KYC | "Acme Capital AIF Managers", FI code `IN13819` |
| CKYC number | 14-digit identity number of an investor's registry record | `61695549804457` |
| CKYC identity | One registry person per fund and PAN, shared by every KYC with that PAN | Your own KYC + your joint KYC (you first holder) → one identity |
| CKYC connection | The fund's own link to the registry. CapHive hosts it; it holds the fund's keys and credentials | "Connected · UAT" / "Connected · Live" |
| Search key | Proof that the fund searched before registering. Valid for 15 days | `IOV26110326200970997` |
| Consent | The investor's permission to download their record: OTP, face check or signed form | OTP to `95••••75` |
| Lifetime consent | Consent is given once per investor per fund | Second lookup: no OTP |
| Registration | Creating a new registry record for an investor who has none | Status "Awaiting registry" → "Registered" |
| Update | Sending changes to an existing registry record | New address → "Update CKYC record" |
| Possible duplicate | The registry thinks this investor may already be on file. The fund confirms or rejects | 2 possible matches, 12 days left to decide |
| Undertaking | The fund's standard statement that it obtained consent. Attached to every registration by the hosted service (A36) | CERSAI template 1–4 |

**Lifetime consent**
- What: the first successful download records the investor's consent against this fund.
- Why: the registry no longer asks for an OTP every time the record is fetched.
- Not covered: consent given to *another* fund doesn't count. Each fund asks once.
- Example: Priya consents by OTP in March. When Acme re-fetches her record in July, there's no OTP.

**CKYC identity**
- What: the registry knows people and legal entities, not KYCs. CapHive keeps one identity per fund and
  PAN, and every KYC with that PAN points to it.
- Why: one consent and one registration per person; two KYCs can't register the same person twice.
- Not covered: joint holders other than the first. CapHive keeps only the first holder's PAN on a
  KYC, so the second holder's identity comes in a later phase.
- Example: Sourav has 3 KYCs at Acme. His own and his joint KYC with his wife (Sourav first
  holder) share identity A. His SPV's KYC has the SPV's PAN, which is its own identity C (a legal
  entity). His wife's identity B is not handled yet.

```mermaid
flowchart LR
    K1["KYC 1 · Sourav"] --> A["Identity A<br/>PAN MICPK8406Q"]
    K2["KYC 2 · Sourav + wife (joint)"] --> A
    K2 -. "later phase" .-> B["Identity B<br/>wife's PAN"]
    K3["KYC 3 · Sourav SPV Pvt Ltd"] --> C["Identity C<br/>SPV PAN (legal entity)"]
```

**Possible duplicate**
- What: the registry pauses a registration because the details look like one or more existing
  records.
- Why: one person must have only one CKYC number.
- Not covered: duplicates the registry resolves on its own. Those settle automatically as an update
  of the existing record.
- Example: 2 matches. The fund picks "This is the investor" on match 1, and CapHive switches to
  updating that record.
- The fund has 15 days to decide. After that, the registration fails and has to be resubmitted.

### Flow Diagram

**Looking up an investor (fund user or investor)**

```mermaid
flowchart LR
    A["Enter PAN<br/>and mobile"] --> B["Search registry<br/>(1.0, broken)"] --> C["OTP to typed<br/>mobile only"] --> D["Enter OTP"] --> E["Pre-fill KYC"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class A,B,C manual
```

```mermaid
flowchart LR
    A["Enter PAN"] --> B["Search registry 2.0"] --> G{"Consented<br/>before?"}
    G -- "yes" --> E["Pre-fill KYC"]
    G -- "no" --> H{"Registry has<br/>mobile/email?"}
    H -- "yes" --> C["OTP to registered<br/>mobile + email"] --> D["Enter OTP"] --> E
    H -- "no" --> F["Face check or<br/>signed consent form"] --> E
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,G,H,C,F new
```

**Getting an investor into the registry**

```mermaid
flowchart LR
    A["KYC verified<br/>in CapHive"] --> X["Ops re-key it on<br/>CERSAI portal / SFTP"] --> Y["Checker approves<br/>next day"] --> N["CKYC number<br/>emailed / looked up"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class X,Y,N manual
```

```mermaid
flowchart LR
    A["KYC verified<br/>in CapHive"] --> B["Register with CKYC"] --> C{"Registry<br/>answer"}
    C -- "registered" --> N["CKYC number<br/>saved on KYC"]
    C -- "possible duplicate" --> D["Fund decides"] --> N
    C -- "rejected" --> F["Fix the shown reason,<br/>resubmit"] --> B
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D,N new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Ravi | CapHive operations (admin) | Sets up and hosts the fund's CKYC connection |
| Meera | Acme's compliance officer (CERSAI nodal officer) | Completes CERSAI onboarding, uploads certificates, approves on CERSAI's portal |
| Arjun | Acme fund user (KYC team) | Looks up, verifies and registers investors |
| Priya | Investor | Gives consent (OTP / face / signed form) and fills in her KYC |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Acme uses CapHive KYCs"]
        Z2["Acme is registered on CKYC 2.0<br/>(testbed done, FI code issued)"]
    end
    subgraph PA["Part A — once per fund (setup)"]
        A1["A1 Ravi creates Acme's<br/>connection (UAT)"] --> A2["A2 Meera uploads 3 certificates<br/>+ whitelists CapHive's IP on CERSAI"]
        A2 --> A3{"A3 Test connection<br/>passes?"}
        A3 -- "no" --> A2
        A3 -- "yes" --> A4["A4 Repeat for Live,<br/>switch CKYC on for Acme"]
    end
    subgraph PB["Part B — every investor"]
        B1["B1 Arjun / Priya enters PAN"] --> B2{"B2 Found in<br/>registry?"}
        B2 -- "yes" --> B3["B3 Consent<br/>(skipped if given before)"] --> B4["B4 Pre-fill KYC,<br/>complete, verify"]
        B2 -- "no" --> B5["B5 Fill KYC by hand,<br/>verify"] --> B6["B6 Register with CKYC"]
        B6 --> B7{"B7 Registry<br/>answer"}
        B7 -- "possible duplicate" --> B8["B8 Arjun decides"] --> B9
        B7 -- "rejected" --> B10["B10 Fix reason"] --> B6
        B7 -- "registered" --> B9["B9 CKYC number on KYC"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 Investor's details change"] --> C2["C2 Update CKYC record"] --> B7
    end
    P0 --> A1
    A4 --> B1
    B4 --> C1
    B9 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4 once
    class B1,B2,B3,B4,B5,B6,B7,B8,B9,B10 every
    class C1,C2 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Fund registered on CKYC 2.0 | Only a registered reporting entity can use the registry | Fund's nodal officer, on CERSAI's portal |
| Testbed activities completed | CERSAI releases live credentials only after these | Fund, on CERSAI's testbed portal |
| FI code, RE ID, consumer key and secret | Identify the fund to the registry | CERSAI emails them to the nodal officer |
| Money in the CERSAI wallet | Each download and registration is charged | Fund, on CERSAI's portal › Billing |
| Digio CKYC agreement | Digio licenses the service and bills per call | CapHive / fund with Digio |

### Part A — once per fund (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Ravi | CKYC host (ops runbook), then Admin › CKYC connections › New | Provisions Acme's hosted service with its CERSAI credentials (kept only on the host); records the service address, API client credentials, RE ID, branch and region in CapHive; picks UAT | Hosted service starts and creates Acme's 3 key pairs; CapHive stores only the public certificates | "Connection created · Not tested" + 3 certificate files to download |
| A2 | Meera | CERSAI portal › IP Whitelisting | Uploads the encryption, signing and mTLS certificates, and whitelists CapHive's IP | — (CERSAI approves, usually in 1–2 days) | CERSAI shows "Approved" |
| A3 | Ravi | CKYC connection › Test connection | Clicks Test | Runs a search for CERSAI's test record | "Connected · UAT" (green) — or the reason it failed |
| A4 | Ravi | CKYC connection › Switch to Live; Entity › Permissions | Repeats A1–A3 with Live credentials, then ticks **Enable CKYC** | — | "Connected · Live"; CKYC buttons appear on Acme's KYCs |

### Part B — every investor

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Arjun (or Priya) | KYCs › New KYC (or the KYC link) | Enters PAN `MICPK8406Q` | Searches the registry | "Found: Sourav Kumar · CKYC ••••4457" or "Not in the registry" |
| B2a | — | — | Several records for the PAN | — | Choose-record screen, as today |
| B3 | Priya | OTP screen | Enters the OTP sent to `84••••39` / `so••••ar@digio.in` | Downloads the record | Compare screen with CKYC data |
| B3′ | — | — | Consented to Acme before | Downloads straight away, with no OTP | Compare screen |
| B3″ | Priya | Consent screen | No mobile or email in the registry: takes a live photo, or e-signs the consent form | Sends the photo or signed form as consent | Compare screen |
| B4 | Arjun | Compare › Select CKYC data | Picks fields, completes and verifies the KYC | Pre-fills the KYC; saves the CKYC number | KYC shows "CKYC 61695549804457" |
| B5 | Arjun | KYC edit | Investor not found: KYC filled by hand, then **CKYC registration details** filled in (structured address, father's/spouse name, gender, ID documents, verifying officer) | Validates against the registry's rules before sending | Missing items listed in one go |
| B6 | Arjun | KYC › Register with CKYC | Confirms | Sends the documents and, if uploaded, the signed declaration; the service adds the undertaking | "Submitted · Awaiting registry" |
| B7 | — | — | Registry answers (minutes to hours) | Status updates on the KYC; Arjun gets a notification | "Registered", "Possible duplicate — decide by 18 Dec", or "Rejected: …" |
| B8 | Arjun | KYC › Review possible duplicates | Compares photo, name, father's name and age; picks one or "None of these" | Sends the decision | "Matched to existing record — updating it" or "Registering as new" |
| B9 | — | — | — | Saves the CKYC number | KYC shows "CKYC 10042416186717 · Registered 3 Dec 2026" |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Priya / Arjun | KYC edit | Changes address, re-verifies | (Later: mark the KYC "Registry out of date") | (Later: yellow badge "CKYC record differs"; today the team clicks Update CKYC record) |
| C2 | Arjun | KYC › Update CKYC record | Confirms | Sends the full record; the service submits only the changed sections | "Update submitted" → "Updated", or "No changes to send" |

### What you see

**Look-up result (fund user)**
```
┌──────────────────────────────────────────────────────────────┐
│ CKYC lookup · PAN MICPK8406Q                                  │
│                                                              │
│  ✓ Found in the CKYC registry                                │
│    Sourav Kumar · KYC date 21/09/2026                        │
│                                                              │
│  An OTP was sent to the investor's registered contacts:      │
│    Mobile 84••••39     Email so••••ar@digio.in               │
│                                                              │
│  OTP  [ _ _ _ _ _ _ ]   Channel (•) Mobile ( ) Email         │
│                                                              │
│  [ Fetch record ]   Resend OTP (in 74s · 2 left)             │
│  No access to either? Use face check or a signed form →      │
└──────────────────────────────────────────────────────────────┘
```

**Registration panel on a verified KYC**
```
┌──────────────────────────────────────────────────────────────┐
│ CKYC registry                                                │
│  Status   ● Possible duplicate — decide by 18 Dec 2026       │
│  Sent     3 Dec 2026 14:02 by Arjun                          │
│                                                              │
│  Possible matches (2)                       Matching         │
│  1 ▣ SOURAV KUMAR · s/o Sanjay Sharma · 23y      92%  [This one]
│  2 ▣ SOURABH KUMAR · s/o Suresh Kumar · 41y      61%  [  —  ] │
│                                                              │
│  [ None of these — register as new ]                         │
└──────────────────────────────────────────────────────────────┘
```

**Registration size check** (the registry's limit is 500 KB per individual; CapHive checks 440 KB before
Digio's compression, keeping 60 KB for the undertaking the service attaches, A37)
```
photo 92 KB + PAN 110 KB + Aadhaar 180 KB = 382 KB  ≤ 440 KB   ✓ within the limit
```

### What goes wrong

- **Rejected for a district code.** The registry answers "Entered Permanent District code does not
  exist for state GJ".
  - Arjun sees "Rejected" with that reason and a link to the address fields.
  - He picks the district from the dropdown, which typing the pincode narrows, and
    resubmits.
- **OTP not received.**
  - Priya uses Resend. This is limited to 3 per 30 minutes, 90 seconds apart, as today.
  - If neither the mobile nor the email reaches her, she uses the face check or the signed consent
    form instead.
- **Connection not approved yet.** Test connection says "CERSAI has not approved the mTLS
  certificate yet". Meera chases the approval on CERSAI's portal, and Ravi tests again.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Create the fund's connection (UAT, then Live) | Ravi | Once per fund |
| 2 | Upload 3 certificates and whitelist the IP on CERSAI | Meera | Once per environment, and again on key renewal (yearly) |
| 3 | Look up by PAN and give consent | Arjun / Priya | Every new investor |
| 4 | Register with CKYC | Arjun | Every investor not in the registry |
| 5 | Decide possible duplicates | Arjun | Only when the registry asks |
| 6 | Update CKYC record | Arjun | When a registered investor's details change |

---

## User Stories

### US-1: Look up an investor in the 2.0 registry
**As a** fund user, **I want** to find an investor in the CKYC registry by PAN and pre-fill their
KYC, **so that** nobody retypes data the registry already holds.

**Acceptance criteria:**
- Search by PAN returns the name and KYC date, or "Not in the registry" (the CKYC number comes with the download, A19).
- When there are several records, the user chooses one before any consent is asked for, as today.
- The user is never asked for the investor's mobile number.
- The OTP screen shows the registered mobile and email masked, and lets the user pick which OTP is
  being entered.
- After a successful download, the Compare and "Select CKYC data" screens work as today, including
  the PAN card image.

### US-2: Lifetime consent
**As a** fund user, **I want** a second lookup of the same investor to skip the OTP, **so that**
re-fetching the record doesn't bother the investor.
- When the registry reports consent is already in place, the record downloads straight away, and
  the screen says "Consent already on file".

### US-3: Consent without a registered mobile or email
**As an** investor with no mobile or email in the registry, **I want** another way to consent,
**so that** my record can still be used.
- Investor's own KYC link: the choices are **Take a live photo** (with DOB pre-filled from the KYC)
  and **Sign a consent form**.
- Fund user: only **Send consent form to investor** (e-sign) is offered. A fund user can't take the
  investor's live photo.
- The signed form is CERSAI's consent template, filled with the investor's name, DOB, PAN and CKYC
  number.

### US-4: Register a new investor
**As a** fund user, **I want** to register a verified investor who isn't in the registry, **so
that** the fund meets its CKYC duty without leaving CapHive.
- **Register with CKYC** shows only on a *verified* KYC that has no CKYC number, and only for a fund
  whose CKYC connection is Live (on staging, UAT, A53).
- Before sending, CapHive lists every missing or invalid item in one go (see Validation Rules).
- The undertaking is attached by the hosted service (A36); the investor's signed declaration is sent when it
  is uploaded on the KYC tagged "CKYC Declaration".
- The status shows on the KYC and in a **CKYC** column and filter on the KYC list.

### US-5: Decide a possible duplicate
**As a** fund user, **I want** to compare the registry's possible matches with my investor, **so
that** the investor doesn't end up with two CKYC numbers.
- Each match shows the photo, name, father's/spouse name, age, gender, masked mobile and email, and
  the match percentage.
- "This one" (confirm a match) or "None of these" (register as new); one decision covers all the
  matches.
- The deadline is shown. After it, the registration shows "Failed — no decision within 15 days" and
  can be resubmitted.

### US-6: Update a registered investor
**As a** fund user, **I want** to send changed details to the registry, **so that** the record stays
current.
- **Update CKYC record** shows on a verified KYC that has a CKYC number.
- If nothing changed, the result is "No changes to send".

### US-7: Set up a fund's CKYC connection
**As** CapHive operations, **I want** to set up and test a fund's connection, **so that** CKYC is
switched on only when it works.
- The fund's **Enable CKYC** permission can't be ticked until the connection's Test passes.
- The 3 certificates can be downloaded; private keys are never shown or downloadable.
- Certificate expiry is shown, with a warning 30 days before.

---

## UI Behavior

### CKYC connection (Admin › CKYC connections)
```
┌──────────────────────────────────────────────────────────────┐
│ CKYC connection · Acme Capital                               │
│  Environment   (•) UAT  ( ) Live                             │
│  FI code   IN13819 (entity setting)   RE ID   TBRC00369      │
│  Branch    BENGALURU      Region  SOUTH                      │
│  Service   http://10.0.3.21:1431   API secret ••••  [Replace]│
│                                                              │
│  Certificates (upload on CERSAI portal)   Valid until        │
│   Encryption  [Download .crt]             14 Sep 2027        │
│   Signing     [Download .crt]             14 Sep 2027        │
│   mTLS        [Download .crt]             14 Sep 2027        │
│  (later) CapHive IP to whitelist   13.234.xx.xx              │
│                                                              │
│  Status  ● Connected · UAT   last tested 2 Dec 2026 15:10    │
│  [ Test connection ]                                         │
└──────────────────────────────────────────────────────────────┘
```
- Test results are shown in plain words: "Waiting for CERSAI to approve the mTLS certificate",
  "The API login for this fund's CKYC service was refused", "CapHive's CKYC service for this fund is not
  responding" (built; IP and consumer-key messages need Digio's wording, later).

### KYC page — CKYC panel
- Shows one of: *Not looked up* · *Found (CKYC ••••4457)* · *Not in registry* · *Submitted* ·
  *Possible duplicate* · *Registered* · *Rejected (reason)* · *Update submitted*.
- Buttons follow the status: Look up · Register with CKYC · Review possible duplicates · Update CKYC
  record · Resubmit.
- (Later) Status changes arrive without reloading the page. Built: the page shows the latest status when opened,
  and the submitter gets a bell notification and email.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Bulk registration from a CSV | Later phase |
| "Registry changed this record" notifications pushed by CERSAI | Later phase |
| Search by photo, demographics or verifiable-credential alias | Later phase (PAN only now) |
| CERSAI onboarding of the fund itself (registration, testbed, wallet top-up) | Fund, on CERSAI's portal |
| KRA lookups | Unchanged |
| Registering legal entities (non-individual KYCs) | Later phase — lookup works for them now |
| Joint holders other than the first (e.g. the wife on a joint KYC) | Later phase — needs structured joint-holder details on the KYC |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| PAN | 10 characters, `AAAAA9999A` | — |
| Permanent and current address | Line 1, city, state code, district code (from the registry's list) and a 6-digit pincode valid for that district | Current = permanent |
| Father's or spouse's name | Required for individuals | — |
| Gender | M / F / T | — |
| Photograph | JPG/PDF/TIFF, ≤ 150 KB after compression | — |
| Total documents | ≤ 500 KB for an individual, after compression | — |
| Proof of identity / address | At least one ID document, with how it was verified (original seen / DigiLocker / e-document) | — |
| Verifying officer | Name, designation, employee code; their CKYC number for face-to-face KYC | From the fund's officer list |
| KYC mode | Face-to-face, non-face-to-face, digital KYC, video KYC | — (chosen on the form) |
| Search key | From a lookup in the last 15 days | Refreshed automatically |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Fund's connection isn't Live | CKYC can't be switched on, so the panel is hidden; a lookup says "CKYC is not available for this fund right now. Please contact support." |
| Investor already has a CKYC number | "Register" is hidden; "Update CKYC record" is shown |
| Another KYC with the same PAN already registered | "Registered via KYC: Sourav Kumar"; no Register button |
| Another KYC with the same PAN has a submission in progress | "Submitted from KYC: Sourav Kumar · Awaiting registry"; no actions |
| KYCs with the same PAN disagree when updating | Confirmation lists the differing fields; the most recently verified KYC is sent |
| Registration already in progress | Buttons disabled; "Waiting for the registry" |
| Registry down | "The CKYC registry isn't responding. We'll keep trying." (retried automatically) |
| Registry resolves a duplicate itself | "Matched to an existing registry record" with its number (counts as success, A44) |
| Wallet empty at CERSAI | (Later) "CERSAI wallet balance is too low — top up on CERSAI's portal". Today: the registry's own message |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Who hosts Digio's CKYC 2.0 service | **CapHive**, one connection per fund, in CapHive's AWS |
| 2 | Scope | Lookup (search + download) **and** registration / update |
| 3 | Keep the 1.0 lookup? | No — removed; it is broken and unused |
| 4 | Auto-register when a KYC is verified? | No — a deliberate **Register with CKYC** click (to be reviewed after launch) |
| 5 | Who can use face check | Only the investor, on their own KYC link |
| 6 | Identity documents for search | PAN only in this release |
| 7 | How KYCs map to registry records | One CKYC identity per fund + PAN; KYCs with the same PAN share it |
| 8 | Joint holders | First holder only in this release |
| 9 | Which KYC wins when same-PAN KYCs disagree | The most recently verified one, after showing the differences |

---

## Capabilities

### New Capabilities
- `kyc/ckyc-connection`: a fund's hosted CKYC 2.0 connection — setup, keys and certificates, test,
  environment, and gating of the CKYC permission.
- `kyc/ckyc-lookup`: search by PAN, consent (OTP / lifetime / face check / signed form), download
  and pre-fill.
- `kyc/ckyc-registration`: registering and updating investors, status tracking, and possible
  duplicate decisions.

### Modified Capabilities
- (none — no existing spec covers CKYC)

---

## Impact

- **Investor KYC screens:** New KYC lookup, OTP, choose-record, compare, and the KYC page (new CKYC
  panel and fields).
- **KYC list:** new CKYC status column and filter.
- **Admin:** new CKYC connections page (one per fund).
- **Hosting:** a new Digio CKYC service run by CapHive per fund (server, database, storage, message
  queue, fixed outbound IP).
- **Digio and CERSAI billing:** charged per search, download and registration, from the fund's CERSAI
  wallet and Digio's per-call billing.

---

## Benefits

1. A KYC is pre-filled from the registry again, and the record is fetched without an OTP once the
   investor has consented to the fund.
2. Investors are registered in the registry from CapHive, so there's no re-keying on CERSAI's portal
   and no next-day checker approval.
3. The CKYC number and registry status sit on the KYC, so compliance can see at a glance who isn't
   registered yet.
4. Funds don't run any servers or manage keys; CapHive does.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Users of funds whose CKYC connection is Live and whose **Enable CKYC** permission is on; investors on their own KYC link (lookup only) |
| Does the fund still need to register with CERSAI? | Yes. CapHive can't do the fund's CERSAI onboarding, testbed or wallet top-ups |
| Who pays? | CERSAI charges the fund's wallet per transaction; Digio bills per call. CapHive pricing is TBD |
| What happens to existing CKYC lookups? | Old results stay readable; new lookups use 2.0 |
| Does the investor get notified? | The registry sends its own OTPs. CapHive sends consent-form e-sign emails |
| Can a registration be undone? | No. Wrong details are corrected with **Update CKYC record** |
| What if keys expire? | Certificates last 1 year. CapHive warns 30 days ahead; renewal repeats Part A steps 1–2 |
| Is investor data stored outside CapHive? | Yes, in the fund's hosted CKYC service (CapHive's AWS, India region) and at CERSAI. See design.md |

---

## Design Principle for the Next Phase

- **Hosting topology is the biggest risk.** Digio's service is configured for *one* reporting entity
  (one FI code, one set of keys). Before designing, confirm with Digio whether one deployment can
  serve several funds. If it can't, the design needs a container per fund, which needs provisioning,
  monitoring and per-fund secrets. Design for "one connection per fund" either way.
- **Registry status comes back through a message queue (AWS SQS), not an HTTP webhook.** Reuse the
  existing background-job and live-update patterns rather than building a new event system. (Built: the app
  polls Digio's status endpoint instead and doesn't read the queue, design D5.)
- **Registration data is the biggest data-model change.** CapHive keeps the address as one block of
  text; the registry wants coded state, district and pincode, plus fields CapHive doesn't collect
  today. Prefer one reusable "registry details" section over scattering new columns, and pre-fill it
  from KRA or CKYC data where possible.
- **Reuse the existing CKYC lookup code** (call log, OTP limits, choose-record, compare, pre-fill).
  Change only the registry client and the response readers, so the 1.0 → 2.0 switch is contained.
- **Use the CapHive documents and e-sign flow** for the consent form and the client consent
  declaration. Don't build a second signing path.
