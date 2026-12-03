# CKYC 2.0 (via Digio) — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row has at least one Cucumber scenario; X23–X25 also have a paired allowed-user scenario, E52 has two, X29 and E46 are outlines.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Connection — Phase 2](#1-connection--phase-2)
- [2. Lookup — Phase 3](#2-lookup--phase-3)
- [3. Consent fallbacks — Phase 4](#3-consent-fallbacks--phase-4)
- [4. Registration details — Phase 5](#4-registration-details--phase-5)
- [5. Register and track — Phase 6](#5-register-and-track--phase-6)
- [6. Possible duplicates and updates — Phase 7](#6-possible-duplicates-and-updates--phase-7)
- [7. Screens, access and notifications — Phases 3-6](#7-screens-access-and-notifications--phases-3-6)
- [8. Key backup — operations](#8-key-backup--operations)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P2["Phase 2"]
        G1["1 Connection"]
    end
    subgraph P3["Phase 3"]
        G2["2 Lookup"]
    end
    subgraph P4["Phase 4"]
        G3["3 Consent fallbacks"]
    end
    subgraph P5["Phase 5"]
        G4["4 Registration details"]
    end
    subgraph P6["Phases 6-7"]
        G5["5 Register and track"]
        G6["6 Duplicates and updates"]
    end
    G7["7 Screens and access"]
    G1 --> S1["ckyc-connection"]
    G2 --> S2["ckyc-lookup"]
    G3 --> S2
    G4 --> S3["ckyc-registration"]
    G5 --> S3
    G6 --> S3
    G7 --> S2
    G7 --> S3
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the whole file.
- **Spec scenario** column: `<short name>: <scenario>`. Short names: **CN** = ckyc-connection, **LK** = ckyc-lookup, **RG** = ckyc-registration.
- **Feature** column: the Cucumber file. `misc/` = `features/misc/`, `security/` = `features/security/`.
- Every scenario carries a comment above it: `# E12 — Edge case: …`.
- Digio's hosted service is faked one level below `Ckyc::Client`'s public methods (HTTP via WebMock), using fixtures in `features/support/ckyc/` (assumption A14).
- Dates shown as `dd/mm/yyyy` in the IST time zone.

---

## Shared setup

| Name | What it is |
|---|---|
| **Acme Capital** | Fund entity, India region, FI code `IN13819`, `enable_kycs` on |
| **Beta Ventures** | Second fund entity (isolation rows), FI code `IN20001` |
| **Acme connection** | Live, Connected; RE ID `TBRC00369`, branch `MUM01`, region `WEST`, service `http://ckyc-acme.test:1431`, client id `acme-app` |
| **Ravi** | CapHive admin (super user) |
| **Meera** | Acme compliance officer: KYC create/update/verify rights |
| **Arjun** | Acme KYC team: KYC create/update, **no** verify |
| **Bina** | Beta user with KYC rights |
| **Sourav Kumar** | Acme investor; KYC 1 individual PAN `MICPK8406Q`; KYC 2 joint, first holder PAN `MICPK8406Q`; KYC 3 non-individual "Sourav Holdings Pvt Ltd" PAN `AAECS1234K` |
| **Priya Shah** | Acme investor, individual KYC PAN `BQTPS5521M`, not in the registry, verified |
| Registry record (Sourav) | CKYC number `61695549804457`, reference id `IOV2612020001`, mobile `84••••39`, email `so••••ar@digio.in` |
| Officer | Neha Rao, an Acme user tagged CkycOfficer: Compliance Manager, EMP042, CKYC 20023456789012 |

---

## 1. Connection — Phase 2

| ID | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|
| H1 | Acme has no connection | Ravi creates a UAT connection with RE ID `TBRC00369`, service and client creds | saved, status "Not tested", secret shows `••••••••` | CN: Create a connection | misc/ckyc_connection |
| H2 | Acme connection Not tested; service answers search | Ravi clicks "Test connection" | status "Connected", test time shown | CN: Test passes | misc/ckyc_connection |
| H3 | Acme connection Live + Connected | Ravi ticks Enable CKYC on Acme | saved; a `ckyc_connection.changed` security event (change `ckyc_enabled`) is recorded | CN: Enable allowed with a Live connection | misc/ckyc_connection |
| E1 | Acme FI code blank | Ravi creates a connection | refused "Set the entity's FI code first" | CN: Entity without an FI code | misc/ckyc_connection |
| E2 | Acme already has a connection | Ravi creates another | refused "This entity already has a CKYC connection" | CN: Second connection refused | misc/ckyc_connection |
| E3 | Acme connection UAT + Connected | Ravi ticks Enable CKYC | refused "CKYC needs a tested Live connection first" | CN: Enable refused without a Live connection | misc/ckyc_connection |
| E4 | Acme connection Connected | Ravi changes the service address | status back to "Not tested" | CN: Connection test | misc/ckyc_connection |
| E5 | Saved connection | Ravi opens it (show + edit + JSON) | secret never in page or JSON; no consumer-secret or private-key field | CN: Secret is never shown back | misc/ckyc_connection |
| E6 | Signing cert expires in 30 days | nightly expiry job runs twice | one alert to ops naming Acme, "signing", date; page shows "Expires in 30 days" | CN: Expiry warning | misc/ckyc_connection |
| X1 | Service returns TLS/495 error | Ravi tests | "Failed" + "Waiting for CERSAI to approve the mTLS certificate" | CN: Test fails because the certificate is not approved | misc/ckyc_connection |
| X2 | Service does not answer | Ravi tests | "Failed" + "CapHive's CKYC service for this fund is not responding" | CN: Test fails because the service cannot be reached | misc/ckyc_connection |
| X3 | — | Ravi saves service `http://169.254.169.254` | refused "Service URL is not an allowed CKYC host" | CN: Service address not allowed | misc/ckyc_connection |
| X4 | App region is US | Ravi creates a connection | refused "CKYC is only available in the India region" | CN: CKYC not offered outside India | misc/ckyc_connection |
| X5 | Acme connection Failed, CKYC enabled | Meera starts a lookup | refused "CKYC is not available for this fund right now. Please contact support." | CN: Actions refused when the connection later fails | misc/ckyc_lookup |
| X41 | Digio answers the test search with success false and "search_results": null (CERSAI refused its login) | Test connection | "Failed" with the registry's message (e.g. "CKYC 2.0 token rejected…"), never "Connected" | CN: Test fails when the registry refuses the login | misc/ckyc_connection |
| E49 | Staging (`CKYC_ALLOW_UAT=1`), Acme connection UAT + Connected | Ravi ticks Enable CKYC | saved; lookups use the UAT service. Never in production (A53) | CN: Enable allowed with a UAT connection on staging | misc/ckyc_connection |
| E50 | Acme connection UAT + Connected | Ravi switches it to Live, same service | status back to "Not tested" | CN: Connection test | misc/ckyc_connection |
| E51 | Test PAN not in CKYC | Ravi tests | service answers "No record found" → Connected (A15) | CN: Test passes | misc/ckyc_connection |

## 2. Lookup — Phase 3

| ID | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|
| H4 | Registry has one record for `MICPK8406Q`, no consent | Meera looks up KYC 1 | sees "Found in the CKYC registry: Sourav Kumar · KYC date 21/09/2026", OTP screen (the search returns a registry reference, not the CKYC number — A19) | LK: One record found | misc/ckyc_lookup |
| H5 | H4's OTP screen | Meera enters correct mobile OTP | record downloads; Compare screen; identity has consent + CKYC number | LK: Correct OTP | misc/ckyc_lookup |
| H6 | Compare screen from H5 | Meera clicks "Select CKYC Data" | KYC name, DOB, addresses, email, phone filled; PAN image saved; the CKYC data page shows CKYC number 61695549804457 | LK: Select CKYC data | misc/ckyc_lookup |
| H7 | Consent on file for Sourav at Acme | Meera looks up KYC 1 again | downloads straight away, "Consent already on file" | LK: Second lookup skips the OTP | misc/ckyc_lookup |
| H8 | Consent given via KYC 1 | Meera looks up KYC 2 (same PAN) | downloads without OTP | LK: Consent shared across KYCs | misc/ckyc_lookup |
| H9 | KYC 3 (non-individual) | Meera looks up `AAECS1234K` | OTP sent to entity contacts on choose, no consent-type choice | LK: Legal entity OTP | misc/ckyc_lookup |
| H10 | KYC 1 and KYC 2 both PAN `MICPK8406Q` | saved | same identity, customer ref `CH-<entity id>-<identity id>` | LK: Two KYCs share an identity | misc/ckyc_lookup |
| H11 | KYC 1 and Priya | saved | different identities | LK: Different PANs | misc/ckyc_lookup |
| H12 | Acme and Beta each have PAN `MICPK8406Q` | consent given at Acme | Beta identity has no consent | LK: Same PAN at another entity | misc/ckyc_lookup |
| E7 | Registry returns two records | Meera looks up | both shown; must choose; no OTP until chosen | LK: Several records found | misc/ckyc_lookup |
| E8 | Registry has none for `BQTPS5521M` | Meera looks up Priya | "No CKYC record was found for PAN BQTPS5521M" + continue by hand | LK: Not found | misc/ckyc_lookup |
| E9 | — | Meera opens the lookup | no mobile number field | LK: Lookup does not ask for a mobile number | misc/ckyc_lookup |
| E10 | KYC 1 PAN changed to `MICPK8406R` | saved | KYC 1 on new identity; no CKYC number shown | LK: PAN corrected on a KYC | misc/ckyc_lookup |
| E11 | PAN `micpk 8406q` | saved | normalised to `MICPK8406Q`, same identity as KYC 2 | LK: CKYC identity per fund and PAN | misc/ckyc_lookup |
| E12 | KYC without PAN | saved | no identity; a lookup is refused with "Add a PAN to the KYC first." and no call is made | LK: CKYC identity per fund and PAN | misc/ckyc_lookup |
| E13 | KYC 1 deleted | — | identity remains with consent + number for KYC 2 | LK: CKYC identity per fund and PAN | misc/ckyc_lookup |
| E14 | Identity searched 3 days ago | Meera looks up again | no new search call (reference reused) | LK: Search by PAN | misc/ckyc_lookup |
| E15 | OTP screen | Meera enters wrong OTP | stays, "That OTP is not correct", no new OTP | LK: Wrong OTP | misc/ckyc_lookup |
| E16 | Record has mobile + email | OTP screen | shows "Mobile 84••••39", "Email so••••ar@digio.in", channel default Mobile | LK: OTP sent to registered contacts | misc/ckyc_lookup |
| E17 | 3 OTPs sent in last 30 min for identity (via KYC 1 and KYC 2) | Meera resends | "Too many OTP requests for this PAN. Please try again in N minutes" | LK: Resend limit | misc/ckyc_lookup |
| E18 | Email channel chosen | correct email OTP | download succeeds, `otp_channel` EMAIL sent | LK: Correct OTP | misc/ckyc_lookup |
| E19 | KycData saved by 1.0 | Meera opens it | name, addresses shown, note "Fetched from CKYC 1.0" | LK: Old result still shown | misc/ckyc_lookup |
| E20 | Any lookup | call log inspected | PAN, OTP, photos masked in stored request/response | LK: Access to lookups | misc/ckyc_lookup |
| X6 | Service times out on search | Meera looks up | "The CKYC registry isn't responding right now…"; KycData status "Unavailable" | LK: Search by PAN | misc/ckyc_lookup |
| X7 | Resend within 90 s | Meera resends | "Please wait N seconds before requesting another OTP" | LK: Resend limit | misc/ckyc_lookup |
| X8 | Registry returns error on download | Meera enters OTP | shows "Registry said: <registry message>"; stays on OTP | LK: Wrong OTP | misc/ckyc_lookup |
| X9 | Acme connection UAT + Connected (`CKYC_ALLOW_UAT` not set) | Meera looks up | X5 message, no call | CN: Actions refused | misc/ckyc_lookup |
| X10 | Service returns 500 | any call | `Unavailable` → registry-down message | LK: Search by PAN | misc/ckyc_lookup |
| X11 | Service returns 401 | any call | "CKYC is not available for this fund right now. Please contact support."; connection set to Failed; ops email "CKYC login refused for Acme Capital" | LK: Search by PAN | misc/ckyc_lookup |
| X12 | Service returns non-JSON | any call | registry-down message | LK: Search by PAN | misc/ckyc_lookup |
| E52 | KycData saved by 1.0, Acme connection not usable | Meera looks up | refused (X5); the 1.0 record still shows. Once usable, a lookup copies the 1.0 record into the call log before starting on 2.0, and the record stays on the KYC until a 2.0 download replaces it (A51, E60) | LK: Old result still shown | misc/ckyc_lookup |
| E53 | KycData left at "choose a record" by 1.0 | Meera picks a record | searched again on 2.0; OTP screen | LK: Several records found | misc/ckyc_lookup |
| E59 | Kept search reference refused by the registry; or a registration searched again after 15 days | Meera looks up; or registers | the refused reference is dropped and the next lookup searches again; the registration search keeps only its own single result, never makes an older reference look fresh (A55) | LK: Refused search reference searched again | misc/ckyc_lookup, misc/ckyc_registration |
| E60 | KYC 1 has a 1.0 record; 2.0 search finds nothing | Meera looks up | "No CKYC record was found…"; the CKYC data still shows the 1.0 record, marked "Fetched from CKYC 1.0" (A51) | LK: Old result kept when 2.0 finds nothing | misc/ckyc_lookup |
| E62 | A kept search reference; the registry refuses to open it for another reason (a limit, throttling) | Meera looks up | "could not be opened"; the reference is kept, so the next lookup doesn't search and pick again (A55) | LK: Refusal that isn't about the reference | misc/ckyc_lookup |
| X32 | KYC saved with a foreign tax id (not an Indian PAN) in the PAN field | saved | the KYC saves; no CKYC identity (A56) | LK: Foreign tax id in the PAN field | misc/ckyc_lookup |
| X40 | KYC with a foreign tax id in the PAN field | open KYC | the CKYC panel says "CKYC needs an Indian PAN on the KYC (like ABCDE1234F)." | LK: Foreign tax id on the KYC page | misc/ckyc_lookup |
| X42 | The registry refuses the search itself (e.g. its login) | Meera looks up | "CKYC could not search for PAN … right now (registry said: …)"; not "No CKYC record was found"; the CKYC data is not marked Not Found | LK: Registry refuses the search | misc/ckyc_lookup |

## 3. Consent fallbacks — Phase 4

| ID | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|
| H13 | Sourav on his own KYC link, record without contacts | chooses "Take a live photo", photo matches | downloads, consent recorded | LK: Investor uses face check | misc/ckyc_consent_fallbacks |
| H14 | Record without contacts | Meera clicks "Send consent form to investor" | a consent document generated with name, DOB, PAN and the registry's KYC reference number; sent for e-sign | LK: Signed consent form | misc/ckyc_consent_fallbacks |
| H15 | H14's form | Sourav e-signs | record downloads automatically; Meera notified "CKYC record downloaded for Sourav Kumar" | LK: Signed consent form | misc/ckyc_consent_fallbacks |
| E21 | Meera at consent step, record without contacts | — | only "Send consent form to investor" offered | LK: Face check not offered to fund users | misc/ckyc_consent_fallbacks |
| E22 | Uploaded document with owner tag "CKYC Download Consent" | Meera clicks "Use uploaded form" | download with that file | LK: Consent without OTP | misc/ckyc_consent_fallbacks |
| E23 | Form signed after request expired | signature completes | job re-initiates, then downloads | LK: Signed consent form | misc/ckyc_consent_fallbacks |
| X13 | Photo does not match | investor submits | "The photo didn't match the registry's record" with retry / consent form | LK: Face check fails | misc/ckyc_consent_fallbacks |
| X14 | Photo > 500 KB after compression | submits | "Photo is too large…"; no download call | LK: Consent without OTP | misc/ckyc_consent_fallbacks |

## 4. Registration details — Phase 5

| ID | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|
| H16 | Priya has KRA result with structured address | Meera opens "CKYC details" | address lines, city, state, pincode pre-filled | RG: Pre-filled from KRA | misc/ckyc_registration_details |
| H17 | Form complete and valid | Meera saves | saved; panel shows "Ready to register" | RG: Registration details | misc/ckyc_registration_details |
| H18 | Neha Rao is tagged CkycOfficer | form | officer select shows "Neha Rao — Compliance Manager" | RG: Registration details | misc/ckyc_registration_details |
| E24 | State `GJ`, pincode `211003` | save | "Pincode 211003 is not in a Gujarat district" | RG: District must belong to the state and pincode | misc/ckyc_registration_details |
| E25 | No photo, no officer | Register clicked | one message lists "Photograph is missing" and "Verifying officer is missing" | RG: All problems listed together | misc/ckyc_registration_details |
| E63 | Priya's details picked Neha; Neha's user is deactivated | Meera opens the details | Neha isn't offered; "Verifying officer is missing" | RG: Officer deactivated drops off | misc/ckyc_registration_details |
| E64 | Neha's CkycOfficer tag is removed | Meera opens the details | Neha isn't offered | RG: Officer untagged drops off | misc/ckyc_registration_details |
| X46 | A company admin tags Arjun as officer with CKYC number "12345" | Saved | Refused: "must be the officer's 14-digit CKYC number" | RG: Officer tag refused without a valid CKYC number | misc/ckyc_registration_details |
| E26 | Current address same as permanent ticked | save | current address copied | RG: Registration details | misc/ckyc_registration_details |
| E27 | Father/spouse flag "Spouse" without name | save | "Spouse's name is missing" | RG: Registration details | misc/ckyc_registration_details |
| E28 | Pincode `400001` | picks pincode | district list narrowed to Mumbai | RG: Registration details | misc/ckyc_registration_details |
| E29 | No KRA, CKYC download exists | open form | pre-filled from CKYC download | RG: Registration details | misc/ckyc_registration_details |
| E61 | Details saved (with blank fields) before the CKYC download | open form after the lookup | the blank fields fill from the download; only fields the user emptied on purpose stay empty (A57) | RG: Details saved before the download | misc/ckyc_registration_details |
| E30 | Non-individual KYC | open form link | not offered: "Registering companies, trusts and other entities is not available yet" | RG: Register refused for a non-individual KYC | misc/ckyc_registration_details |
| E31 | Crafted params `ckyc_status`, `ckyc_number` | PATCH details | ignored | RG: Access to registration | misc/ckyc_registration_details |
| E57 | Pre-filled middle name cleared and saved | reopen, register | stays empty and is sent empty: saved fields are never refilled (A57) | RG: Cleared detail stays cleared | misc/ckyc_registration |
| E58 | Proof of address Aadhaar "1234 5678 9012" | save | only "9012" is kept and shown | RG: Aadhaar number kept as its last 4 digits | misc/ckyc_registration |
| X36 | Photograph picked is a PNG | open form / panel | "Photograph must be a JPG, PDF or TIFF file (…)"; Register not offered | RG: File type the registry doesn't take | misc/ckyc_registration |
| X39 | A document is swapped for a PNG while the submission waits to be sent | send retry | "Rejected" with "Photograph must be a JPG, PDF or TIFF file"; nothing sent | RG: File type checked again when sending | misc/ckyc_registration |

## 5. Register and track — Phase 6

| ID | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|
| H19 | Priya verified, details valid | Meera views KYC | "Register with CKYC" shown | RG: Register offered | misc/ckyc_registration |
| H20 | H19 | Meera clicks Register | "Submitted · Awaiting registry" with time and "Meera" | RG: Submission accepted | misc/ckyc_registration |
| H21 | H20; registry SUCCESS `10042416186717` | poll job runs | "Registered", number shown, Meera notified "CKYC registration complete for Priya Shah: 10042416186717" (bell + email) | RG: Registered | misc/ckyc_registration |
| H22 | Registered via KYC 1 | open KYC 2 | "Registered via KYC: Sourav Kumar", no Register | RG: Register hidden on a joint KYC | misc/ckyc_registration |
| H23 | Verified KYCs, one not registered | filter "CKYC: Not registered" | only that KYC | RG: Filter KYCs not registered | misc/ckyc_registration |
| E32 | Identity has CKYC number | open KYC | Register hidden, "Update CKYC record" shown | RG: Register hidden when a CKYC number exists | misc/ckyc_registration |
| E33 | Non-individual | open KYC | Register hidden; panel shows "Registering companies, trusts and other entities is not available yet" | RG: Register refused for a non-individual KYC | misc/ckyc_registration |
| E34 | — | Register clicked twice | one submission | RG: Double click | misc/ckyc_registration |
| E35 | Submission in progress from KYC 1 | open KYC 2 | "Submitted from KYC: Sourav Kumar · Awaiting registry", no actions | RG: Second KYC while one is in progress | misc/ckyc_registration |
| E36 | Submission already terminal | stale job runs | no-op | RG: Registration status | misc/ckyc_registration |
| E37 | Registry reports CONFIRM_MATCH `10042416186717` | poll | "Registered" + "Matched to an existing registry record" | RG: Registry resolves a duplicate itself | misc/ckyc_registration |
| E38 | Picked documents | payload built | files named `file01.jpg…`, uploaded declaration attached, undertaking from the service's template (A36) | RG: Register with CKYC | misc/ckyc_registration |
| E39 | KYC not verified | open KYC | Register hidden; panel shows "Verify the KYC, then register it with CKYC." | RG: Register offered | misc/ckyc_registration |
| E40 | Digio returns unknown status "FOO" | poll | stays "Awaiting registry"; Digio status FOO kept on the submission | RG: Registration status | misc/ckyc_registration |
| X15 | Registry rejects with district message | poll | "Rejected" + "Entered Permanent District code does not exist for state GJ" + "Fix and resubmit" | RG: Rejected with a reason | misc/ckyc_registration |
| X16 | Documents total > 440 KB | Register | "Documents are too large for the registry: the photo, PAN card, address proof and any signed declaration must be under 440 KB together…"; nothing sent | RG: Documents over the size limit | misc/ckyc_registration |
| X17 | Service unreachable on submit | job | retried, "Waiting to send"; after 5 → "Failed" | RG: Registry unavailable | misc/ckyc_registration |
| X18 | X15 | Meera fixes and resubmits | new submission row; old kept | RG: Rejected with a reason | misc/ckyc_registration |
| X19 | Digio 400 "already in processing" | submit | treated as submitted | RG: Registration status | misc/ckyc_registration |
| E54 | Digio SUCCESS without a CKYC number | poll | stays "Submitted · Awaiting registry" until a poll carries the number; Register not offered again (A52) | RG: Registered | misc/ckyc_registration |
| X30 | Sending fails with an unexpected error | job | counted as a failed send: "Waiting to send", retried, after 5 → "Failed" with "Something went wrong on CapHive's side while sending…"; the error itself is only logged | RG: Registry unavailable | misc/ckyc_registration |
| X31 | Submitted, then Acme connection Failed | poll | no status call; next check scheduled later | RG: Registration status | misc/ckyc_registration |
| E55 | Verified KYC saved before CKYC 2.0 (no identity yet) | open, register; post-deploy backfill | panel offers Register; Register links the identity; `ckyc:link_identities` links it for the list (A56) | RG: KYC saved before CKYC 2.0 | misc/ckyc_registration |
| E56 | Registry answers REJECTED on a confirmed match (also after a poll that named the matched record's number) | poll | "Rejected" with the reason, and "Fix and resubmit"; the matched number is not given to the person (rejected and failed win over the match flag) | RG: Rejected after a registry match | misc/ckyc_registration |
| X34 | Service answers the registration with HTTP 4xx and only a code and message | Register | "Rejected" with the message; not shown as submitted | RG: Validation refusal when sent | misc/ckyc_registration |
| X37 | The search before a registration is refused (HTTP 4xx) | Register | the registration goes on; the person's kept search reference and search time are left as they were | RG: Refused search before registering | misc/ckyc_registration |
| X38 | Service answers the registration with HTTP 4xx and a body that isn't JSON | Register | "Rejected" with "The CKYC service refused the request (HTTP 400)"; not retried as an outage | RG: Validation refusal when sent | misc/ckyc_registration |

## 6. Possible duplicates and updates — Phase 7

| ID | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|
| H24 | Poll sees AWAITING_DECISION_REQUEST with 2 matches | Meera opens matches | photo, name, relation, age, gender, masked contacts, % per row; deadline | RG: Possible duplicate decision | misc/ckyc_duplicates_updates |
| H25 | H24 | Meera clicks "This one" on `10042416186717` | decision CM sent; ends "Registered" with that number | RG: Confirm a match | misc/ckyc_duplicates_updates |
| H26 | Registered identity, address changed + re-verified | Meera clicks "Update CKYC record" | update submitted; ends "Updated" | RG: Address changed | misc/ckyc_duplicates_updates |
| E41 | H24 | "None of these — register as new" | decision NM; back to "Awaiting registry" | RG: None of these | misc/ckyc_duplicates_updates |
| E42 | Decision pending 15 days | daily expiry job | "Failed — no decision within 15 days" + Resubmit | RG: Deadline passes | misc/ckyc_duplicates_updates |
| E43 | Update with no changes | registry completes | "No changes to send" | RG: Nothing changed | misc/ckyc_duplicates_updates |
| E44 | KYC 1 and KYC 2 differ in permanent address | Update clicked | "These KYCs differ: Permanent address" + names most recent KYC | RG: KYCs disagree | misc/ckyc_duplicates_updates |
| X20 | Sourav (investor) opens own KYC while decision pending | — | "Under review by Acme Capital", no matches | RG: Investor cannot decide | misc/ckyc_duplicates_updates |
| X21 | Submission not awaiting decision | decide posted | refused "This submission isn't waiting for a decision" | RG: Possible duplicate decision | misc/ckyc_duplicates_updates |
| X22 | Decide API error | decide | shows "Registry said: <message>"; stays awaiting decision | RG: Possible duplicate decision | misc/ckyc_duplicates_updates |
| X33 | Matches not stored by the poll; page opened on the read-only replica | open possible duplicates | matches read and shown; the save goes to the primary | RG: Possible duplicates read when the page opens | misc/ckyc_duplicates_updates |
| X35 | Decision answered with HTTP 4xx and only a code and message | decide | "Registry said: <message>"; stays awaiting decision | RG: Decision refused with a validation answer | misc/ckyc_duplicates_updates |

## 7. Screens, access and notifications — Phases 3-6

| ID | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|
| H27 | Registered | KYC list | CKYC column badge "Registered" | RG: Registration status | misc/ckyc_registration |
| H28 | Rejected | Meera's notifications | "CKYC registration rejected for Priya Shah" bell + email | RG: Registration status | misc/ckyc_registration |
| H29 | Investor views own KYC after registration | — | "CKYC 10042416186717", no actions | RG: Access to registration | misc/ckyc_registration |
| E45 | KYC list with 25 KYCs | page loads | identities read with the list, never once per row (no N+1) | RG: Registration status | misc/ckyc_registration |
| E46 | Panel | each status | "What's next" line per status, including "Sending to CKYC" before the first send | RG: Registration status | misc/ckyc_registration |
| E47 | Ransack param `ckyc_status_eq=registered` | list | filtered via allowlisted scope only | RG: Filter KYCs not registered | misc/ckyc_registration |
| E48 | CKYC not enabled for Acme | open KYC | no CKYC panel | CN: CKYC permission gated | misc/ckyc_registration |
| X23 | Bina (Beta) | requests Acme KYC lookup by URL | not authorized, no registry call | LK: Other firm's user refused | security/ckyc_access |
| X24 | Bina | posts decision on Acme submission | not authorized, nothing sent | RG: Other firm's user refused a decision | security/ckyc_access |
| X25 | Arjun (no verify) | posts register | not authorized, nothing sent | RG: User without verify rights refused | security/ckyc_access |
| X26 | Meera (fund admin) | opens Admin › CKYC connections | not authorized | CN: Fund admin refused | security/ckyc_access |
| X27 | Ravi impersonating Sourav | posts face_auth | not authorized | LK: Face check not offered to fund users | security/ckyc_access |
| X28 | Sourav (investor) | posts register on own KYC | not authorized | RG: Access to registration | security/ckyc_access |
| X29 | Meera | opens a CKYC lookup page with `back_to` = `javascript:…`, `//host/…` or `https://host/…` | the address is dropped; "Skip for now" and redirects go to the KYC's CKYC comparison | LK: Return address off the site ignored | security/ckyc_access |
| X47 | Ravi, an Acme employee who isn't a company admin, saves his own profile with tag CkycOfficer and a CKYC number | Saved | His other tags save; CkycOfficer and the officer details don't | RG: Officers set by company admins only | security/ckyc_access |
| X48 | Neha is an officer; Meera saves Neha's user with only a custom field | Saved | Neha keeps the tag and her CKYC number; the custom field saves | RG: Officers set by company admins only | security/ckyc_access |

---

## 8. Key backup — operations

A fund's private keys exist only on the CKYC host. `ckyc:keys:backup` keeps an encrypted copy in the repo
(`config/ckyc_keys/<env>/<fund>.yml.enc`, the environment's credentials key); `ckyc:keys:restore` puts it back.

| ID | Given | When | Then | Scenario | Feature |
|---|---|---|---|---|---|
| H30 | A fund's keys, JWT keys and `ckyc-properties.yml` from the host | Backed up, then restored | The file in the repo shows none of the contents; restore gives back the same files, mode 600 | KV: Keys backed up and restored | misc/ckyc_key_vault |
| X43 | The tar lacks a private key | Backed up | Refused, "missing ckyc2-keys/mtls_private_key.pem"; nothing written | KV: Backup refused without a private key | misc/ckyc_key_vault |
| X44 | The tar holds a file other than keys and settings (e.g. a database dump) | Backed up | Refused, "unexpected file …"; nothing written | KV: Backup refused for an unexpected file | misc/ckyc_key_vault |
| X45 | A backup made with staging's key | Read with another key | Fails to decrypt | KV: Backup unreadable with the wrong key | misc/ckyc_key_vault |

---

## Coverage

| Group | H | E | X | Feature |
|---|---|---|---|---|
| 1 Connection | 3 | 9 | 6 | `features/misc/ckyc_connection.feature` |
| 2 Lookup | 9 | 19 | 10 | `features/misc/ckyc_lookup.feature` |
| 3 Consent fallbacks | 3 | 3 | 2 | `features/misc/ckyc_consent_fallbacks.feature` |
| 4 Registration details | 3 | 13 | 3 | `features/misc/ckyc_registration_details.feature` |
| 5 Register and track | 5 | 12 | 10 | `features/misc/ckyc_registration.feature` |
| 6 Duplicates and updates | 3 | 4 | 5 | `features/misc/ckyc_duplicates_updates.feature` |
| 7 Screens and access | 3 | 4 | 9 | `misc/ckyc_registration` + `features/security/ckyc_access.feature` |
| 8 Key backup | 1 | 0 | 3 | `features/misc/ckyc_key_vault.feature` |
| **Total** | **30** | **64** | **48** | |
