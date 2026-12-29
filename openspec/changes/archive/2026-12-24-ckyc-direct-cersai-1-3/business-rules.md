# CKYC Lookups Direct to CERSAI (API v1.3) — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Connection — Phase 2](#1-connection--phase-2)
- [2. Lookup — Phase 3](#2-lookup--phase-3)
- [3. Sealing and opening — Phase 1](#3-sealing-and-opening--phase-1)
- [4. Certificates and expiry — Phase 4](#4-certificates-and-expiry--phase-4)
- [5. Tunnel — Phase 3](#5-tunnel--phase-3)
- [6. Access, isolation and budgets — Phases 2–3](#6-access-isolation-and-budgets--phases-23)
- [Existing CKYC 1.0 scenarios](#existing-ckyc-10-scenarios)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G3["3 Sealing and opening<br/>(X rows in phases 2–3)"]
    end
    subgraph P2["Phase 2"]
        G1["1 Connection"]
        G6a["6 Access"]
    end
    subgraph P3["Phase 3"]
        G2["2 Lookup"]
        G5["5 Tunnel"]
        G6b["6 Budgets"]
    end
    subgraph P4["Phase 4"]
        G4["4 Certificates"]
    end
    G1 --> CC["CC ckyc-connection"]
    G4 --> CC
    G3 --> CL["CL ckyc-1-0-lookup"]
    G2 --> CL
    G5 --> CL
    G5 --> CC
    G6a --> D["design Security"]
    G6b --> D
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run
  across the whole file.
- **Spec scenario** column: `CC: <scenario>` = `kyc/ckyc-connection`, `CL: <scenario>` =
  `kyc/ckyc-1-0-lookup`. A `—` row proves a design decision (named in brackets), not a spec scenario.
- Every scenario's name starts with its ID: `Scenario: E12 Resend repeats its number`.
- Times are IST (Asia/Kolkata). Request numbers are 8 digits, zero-padded.
- CERSAI is played by `features/support/cersai_ckyc_fake.rb` with test keys. No real CERSAI, FI code
  or key appears in a feature.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| CapHive super user | Priya | Admin access to CKYC connections |
| Fund entity | Acme Capital | FI code `IN13819`, India |
| Second fund entity | Beta Ventures | FI code `IN20001`, India; for isolation and the CERSAI alert |
| Fund user | Meera | Acme Capital employee with KYC rights |
| Other fund's admin | Anil | Beta Ventures admin |
| Investor KYC | Rahul Mehta | Individual, PAN `ABCDE1234F`, mobile `98200 12345`, DOB 16 Aug 1985 |
| CKYC records | Rahul's | Reference `INHELN17011111`, masked number `XXXXXXXXXX5555`; a second record `INHELN22222222` where stated |
| Company KYC | Lakeview Traders Pvt Ltd | Non-individual, PAN `AAACL1234K`, incorporated 14 Jun 2011 |
| Fund test key pair | acme-test | RSA 2048; certificate valid until 07 Dec 2028 |
| Other key | stray-test | RSA 2048, not matching acme-test's certificate |
| CERSAI test key pair | cersai-test | Played by the fake; its certificate stands in for `config/ckyc/cersai_uat.cer` / `cersai_live.cer` |
| Clock | — | 16 Dec 2026 11:39:58 IST unless a row says otherwise |
| Connection (default) | Acme Capital | Live, key + cert acme-test, Connected, CKYC enabled, last request number 0 |

---

## 1. Connection — Phase 2

Feature: `features/kyc/ckyc_direct_connection.feature`

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Create a connection | Acme Capital, no connection | Priya saves UAT, key + cert acme-test | Saved, "Not tested", signing key "••••••••" | CC: Create a connection | ckyc_direct_connection |
| H2 | UAT test passes on "No records found" | H1 saved | Priya clicks Test connection; testbed answers signed "No records found" | "Connected", test time recorded; the call went to the testbed address | CC: Test passes | ckyc_direct_connection |
| H3 | Live test passes on a record | Live connection, Not tested | Test connection; live answers one signed record | "Connected"; the call went to the live address | CC: Test passes | ckyc_direct_connection |
| H4 | Replacing key and certificate | Connected connection | Priya replaces key + cert with a new matching pair | "Not tested"; Security Events shows "CKYC connection changed" with change "signing_key" | CC: Replacing the signing key needs a new test | ckyc_direct_connection |
| H5 | Blank key on edit keeps it | Connected connection | Priya saves the form with the key field blank | Key unchanged; the next test is signed with acme-test and passes | CC: Blank key on edit keeps it | ckyc_direct_connection |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Secrets never shown back | Saved connection | Priya opens show, edit, the record's JSON, its audit | Key masked with "Replace"; not in any page, JSON or audit; no field for a CERSAI consumer secret | CC: Secrets are never shown back | ckyc_direct_connection |
| E2 | Switching environment resets | Connected UAT | Priya switches to Live | "Not tested" | CC: Switching environment needs a new test | ckyc_direct_connection |
| E3 | Old Digio fields ignored | Connection that still holds a service URL and API login from before | Test connection | Only CERSAI's address is called; the service URL is not | — (D1, D6) | ckyc_direct_connection |
| E4 | Key with Windows line endings | acme-test PEM with CRLF line endings | Priya saves it | Saved; test passes | — (D3) | ckyc_direct_connection |
| E5 | Each test takes the next number | Last number 0 | Priya tests twice | Request numbers `00000001` then `00000002` | — (D7) | ckyc_direct_connection |
| E6 | Test allowed before CKYC is enabled | Not tested, CKYC off | Test connection | The test runs and records its result | — (card ①) | ckyc_direct_connection |
| E7 | Development scrub empties the key | Saved connection | `DevPiiScrubber` runs | `signing_private_key` empty; the certificate kept | — (Security 21) | ckyc_direct_connection |
| E8 | Fund name with HTML shown as text | Entity named `<b>Acme</b>` | Priya opens the connection | Shows `<b>Acme</b>` literally | — (Security 23) | ckyc_direct_connection |
| E9 | Connection from before, without a key | Connected connection saved before this change, no signing key | Meera clicks Next on a CKYC lookup | "CKYC isn't set up for this fund yet."; no call; the connection page shows the key as missing | — (D1) | ckyc_direct_connection |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Key and certificate don't match | — | Priya saves key stray-test, cert acme-test | "The signing key does not match the signing certificate" | CC: Key and certificate don't match | ckyc_direct_connection |
| X2 | No key | — | Saves a new connection with a cert only | "A CKYC connection needs the fund's signing key and certificate" | CC: Connection without a key | ckyc_direct_connection |
| X3 | No certificate | — | Saves a new connection with a key only | Same message | CC: Connection without a key | ckyc_direct_connection |
| X4 | Unreadable key | — | Saves a passphrase-protected PEM | "The signing key could not be read" | — (D3, Security 7) | ckyc_direct_connection |
| X5 | Expired certificate | Cert expired 01 Dec 2026 | Saves it | "The signing certificate has expired" | — (proposal Validation Rules) | ckyc_direct_connection |
| X6 | Entity without an FI code | FI code blank | Priya creates a connection | "Set the entity's FI code first" | CC: Entity without an FI code | ckyc_direct_connection |
| X7 | Second connection refused | Acme already has one | Priya creates another | "This entity already has a CKYC connection" | CC: Second connection refused | ckyc_direct_connection |
| X8 | Test: IP not configured | UAT | Test; "Please configure your IP address." | Failed: "CERSAI doesn't accept CapHive's IP for this fund yet. The fund's CKYC admins must register it on the CKYC portal and approve it." + CERSAI's text in brackets | CC: Test fails on the IP | ckyc_direct_connection |
| X9 | Test: IP mismatch | UAT | Test; "The given IP does not match with the institution's registered IP." | Same message + text | CC: Test fails on the IP | ckyc_direct_connection |
| X10 | Test: signature | UAT | Test; "Digital signature cannot be verified" | Failed: "CERSAI couldn't verify the fund's signature. Check that the certificate approved on the CKYC portal is the one on this connection." + text | CC: Test fails on the signature | ckyc_direct_connection |
| X11 | Test: public key missing | UAT | Test; "Public key not available in the server. Please upload key" | Same as X10 | CC: Test fails on the signature | ckyc_direct_connection |
| X12 | Test: FI code | UAT | Test; "Institution does not exists" | Failed: "CERSAI doesn't recognise the fund's FI code" + text | CC: Test fails on the FI code | ckyc_direct_connection |
| X13 | Test: clock | UAT | Test; "Time difference should be less than 5 minutes" | Failed: "CERSAI refused the request time. CapHive's server clock needs checking." | CC: Test fails on the clock | ckyc_direct_connection |

---

## 2. Lookup — Phase 3

Feature: `features/kyc/ckyc_direct_lookup.feature`. Default: Acme Capital's Connected Live connection.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | One record found | CERSAI holds Rahul's record | Meera enters PAN `ABCDE1234F`, mobile `98200 12345`, Next, Continue to CKYC | "An OTP has been sent by CKYC to the investor's registered mobile ••••••2345" | CL: One record found | ckyc_direct_lookup |
| H7 | Calls go straight to CERSAI live | H6 | The search and OTP run | Both went to CERSAI's live v1.3 addresses; no Digio address called | CL: Calls go straight to CERSAI | ckyc_direct_lookup |
| H8 | OTP requested with the reference id | Search found `INHELN17011111` | The OTP is requested | CERSAI's download asked for `INHELN17011111` with auth factor `03` `9820012345` | CL: OTP requested with the reference id | ckyc_direct_lookup |
| H9 | Right OTP | OTP pending | Meera enters `482913`, Submit | "CKYC Data found for PAN: ABCDE1234F"; comparison offers Select CKYC Data | CL: Right OTP | ckyc_direct_lookup |
| H10 | Downloaded record compared | CERSAI returns "RAHUL K MEHTA", DOB `16-08-1985`, perm `12 Lake View`, `Andheri`, `Mumbai`, state code `MH`, PIN `400053` | Download completes | Comparison shows "RAHUL K MEHTA", "16-08-1985", "12 Lake View, Andheri, Mumbai, Maharashtra, 400053" beside the KYC's values | CL: Downloaded record compared | ckyc_direct_lookup |
| H11 | Several records | CERSAI holds `INHELN17011111`, `INHELN22222222` | Meera clicks Next | Choice screen lists both with photo, name, father's name, age, masked number, KYC date; 0 OTPs sent | CL: Several records from a search | ckyc_direct_lookup |
| H12 | Record picked | H11 | Meera picks `INHELN22222222`, Send OTP to this record | 1 download for `INHELN22222222`; OTP screen shown | CL: Record picked | ckyc_direct_lookup |
| H13 | Fund setup refused | CERSAI answers "The given IP does not match with the institution's registered IP." | Meera clicks Next | "CKYC isn't working for this fund right now because of its CKYC setup. CapHive support has been told. Continue with KRA data if you have it, or fill the KYC by hand." + text; one email "CKYC setup refused for Acme Capital" to ops with no PAN | CL: Fund setup refused | ckyc_direct_lookup |
| H14 | Resend | OTP sent 11:40:00 | Resend at 11:42:00; CERSAI "OTP re-sent successfully to registered Mobile number XXXXXX2345. Remaining attempts= 1" | "The OTP was sent again to ••••••2345."; 1 OTP left | CL: Resend | ckyc_direct_lookup |
| H15 | Full lookup | One record | Search → OTP → right OTP | Exactly verify, download, ValidateOTP were called, in that order | CL: Full lookup | ckyc_direct_lookup |
| H16 | Call log without secrets | H15 | Open the KYC's CKYC call log | Each step's request details and CERSAI's answer are there; no signing key, session key, signature or encrypted payload | CL: No secret in the call log; CL: Call log kept | ckyc_direct_lookup |
| H17 | Company KYC | Lakeview Traders, DOI 14 Jun 2011, one record | Meera starts the lookup | No OTP; download with auth factor `01` `14-06-2011`; record on review | CL: Company KYC | ckyc_direct_lookup |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E10 | Request numbers never repeat | Last number 0 | 2 searches and 3 downloads on 16 Dec, 1 search on 17 Dec | 6 different numbers, `00000001`–`00000006` | CL: Request numbers never repeat | ckyc_direct_lookup |
| E11 | OTP validation repeats its number | Download asked for the OTP with `00000042` | Meera enters the OTP | ValidateOTP carries `00000042` | CL: OTP validation repeats its download's number | ckyc_direct_lookup |
| E12 | Resend repeats its number | Download `00000042` pending | Resend | ValidateOTP with empty OTP carries `00000042`; no new number taken | — (D7) | ckyc_direct_lookup |
| E13 | Funds count separately | Acme at 5, Beta at 0 | Beta searches | Beta's number `00000001`; Acme still 5 | — (D7) | ckyc_direct_lookup |
| E14 | Counter wraps after 8 digits | Acme at 99,999,999 | A search | Number `00000001` | — (D7) | ckyc_direct_lookup |
| E15 | Unsigned error only picks the message | CERSAI answers unsigned "The given IP does not match…" with no investor data | Meera clicks Next | Setup message + CERSAI's text in brackets; nothing else from the answer used | CL: Unsigned error answer only chooses the message | ckyc_direct_lookup |
| E16 | No mobile line | 2 records | Choice screen | Neither record shows a mobile line or "No mobile on record" | CL: No mobile line | ckyc_direct_lookup |
| E17 | Two records, no OTP | 2 records | Meera clicks Next | "CKYC has 2 records for PAN ABCDE1234F. Choose the investor's record to send the OTP."; 0 downloads | CL: Two records | ckyc_direct_lookup |
| E18 | Mobile normalised | Mobile entered `+91 98200 12345` | OTP requested | Auth factor value `9820012345` | — (card ④) | ckyc_direct_lookup |
| E19 | Codes mapped | Perm state `MH`, country `IN`; corr state `ZZ` (unknown), country `AE` | Download completes | Perm "Maharashtra", "India"; corr state `ZZ`, country `AE` kept as codes | — (card ⑧) | ckyc_direct_lookup |
| E20 | Too soon | OTP sent 30 s ago | Meera clicks Resend | "An OTP was sent a moment ago. Please wait … seconds before requesting another."; CERSAI not called | CL: Too soon | ckyc_direct_lookup |
| E21 | Fourth OTP | 3 OTPs sent in the last 30 minutes | Meera asks again | "Too many OTP requests for this PAN. …"; CERSAI not called | CL: Fourth OTP | ckyc_direct_lookup |
| E22 | Refresh on the OTP screen | OTP sent 1 minute ago | Refresh | "An OTP was already sent to ••••••2345. Enter it below, or use Resend OTP."; no call | CL: Refresh on the OTP screen | ckyc_direct_lookup |
| E23 | Allowance reset | 2 OTPs sent | Download succeeds | 3 OTPs left | CL: Allowance reset | ckyc_direct_lookup |
| E24 | One alert a day | Setup refusal already alerted on 16 Dec | A second refusal at 15:00, then one at 09:00 on 17 Dec | No email at 15:00; one email on 17 Dec | — (D9) | ckyc_direct_lookup |
| E25 | Status left alone | Connected connection | A setup refusal during a lookup | Status still "Connected" | — (D9) | ckyc_direct_lookup |
| E26 | KRA off | KRA off, CKYC on | Meera clicks Next | OTP screen without a KRA step | CL: KRA off | ckyc_direct_lookup |
| E27 | No usable connection | Connection "Not tested" | Meera clicks Next | "CKYC isn't set up for this fund yet."; CERSAI not called | CL: No usable CKYC connection | ckyc_direct_lookup |
| E28 | Photo shown | Download has a JPEG photo in its image details | Review | The photo shows on the comparison | — (card ⑧) | ckyc_direct_lookup |
| E29 | Company with several records | Lakeview Traders, 2 records | Meera picks one | Download with `01` `14-06-2011` for the picked reference; no OTP | — (card ③) | ckyc_direct_lookup |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X14 | Not in the registry | PAN `ZZZZZ9999Z`; CERSAI "No records found" | Next | "No CKYC record was found for PAN ZZZZZ9999Z. Continue with KRA data if you have it, or fill the KYC by hand." | CL: Not in the registry | ckyc_direct_lookup |
| X15 | Not the registered mobile | CERSAI "Authentication Failed: Mobile number entered does not match with the CKYC Reference ID INHELN17011111" | OTP request | "••••••2345 isn't the mobile registered with CKYC…" | CL: Not the registered mobile | ckyc_direct_lookup |
| X16 | No mobile on the record | CERSAI "Download failed. Mobile number is not registered in the KYC record. Please download using bulk file methods" | OTP request | "This CKYC record has no mobile number, so CKYC can't send an OTP. Continue with KRA data if you have it, or fill the KYC by hand." | CL: No mobile on the record | ckyc_direct_lookup |
| X17 | Wrong OTP | CERSAI "Invalid OTP entered. Remaining attempts:2" | Meera submits `111111` | OTP screen stays: "That OTP is not correct (2 attempts left). Please check it with the investor and try again." | CL: Wrong OTP | ckyc_direct_lookup |
| X18 | Too many wrong OTPs | CERSAI "Download failed as OTP validation was unsuccessful" | Submit | "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to get a new OTP."; pending OTP forgotten | CL: Wrong OTP too many times | ckyc_direct_lookup |
| X19 | Expired OTP | CERSAI answers the OTP expired | Submit | "This OTP has expired. Use Resend OTP to get a new one." | CL: Expired OTP | ckyc_direct_lookup |
| X20 | Resends used up | CERSAI "Download failed. Number of attempts to resend OTP exceeded 3" | Resend | "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP."; pending OTP forgotten | CL: CKYC refuses another resend | ckyc_direct_lookup |
| X21 | CERSAI's own 90 s rule | CERSAI "Resend OTP will be enabled after 90s from first request" | Resend at 95 s by our clock | "An OTP was sent a moment ago. Please wait … seconds before requesting another." | — (card ②) | ckyc_direct_lookup |
| X22 | Record not from the search | Search found 2 records | A request picks `INHELN99999999` | "Please choose one of the CKYC records found for this PAN."; no call | CL: Record not from the search | ckyc_direct_lookup |
| X23 | Company date doesn't match | CERSAI "Date of birth does not match with the given CKYC Reference ID" | Company download | "The date of incorporation doesn't match CKYC's record for PAN AAACL1234K. …" + text | CL: Company date doesn't match | ckyc_direct_lookup |
| X24 | Company without a date of incorporation | Lakeview Traders, DOI blank | Start lookup | "Add the date of incorporation to the KYC first: CKYC checks it instead of sending an OTP for a company or other entity."; no call | CL: Company KYC without a date of incorporation | ckyc_direct_lookup |
| X25 | Signature refused in a lookup | CERSAI "Digital signature cannot be verified" | Next | Setup message (as H13), PAN and mobile not blamed; ops alerted once | CL: Fund setup refused | ckyc_direct_lookup |
| X26 | Registry times out | CERSAI doesn't answer within 30 s | Next | "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it." | CL: Registry not responding | ckyc_direct_lookup |

---

## 3. Sealing and opening — Phase 1

Feature: `features/kyc/ckyc_direct_envelope.feature` for the H and E rows. The X rows check what a user
sees, so they run through the screens: X28 in `ckyc_direct_connection.feature` (phase 2), X27, X29
and X30 in `ckyc_direct_lookup.feature` (phase 3).

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H18 | Golden signature | Fixed search request (FI `IN13819`, number `00000001`, fixed PID and session key bytes) and key acme-test | Signed | `SignatureValue` equals the stored one produced by `xmlsec1` | — (D4) | ckyc_direct_envelope |
| H19 | Our signature verifies | Any search request | Signed and sent to the fake | The fake verifies it with acme-test's certificate and answers | CL: Lookups are signed, encrypted and verified | ckyc_direct_envelope |
| H20 | Envelope opens at CERSAI | Search for `ABCDE1234F` | Sealed | The fake decrypts the session key with cersai-test and reads PAN `ABCDE1234F` | — (card ④) | ckyc_direct_envelope |
| H21 | Signed answer opened | The fake signs an answer with cersai-test and encrypts it to acme-test | Read | Signature verified; PID decrypted; record available | — (card ⑦) | ckyc_direct_envelope |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E30 | Fresh session key | Two identical searches | Both sealed | Different session keys and different encrypted PIDs | — (card ④) | ckyc_direct_envelope |
| E31 | Time in IST | Server clock 06:09:58 UTC | Request built | The sealed PID's `DATE_TIME` is `16-12-2026 11:39:58` | — (card ④) | ckyc_direct_envelope |
| E32 | XML characters escaped | Company name `A&B <Traders>` in the PID | Sealed and signed | The fake reads `A&B <Traders>` and the signature verifies | — (Security 5) | ckyc_direct_envelope |
| E33 | Change after signing | Signed request with one space added after signing | Sent to the fake | The fake answers "Digital signature cannot be verified" | — (D4) | ckyc_direct_envelope |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X27 | Answer signature fails | Answer signed by stray-test, not CERSAI | A lookup reads it | "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it."; nothing stored | CL: Unverifiable answer | ckyc_direct_lookup |
| X28 | Test: answer not from CERSAI | Same answer during Test connection | Test | Failed: "The answer could not be verified as coming from CERSAI" | CC: Answer not signed by CERSAI | ckyc_direct_connection |
| X29 | Record without a signature | Unsigned answer carrying a record | A lookup reads it | Registry-not-responding message; nothing stored | CL: Unverifiable answer | ckyc_direct_lookup |
| X30 | Answer encrypted to another key | Signed answer whose PID is encrypted to stray-test | A lookup reads it | Registry-not-responding message; nothing stored | — (card ⑦) | ckyc_direct_lookup |

---

## 4. Certificates and expiry — Phase 4

Feature: `features/kyc/ckyc_1_0_certificate_expiry.feature` (extended)

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H22 | CERSAI's certificate expiring | CERSAI cert expires 24 Sep 2027; Acme and Beta have connections; date 25 Aug 2027 | Nightly job | One email to ops naming CERSAI's certificate, "Sep 24, 2027", Acme Capital and Beta Ventures | CC: CERSAI's certificate expiring | ckyc_1_0_certificate_expiry |
| H23 | Fund's signing certificate expiring | Acme cert expires 07 Dec 2028; date 07 Nov 2028 | Nightly job | Ops alerted once; connection page "Expires in 30 days" | CC: Expiry warning | ckyc_1_0_certificate_expiry |
| H24 | Download the signing certificate | Acme's connection | Priya clicks Download next to the signing certificate | The certificate downloads; its valid-until date shows beside it | CC: Download the signing certificate | ckyc_1_0_certificate_expiry |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E34 | No private key download | Acme's connection | Priya opens the connection | "Download" only for the signing certificate, none for the key; a direct request for the key is refused | CC: No private key download | ckyc_1_0_certificate_expiry |
| E35 | CERSAI alert not repeated | H22 sent | The job runs the next night | No email | — (Notifications) | ckyc_1_0_certificate_expiry |
| E36 | New fund after the alert | H22 sent; a third fund gets a connection | Next night | No email; the memo is written on the new connection | — (Notifications) | ckyc_1_0_certificate_expiry |
| E37 | No connections | No CKYC connections | Nightly job on 25 Aug 2027 | No CERSAI email | — (Notifications) | ckyc_1_0_certificate_expiry |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X31 | CERSAI certificate unreadable | The certificate file can't be parsed | Nightly job | Error logged; the funds' own expiry alerts still sent | — (card ①) | ckyc_1_0_certificate_expiry |

---

## 5. Tunnel — Phase 3

Feature: `features/kyc/ckyc_direct_transport.feature`

### Happy path

None. The happy path through the tunnel is every H row in § 2.

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E38 | Through the proxy | `CKYC_EGRESS_PROXY=http://10.9.9.9:8888` (test value) | A search | The request goes via that proxy to CERSAI's host | — (D5) | ckyc_direct_transport |
| E39 | TLS 1.3 only | — | The transport opens a connection | Minimum TLS version 1.3, peer verification on | — (D5) | ckyc_direct_transport |
| E40 | No retry | CERSAI times out | A search | Exactly 1 call made | — (card ⑤) | ckyc_direct_transport |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X32 | Test can't reach CERSAI | No answer within the timeout | Test connection | Failed: "CERSAI is not responding. Please try again later." | CC: Test cannot reach CERSAI | ckyc_direct_transport |
| X33 | Proxy refuses with an HTML page | 403 HTML from the proxy | Lookup | Registry-not-responding message | CL: Registry not responding | ckyc_direct_transport |
| X34 | CERSAI 500 | HTTP 500 | Lookup | Same | CL: Registry not responding | ckyc_direct_transport |
| X35 | Not XML | Body `OK` | Lookup | Same | CL: Registry not responding | ckyc_direct_transport |

---

## 6. Access, isolation and budgets — Phases 2–3

Features: `features/security/ckyc_connection_access.feature` (new) for the X rows; budgets in the
phase features.

### Happy path

None. Allowed access is proven by § 1 (Priya).

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E41 | Test connection query budget | 3 other connections exist | Test connection | Runs at most 8 database queries | — (Query budget) | ckyc_direct_connection |
| E42 | Search step query budget | Acme with 20 KYCs | One search step | Runs at most the baseline recorded on main before this change + 3 queries | — (Query budget) | ckyc_direct_lookup |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X36 | Fund admin refused | Anil signed in | Opens Admin › CKYC connections, and POSTs `test_connection` by URL | Both refused; nothing changes | — (Security 1, 12) | ckyc_connection_access |
| X37 | No cross-fund use | Acme and Beta each have a connection with their own key | Meera looks up a KYC of Acme | Acme's key and counter used; Beta's counter unchanged | — (Security 2) | ckyc_connection_access |
| X38 | Protected fields not settable | Priya | An update sends `status=connected`, `request_number=99`, `setup_alerted_on`, `entity_id` of Beta | None of them change | — (Security 3, 16, 19) | ckyc_connection_access |
| X39 | Key never logged | Priya saves a key | The request is logged | The log shows `[FILTERED]` for the key; no PEM text in the log | — (Security 11, 21) | ckyc_connection_access |
| X40 | Support signed in as a client | A support user impersonating Meera | Opens Admin › CKYC connections | Refused | — (Security 17) | ckyc_connection_access |

---

## Existing CKYC 1.0 scenarios

- `features/kyc/ckyc_1_0_lookup.feature`, `ckyc_1_0_robustness.feature` and the CKYC rows of
  `ckyc_kra_errors.feature` fake Digio's HTTP calls today (`DigioCkycV1Fake`, `api_*` stubs). Once
  lookups go to CERSAI, they would fail.
- Phase 3 moves them onto `CersaiCkycFake`. They keep their own IDs from `restore-ckyc-1-0`, and
  their Given/When/Then wording stays where it isn't about Digio.
- Four of them check Digio's own wire format and are replaced by rows here, then removed:

| Existing scenario | Replaced by |
|---|---|
| Sample requests | H8 |
| Fund's own CKYC service | H7 |
| Download only | H15 |
| Digio's own 90 s rule | X21 |

- `DigioCkycV1Fake` and `DigioCkycV1Samples` stay in the repository, unused.

---

## Coverage

```mermaid
flowchart LR
    S["56 spec scenarios<br/>(2 specs)"] --> R["Every scenario named in<br/>at least 1 Spec scenario cell"]
    R --> F["Every row → 1 Cucumber scenario<br/>named with its ID"]
```

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Connection | 5 | 9 | 13 | 27 |
| 2 Lookup | 12 | 20 | 13 | 45 |
| 3 Sealing and opening | 4 | 4 | 4 | 12 |
| 4 Certificates and expiry | 3 | 4 | 1 | 8 |
| 5 Tunnel | 0 | 3 | 4 | 7 |
| 6 Access, isolation and budgets | 0 | 2 | 5 | 7 |
| **Total** | **24** | **42** | **40** | **106** |

- `features/security/ckyc_connection_access.feature` gathers every refusal row. In it, the
  attacker is refused, the owner (Priya) is allowed, and a direct request is refused.
- An edge case found during apply gets a new row here **and** a scenario, never a scenario alone.
