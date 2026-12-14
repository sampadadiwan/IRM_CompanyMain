# CKYC 2.0 (via Digio) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail. Row IDs match [business-rules.md](business-rules.md), so a failure maps to its Cucumber scenario.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check · **M** = Manual-only check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Manual-only Checks](#manual-only-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in, with the CKYC host running Acme's UAT container against CERSAI's testbed |
| Accounts | Ravi (CapHive admin), Meera (Acme, KYC verify), Arjun (Acme, KYC edit only), Sourav (Acme investor), Bina (Beta Ventures) |
| Second entity | Beta Ventures with a KYC for PAN `MICPK8406Q` |
| Seed data | As in [business-rules › Shared setup](business-rules.md#shared-setup); test PANs from CERSAI's testbed sheet replace the example PANs |
| Staging settings | `CKYC_ALLOW_UAT=1` (lets the UAT connection be used; without it Enable CKYC and lookups are refused) and `AWS_REGION` starting with `ap-south` (otherwise the poll and expiry jobs aren't scheduled and CKYC is refused). With the flag on, **E3 and X9 can't be reproduced on staging**: they're covered by automated tests only |
| Background work | Status poll runs every 5 minutes; to run now ask a developer: `CkycStatusPollJob.perform_now`. Expiry checks: `CkycCertificateExpiryJob.perform_now`, `CkycDecisionExpiryJob.perform_now` |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Create a connection | Acme has no connection | 1. Ravi creates a UAT connection with RE ID `TBRC00369`, service and client creds | saved, status "Not tested", secret shows `••••••••` | | |
| ☐ | H2 | Test passes | Acme connection Not tested; service answers search | 1. Ravi clicks "Test connection" | status "Connected", test time shown | | |
| ☐ | H3 | Enable allowed with a Live connection | Acme connection Live + Connected | 1. Ravi ticks Enable CKYC on Acme | saved; a `ckyc_connection.changed` security event (change `ckyc_enabled`) appears on Security Events | | |
| ☐ | H4 | One record found | Registry has one record for `MICPK8406Q`, no consent | 1. Meera looks up KYC 1 | sees "Found in the CKYC registry: Sourav Kumar · KYC date 21/09/2026", OTP screen | | |
| ☐ | H5 | Correct OTP | H4's OTP screen | 1. Meera enters correct mobile OTP | record downloads; Compare screen; identity has consent + CKYC number | | |
| ☐ | H6 | Select CKYC data | Compare screen from H5 | 1. Meera clicks "Select CKYC Data" | KYC name, DOB, addresses, email, phone filled; PAN image saved; the CKYC data page shows CKYC number 61695549804457 | | |
| ☐ | H7 | Second lookup skips the OTP | Consent on file for Sourav at Acme | 1. Meera looks up KYC 1 again | downloads straight away, "Consent already on file" | | |
| ☐ | H8 | Consent shared across KYCs | Consent given via KYC 1 | 1. Meera looks up KYC 2 (same PAN) | downloads without OTP | | |
| ☐ | H9 | Legal entity OTP | KYC 3 (non-individual) | 1. Meera looks up `AAECS1234K` | OTP sent to entity contacts on choose, no consent-type choice | | |
| ☐ | H10 | Two KYCs share an identity | KYC 1 and KYC 2 both PAN `MICPK8406Q` | 1. saved | same identity, customer ref `CH-<acme>-<id>` | | |
| ☐ | H11 | Different PANs | KYC 1 and Priya | 1. saved | different identities | | |
| ☐ | H12 | Same PAN at another entity | Acme and Beta each have PAN `MICPK8406Q` | 1. consent given at Acme | Beta identity has no consent | | |
| ☐ | H13 | Investor uses face check | Sourav on his own KYC link, record without contacts | 1. chooses "Take a live photo", photo matches | downloads, consent recorded | | |
| ☐ | H14 | Signed consent form | Record without contacts | 1. Meera clicks "Send consent form to investor" | a consent document generated with name, DOB, PAN, CKYC number; sent for e-sign | | |
| ☐ | H15 | Signed consent form | H14's form | 1. Sourav e-signs | record downloads automatically; Meera notified "CKYC record downloaded for Sourav Kumar" | | |
| ☐ | H16 | Pre-filled from KRA | Priya has KRA result with structured address | 1. Meera opens "CKYC details" | address lines, city, state, pincode pre-filled | | |
| ☐ | H17 | Registration details | Form complete and valid | 1. Meera saves | saved; panel shows "Ready to register" | | |
| ☐ | H18 | Registration details | Neha Rao is tagged CkycOfficer | 1. form | officer select shows "Neha Rao — Compliance Manager" | | |
| ☐ | H19 | Register offered | Priya verified, details valid | 1. Meera views KYC | "Register with CKYC" shown | | |
| ☐ | H20 | Submission accepted | H19 | 1. Meera clicks Register | "Submitted · Awaiting registry" with time and "Meera" | | |
| ☐ | H21 | Registered | H20; registry SUCCESS `10042416186717` | 1. poll job runs | "Registered", number shown, Meera notified | | |
| ☐ | H22 | Register hidden on a joint KYC | Registered via KYC 1 | 1. open KYC 2 | "Registered via KYC: Sourav Kumar", no Register | | |
| ☐ | H23 | Filter KYCs not registered | Verified KYCs, one not registered | 1. filter "CKYC: Not registered" | only that KYC | | |
| ☐ | H24 | Possible duplicate decision | Poll sees AWAITING_DECISION_REQUEST with 2 matches | 1. Meera opens matches | photo, name, relation, age, gender, masked contacts, % per row; deadline | | |
| ☐ | H25 | Confirm a match | H24 | 1. Meera clicks "This one" on `10042416186717` | decision CM sent; ends "Registered" with that number | | |
| ☐ | H26 | Address changed | Registered identity, address changed + re-verified | 1. Meera clicks "Update CKYC record" | update submitted; ends "Updated" | | |
| ☐ | H27 | Registration status | Registered | 1. KYC list | CKYC column badge "Registered" | | |
| ☐ | H28 | Registration status | Rejected | 1. Meera's notifications | "CKYC registration rejected for Priya Shah" bell + email | | |
| ☐ | H29 | Access to registration | Investor views own KYC after registration | 1. — | "CKYC 10042416186717", no actions | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Entity without an FI code | Acme FI code blank | 1. Ravi creates a connection | refused "Set the entity's FI code first" | | |
| ☐ | E2 | Second connection refused | Acme already has a connection | 1. Ravi creates another | refused "This entity already has a CKYC connection" | | |
| ☐ | E3 | Enable refused without a Live connection | Acme connection UAT + Connected | 1. Ravi ticks Enable CKYC | refused "CKYC needs a tested Live connection first" | | |
| ☐ | E4 | Connection test | Acme connection Connected | 1. Ravi changes the service address | status back to "Not tested" | | |
| ☐ | E5 | Secret is never shown back | Saved connection | 1. Ravi opens it (show + edit + JSON) | secret never in page or JSON; no consumer-secret or private-key field | | |
| ☐ | E6 | Expiry warning | Signing cert expires in 30 days | 1. nightly expiry job runs twice | one alert to ops naming Acme, "signing", date; page shows "Expires in 30 days" | | |
| ☐ | E7 | Several records found | Registry returns two records | 1. Meera looks up | both shown; must choose; no OTP until chosen | | |
| ☐ | E8 | Not found | Registry has none for `BQTPS5521M` | 1. Meera looks up Priya | "No CKYC record was found for PAN BQTPS5521M" + continue by hand | | |
| ☐ | E9 | Lookup does not ask for a mobile number | — | 1. Meera opens the lookup | no mobile number field | | |
| ☐ | E10 | PAN corrected on a KYC | KYC 1 PAN changed to `MICPK8406R` | 1. saved | KYC 1 on new identity; no CKYC number shown | | |
| ☐ | E11 | CKYC identity per fund and PAN | PAN `micpk 8406q` | 1. saved | normalised to `MICPK8406Q`, same identity as KYC 2 | | |
| ☐ | E12 | CKYC identity per fund and PAN | KYC without PAN | 1. saved | no identity; Fetch CKYC Data refused with "Add a PAN to the KYC first.", no registry call | | |
| ☐ | E13 | CKYC identity per fund and PAN | KYC 1 deleted | 1. — | identity remains with consent + number for KYC 2 | | |
| ☐ | E14 | Search by PAN | Identity searched 3 days ago | 1. Meera looks up again | no new search call (reference reused) | | |
| ☐ | E15 | Wrong OTP | OTP screen | 1. Meera enters wrong OTP | stays, "That OTP is not correct", no new OTP | | |
| ☐ | E16 | OTP sent to registered contacts | Record has mobile + email | 1. OTP screen | shows "Mobile 84••••39", "Email so••••ar@digio.in", channel default Mobile | | |
| ☐ | E17 | Resend limit | 3 OTPs sent in last 30 min for identity (via KYC 1 and KYC 2) | 1. Meera resends | "Too many OTP requests for this PAN. Please try again in N minutes" | | |
| ☐ | E18 | Correct OTP | Email channel chosen | 1. correct email OTP | download succeeds, `otp_channel` EMAIL sent | | |
| ☐ | E19 | Old result still shown | KycData saved by 1.0 | 1. Meera opens it | name, addresses shown, note "Fetched from CKYC 1.0" | | |
| ☐ | E20 | Access to lookups | Any lookup | 1. call log inspected | PAN, OTP, photos masked in stored request/response | | |
| ☐ | E21 | Face check not offered to fund users | Meera at consent step, record without contacts | 1. — | only "Send consent form to investor" offered | | |
| ☐ | E22 | Consent without OTP | Uploaded document with owner tag "CKYC Download Consent" | 1. Meera clicks "Use uploaded form" | download with that file | | |
| ☐ | E23 | Signed consent form | Form signed after request expired | 1. signature completes | job re-initiates, then downloads | | |
| ☐ | E24 | District must belong to the state and pincode | State `GJ`, pincode `211003` | 1. save | "Pincode 211003 is not in a Gujarat district" | | |
| ☐ | E25 | All problems listed together | No photo, no officer | 1. Register clicked | one message lists "Photograph is missing" and "Verifying officer is missing" | | |
| ☐ | E26 | Registration details | Current address same as permanent ticked | 1. save | current address copied | | |
| ☐ | E27 | Registration details | Father/spouse flag "Spouse" without name | 1. save | "Spouse's name is missing" | | |
| ☐ | E28 | Registration details | Pincode `400001` | 1. picks pincode | district list narrowed to Mumbai | | |
| ☐ | E29 | Registration details | No KRA, CKYC download exists | 1. open form | pre-filled from CKYC download | | |
| ☐ | E30 | Register refused for a non-individual KYC | Non-individual KYC | 1. open form link | not offered: "Registering companies, trusts and other entities is not available yet" | | |
| ☐ | E31 | Access to registration | Crafted params `ckyc_status`, `ckyc_number` | 1. PATCH details | ignored | | |
| ☐ | E32 | Register hidden when a CKYC number exists | Identity has CKYC number | 1. open KYC | Register hidden, "Update CKYC record" shown | | |
| ☐ | E33 | Register refused for a non-individual KYC | Non-individual | 1. open KYC | Register hidden with message | | |
| ☐ | E34 | Double click | — | 1. Register clicked twice | one submission | | |
| ☐ | E35 | Second KYC while one is in progress | Submission in progress from KYC 1 | 1. open KYC 2 | "Submitted from KYC: Sourav Kumar · Awaiting registry", no actions | | |
| ☐ | E36 | Registration status | Submission already terminal | 1. stale job runs | no-op | | |
| ☐ | E37 | Registry resolves a duplicate itself | Registry reports CONFIRM_MATCH `10042416186717` | 1. poll | "Registered" + "Matched to an existing registry record" | | |
| ☐ | E38 | Register with CKYC | Picked documents | 1. payload built | files named `file01.jpg…`; the undertaking comes from the service's template; a declaration is attached only if one tagged "CKYC Declaration" was uploaded | | |
| ☐ | E39 | Register offered | KYC not verified | 1. open KYC | Register hidden | | |
| ☐ | E40 | Registration status | Digio returns unknown status "FOO" | 1. poll | stays "Awaiting registry"; logged | | |
| ☐ | E41 | None of these | H24 | 1. "None of these — register as new" | decision NM; back to "Awaiting registry" | | |
| ☐ | E42 | Deadline passes | Decision pending 15 days | 1. daily expiry job | "Failed — no decision within 15 days" + Resubmit | | |
| ☐ | E43 | Nothing changed | Update with no changes | 1. registry completes | "No changes to send" | | |
| ☐ | E44 | KYCs disagree | KYC 1 and KYC 2 differ in permanent address | 1. Update clicked | "These KYCs differ: Permanent address" + names most recent KYC | | |
| ☐ | E45 | Registration status | KYC list with 25 KYCs | 1. page loads | one identity query (no N+1) | | |
| ☐ | E46 | Registration status | Panel | 1. each status | "What's next" line per status | | |
| ☐ | E47 | Filter KYCs not registered | Ransack param `ckyc_status_eq=registered` | 1. list | filtered via allowlisted scope only | | |
| ☐ | E48 | CKYC permission gated | CKYC not enabled for Acme | 1. open KYC | no CKYC panel | | |
| ☐ | E49 | Enable allowed with a UAT connection on staging | Staging with `CKYC_ALLOW_UAT=1`; Acme connection UAT + Connected | 1. Ravi ticks Enable CKYC | saved; lookups use the UAT service | | |
| ☐ | E50 | Switching environment needs a new test | Acme connection UAT + Connected | 1. Ravi edits it to Live, same service URL | status back to "Not tested" | | |
| ☐ | E51 | Test passes when the test PAN is not found | Real `CKYC_TEST_PAN`, not in CKYC | 1. Ravi clicks "Test connection" | "Connected". Note Digio's exact "no record" wording | | |
| ☐ | E52 | Old 1.0 result kept | A KYC with a CKYC 1.0 result | 1. With the connection Failed, Meera looks up. 2. With it Connected, looks up again | 1: refused, 1.0 result still shows. 2: OTP screen; 1.0 record kept in the call log | | |
| ☐ | E53 | 1.0 choice restarts on 2.0 | A KYC left on 1.0's "choose a record" | 1. Meera picks a record | PAN searched again on 2.0; OTP screen | | |
| ☐ | E54 | SUCCESS without a CKYC number | Only if Digio ever answers SUCCESS without `ckyc_no` (A52) | 1. Status poll runs | stays "Submitted · Awaiting registry"; no Register button | | |
| ☐ | E55 | KYC saved before the release | A verified KYC created before deploy, details complete | 1. Open it. 2. Register with CKYC | 1: "Not registered", Register offered. 2: submitted. After `ckyc:link_identities` it shows in the CKYC list column | | |
| ☐ | E56 | Rejected after a registry match | Automated only (needs Digio to send both flags) | — | — | | covered by `ckyc_registration.feature` |
| ☐ | E57 | Cleared detail stays cleared | KYC named "Priya Kumari Shah" | 1. Clear the middle name, save. 2. Reopen | middle name still empty | | |
| ☐ | E58 | Aadhaar kept as last 4 | — | 1. Proof of address Aadhaar, number 1234 5678 9012, save. 2. Reopen | only 9012 shown | | |
| ☐ | E59 | Refused search reference | A lookup reused within 15 days, Digio refuses it | 1. Look up. 2. Look up again | 1: "could not be opened". 2: searched again, OTP screen | | |
| ☐ | E60 | 1.0 record kept when 2.0 finds nothing | A KYC with a 1.0 result whose PAN 2.0 doesn't find | 1. Look up. 2. View CKYC Data | 1: not found. 2: the 1.0 record, "Fetched from CKYC 1.0" | | |
| ☐ | E61 | Saved details still pre-fill | A KYC with a CKYC record, details not yet looked up | 1. Open and save the CKYC details. 2. Look up with OTP. 3. Reopen the details | 3: address and relation filled from the download | | |
| ☐ | E62 | Refusal that isn't about the reference | Automated only | — | — | | covered by `ckyc_lookup.feature` |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Test fails because the certificate is not approved | Service returns TLS/495 error | 1. Ravi tests | "Failed" + "Waiting for CERSAI to approve the mTLS certificate" | | |
| ☐ | X2 | Test fails because the service cannot be reached | Service does not answer | 1. Ravi tests | "Failed" + "CapHive's CKYC service for this fund is not responding" | | |
| ☐ | X3 | One connection per fund entity | — | 1. Ravi saves service `http://169.254.169.254` | refused "Service URL is not an allowed CKYC host" | | |
| ☐ | X4 | CKYC not offered outside India | App region is US | 1. Ravi creates a connection | refused "CKYC is only available in the India region" | | |
| ☐ | X5 | Actions refused when the connection later fails | Acme connection Failed, CKYC enabled | 1. Meera starts a lookup | refused "CKYC is not available for this fund right now. Please contact support." | | |
| ☐ | X41 | Test connection with CERSAI refusing the login | A UAT connection before CERSAI approves the certificates | 1. Test connection | "Failed" with "CKYC 2.0 token rejected…", not "Connected" | | seen on staging 2026-12-03 |
| ☐ | X6 | Search by PAN | Service times out on search | 1. Meera looks up | "The CKYC registry isn't responding right now…" | | |
| ☐ | X7 | Resend limit | Resend within 90 s | 1. Meera resends | "Please wait N seconds before requesting another OTP" | | |
| ☐ | X8 | Wrong OTP | Registry returns error on download | 1. Meera enters OTP | shows the registry message; stays on OTP | | |
| ☐ | X9 | Actions refused | Acme connection not usable | 1. Meera looks up | X5 message, no call | | |
| ☐ | X10 | Search by PAN | Service returns 500 | 1. any call | `Unavailable` → registry-down message | | |
| ☐ | X11 | Search by PAN | Service returns 401 | 1. any call | "CKYC is not available for this fund right now. Please contact support." + ops alert | | |
| ☐ | X12 | Search by PAN | Service returns non-JSON | 1. any call | registry-down message | | |
| ☐ | X13 | Face check fails | Photo does not match | 1. investor submits | "The photo didn't match the registry's record" with retry / consent form | | |
| ☐ | X14 | Consent without OTP | Photo > 500 KB after compression | 1. submits | "Photo is too large" and no call | | |
| ☐ | X15 | Rejected with a reason | Registry rejects with district message | 1. poll | "Rejected" + "Entered Permanent District code does not exist for state GJ" + "Fix and resubmit" | | |
| ☐ | X16 | Documents over the size limit | Documents total > 440 KB | 1. Register | "Documents are too large for the registry: the photo, PAN card, address proof and any signed declaration must be under 440 KB together…"; nothing sent | | |
| ☐ | X17 | Registry unavailable | Service unreachable on submit | 1. job | retried, "Waiting to send"; after 5 → "Failed" | | |
| ☐ | X18 | Rejected with a reason | X15 | 1. Meera fixes and resubmits | new submission row; old kept | | |
| ☐ | X19 | Registration status | Digio 400 "already in processing" | 1. submit | treated as submitted | | |
| ☐ | X20 | Investor cannot decide | Sourav (investor) opens own KYC while decision pending | 1. — | "Under review by Acme Capital", no matches | | |
| ☐ | X21 | Possible duplicate decision | Submission not awaiting decision | 1. decide posted | refused "This submission isn't waiting for a decision" | | |
| ☐ | X22 | Possible duplicate decision | Decide API error | 1. decide | message shown, status unchanged | | |
| ☐ | X23 | Other firm's user refused | Bina (Beta) | 1. requests Acme KYC lookup by URL | not authorized, no registry call | | |
| ☐ | X24 | Other firm's user refused a decision | Bina | 1. posts decision on Acme submission | not authorized, nothing sent | | |
| ☐ | X25 | User without verify rights refused | Arjun (no verify) | 1. posts register | not authorized, nothing sent | | |
| ☐ | X26 | Fund admin refused | Meera (fund admin) | 1. opens Admin › CKYC connections | not authorized | | |
| ☐ | X27 | Face check not offered to fund users | Ravi impersonating Sourav | 1. posts face_auth | not authorized | | |
| ☐ | X28 | Access to registration | Sourav (investor) | 1. posts register on own KYC | not authorized | | |
| ☐ | X29 | Return address off the site ignored | — | 1. Open a lookup page with `back_to=https://evil.example/phish` | "Skip for now" goes to the KYC's CKYC comparison, not the other site | | |
| ☐ | X30 | Unexpected error while sending | Automated only (can't be caused by hand) | — | — | | covered by `ckyc_registration.feature` |
| ☐ | X31 | Connection fails while a submission is with the registry | Submitted registration | 1. Stop the fund's container and re-test so the connection is Failed. 2. Wait for a poll | no error shown; once fixed and re-tested, the status updates | | |
| ☐ | X32 | Foreign tax id in the PAN field | India region | 1. Save a KYC with a 12+ character tax id | saves; no CKYC panel actions | | |
| ☐ | X33 | Matches page on the read replica | Automated only | — | — | | covered by `ckyc_duplicates_updates.feature` |
| ☐ | X34 | Registration refused with a validation answer | Digio UAT: send a record it rejects at once | 1. Register | "Rejected" with Digio's message, not "Submitted" | | |
| ☐ | X35 | Decision refused with a validation answer | Automated only | — | — | | covered by `ckyc_duplicates_updates.feature` |
| ☐ | X36 | PNG photograph | A PNG among the KYC's documents | 1. Pick it as the photograph | "Photograph must be a JPG, PDF or TIFF file (…)"; no Register button | | |
| ☐ | X37 | Refused search before registering | Automated only | — | — | | covered by `ckyc_registration.feature` |
| ☐ | X38 | 4xx that isn't JSON | Automated only | — | — | | covered by `ckyc_registration.feature` |
| ☐ | X39 | File type checked when sending | Automated only | — | — | | covered by `ckyc_registration.feature` |
| ☐ | X40 | Foreign tax id on the KYC page | A KYC with a 12+ character foreign tax id as PAN | 1. Open the KYC | CKYC panel: "CKYC needs an Indian PAN on the KYC (like ABCDE1234F)." | | |
| ☐ | X42 | Lookup while CERSAI refuses the login | Same | 1. Look up a KYC | "CKYC could not search for PAN … right now"; not "No CKYC record was found" | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | KYC › CKYC panel | open a verified KYC | panel under the KYC details | | |
| ☐ | J1.2 | CKYC panel | — | status badge from the identity (e.g. "Not registered") | | |
| ☐ | J1.3 | CKYC panel | — | every blocking item listed, each linked to its field | | |
| ☐ | J1.4 | CKYC panel | click Register with CKYC | panel changes in place to "Submitted · Awaiting registry" | | |
| ☐ | J2.1 | Admin › CKYC connections | open list | one row per fund, status, environment | | |
| ☐ | J2.2 | connection page | click Test connection | status and message updated, time shown | | |
| ☐ | J3.1 | KYC list | add filter "CKYC: Not registered" | only matching KYCs; CKYC column badges | | |
| ☐ | J4.1 | Possible duplicates page | open from the panel | matches table, deadline badge, "This one" per row, "None of these" | | |

---

## Role Sweep

| ☐ | ID | Role | Look up | Register / update / decide | See status | Admin connections |
|---|---|---|---|---|---|---|
| ☐ | R1 | Meera (verify) | allowed | allowed | yes | refused |
| ☐ | R2 | Arjun (edit, no verify) | allowed | refused (even by direct link) | yes | refused |
| ☐ | R3 | Sourav (investor, own KYC) | allowed (+ live photo) | refused | status only | refused |
| ☐ | R4 | Bina (other entity) | refused | refused | no | refused |
| ☐ | R5 | Ravi (CapHive admin) | as impersonated user; no live photo | as impersonated user | yes | allowed |

---

## Cross-cutting Checks

| ☐ | ID | What to check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Notification emails (registered, rejected, decision needed, consent download) | received; dates in the same format as other CapHive emails | | |
| ☐ | C2 | Screen dates (panel, deadlines, test time) | locale date format | | |
| ☐ | C3 | Narrow / mobile width | panel, OTP screen and matches page usable | | |
| ☐ | C4 | Tenant isolation | Bina cannot open Acme's KYC, lookup, submission or matches by URL | | |
| ☐ | C5 | Regression: existing Compare screen, KRA lookup, KYC list, KYC edit | unchanged behaviour | | |
| ☐ | C6 | Security event | creating a connection, replacing its secret and enabling CKYC appear on Security Events | | |
| ☐ | C7 | HTML in investor name `<b>Priya</b>` | shown as text on panel, matches and emails | | |
| ☐ | C8 | Secret never shown | connection page and its JSON never contain the API secret | | |
| ☐ | C9 | Support impersonation | Ravi impersonating Sourav cannot take the live photo | | |

---

## Manual-only Checks

Things the automated tests can't cover: real devices, real third parties, and the JavaScript on the page.

| ☐ | ID | What to check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | M1 | Live photo on a real iPhone (Safari) and Android phone (Chrome), and on a laptop camera | camera opens; a good photo downloads the record; a denied camera permission shows a clear message; the photo sent stays under 500 KB | | |
| ☐ | M2 | Real e-sign round trip for the consent form | investor gets the email, signs, the record downloads within a minute and Meera is notified | | |
| ☐ | M3 | Consent PDF | dates as dd-mm-yyyy; layout matches CERSAI's "Consent to Access and Download My CKYC Record" | | |
| ☐ | M4 | Pincode on the CKYC details form | typing a 6-digit pincode narrows the district list and sets the state | | |
| ☐ | M5 | Resend OTP countdown | Resend is disabled for 90 seconds, then enabled | | |
| ☐ | M6 | Real OTP delivery | OTP arrives on the testbed record's mobile and email | | |
| ☐ | M7 | Digio's real wording | record: the mTLS refusal (X1), "no record" (E51), "no changes" on an update (A46), whether SUCCESS carries `ckyc_no` (A52) | | |
| ☐ | M8 | Possible-duplicate answer from Digio UAT | matches page shows photo, name, age, contacts, match %; "This one" and "None of these" accepted with the API login (A18) | | |
| ☐ | M9 | Registration retry timing (X17) | with the service stopped, "Failed" after about 75 minutes (retries at 5, 10, 20, 40 min) | | |
| ☐ | M10 | A CKYC 1.0 OTP row after the switch (E53) | on a KYC whose 1.0 lookup sent an OTP before this release, entering the OTP shows "CKYC has moved to a new service since this OTP was sent. Use Fetch CKYC Data to send a new one." | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |

### Key backup (operations)

| ☐ | ID | Check | Setup | Steps | Expected | Result | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H30 | Back up and restore a fund's keys | A provisioned fund | 1. Run the backup from the checklist step 2.4. 2. `ckyc:keys:show`. 3. Compare with `sha256sum` on the host | Same names and hashes; the `.yml.enc` shows no key text | | |
| ☐ | X43 | Backup refused without a private key | — | Pipe a tar without `mtls_private_key.pem` | "missing ckyc2-keys/mtls_private_key.pem" | | |

### Verifying officers (tagged users)

| ☐ | ID | Check | Setup | Steps | Expected | Result | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E63 | Deactivated officer drops off | A KYC's details picked an officer | 1. Deactivate the officer's user 2. Open the KYC's CKYC details | Not offered; "Verifying officer is missing" | | |
| ☐ | X46 | CKYC number checked | — | Tag a user CkycOfficer with CKYC number "12345" | "must be the officer's 14-digit CKYC number" | | |
| ☐ | X47 | Employee can't make themselves an officer | A non-admin employee | Edit own profile, add tag CkycOfficer | Tag not saved | | |
