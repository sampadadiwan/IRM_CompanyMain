# KRA Lookups Direct to CVL — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **KRA lookups fail for the first fund that brought its own CVL account.** Every lookup through Digio's KRA Hub
  comes back with CVL's `WEBERR-001` ("invalid user ID / POS code / password / access privilege not set").
- **We can't see which part fails.** Digio returns one message for the whole chain (login, status check, record
  fetch). Each fix waits on Digio's support and on guesses about which CVL interface Digio calls.
- **The fund already holds everything CVL's own API needs:** its POS code, an API user, the API key and the
  encryption key CVL issued for its JSON API (KRA PAN Check API, V2.6).
- **Calling CVL directly removes the middle hop.** We see each step's answer, and the fix for a refused login is
  between the fund and CVL, not three parties.

```mermaid
flowchart LR
    U["Fund user: Fetch KRA"] --> D["Digio KRA Hub<br/>(holds the fund's CVL login)"] --> C["CVL"]
    C -- "WEBERR-001" --> D -- "one opaque error" --> U
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class D bad
```

## What Changes

- **A fund can be switched to "KRA direct to CVL".** CapHive support adds a **KRA connection** for the fund in
  Admin, holding the fund's own CVL login and keys, and tests it.
- **Funds without a KRA connection are unchanged.** They keep using Digio's KRA Hub.
- **Fund users and investors see the same KRA lookup:** PAN and date of birth, the same review, the same reuse
  and retry rules, the same messages.
- **A Validated record is usable whichever KRA holds it.** CVL reports a record held at NDML, CAMS, KFin or
  Karvy with its own status code (for example `107` for an NDML record that is Validated). Today only `007` counts
  as Validated; direct lookups treat every KRA's "Validated" code the same way.
- **The fund no longer chooses a "KRA service provider"** when it uses a KRA connection. CVL looks the PAN up
  across all KRAs and fetches the record from whichever holds it.
- **Account problems get their own messages**, telling support what to fix (login refused, IP not whitelisted,
  password expired, fetching not allowed), never telling the user to check the investor's PAN.
- **Calls leave from one fixed address**, the public IP of CapHive's existing CKYC host, so the fund's CVL user
  needs only that IP whitelisted.
- **NDML direct is a later option.** The design leaves room for it; nothing for NDML is built now.

### Key concepts

```mermaid
flowchart LR
    F["Fund<br/>(SEBI-registered)"] -- "registered with" --> CVL["CVL KRA"]
    F -- "has" --> POS["POS code"]
    POS -- "users created under it" --> AU["API user<br/>+ API key + encryption key"]
    AU -- "entered by support into" --> KC["KRA connection<br/>(in CapHive Admin)"]
    KC -- "calls through" --> IP["CapHive's fixed IP"] --> CVL
    CVL -- "interop: fetches from" --> OK["NDML / CAMS / KFin / Karvy"]
```

| Concept | What it means for you | Example |
|---|---|---|
| KRA | The SEBI registry of investor KYC records, run by several agencies | CVL, NDML, CAMS, KFin, Karvy |
| CVL | The KRA run by CDSL Ventures; the one we call | `api.kracvl.com` |
| Interop | Any KRA fetches a record held by another KRA | Ask CVL, get an NDML record |
| Holding KRA | The KRA where the investor's record lives | "Held by NDML" |
| POS code | The fund's own ID at CVL, under which its users sit | A code CVL gave the fund at registration |
| API user | A CVL login that only machines use; it cannot log in to CVL's website | The fund's "web user" |
| API key, encryption key | Two secrets CVL issues to the API user | Sent by CVL to the fund |
| KRA connection | The fund's CVL login and keys, stored in CapHive, entered by support | One per fund |
| Fixed IP | The single internet address all our CVL calls come from | The CKYC host's public IP |
| Validated | The only KRA status whose data may pre-fill a KYC | `007` at CVL, `107` at NDML, `307` at CAMS |

**KRA connection**
- What: one record per fund with the CVL username, POS code, password, API key and encryption key.
- Why: CVL answers only that fund's API user, from a whitelisted IP.
- Not covered: creating the CVL user or whitelisting the IP; the fund's CVL admin does both on CVL's website.
- Example: support enters the five values, clicks **Test connection**, sees "Connected".

**Validated, whichever KRA holds it**
- What: a status code ending in `07` is Validated; the first digit names the holding KRA.
- Why: CVL passes on other KRAs' codes unchanged.
- Not covered: other statuses (On Hold, Rejected...) stay unusable, as today.
- Example: `107` shows "Validated (held by NDML)" and its fields can be copied.

### Flow Diagram

Before: every fund's lookup goes through Digio's KRA Hub.

```mermaid
flowchart LR
    A["Fund user enters<br/>PAN + date of birth"] --> B["CapHive asks Digio"] --> C["Digio logs in to CVL<br/>with the fund's details"] --> D{"CVL accepts?"}
    D -- "no" --> E["'KRA isn't set up'<br/>no detail"]
    D -- "yes" --> F["Record shown for review"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C,E manual
```

After: a fund with a KRA connection asks CVL itself; the rest is unchanged.

```mermaid
flowchart LR
    A["Fund user enters<br/>PAN + date of birth"] --> K{"Fund has a<br/>KRA connection?"}
    K -- "no" --> B["CapHive asks Digio<br/>(as today)"] --> F["Record shown for review"]
    K -- "yes" --> L["CapHive logs in to CVL<br/>(fund's own API user)"] --> S["CVL finds the<br/>holding KRA"] --> G["CVL returns the record"] --> F
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class K,L,S,G new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Ankit | Fund's compliance officer, CVL admin | Creates the API user at CVL, gets the keys, whitelists the IP |
| Priya | CapHive support | Adds and tests the fund's KRA connection |
| Meera | Fund manager | Runs KRA lookups on KYCs |
| Rahul | Investor | Fills in his own KYC from the email link |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund registered with CVL<br/>(has a POS code)"]
        Z2["KRA turned on for the fund"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Ankit: API user, keys,<br/>CapHive IP whitelisted at CVL"] --> A2["A2 Priya: Admin › KRA connections › New"]
        A2 --> A3["A3 Priya: Test connection"] --> A4{"A4 Connected?"}
        A4 -- "no: message names the cause" --> A5["A5 Ankit fixes it with CVL<br/>or Priya fixes a typo"] --> A3
    end
    subgraph PB["Part B — every time"]
        B1["B1 Meera or Rahul: PAN + date of birth, Next"] --> B2["B2 CVL record fetched"] --> B3{"B3 Validated?"}
        B3 -- "yes" --> B4["B4 Review, Use selected"]
        B3 -- "no" --> B5["B5 Status explained,<br/>continue without KRA"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 Lookup: 'CVL refused the fund's login'"] --> C2["C2 Ankit resets the password at CVL"] --> C3["C3 Priya updates the connection, tests"]
    end
    P0 --> A1
    A4 -- "yes" --> B1
    B2 -. "login refused" .-> C1
    C3 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5 once
    class B1,B2,B3,B4,B5 every
    class C1,C2,C3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Fund registered with CVL | Only a SEBI-registered intermediary has a POS code | The fund, with CVL |
| API user with API key and encryption key | CVL's JSON API logs in with all of them | The fund creates the user; CVL emails the keys |
| CapHive's fixed IP whitelisted for that user | CVL refuses other addresses | The fund's CVL admin adds it by editing the user on CVL's website |
| A passing diagnostic run | Proves login works from our IP before any build is used | CapHive ops run the CVL diagnostic on the CKYC host |
| KRA turned on for the fund | As today | Fund settings |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Ankit | CVL's website (outside CapHive) | Creates the API user, receives the keys, edits the user to whitelist CapHive's IP | — | The IP on the user |
| A1b | Ankit | Secure channel agreed with CapHive | Sends the five values to Priya | — | — |
| A2 | Priya | Admin › KRA connections › New | Picks the fund, enters username, POS code, password, API key, encryption key; environment Live | Checks the formats; stores the secrets encrypted | "KRA connection created. Not tested." |
| A3 | Priya | KRA connection › Test connection | Clicks it | Logs in to CVL through the fixed IP | "Connected" or the cause |
| A4 | — | — | — | A "Connected" connection routes the fund's lookups to CVL | Status "Connected", time of the test |
| A5 | Ankit / Priya | CVL / the connection form | Fixes what the message names | — | Retest from A3 |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | KYC › New (or Rahul from the email link) | Enters PAN ABCDE1234F, date of birth 16/08/1985, Next | Reuse rule first (as today); else logs in to CVL (reusing the day's login), asks which KRA holds the PAN, fetches it | Busy button, then the KRA step |
| B2 | — | — | — | Translates CVL's answer into the same review as today | — |
| B3 | Meera | KRA step | Reads the status | `07` from any KRA = Validated | "Validated (held by NDML)" |
| B4 | Meera | KRA step › Use selected | Keeps or takes each field | Saves the chosen fields, as today | Next step |
| B5 | Meera | KRA step | Status not Validated | No copying, as today | "KRA has a record..., but its status is On Hold" |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | KRA step | A lookup | CVL refuses the login; recorded as "Not Configured", never reused | "KRA isn't working for this fund right now: CVL refused the fund's login. CapHive support has been told." |
| C2 | Ankit | CVL | Resets the API user's password | — | — |
| C3 | Priya | KRA connection › Edit | Enters the new password, Test connection | Stores it; tests | "Connected" |

### What you see

```
Admin › KRA connections › Fund: Example Growth Fund I                         [Test connection]
-------------------------------------------------------------------------------------------
 Route            Direct to CVL                     Environment   Live
 Username         webuser                           POS code      (shown)
 Password         ••••••••  (never shown again)     API key       •••••••• (never shown again)
 Encryption key   ••••••••  (never shown again)
 Status           Connected     tested 16 Dec 2026 11:42 by Priya
 Last message     CVL login OK from the fixed IP
-------------------------------------------------------------------------------------------

KYC › Rahul Mehta › KRA                                             Details > KRA > Review
-------------------------------------------------------------------------------------------
 KRA record for PAN ABCDE1234F         Status: Validated (held by NDML, code 107)
                       Your KYC              KRA
 Name                  (o) Rahul Mehta       ( ) RAHUL K MEHTA
 Permanent address     ( ) (empty)           (o) 12 Lake View, Andheri, Mumbai, Maharashtra, India - 400053
 [Back]  [Continue without KRA data]                                    [Use selected]
-------------------------------------------------------------------------------------------
```

- How `107` reads: first digit = the holding KRA (`0` CVL, `1` NDML, `3` CAMS, `4` Karvy, `6` KFin), last two `07` = Validated.

### What goes wrong

- **Test connection says "CVL refused this IP address (WEBERR-029)".**
  - Why: the fund's API user doesn't have CapHive's fixed IP whitelisted.
  - Fix: Ankit edits the user on CVL's website and adds the IP; Priya clicks Test connection again.
- **Test connection says "CVL refused the login (WEBERR-001)".**
  - Why: username, POS code or password is wrong, the password expired, or the user lacks the access privilege.
  - Fix: Priya re-checks the values; if they are right, Ankit asks CVL which of these it is.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Create the API user, get keys, whitelist the IP on the user | Ankit | Once |
| 2 | Add and test the KRA connection | Priya | Once |
| 3 | Run a KRA lookup | Meera / Rahul | Every KYC |
| 4 | Update the password after a reset or expiry | Ankit, then Priya | When CVL asks |

---

## User Stories

### US-1: Support connects a fund to CVL

**As** CapHive support, **I want** to enter a fund's CVL login and keys and test them,
**so that** the fund's KRA lookups go to CVL directly.

**Acceptance criteria:**
- Admin › KRA connections lists one connection per fund; a second one for the same fund is refused.
- Secrets (password, API key, encryption key) are never shown back; leaving them blank on edit keeps the saved ones.
- Test connection shows "Connected" or a message naming the cause (login refused, IP refused, API key refused,
  encryption key refused, CVL not responding).
- Only CapHive support can open the page.

### US-2: Fund user runs a lookup on a directly connected fund

**As** a fund manager, **I want** the KRA lookup to behave exactly as before,
**so that** nothing about my KYC work changes.

**Acceptance criteria:**
- Same form, same required date of birth, same reuse window, same review, same messages for investor problems.
- No screen mentions CVL, Digio or "direct".

### US-3: Record held by another KRA

**As** a fund manager, **I want** a Validated record held at NDML or CAMS to be usable,
**so that** I can pre-fill the KYC whichever KRA the investor used.

**Acceptance criteria:**
- Code `107` shows "Validated (held by NDML)" and offers field selection.
- Code `103` shows "KRA has a record for PAN ABCDE1234F, but its status is Hold, code 103" and offers nothing to copy.

### US-4: Account problems point at support, not the investor

**As** a fund manager, **I want** a clear message when the fund's KRA account is the problem,
**so that** I don't chase the investor about their PAN.

**Acceptance criteria:**
- Login refused, IP refused, API key refused, password expired or fetching not allowed: the message says the
  fund's KRA account needs CapHive support; the answer is not reused, so the next lookup tries again.
- CapHive support receives an email naming the fund and CVL's error code.

### US-5: Investor from the email link

**As** an investor, **I want** the KRA step from my KYC email link to work the same way,
**so that** I can complete my KYC myself.

**Acceptance criteria:** as US-2, for the investor's own KYC.

---

## UI Behavior

### Admin › KRA connections

```
┌───────────────────────────────────────────────────────────────┐
│  New KRA connection                                         ✕ │
│                                                               │
│  Fund entity      [ Example Growth Fund I          v ]        │
│  Route            Direct to CVL                               │
│  Environment      (o) Live   ( ) UAT                          │
│  Username         [ webuser                         ]         │
│  POS code         [ ••••••                          ]         │
│  Password         [ ••••••••                        ]         │
│  API key          [ ••••••••                        ]         │
│  Encryption key   [ ••••••••                        ]         │
│                                                               │
│                              [Cancel]  [Save]                 │
└───────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- After saving: status "Not tested"; lookups keep going through Digio until a test passes.
- Changing the username, POS code, password or keys resets the status to "Not tested".
- Test connection runs in place and shows the result with the time and who ran it.
- Every create, edit and test is recorded in the audit trail without the secret values.

### KRA step

- Unchanged, except the status line names the holding KRA for a direct lookup ("Validated (held by NDML)").

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| NDML direct (NDML shares its API document only on request) | A later change; request the document now |
| Uploading or modifying KYC records at CVL | Not planned |
| Images and documents from KRA (data only, as today) | Not planned |
| CVL's older SOAP web service | Fallback only if CVL says the JSON API isn't enabled |
| Staging calling live CVL | Only if the fund's CVL admin also adds staging's IP to the user |
| Creating the CVL user or whitelisting the IP | The fund's CVL admin, on CVL's website |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Fund entity | One KRA connection per fund; India region only | — |
| Environment | Live or UAT | Live |
| Username, POS code | Required; up to 100 / 20 characters | — |
| Password | Required on create; blank on edit keeps it | — |
| API key | Required on create | — |
| Encryption key | Required on create; must be a valid AES key (16, 24 or 32 bytes) | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Fund has no KRA connection | Lookup through Digio, as today |
| Connection saved but not tested, or last test failed | Lookup through Digio, as today |
| Connection Connected | Lookup direct to CVL |
| CVL status `x07` from any KRA | Validated, with the holding KRA named |
| CVL status Hold / Rejected / Not available | As today's non-Validated message, with the code |
| CVL `WEBERR-012` (date of birth) | As today: the date of birth doesn't match |
| CVL `WEBERR-027` (PAN format) | As today: KRA says the PAN isn't valid |
| CVL `WEBERR-013` (not allowed to fetch) | Fund's KRA account needs support; support emailed |
| CVL `WEBERR-001`, `-026`, `-029` (login, API key, IP) | Fund's KRA account needs support; support emailed; not reused |
| CVL not responding / timeout | As today: "The KRA registry isn't responding right now..." |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | All funds or per fund? | Per fund: a Connected KRA connection switches that fund; others stay on Digio |
| 2 | Which CVL interface? | The JSON API (V2.6) the fund's keys were issued for; SOAP only as a fallback |
| 3 | Where do calls leave from? | Through the existing CKYC host's fixed IP, as a tunnel; the host never sees logins or investor data |
| 4 | Where are the fund's CVL secrets kept? | In CapHive, encrypted, entered by support in Admin; never in files, email or the code repository |
| 5 | Which statuses count as Validated? | Any KRA's `07`; the holding KRA is shown |
| 6 | Does the KRA service provider setting still apply? | Only to funds on Digio |

Still open, for the design phase:
- How long CVL passwords last before expiring (ask CVL), and whether to warn before expiry.
- The written authorisation from each fund for CapHive to call CVL on its behalf (contracts).

---

## Capabilities

### New Capabilities

- `kyc/kra-connection`: a fund's direct CVL connection — one per fund, secrets stored encrypted and never shown,
  connection test, routing of the fund's lookups, support-only access, audit.

### Modified Capabilities

- `kyc/kra-lookup`: the request requirement (direct lookups send PAN and date of birth to CVL; the service
  provider is required only for Digio funds), "Only Validated KRA records are usable" (any KRA's `07`, holding KRA
  named), and "KRA failures are explained by cause" (CVL's account errors).

---

## Impact

- **KYC lookups:** the KRA call gains a second route; the lookup screens, reuse rules and review are unchanged.
- **Admin:** a new KRA connections page for CapHive support.
- **Fund settings:** "KRA service provider" no longer required for a directly connected fund.
- **CKYC host:** gains a small outbound tunnel limited to CVL's address, so calls leave from its fixed IP.
- **Operations:** a setup runbook for a fund's CVL connection, an email to support on account errors, and the
  CVL diagnostic script kept with the runbook.
- **Security:** the fund's CVL secrets are now held by CapHive, encrypted and audited.

---

## Benefits

1. The first fund on its own CVL account can run KRA lookups again.
2. A failed login names its cause, so it is fixed in one email to CVL instead of a three-way thread.
3. Records held at any KRA can pre-fill a KYC, not only CVL's own.
4. No Digio KRA fee on directly connected funds' lookups.

---

## FAQ

| Question | Answer |
|---|---|
| Who can set up a KRA connection? | CapHive support only. |
| Does the fund have to register again with CVL? | No. It uses its existing POS code and the API user it created. |
| Does CapHive register with CVL? | No. Calls run under the fund's own POS code and user. |
| What changes for fund users and investors? | Nothing visible, except the holding KRA named next to the status. |
| What happens to funds that don't set this up? | Nothing; they stay on Digio. |
| What about KRA answers stored before the switch? | They stay as they are and are read the same way. |
| Can we switch a fund back to Digio? | Yes: remove or disable the connection; lookups go through Digio again. |
| Does this change pricing? | Digio's KRA fee no longer applies to that fund's lookups; any CVL charges are between the fund and CVL. |
| Will NDML work directly? | Not in this change. CVL already returns NDML-held records. |

---

## Design Principle for the Next Phase

- **Translate, don't rebuild.** Turn CVL's answer into the shape the lookup already reads, so screens, messages,
  reuse rules and tests stay as they are. The mapping of CVL's fields (names, addresses, status) is the one piece of
  real work; keep it in one place.
- **Copy the CKYC connection pattern** (admin page, encrypted secret, "blank keeps it", test button, audit,
  India-only) rather than inventing a new one.
- **Keep the provider switch thin:** Digio or CVL now, room for NDML later, no framework.
- **Flagged complexity:**
  - The status-code rule touches existing stored answers; the Digio route must keep reading `007` exactly as today.
  - CVL's login token lasts a day; reuse it per fund and renew on "invalid token", without a new moving part.
  - The tunnel on the CKYC host is a production server change; it must allow only CVL's address.
