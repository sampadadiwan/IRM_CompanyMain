# CKYC 2.0 in CapHive — how it works

> **For:** CapHive operations, customer success, sales, and fund compliance teams. No technical background needed.
> **Engineers:** see the [feature docs index](../../../openspec/changes/archive/2026-12-24-ckyc-2-0-digio/README.md).
> **Not live.** CKYC 1.0 is the live path: CapHive calls CERSAI directly from each fund's own host, with no Digio
> service ([CKYC 1.0 setup](../../operations/ckyc_1_3_setup.md)). This page describes CKYC 2.0 with a Digio service
> that CapHive would host per fund. That service is no longer on our hosts, and its runbook and setup checklist have
> been removed. 2.0 stays in the code, off unless `CKYC_VERSION=2`.
>
> **Status:** built and tested in CapHive. Waiting on Digio's test environment and the first fund going live
> ([where we are](#where-we-are)).

---

## 1. The short version

- **CKYC** is India's central register of KYC records, run by **CERSAI**. If an investor has done KYC with any
  bank, broker or fund, their record is probably there, with a 14-digit **CKYC number**.
- A fund can use it in two ways:
  - **Look up:** download the investor's existing record instead of collecting every document again.
  - **Register:** put a new investor's KYC into the register, so the investor gets a CKYC number.
- CERSAI replaced the old system with **CKYC 2.0**. CapHive's old lookup stopped working.
- Under 2.0, every call to the register must come from software holding **the fund's own keys**, approved by CERSAI.
  CapHive can't make the calls under its own name.
- So **CapHive runs a CKYC server** with a separate copy of **Digio's CKYC 2.0 software** for each fund that wants
  CKYC. CapHive talks to that copy, and the copy talks to CERSAI.
- What the fund's team can now do, from the KYC page:
  1. **Look up** an investor by PAN, get their consent, download the record and fill in the KYC.
  2. **Register** a new individual investor with one click, and get the CKYC number back.
  3. **Update** a registered investor's record when their details change.
- Records downloaded the old way stay on the KYC, marked "Fetched from CKYC 1.0", until a new lookup replaces them.

## 2. Words used in this document

| Word | Meaning |
|---|---|
| **CERSAI** | The government body that runs the CKYC register |
| **CKYC number** | The investor's 14-digit number in the register. Same at every institution |
| **Reporting entity** | An institution registered with CERSAI to use CKYC. Here: **each fund** (fund manager), not CapHive |
| **FI code** | The fund's CERSAI ID. Kept in the fund's CapHive settings |
| **Digio** | The vendor whose CKYC 2.0 software CapHive runs |
| **CKYC server** | CapHive's server in India that runs one copy of Digio's software per fund |
| **Connection** | The CapHive settings that link a fund to its copy on the CKYC server |
| **UAT / Live** | CERSAI's test register and the real one. Every fund goes through UAT first |
| **Certificates / keys** | Digital ID files that prove a request really comes from the fund. The secret half (keys) never leaves the CKYC server. The public half (certificates) is uploaded to CERSAI |
| **RE ID** | A second CERSAI ID for the fund ("reporting entity ID"), used with the FI code |
| **Verifying officer** | The person at the fund who checked the investor's documents. Named on every registration |
| **KRA** | The separate KYC registration agencies for securities markets. Not changed by this work |
| **Consent** | The investor's permission for this fund to download their record (by OTP, signed form or live photo) |

## 3. The big picture

```mermaid
flowchart LR
    classDef people fill:#fff8e1,stroke:#f9a825,color:#000
    classDef caphive fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef outside fill:#fde2e1,stroke:#c62828,color:#000

    T["Fund's KYC team"]:::people
    I["Investor"]:::people
    OPS["CapHive ops"]:::people

    subgraph CH["CapHive (India)"]
        APP["CapHive app<br/>KYC pages, checks, status, notifications"]:::caphive
        subgraph SRV["CapHive CKYC server"]
            C1["Fund A's copy of Digio's software<br/>holds Fund A's keys"]:::caphive
            C2["Fund B's copy<br/>holds Fund B's keys"]:::caphive
        end
    end

    CERSAI["CERSAI<br/>CKYC register"]:::outside
    ES["E-sign provider"]:::outside

    T -- "look up, register, decide" --> APP
    I -- "own KYC page: OTP, live photo" --> APP
    APP -- "for Fund A" --> C1
    APP -- "for Fund B" --> C2
    C1 -- "signed with Fund A's keys" --> CERSAI
    C2 -- "signed with Fund B's keys" --> CERSAI
    CERSAI -- "OTP by SMS / email" --> I
    APP -- "consent form to sign" --> ES
    ES -- "signed form" --> APP
    OPS -- "sets up each fund's copy and connection" --> SRV
```

### What each part is, and why it's there

| Part | What it does | Why it's needed |
|---|---|---|
| **CapHive app** | Everything people see: the KYC page's CKYC card, checks before anything is sent, status, notifications | Teams work where the KYC already is. CapHive also catches mistakes before they reach CERSAI |
| **CapHive CKYC server** | Runs Digio's software, one copy per fund | CKYC 2.0 requires each fund's calls to be signed with that fund's keys, from a server CERSAI has approved |
| **One copy per fund** | Each copy holds one fund's keys and CERSAI login | Digio's software serves one institution at a time. It also keeps each fund's keys and data apart |
| **Digio's software** | Does the encryption, signing and CERSAI's message formats | Building this ourselves would mean following CERSAI's specification ourselves. Digio already maintains it |
| **CERSAI** | Answers searches, sends the investor's OTP, registers records, flags possible duplicates | It is the register |
| **E-sign provider** | Gets the investor's signature on a consent form | Used when the investor has no mobile or email in the register |

**Why not one CapHive login for everyone?** Under CKYC 2.0 the fund is the institution answerable to CERSAI: it
signs up, owns the keys and is billed for its calls. CapHive supplies the software and the server, but it can't
act in the fund's name.

## 4. Who does what

| Who | Does | When |
|---|---|---|
| **Fund's compliance officer** | Registers the fund with CERSAI for CKYC 2.0, uploads the certificates CapHive sends, asks CERSAI to approve CapHive's server address | Once per fund, then yearly certificate renewal |
| **CapHive ops** | Sets up the fund's copy on the CKYC server, adds the connection in CapHive, tests it, switches CKYC on | Once per fund |
| **Fund's KYC team** | Looks up investors, sends consent forms, fills registration details, registers and updates, decides possible duplicates | Day to day |
| **Investor** | Gives consent: reads out an OTP, signs a form, or takes a live photo | Once per fund |
| **CERSAI** | Approves certificates, answers, registers | — |
| **Digio** | Supplies and supports the software | — |

## 5. Setting up a fund (once)

The guide to send a new fund is [CKYC 2.0 on CapHive — what your team needs to do](ckyc_2_0_fund_onboarding.md).

**What the fund ends up with:** its own copy of Digio's software on CapHive's CKYC server, approved by CERSAI, linked
to the fund in CapHive, and CKYC switched on for the fund's KYC team.

**Why it needs a set-up at all:** under CKYC 2.0 the register only answers requests that it can prove come from the
fund itself. So before the first lookup, three things must be true:
1. CERSAI knows the fund (the fund is registered with CERSAI as an institution).
2. CERSAI has the fund's **certificates**, so it can check that each request is really from the fund.
3. CERSAI has approved the **address of the server** the requests come from (CapHive's CKYC server).

**Why it takes time:** steps 1 to 3 are CERSAI's. Registering and approving certificates and the server address
usually take **several days**, and we can't speed them up. CapHive's own part takes about an hour per fund.

### The pieces, in plain words

| Piece | What it is | Who makes it | Why it's needed |
|---|---|---|---|
| **FI code, RE ID, branch and region codes** | The fund's identity at CERSAI | CERSAI, when the fund registers | Every request carries them so CERSAI knows which fund is asking |
| **CERSAI login (consumer key and secret)** | The fund's username and password for CERSAI's system | CERSAI | Digio's software logs in to CERSAI as the fund |
| **Digio access key** | The licence for the fund's copy of Digio's software | Digio, issued to CapHive (CapHive pays Digio) | Digio's software won't run without it |
| **Keys and certificates** (3 pairs: encryption, signing, secure connection) | A **key** is a secret that stays on CapHive's server and is used to sign and encrypt each request. The matching **certificate** is the public half: CERSAI uses it to check the signature | Made on CapHive's server during set-up | Proves a request really came from the fund. The keys never leave the server, so nobody can pretend to be the fund. Valid for **one year** |
| **Server address (IP)** | The fixed internet address of CapHive's CKYC server | CapHive | CERSAI only accepts requests from addresses it has approved |
| **Connection** (a settings record in CapHive Admin) | The link between the fund in CapHive and the fund's copy of Digio's software | CapHive ops | Without it CapHive doesn't know where to send the fund's CKYC requests. See below |
| **Verifying officers** (the fund's own users, tagged **CkycOfficer**) | The people at the fund who check investors' KYC documents and sign off on them | The fund's company admin tags them | CERSAI requires every registration to name the person who verified the investor. See below |

**The connection, in more detail.** CapHive's CKYC server runs a separate copy of Digio's software for each fund
(one copy can only act for one fund, because it holds that fund's keys). The connection is how the CapHive app
finds and uses the right copy. It holds:
- **the copy's address** on CapHive's CKYC server (for example "copy number 1431 on the staging server");
- **the login** the CapHive app uses to talk to that copy (a username and password created in Digio's software);
- **test or live:** whether the copy points at CERSAI's test register (UAT) or the real one (Live);
- **the 3 certificates** and the fund's CERSAI codes, kept so CapHive ops can download the certificates again and be
  warned before they expire.

It also has a **Test connection** button: CapHive sends one harmless search through the copy to CERSAI and shows
whether it worked, or what is wrong in plain words. CapHive won't switch CKYC on for the fund until this says
**Connected**. Only CapHive's own administrators can see or change connections; fund users never do.

**Verifying officers, in more detail.** When a fund registers an investor with CKYC, CERSAI records who at the fund
verified the investor's documents (the in-person or video check, the "original seen and verified" step). Each
registration must carry that person's name, designation (job title), employee code and their own CKYC number
(officers must themselves be in the CKYC register). So:
- officers are the fund's own CapHive users: a **company admin** adds the tag **CkycOfficer** on the user's page and
  fills in the three CKYC fields shown there (designation, employee code, the officer's 14-digit CKYC number);
- when the fund's team fills in a KYC's CKYC details, they **pick the officer** from the fund's active users with
  that tag instead of typing the details every time;
- someone who leaves is simply deactivated (or untagged) and stops being offered; a KYC that had picked them asks
  for an officer again. Registrations already sent keep the officer they were sent with;
- only a company admin can add or remove the tag or change those fields: an employee editing their own profile
  can't make themselves an officer.

Until an officer is picked, the CKYC details form lists "Verifying officer is missing"; an officer without a CKYC
number shows "Officer [name] has no CKYC number on their user profile". Either way, registration waits.

### Two rounds: test first, then live

CERSAI runs a **test register (UAT)** with dummy records, and the **real register (Live)**. Every fund goes through
both:
- **Round 1, UAT, on CapHive's staging site.** The fund's test login is set up on the staging CKYC server, and the
  team tries everything (look up, OTP, register) with test records. Nothing touches real investors.
- **Round 2, Live, on CapHive's production site.** The same steps with the fund's live login, on the production
  CKYC server. Only then is CKYC switched on for the fund's real KYCs.

Each round has its own certificates and its own server address to approve, because staging and production are
separate servers.

### Step by step (each round)

| # | Who | What they do | Why | Typical time |
|---|---|---|---|---|
| 1 | Fund's compliance officer | Registers the fund with CERSAI for CKYC 2.0 (UAT first, then Live) and gets the codes and CERSAI login | The fund is the institution answerable to CERSAI | CERSAI's timeline, days to weeks |
| 2 | Fund's compliance officer | Sends CapHive the codes and the CERSAI login, **through a secure channel, never plain email** (CapHive gets the Digio access key from Digio) | CapHive needs them to set up the fund's copy | Same day |
| 3 | CapHive ops | Sets up the fund's copy on the CKYC server. The software creates the 3 key pairs there | Keys must be made where they will be used, so they never travel | About an hour |
| 4 | CapHive ops | Sends the fund the 3 **certificates** (not the keys) and the server's address | CERSAI needs the certificates and the address from the fund | Same day |
| 5 | Fund's compliance officer | Uploads the certificates on CERSAI's portal and asks CERSAI to approve the server address | Only the fund can do this on CERSAI's portal | Minutes, then CERSAI's review: **usually several days** |
| 6 | CapHive ops | Adds the fund's **connection** in CapHive Admin and clicks **Test connection**. CapHive sends one test search through the fund's copy to CERSAI | Proves the whole path works: app, the fund's copy, CERSAI, the certificates and the address | Minutes |
| 7 | CapHive ops | When the test says **Connected**: switches on **Enable CKYC** (the fund's company admin tags its verifying officers) | CapHive refuses to switch CKYC on until the connection is Connected | Minutes |
| 8 | Fund's KYC team and CapHive | Round 1 only: try lookups, consent and a registration with CERSAI's test records | Catch problems before real investors | A day or two |

### What it looks like (round 1, UAT on staging)

```mermaid
sequenceDiagram
    autonumber
    actor F as Fund's compliance officer
    actor O as CapHive ops
    participant S as CapHive CKYC server (staging)
    participant C as CERSAI test register
    participant A as CapHive app (staging)

    F->>C: Register the fund for CKYC 2.0 (UAT)
    C-->>F: FI code, RE ID, codes, CERSAI login
    F->>O: Codes, CERSAI login (securely)
    O->>S: Set up the fund's copy
    Note over S: 3 key pairs created here, keys never leave
    S-->>O: 3 certificates (public halves)
    O->>F: 3 certificates and the server's address
    F->>C: Upload certificates, ask to approve the address
    Note over C: CERSAI reviews, usually several days
    C-->>F: Approved
    O->>A: Add the connection, click Test connection
    A->>S: Test search
    S->>C: Test search, signed with the fund's keys
    C-->>S: Answer (found or not found, both are fine)
    S-->>A: Answer
    A-->>O: Connected
    O->>A: Switch on CKYC
    Note over F,A: Round 1 ends with test lookups and registrations on staging
```

**Round 2 (Live)** repeats the same steps on CapHive's **production** site with the fund's **live** CERSAI login
and the production server's address. After it says **Connected**, CapHive switches CKYC on and the fund's team can
use it on real KYCs.

### What CapHive needs from the fund (checklist)

- [ ] FI code, RE ID, branch code, region code (UAT and Live)
- [ ] CERSAI login: consumer key and secret (UAT and Live), sent securely
- [ ] Verifying officers: which of the fund's users, with their designation, employee code and CKYC number (the fund's company admin tags them **CkycOfficer**)
- [ ] Someone at the fund who can log in to CERSAI's portal to upload certificates and request address approval
- [ ] A few test investors (UAT) for round 1

### What the fund gets from CapHive

- The 3 certificates and the server address for each round
- A confirmation when the connection is **Connected** and CKYC is switched on

### Common hold-ups

| Symptom | Usual cause | Who fixes it |
|---|---|---|
| Test connection: "Waiting for CERSAI to approve the mTLS certificate" | CERSAI hasn't approved the certificates or the address yet | Fund chases CERSAI |
| Test connection: "The API login for this fund's CKYC service was refused" | CapHive's login to the fund's copy is wrong | CapHive ops |
| Test connection: "CapHive's CKYC service for this fund is not responding" | The fund's copy isn't running | CapHive ops |
| Enable CKYC refused: "CKYC needs a tested Live connection first" | The connection isn't Connected (or, on production, is still UAT) | CapHive ops |

### Every year: renewing certificates

Certificates are valid for one year. CapHive ops get an email **30 days before** one expires. Renewal repeats steps 3
to 6: new keys and certificates on the server, the fund uploads the new certificates to CERSAI, CapHive tests the
connection again. Plan it early: CERSAI's approval can take days, and lookups stop if a certificate expires.

## 6. Looking up an investor

**What:** download the investor's existing CKYC record and fill in the KYC from it.
**Why:** saves collecting and checking documents again, and the data is already verified.
**Where:** on the KYC page, **KYC Actions → Fetch CKYC Data**. The investor can also do it from their own KYC page.

```mermaid
sequenceDiagram
    autonumber
    actor T as Fund's KYC team
    participant A as CapHive app
    participant S as Fund's copy on CKYC server
    participant C as CERSAI
    actor I as Investor

    T->>A: Fetch CKYC Data (uses the KYC's PAN)
    A->>S: Search this PAN
    S->>C: Search
    C-->>A: Found: name and KYC date
    Note over A,C: From here on, every call to CERSAI also goes through the fund's copy
    alt Investor already gave this fund consent
        A->>C: Download (no OTP needed)
        C-->>A: Full record
    else First time for this fund
        A->>C: Ask for the record
        C->>I: OTP by SMS and email
        I-->>T: Tells the team the OTP
        T->>A: Enter OTP
        A->>C: Download with OTP
        C-->>A: Full record
        Note over A: Consent is now on file for this fund
    end
    A-->>T: Side-by-side comparison
    T->>A: Select CKYC Data
    Note over A: KYC filled in, CKYC number saved
```

**What the team sees along the way:**
- **Several records for one PAN:** CapHive lists them (name, father or spouse, age) and the team picks the
  investor's own. No OTP is sent until then.
- **Not found:** "No CKYC record was found for PAN …". Fill in the KYC by hand, and register it later (section 7).
- **Mobile or email:** the OTP screen shows both (masked). The team picks where the investor received it.
- **OTP limits:** 3 OTPs per person per 30 minutes, at least 90 seconds apart. CERSAI charges per call, so the
  limits keep costs and spam down.
- **Second lookup:** once consent is on file, any KYC of the same person at the same fund downloads without an
  OTP.
- **Looking up again:** if the KYC already has CKYC data (including an old 1.0 record), the menu shows **View CKYC
  Data** instead. Open it and click **Re-fetch CKYC Data**.

### When there's no OTP: other ways to give consent

Some records have no mobile or email, so CERSAI can't send an OTP.

| Way | Who | What happens | Why it exists |
|---|---|---|---|
| **Signed consent form** | The team clicks **Send consent form to investor**. The investor e-signs | CapHive makes the form in CERSAI's layout and sends it through the fund's usual e-sign. When it's signed, the record downloads by itself and the team is notified | Works for anyone with an email for e-signing |
| **Uploaded form** | The team uploads a form the investor signed on paper (tag "CKYC Download Consent"), then **Use uploaded form** | Downloads straight away | For investors who sign on paper |
| **Live photo** | **The investor only**, on their own KYC page, with a phone or laptop camera | CERSAI compares the photo with the one in the register | Fastest, but only the investor themself may do it, never the fund or CapHive support |

All three need the investor's **date of birth** on the KYC (CERSAI checks it). The e-signed form also needs the
investor's email for e-signing. When a signed form downloads the record, the team member who sent it sees an
on-screen alert. They then open the CKYC data and click **Select CKYC Data**.

## 7. Registering a new investor

**What:** send a verified KYC to CERSAI so the investor gets a CKYC number.
**Why:** funds are required to upload KYC records of new investors to CKYC.
**Important:** this is **not instant**. CERSAI processes registrations in the background, usually within a few hours.
CapHive keeps checking and tells the person who registered.

```mermaid
sequenceDiagram
    autonumber
    actor T as Fund's KYC team
    participant A as CapHive app
    participant S as Fund's copy on CKYC server
    participant C as CERSAI

    T->>A: Edit CKYC details (address codes, documents, officer)
    A-->>T: "Ready to register" or a list of what's missing
    T->>A: Register with CKYC
    Note over A: Checks again: KYC verified, details complete,<br/>documents small enough, nothing already in progress
    A->>S: Send registration with documents
    A-->>T: "Sending to CKYC", then "Submitted, awaiting registry"
    S->>C: Upload
    Note over C: CERSAI processes it, minutes to hours
    loop Every 5 minutes, less often over time
        A->>S: Any news?
        S-->>A: Status
    end
    alt Registered
        A-->>T: Bell and email "CKYC registration complete", CKYC number on the KYC
    else Rejected
        A-->>T: Reason shown, team clicks Fix and resubmit
    else Possible duplicate
        A-->>T: Decide which record it is (section 8)
    end
```

**Before the click:** the **CKYC details** page asks for what CERSAI needs and the KYC doesn't hold:
- CERSAI's district codes, filled in from the pincode where possible;
- the photo, PAN card and address proof, picked from the KYC's documents. Together with a signed declaration, if
  one is uploaded, they must be **under 440 KB** (CERSAI allows 500 KB, and 60 KB is kept for the undertaking);
- the fund officer who verified the investor.

Documents must be **JPG, PDF or TIFF** files (CERSAI's formats). For an Aadhaar proof of address, CapHive keeps
and sends only the **last 4 digits**. A value the team clears on the form stays cleared: CapHive only pre-fills
fields that were never saved.

It lists **every** problem at once, so the team fixes them in one go, not one rejection at a time.

**Attached automatically:** CERSAI's undertaking template (added by Digio's software). A declaration signed by the
investor is added only if the team uploaded one with the tag "CKYC Declaration".

### What the status means

The CKYC card on the KYC shows the status. The KYC list has a **CKYC** column and a filter, e.g. "Not registered"
for verified KYCs not yet sent.

| Status | Means | Who acts |
|---|---|---|
| **Not registered** | Never sent | Team: fill CKYC details, Register |
| **Sending to CKYC** | Just clicked; CapHive is sending it in the background | Nobody: refresh in a minute |
| **Waiting to send** | CapHive couldn't reach the CKYC server; it keeps trying by itself (5 tries over about 75 minutes) | Nobody, unless it turns Failed |
| **Submitted · Awaiting registry** | With CERSAI | Nobody: wait for the notification |
| **Possible duplicate** | CERSAI thinks the person may already exist | Team: decide before the date shown (section 8) |
| **Registered** | Done. The CKYC number shows on every KYC with this PAN | — |
| **Updated** | CERSAI accepted an update (the card may say "No changes to send") | — |
| **Rejected** | CERSAI refused it, with a reason (e.g. wrong district) | Team: fix, **Fix and resubmit** |
| **Failed** | Couldn't be sent after retries, or no decision in time | Team: **Resubmit**. Tell CapHive support if it repeats |

The investor sees only "Under review by the fund", then their CKYC number.

## 8. Possible duplicates and updates

**Possible duplicate.** **What:** CERSAI pauses a registration because the person may already be in the register.
**Why:** one person must have only one CKYC record.

```mermaid
sequenceDiagram
    autonumber
    participant C as CERSAI
    participant A as CapHive app
    actor T as Fund's KYC team

    C-->>A: Possible duplicate, with candidate records
    A-->>T: Card shows "Possible duplicate, decide by" a date
    T->>A: Review possible duplicates
    Note over T: Compares our investor (top row) with each candidate:<br/>photo, name, father or spouse, age, match %
    alt It's one of them
        T->>A: This one
        A->>C: Same person
        C-->>A: Registered with the existing CKYC number
    else None of them
        T->>A: None of these, register as new
        A->>C: Different person
        C-->>A: Registered with a new CKYC number
    end
```

- **15 days** to decide. After that it turns Failed and must be resubmitted.
- Sometimes CERSAI decides by itself that it's the same person. CapHive shows "Matched to an existing registry
  record", and nobody needs to act.
- The other people's photos are deleted once the team decides. They are other people's data.

**Updating a record.** **What:** when a registered investor's details change (say, a new address), the team
re-verifies the KYC and clicks **Update CKYC record**. **Why:** the register must stay current.
- If two KYCs of the same person disagree, CapHive shows the differences side by side first, and sends the most
  recently changed one.
- If nothing changed, the card shows "No changes to send". (How CERSAI words this is still to be confirmed with
  Digio. Until then it may simply show "Updated".)

## 9. One person, several KYCs

CERSAI keeps **one record per person** (or per company), not one per KYC. So CapHive groups a fund's KYCs by PAN:
one consent, one registration and one CKYC number per person at each fund.

```mermaid
flowchart LR
    K1["KYC 1 · Sourav, individual"] --> A["Sourav's CKYC record<br/>one consent, one registration, one number"]
    K2["KYC 2 · Sourav and wife, joint<br/>(first holder Sourav)"] --> A
    K3["KYC 3 · Sourav's company"] --> B["The company's own record<br/>look up now, register later"]
    K2 -. "not yet: needs the wife's PAN" .-> W["Wife's own record"]
```

- **At another fund**, Sourav is the same CERSAI record, but that fund asks for his consent separately. Consent is
  per fund.
- **A wrong PAN corrected on a KYC** moves that KYC to the right person automatically.

## 10. When something goes wrong

| What the team sees | What it means | What to do |
|---|---|---|
| "The CKYC registry isn't responding right now…" | The CKYC server or CERSAI is down or slow | Try again in a few minutes. Registrations retry by themselves |
| "CKYC is not available for this fund right now. Please contact support." | The fund's connection stopped working (e.g. login refused). CapHive ops get an email at the same time | CapHive ops fix the connection and test it |
| "That OTP is not correct…" | Wrong OTP | Check it with the investor |
| "Too many OTP requests for this PAN…" or "Please wait N seconds before requesting another OTP." | OTP limit reached (3 per person in 30 minutes, 90 seconds apart) | Wait for the time shown |
| "Documents are too large for the registry…" | Over 440 KB together | Replace the biggest scans with smaller ones |
| "Pincode … is not in a … district" | Address codes don't match CERSAI's list | Fix state, district or pincode |
| Card on **Waiting to send**, then **Failed** after about 75 minutes | The CKYC server was down | **Resubmit**. Tell CapHive support if it happens again |
| Ops email "CKYC mtls certificate for Fund A expires …" (or encryption / signing) | Yearly renewal due | Ops and the fund renew (section 5) |

## 11. Not in this release

- **Registering or updating companies, trusts, LLPs and partnerships.** Lookup works; registration comes later.
- **Joint holders beyond the first holder:** CapHive doesn't hold their PANs as separate fields yet.
- **Bulk** lookup or registration from a file.
- **Notices when another institution changes the investor's record.** Digio sends these, but CapHive doesn't read
  them yet.
- Search by anything other than PAN.
- No change to **KRA**.

## 12. Costs

- **CERSAI and Digio charge per search, download and registration.** These go to each fund under its own agreement.
  To be confirmed with the business.
- **CapHive's cost:** one CKYC server per India environment (staging and production), shared by all funds. Each
  fund adds a small copy of Digio's software on it.

## Where we are

| Step | Status |
|---|---|
| Connections, lookup, consent options, registration details, register and track, duplicates and updates | **Built and tested** (190 automated scenarios, against a stand-in for Digio's software, not the real one) |
| CKYC server setup scripts | **Built**, not yet run |
| Trial against Digio's test environment | **Waiting** for Digio's test credentials. An earlier set was shared insecurely, so Digio must issue new ones first |
| End-to-end test on staging | Plan removed with the Digio hosting docs |
| Live photo on a real phone | To be checked during the staging test |
| First fund live | After staging sign-off and CERSAI's Live approval |

### Known limits today

- CapHive isn't told when another institution changes an investor's record at CERSAI (section 11).
- CapHive ops aren't alerted automatically when a fund's status checks keep failing. They see it only if someone
  reports it.
- If CapHive ever fails over to its backup region, CKYC stops until a CKYC server is set up there and CERSAI
  approves its address.
- The full list, with owners, is in the
  [feature README](../../../openspec/changes/archive/2026-12-24-ckyc-2-0-digio/README.md#open-items-before-go-live).

## Questions still open with Digio

- [ ] Can one copy of the software serve several funds, or must it be one per fund?
- [ ] Is the duplicate-decision step allowed with the same login as everything else?
- [ ] Is the OTP the same on mobile and email?
- [ ] How does CERSAI report an update that changed nothing?
- [ ] Must the fund digitally sign the undertaking?
- [ ] How long does an investor have to sign the consent form?
- [ ] Pricing per call, and is billing per fund?

## Decisions made while building (please confirm)

These were taken without a business decision so the build could continue. Each can be changed. The numbers match
the full list in the [design](../../../openspec/changes/archive/2026-12-24-ckyc-2-0-digio/design.md#assumptions).

| # | Decision | Why | If the business disagrees |
|---|---|---|---|
| A1 | One copy of Digio's software per fund | Digio's set-up holds one institution's keys | If Digio can serve several, funds share one copy |
| A9 | CapHive pays Digio for each fund's copy (confirmed 2026-12-03); any CERSAI charges are the fund's | The fund is CERSAI's institution; Digio is CapHive's supplier | Business to confirm CERSAI's side |
| A17 | Only CapHive super users can add or change a fund's connection | It holds logins | Allow support staff |
| A4 | Looking up needs the **KYC create** right; editing CKYC details needs **KYC update**; registering, updating and deciding duplicates need **KYC approve** | Registration is a compliance act | Change the permission |
| A31 | Verifying officers are the fund's own users tagged CkycOfficer, set by its company admin | The register needs one per record; no second list to keep in step | A separate list kept by CapHive |
| A12 | A search for the same person is reused for 15 days | Saves a paid call | Always search again |
| A29 | Only the investor can do the live photo, never the fund or CapHive support signed in as them | The photo must be the investor's own | — |
| A37 | The photo, PAN, address proof and any declaration must be under 440 KB together | CERSAI's 500 KB cap keeps room for the undertaking | Shrink images automatically |
| A36, A6 | CERSAI's undertaking template is attached by Digio's software, unsigned | Signing requirement unknown | Add the fund's digital signature |
| A35 | If the CKYC server can't be reached, CapHive tries 5 times over about 75 minutes, then shows Failed | Outages are usually short | Retry for longer |
| A38 | A KYC that was sent to CKYC can't be deleted | It's the record of what went to CERSAI | Allow it, keep the record elsewhere |
| A43 | Only the person who clicked Register is notified of the result | They're the one waiting | Notify all KYC approvers |
| A45 | An update is sent from the most recently changed verified KYC of the person | KYCs don't record when they were verified | Let the team choose |
| A47 | Other people's photos from a possible duplicate are deleted after the decision | They're other people's data | Keep them for audit |
| A48 | 15 days to decide a possible duplicate (or what CERSAI says) | CERSAI's window | — |
| A51 | An old CKYC 1.0 download stays on the KYC until a 2.0 lookup replaces it | Nothing is lost before the fund is connected | — |
| A52 | A registration counts as done only when CERSAI's answer includes the CKYC number | Otherwise it could be sent twice | — |
| A53 | Staging uses CERSAI's test register through a staging-only setting | Staging can't use the real register | — |
| A56 | KYCs whose PAN field holds a foreign tax id are left out of CKYC | CKYC only knows Indian PANs | — |
| A54 | Each fund's test round (UAT) happens on CapHive's staging site; production only ever holds the fund's Live set-up | Production refuses test connections for real work | Allow UAT on production per fund |
