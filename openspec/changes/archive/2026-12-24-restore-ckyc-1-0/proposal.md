# Restore CKYC 1.0 — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **CKYC lookups are broken in production.** Since release V9.3.17 (production runs V9.3.18), every fund with CKYC
  switched on gets "CKYC is not available for this fund right now. Please contact support." when it tries to fetch
  an investor's CKYC record.
- **The release moved CKYC to "CKYC 2.0", which is not live.** 2.0 needs a hosted service per fund. None is set up,
  and the hosts are parked.
- **The release also removed the CKYC that works:** "CKYC 1.0", Digio's v1.3 API. It was removed as "broken and
  unused". That was wrong: 1.0 is the CKYC we can use today.
- **The removed code can't just be put back as it was.** It was written before Digio's v1.3 document
  (`docs/operations/ckyc_1_3_digio/digio_digickyc_guide.md`). It calls old addresses and reads replies in a shape the document no longer uses.
  For example, CKYC numbers are now masked, and the OTP must be requested with a separate "reference id".
- **The 2.0 work is not wasted.** It stays in the product, switched off, until 2.0 goes live.

```mermaid
flowchart LR
    U["Fund user: Fetch CKYC"] --> V{"Which CKYC?"}
    V -- "today (V9.3.18)" --> T["CKYC 2.0<br/>no hosted service"] --> X["'CKYC is not available<br/>for this fund right now'"]
    V -- "after this change" --> O["CKYC 1.0<br/>(Digio v1.3)"] --> OK["Investor's record<br/>pre-fills the KYC"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
    class T,X bad
    class O,OK good
```

## What Changes

- **CKYC lookup works again**, the way it did before V9.3.17:
  - The fund user enters the investor's PAN **and mobile number**.
  - CKYC sends an OTP to that mobile.
  - The user enters the OTP and the investor's record downloads.
- **CKYC calls follow Digio's v1.3 document**, using its sample requests:
  - **Download only.** We search, request an OTP and download. We never register or update a CKYC record.
  - The calls go to the fund's own DigiCKYC service (Digio's Docker, on CapHive's CKYC host), through the fund's
    CKYC connection. A fund without a working connection gets "CKYC isn't set up for this fund yet".
  - Resend OTP asks CKYC to resend the same OTP, as the document describes.
  - The messages cover the document's errors too: no mobile on the CKYC record, and wrong OTPs with the attempts
    left.
- **Individuals only.** CKYC's OTP works only for individual records. A company KYC gets a clear message and no paid
  call.
- **The mobile number field comes back:**
  - On the new KYC form.
  - On the "Fetch CKYC Data" form.
- **Every CKYC 2.0 screen disappears:**
  - The "Register with CKYC" panel and the CKYC details form.
  - The consent form / face check pages and the "possible duplicates" page.
  - The CKYC column and "CKYC: Not registered" filter on the KYC list.
  - The CKYC connections admin page and the CKYC officer fields on users.
- **Switching CKYC on for a fund needs only its FI code again.** It no longer asks for a "tested Live connection".
- **One server setting decides which CKYC runs.** It is not set anywhere, so production and staging run 1.0. Setting
  it to 2 brings 2.0 back later, on that server only.
- **The CKYC screens get more robust** (after the restore, same release):
  - The investor's mobile no longer travels in page addresses, so it stays out of server logs and browser history.
  - It is kept with the CKYC lookup, so a retry or Back press no longer loses it.
  - Next, Submit, Resend OTP and "Send OTP to this record" can't be double-clicked into two paid calls.
  - Pressing Back on the new KYC form no longer creates a second KYC when CKYC is on. KRA-only funds already have
    this protection.
  - A CKYC lookup that 2.0 touched since V9.3.17 is moved back to 1.0, not stuck on "CKYC has moved to a new service".
- **BREAKING (internal only):** CKYC 2.0 can't be reached in production or staging. Nobody uses it.
- **In three steps, one release:**
  1. **Restore:** put the 1.0 screens, flow and tests back as they were.
  2. **Align to the document:** the calls, the replies and the messages.
  3. **Robustness:** the items above.

### Key concepts

```mermaid
flowchart LR
    S["Server setting<br/>CKYC version"] -->|"unset (default)"| V1["CKYC 1.0<br/>Digio v1.3"]
    S -->|"2"| V2["CKYC 2.0<br/>(parked)"]
    V1 --> L["CKYC lookup<br/>PAN + mobile"]
    L --> O["OTP to the<br/>investor's mobile"]
    O --> R["CKYC record<br/>(CKYC data)"]
    R --> K["Investor KYC<br/>pre-filled"]
    F["FI code<br/>(fund setting)"] --> L
```

| Concept | What it means for you | Example |
|---|---|---|
| CKYC | India's central KYC registry. A lookup pre-fills a KYC from it. | Name, addresses, PAN photo |
| CKYC 1.0 | Our name for Digio's v1.3 CKYC API, the one that works today | Used by every fund with CKYC on |
| CKYC 2.0 | The newer per-fund hosted service from V9.3.17. Not live; parked. | Hidden after this change |
| CKYC version setting | One server setting that picks 1.0 or 2.0 | Not set → 1.0 |
| FI code | The fund's registry code, sent on every CKYC call | `IN13819` |
| Registered mobile | The mobile the investor gave the registry (usually their bank). The OTP goes there. | `98200 12345` |
| OTP limits | At most 3 OTPs per 30 minutes, at least 90 seconds apart (each OTP is a paid call) | "2 more OTPs can be sent in the next 30 minutes" |
| CKYC data | The saved answer of a lookup, shown on the KYC's "Kyc Data" tab | "CKYC Data found for PAN ABCDE1234F" |
| CKYC reference id | The id CKYC gives each record in place of its CKYC number, which is now masked. The OTP is requested with it. | `INHELN17011111` |
| Download only | We read CKYC records. We never create or change one. | — |

**CKYC version setting**
- What: one setting per server, set by CapHive operations. Not visible to funds.
- Why: 1.0 and 2.0 stay in the product side by side, and only one is ever in use.
- Not covered: choosing a version per fund. It is all funds on a server, or none.
- Example: production and staging leave it unset and run 1.0. A test server set to 2 runs 2.0.

**Registered mobile**
- What: CKYC sends the OTP only to the mobile already on the investor's registry record.
- Why: the fund user must type that number. A different number is refused by CKYC.
- Not covered: email OTPs (2.0 only).
- Example: the investor gave HDFC `98200 12345`. Typing `99000 11111` gives "••••••1111 isn't the mobile registered
  with CKYC".

### Flow Diagram

Before (V9.3.18): a lookup asks no mobile and fails for every fund.

```mermaid
flowchart LR
    A["New KYC: PAN"] --> B["Next"] --> C{"Fund has a 2.0<br/>connection?"}
    C -- "no (every fund)" --> X["'CKYC is not available<br/>for this fund right now'"]
    C -- "yes (none today)" --> D["OTP to record's contacts"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class X bad
```

After: PAN + mobile, OTP to that mobile, record downloaded.

```mermaid
flowchart LR
    A["New KYC: PAN + mobile"] --> B["Next"] --> S{"Several records<br/>for this PAN?"}
    S -- "yes" --> P["Pick the investor's record"] --> O
    S -- "no" --> O["OTP sent to the mobile"]
    O --> E["Enter OTP"] --> R["Record downloaded"] --> C["Compare / Select CKYC Data"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class A,O,E,R new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Arjun | CapHive support (deploys) | Deploys; checks the CKYC version setting; runs the live check on staging |
| Meera | Fund operations user at Acme Capital (CKYC + KRA on) | Creates the KYC and fetches CKYC |
| Ravi Kumar | Investor | Reads out the OTP from his phone |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Acme has CKYC on and FI code IN13819"]
        Z2["Digio live account with CKYC v1.3"]
    end
    subgraph PA["Part A — once (after deploy)"]
        A1["A1 Arjun: confirm CKYC version<br/>setting is NOT set"] --> A2["A2 Arjun: one live lookup<br/>on staging"]
        A2 --> A3{"A3 record<br/>downloaded?"}
        A3 -- "no" --> A4["A4 read the call log,<br/>report to engineering"]
        A3 -- "yes" --> A5["A5 same check on production"]
    end
    subgraph PB["Part B — every time (each new investor)"]
        B1["B1 Meera: New KYC, PAN + DOB + mobile, Next"] --> B2["B2 KRA step: Continue to CKYC"]
        B2 --> B3{"B3 several CKYC<br/>records?"}
        B3 -- "yes" --> B4["B4 pick Ravi's record"] --> B5
        B3 -- "no" --> B5["B5 OTP sent to ••••••2345"]
        B5 --> B6["B6 Ravi reads the OTP; Meera enters it"]
        B6 --> B7{"B7 OTP right?"}
        B7 -- "no" --> B6
        B7 -- "yes" --> B8["B8 Compare, Select CKYC Data, save KYC"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 wrong mobile: Change it, Save"] --> B5
        C2["C2 Re-fetch from the CKYC data page"] --> B5
    end
    P0 --> A1
    A5 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5 once
    class B1,B2,B3,B4,B5,B6,B7,B8 every
    class C1,C2 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| CKYC switched on for the fund | Shows the CKYC steps | Entity settings › Enable CKYC (needs the FI code) |
| The fund's real FI code | Sent on every CKYC call; a wrong one is refused | Entity settings › FI code |
| Digio live account with CKYC v1.3 | Answers the calls | Already used in production; staging uses the same live account |
| The investor's registered mobile at hand | The OTP goes there | The investor |

### Part A — once (after deploy)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Arjun | Server settings | Check the CKYC version setting is not set | — | 1.0 in use |
| A2 | Arjun | Staging › a test KYC with a real PAN | Run Part B with a colleague's PAN and phone | Calls live Digio v1.3 | OTP arrives on the phone |
| A3 | Arjun | CKYC data page | Check the record | — | "CKYC Data found for PAN …" |
| A4 | Arjun | CKYC data page › call log | If it failed: copy the call log, send it to engineering | — | The registry's own error text in brackets |
| A5 | Arjun | Production | Same check with a real investor | — | As A3 |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Investor KYCs › New KYC | PAN `ABCDE1234F`, DOB `01/01/1994`, mobile `98200 12345`, Next | Saves the KYC; keeps the mobile with the CKYC lookup; asks KRA | KRA step |
| B2 | Meera | KRA step › Continue to CKYC | Click | Searches CKYC by PAN | — |
| B3 | system | — | — | One record: sends the OTP. Several: asks to choose. None: says so. | — |
| B4 | Meera | Choose the investor's CKYC record › Send OTP to this record | Pick by name / father's name / age / last 4 digits of the mobile | Sends the OTP for that record | OTP screen |
| B5 | system | — | — | Sends OTP to `9820012345` | "An OTP has been sent by CKYC to the investor's registered mobile ••••••2345" |
| B6 | Meera | OTP screen › Submit | Enter `482913` | Downloads the record | — |
| B7 | system | — | — | Wrong OTP: stays on the screen | "That OTP is not correct (2 attempts left). Please check it with the investor and try again." |
| B8 | Meera | Compare › Select CKYC Data › Save | Pick fields, save | Copies name, addresses, PAN photo | KYC details page |

### What you see

```
┌──────────────────────────────────────────────────────────────┐
│  Details ── KRA ── ● CKYC OTP ── Review ── Complete KYC      │
│                                                              │
│  CKYC — Enter OTP                                            │
│  ┌────────────────────────────────────────────────────────┐  │
│  │ An OTP has been sent by CKYC to the investor's         │  │
│  │ registered mobile ••••••2345.                          │  │
│  │ Ask the investor for the code. It is only used to      │  │
│  │ download their CKYC record and is not stored.          │  │
│  └────────────────────────────────────────────────────────┘  │
│                    OTP  [ 4 8 2 9 1 3 ]                      │
│                         [ Submit ]                           │
│                                                              │
│              [ Resend OTP ]  (available in 0:58)             │
│      2 more OTPs can be sent in the next 30 minutes.         │
│                                                              │
│      Wrong mobile number? Change it · Skip for now           │
└──────────────────────────────────────────────────────────────┘
```

OTP allowance: 3 per 30 minutes − 1 sent = **2 more**. Resend waits 90 s after the last send; 32 s have passed →
**0:58** left.

### What goes wrong

- **Wrong mobile:**
  - Meera typed `99000 11111`. CKYC holds `98200 12345`.
  - She sees: "••••••1111 isn't the mobile registered with CKYC for this PAN. Ask the investor which number they gave
    their bank or registry, then change it and try again."
  - Fix: on the OTP screen she clicks **Change it**, enters `98200 12345` and saves. A new OTP goes to the right number.
- **No mobile on the CKYC record:** "This CKYC record has no mobile number, so CKYC can't send an OTP. Continue with
  KRA data if you have it, or fill the KYC by hand."
- **Three wrong OTPs:** "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to
  get a new OTP."
- **Not in the registry:** "No CKYC record was found for PAN ZZZZZ9999Z. Continue with KRA data if you have it, or
  fill the KYC by hand."
- **Registry down:** "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue
  without it."

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Confirm the CKYC version setting is not set; one live check | Arjun | Once per environment |
| 2 | Enter PAN + mobile, Next, Continue to CKYC | Meera | Every new investor |
| 3 | Enter the OTP the investor reads out | Meera + Ravi | Every new investor |
| 4 | Select CKYC Data, save | Meera | Every new investor |

---

## User Stories

### US-1: Fetch an investor's CKYC record again
**As a** fund user, **I want** to look up an investor in CKYC by PAN and mobile, **so that** the KYC pre-fills.

**Acceptance criteria:**
- The new KYC form shows **Mobile number** (with +91) when CKYC is on, and says CKYC sends an OTP to the investor's
  mobile.
- Next → KRA step (if KRA on) → **Continue to CKYC** → OTP screen naming the masked mobile.
- The right OTP downloads the record: "CKYC Data found for PAN ABCDE1234F".
- With KRA off, Next goes straight to the OTP screen.

### US-2: Choose between several records
**As a** fund user, **I want** to pick the investor's record when CKYC has several for one PAN, **so that** the OTP
goes to the right person.

**Acceptance criteria:**
- "CKYC has 2 records for PAN … Choose the investor's record to send the OTP." No OTP is sent before choosing.
- Each record shows its photo, name, father's / spouse's name, age, masked CKYC number, the last 4 digits of its
  registered mobile, and KYC date.
- **Send OTP to this record** sends one OTP. A record not from the search is refused: "Please choose one of the CKYC
  records found for this PAN."

### US-3: Wrong mobile, wrong OTP, limits
**As a** fund user, **I want** clear messages and a way to fix each problem, **so that** I am never stuck.

**Acceptance criteria:**
- Wrong mobile, wrong OTP, expired OTP and registry-down each give the message in the Behavior Rules.
- **Change it** on the OTP screen opens the CKYC data form with the mobile field; saving sends a new OTP.
- A 4th OTP inside 30 minutes, or one within 90 s of the last, is refused on the server, not just by the timer.
- A wrong OTP says how many attempts are left. After the last one, the OTP is cancelled and a new fetch is needed.
- A successful download resets the allowance to 3.
- A company KYC gets "CKYC lookup by OTP works only for individuals…" and no CKYC call.

### US-4: Fetch CKYC data for an existing KYC
**As a** fund user, **I want** "Fetch CKYC Data" and "Re-fetch" on an existing KYC to work, **so that** I can refresh
a record.

**Acceptance criteria:**
- KYC page › Fetch CKYC Data shows PAN and **Mobile number**; Save sends the OTP.
- CKYC data page › Re-fetch searches again and sends a new OTP.

### US-5: Investor fills their own KYC
**As an** investor sent a KYC request, **I want** the same PAN + mobile lookup, **so that** my details pre-fill.

**Acceptance criteria:**
- The investor's KYC form shows the mobile field and the same OTP screen.

### US-6: No CKYC 2.0 anywhere
**As** CapHive, **I want** every 2.0 screen hidden and unreachable while the setting is not 2, **so that** nobody uses a
service that isn't live.

**Acceptance criteria:**
- No Register with CKYC panel, CKYC details, consent, face check, possible-duplicates page, CKYC list column or filter,
  CKYC connections admin page, or CKYC officer fields.
- Opening any 2.0 address directly is refused like any page the user may not open.
- Switching CKYC on needs only the FI code.
- No 2.0 background job does anything, except the certificate-expiry email, which now also covers 1.0.

### US-7: Robust CKYC screens
**As a** fund user, **I want** the CKYC steps to survive double-clicks, Back and retries, **so that** I don't pay
twice or lose what I typed.

**Acceptance criteria:**
- Next, Submit, Resend OTP and Send OTP to this record are disabled with a busy indicator once clicked.
- Back then Next on a new KYC updates that KYC; no second KYC is created.
- The mobile is not in any page address. A KRA retry, a refresh or Back keeps it.
- A lookup left on 2.0 by V9.3.18 works on 1.0 at the next fetch.

---

## UI Behavior

### New KYC form (CKYC on)

```
┌──────────────────────────────────────────────────────────────┐
│  ⓘ Fill this KYC from KRA and CKYC                           │
│    Enter the investor's PAN and date of birth and mobile     │
│    number. CKYC also sends an OTP to the investor's mobile,  │
│    so keep them at hand.                                     │
│                                                              │
│  PAN            [ ABCDE1234F ]                               │
│  Date of birth  [ 01/01/1994 ]                               │
│  Mobile number  [+91][ 98200 12345 ]  ⓘ                      │
│                 Required to send the CKYC OTP.               │
│                                                              │
│  [ Continue without CKYC/KRA ]                    [ Next → ] │
└──────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The mobile field shows only when CKYC is on. "+91 98200 12345" and "9820012345" are both accepted and stored as
  10 digits. Anything else is refused before the KYC is saved.
- A blank mobile still saves the KYC. The CKYC step then says a 10-digit mobile is needed.
- Next shows a busy indicator and can't be clicked twice.

### Choose the investor's CKYC record

```
┌──────────────────────────────────────────────────────────────┐
│  Choose the investor's CKYC record                           │
│  CKYC has 2 records for PAN ABCDE1234H. Pick the one that    │
│  belongs to this investor; the OTP is sent to the mobile     │
│  registered on that record.                                  │
│   ( ) Ravi Kumar   Father / spouse: Suresh Kumar · Age 41 ·  │
│       CKYC no. ••••8901 · Mobile ••••6045 · KYC 08-04-2017   │
│   (•) Ravi Kumar   Father / spouse: Mohan Kumar · Age 29 ·   │
│       CKYC no. ••••2222 · Mobile ••••2345 · KYC 12-11-2021   │
│  [ Send OTP to this record ]   [ Skip for now ]              │
└──────────────────────────────────────────────────────────────┘
```

### CKYC data page

- Shows the record as before V9.3.17. No "Fetched from CKYC 1.0" badge.
- The KYC page's actions menu: View CKYC Data / Fetch CKYC Data / Assign CKYC/KRA Data, as before. No CKYC panel.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Making CKYC 2.0 work | Later, when 2.0 goes live (its own change) |
| Choosing 1.0 or 2.0 per fund | Not planned |
| Registering or updating CKYC records | Never in 1.0: download only |
| Email OTP, face check, consent form | CKYC 2.0 |
| CKYC for companies (Digio downloads them by date of incorporation, no OTP) | A later change, if wanted |
| Bulk download files | Not planned |
| KRA behaviour | Unchanged (kra-lookup) |
| Deleting 2.0 data or tables | Kept as they are |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| PAN | 10 characters, `AAAAA9999A` | — |
| Mobile number (CKYC lookup) | 10 digits after removing spaces, `+91`, dashes | — |
| OTP | 4–8 digits | — |
| OTPs per PAN lookup | 3 per 30 minutes, 90 s apart | — |
| Enable CKYC | Needs the FI code | Off |
| CKYC version setting | `2` → 2.0; anything else or not set → 1.0 | Not set |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| PAN found, one record | OTP screen: "An OTP has been sent by CKYC to the investor's registered mobile ••••••2345." |
| PAN not in CKYC | "No CKYC record was found for PAN … Continue with KRA data if you have it, or fill the KYC by hand." |
| Several records | Choose-record page; no OTP sent yet |
| Mobile not the registered one | "••••••1111 isn't the mobile registered with CKYC for this PAN. Ask the investor which number they gave their bank or registry, then change it and try again." |
| Other OTP send failure | "The OTP could not be sent to ••••••2345. The mobile must be the one registered with CKYC." |
| No mobile on the CKYC record | "This CKYC record has no mobile number, so CKYC can't send an OTP. Continue with KRA data if you have it, or fill the KYC by hand." |
| Wrong OTP, attempts left | Stays on OTP screen: "That OTP is not correct (2 attempts left). Please check it with the investor and try again." |
| Wrong OTP, no attempts left | "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to get a new OTP." |
| Expired OTP | "This OTP has expired. Use Resend OTP to get a new one." |
| Resend OTP | Same OTP screen: "The OTP was sent again to ••••••2345." |
| CKYC refuses another resend | "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP." |
| Other download failure | "The CKYC record could not be downloaded. Please try again, or use Resend OTP." |
| 4th OTP in 30 min | "Too many OTP requests for this PAN. Please try again in N minutes, or continue without CKYC." |
| Resend within 90 s | "An OTP was sent a moment ago. Please wait N seconds before requesting another." |
| Company KYC | "CKYC lookup by OTP works only for individuals. Continue with KRA data if you have it, or fill the KYC by hand." No CKYC call. |
| Registry down / timeout | "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it." |
| No mobile at the CKYC step | "A 10-digit mobile number is needed to send the CKYC OTP." |
| Refresh or Back on the OTP screen | Same OTP screen: "An OTP was already sent to ••••••2345. Enter it below, or use Resend OTP." No new OTP. |
| Old 2.0 lookup at next fetch | Works on 1.0 (asks for the mobile if it has none) |
| Opening a 2.0 page directly | Refused as not allowed |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Which CKYC is live | 1.0 (Digio v1.3) |
| 2 | How 1.0 and 2.0 coexist | Both in the code; a server setting picks one |
| 3 | The setting | `CKYC_VERSION`: `2` → 2.0, anything else → 1.0 |
| 4 | Staging vs production | Identical: both 1.0, both live Digio |
| 5 | 2.0 screens under 1.0 | Hidden and unreachable, every one |
| 6 | Request and reply shapes | Digio's v1.3 document, using its sample requests. One shape only, no guessing. Fix real differences when the live check shows them. |
| 7 | 2.0 tests | Tagged and commented out |
| 8 | Order of work | Restore, then align to the document, then robustness, one PR |
| 9 | Database changes | None |
| 10 | Mobile number hand-off | Kept with the CKYC lookup, not in page addresses (robustness step) |
| 11 | Register or update CKYC records? | Never. 1.0 is download only. |
| 12 | Which Digio | Digio's cloud, on the account KRA uses: production's own live account; staging uses the same live keys. CKYC is enabled on it. |
| 13 | Company KYCs | No CKYC call; a message says why (OTP is for individuals only) |

---

## Capabilities

### New Capabilities

- `kyc/ckyc-1-0-lookup`: CKYC lookup through Digio's v1.3 API (PAN + typed mobile, OTP, download, choose record,
  limits, messages), the CKYC version setting, and CKYC 2.0 hidden while 1.0 is in use.

### Modified Capabilities

<!-- None: kyc/kra-lookup's requirements are unchanged ("FI code required for CKYC only" still holds). -->

---

## Impact

- **KYC screens:** new KYC form, KRA step, CKYC OTP screen, choose-record screen, CKYC data form and page, KYC page
  menu, KYC list.
- **Fund settings:** Enable CKYC (FI code only).
- **Admin and users:** CKYC connections admin page and CKYC officer fields hidden.
- **Background jobs:** two of the three CKYC 2.0 scheduled jobs do nothing. The certificate-expiry email runs under
  both versions, so ops is warned before a fund's key expires.
- **Digio:** CKYC calls go to Digio's live v1.3 API again (search, OTP, download), from staging and production.
- **Tests:** the CKYC 1.0 tests come back; the CKYC 2.0 tests are commented out.
- **No database changes.**

---

## Benefits

1. Funds can pre-fill KYCs from CKYC again, instead of getting an error.
2. No retyping of names and addresses the registry already holds.
3. Fewer wasted paid calls: no double-clicks, no OTPs lost on Back.
4. Investor mobiles stay out of server logs.
5. 2.0 can come back later by changing one setting.

---

## FAQ

| Question | Answer |
|---|---|
| Who can fetch CKYC data? | Same as before: fund users who may edit the KYC, and investors on their own KYC |
| Do funds need to do anything? | No. Funds with CKYC on can use it right after the deploy. |
| Is anything lost from 2.0? | No. Its data stays. It is hidden, not deleted. |
| Does staging behave differently? | No. Both call Digio live with the same code. |
| What about lookups started during V9.3.17/18? | They failed with "not available". The next fetch runs on 1.0. |
| Pricing? | Each search, OTP and download is a paid Digio call, as before |
| Does this register investors with CKYC or change their record? | No. 1.0 only reads records. |
| How do we turn 2.0 on later? | Set the CKYC version setting to 2 on that server (see [design](design.md)) |

---

## Design Principle for the Next Phase

- **Restore, don't rewrite.** The 1.0 code is in git (just before release V9.3.17). Bring it back as it was, keeping
  KRA lookup phase 1's later changes to the same screens. Then change only what the v1.3 document requires.
- **Risk: no real 1.0 reply has ever been seen.** The shapes come from the document's examples. The live check on
  staging (Part A) is the first real call, so read its call log before production.
- **One switch, one question.** Every place that differs asks the same "is 2.0 on?" helper. No duplicate screens
  where one screen with a small difference will do.
- **Risk: the same screens changed three times** (1.0 → 2.0 → KRA phase 1). Restoring hunk by hand is the main risk.
  The design must list each file and say what comes back.
- **Risk: 2.0 hooks that run without being visible.** For example, linking KYCs to CKYC identities on save, the
  consent-form e-sign hook, and the scheduled jobs. The design must switch each one off, not just hide buttons.
- **Robustness items must stay small** and reuse what KRA phase 1 built (double-click guard, Back protection).
