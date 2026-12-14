# Restore CKYC 1.0 — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes one Cucumber scenario (restored or new).
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Spec](specs/kyc/ckyc-1-0-lookup/spec.md) ·
> [LLD](lld.md)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Version switch — Phase 1](#1-version-switch--phase-1)
- [2. Lookup and mobile — Phase 1](#2-lookup-and-mobile--phase-1)
- [3. Several records — Phase 1](#3-several-records--phase-1)
- [4. Failures and OTP limits — Phase 1](#4-failures-and-otp-limits--phase-1)
- [5. 2.0 dark — Phase 1](#5-20-dark--phase-1)
- [6. Rows left on 2.0 — Phase 1](#6-rows-left-on-20--phase-1)
- [7. Digio v1.3 alignment — Phase 2](#7-digio-v13-alignment--phase-2)
- [8. Robustness — Phase 3](#8-robustness--phase-3)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1 — restore"]
        G1["1 Version switch"]
        G2["2 Lookup and mobile"]
        G3["3 Several records"]
        G4["4 Failures and OTP limits"]
        G5["5 2.0 dark"]
        G6["6 Rows left on 2.0"]
    end
    subgraph P2["Phase 2 — align to the document"]
        G7["7 Digio v1.3 alignment"]
    end
    subgraph P3["Phase 3 — robustness"]
        G8["8 Robustness"]
    end
    G1 & G2 & G3 & G4 & G5 & G6 & G7 & G8 --> S["kyc/ckyc-1-0-lookup<br/>(delta)"]
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the
  whole file.
- **Spec scenario** column: `SC: <scenario name>` from [the delta spec](specs/kyc/ckyc-1-0-lookup/spec.md).
- **Feature** column, under `features/`:
  - **Restored** (from `e430d8ae01^`, scenario name in quotes): `misc/ckyc_kra.feature`,
    `misc/ckyc_kra_errors.feature`, `misc/ckyc_kra_followups.feature`, `misc/ckyc_kra_review.feature`.
  - **New:** `misc/ckyc_1_0_lookup.feature` (phases 1 and 2), `misc/ckyc_1_0_robustness.feature` (phase 3),
    `security/ckyc_2_0_dark.feature` (phase 1).
- Phase 2 changes the restored scenarios' fixtures and registry texts to the document's; their names stay.
- Every scenario carries a comment `# E12 — Edge case: …`.
- Digio is faked at `KycVerify`'s `api_*` methods unless the row says **HTTP** (WebMock on the Digio address).

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Server | test env | `CKYC_VERSION` unset unless the row says otherwise |
| Fund | Acme Capital | `enable_ckyc` on, `enable_kra` on, FI code `IN13819` |
| Other fund | Beta Capital | CKYC on, its own KYC 880 |
| Fund user | Meera | Acme, may edit KYCs |
| Support user | Arjun | super/support role |
| Investor | Ravi Kumar | PAN `ABCDE1234F`, DOB `01/01/1994`, registered mobile `9820012345` |
| Search answer, one record | `search_response` | `ckyc_number` `XXXXXXXXXX5555`, `ckyc_reference_id` `INHELN17011111`, `name` "RAVI KUMAR", `mobile_number` `XXXXXX2345` |
| Search answer, two records | `search_results` | `INHELN11111111` (Suresh Kumar, age 41, mobile `XXXXXX6045`), `INHELN22222222` (Mohan Kumar, age 29, mobile `XXXXXX2345`) |
| get_otp answer | — | `success` true, `request_id` `RQTQR89WVNH5RAHY` |
| Download answer | — | `ckyc_no` `99892672230965`, `personal_details` (name "RAVI KUMAR", `perm_address_city` "MUMBAI", `mobile_no` `9820012345`, `pan` `ABCDE1234F`), one `image_details` photo |
| Company KYC | Kumar Traders Pvt Ltd | `kyc_type` non_individual, PAN `AAACK1234F` |
| 2.0 leftover row | KYC 7's CKYC data | `api_version` 2, no `response`, no `phone` |

---

## 1. Version switch — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Unset runs 1.0 | `CKYC_VERSION` unset | Meera clicks Continue to CKYC for Ravi | the 1.0 search is called once; OTP screen shows "registered mobile ••••••2345" | SC: Setting not present | `security/ckyc_2_0_dark.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | `v2` is not 2 | `CKYC_VERSION=v2` | the lookup runs | the 1.0 search is called; no "CKYC connections" in the admin menu | SC: Unexpected value | `security/ckyc_2_0_dark.feature` |
| E2 | `true` and `1` are not 2 | outline: `true`, `1` | the lookup runs | 1.0 | SC: Unexpected value | `security/ckyc_2_0_dark.feature` |
| E3 | `2` turns 2.0 on | `CKYC_VERSION=2` | Arjun opens the admin menu | "CKYC connections" is listed | SC: Value 2 | `security/ckyc_2_0_dark.feature` |

---

## 2. Lookup and mobile — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H2 | PAN + mobile, one record | Acme, KRA Validated | Meera enters `ABCDE1234F`, `01/01/1994`, `98200 12345`, Next, Continue to CKYC | "An OTP has been sent by CKYC to the investor's registered mobile ••••••2345" | SC: One record found | `misc/ckyc_kra.feature` "Create KYC with CKYC and KRA enabled - All inputs provided" |
| H3 | Right OTP | H2's OTP screen | Meera enters `482913`, Submit | "CKYC Data found for PAN: ABCDE1234F"; compare screen offers Select CKYC Data | SC: Right OTP | `misc/ckyc_kra.feature` "Create KYC with CKYC enabled - Successful verification" |
| H4 | KRA off | Acme with KRA off | Next with PAN + mobile | OTP screen, no KRA step | SC: KRA off | `misc/ckyc_1_0_lookup.feature` |
| H5 | Investor self-serve | Ravi opens his KYC request | PAN, DOB, mobile, Next | KRA step, then the same OTP screen | SC: Investor lookup | `misc/ckyc_kra.feature` "Investor completes KYC process after receiving a request" |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E4 | Formatted number | New KYC form | mobile `+91 98200 12345`, Next | CKYC data `phone` is `9820012345` | SC: Formatted number accepted | `misc/ckyc_1_0_lookup.feature` |
| E5 | Short number | New KYC form | mobile `123 456 789`, Next | "Mobile number must be a 10-digit mobile number"; no KYC for `ABCDE1234J` | SC: Short number refused | `misc/ckyc_kra_errors.feature` "A mobile number that isn't 10 digits is caught before the KYC is saved" |
| E6 | Blank mobile | New KYC form, mobile blank | Next, Continue to CKYC | KYC saved; "A 10-digit mobile number is needed to send the CKYC OTP."; 0 registry calls | SC: No mobile at the CKYC step | `misc/ckyc_1_0_lookup.feature` |
| E7 | CKYC off | Acme with CKYC off | New KYC form | no Mobile number field | SC: Field hidden when CKYC is off | `misc/ckyc_1_0_lookup.feature` |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Change the mobile | OTP sent to ••••••1111 | Change it, mobile `98200 54321`, Save | new OTP to "••••••4321" | SC: Change the mobile | `misc/ckyc_kra.feature` "Edit and refetch CKYC data with a new phone number" |

---

## 3. Several records — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | Pick one of two | search finds two records | Continue to CKYC; pick the second; Send OTP to this record | choose page first, 0 OTPs; then 1 OTP for the picked record | SC: Two records; SC: Record picked | `misc/ckyc_kra_followups.feature` "When CKYC finds several records for the PAN the user picks one before the OTP is sent" |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X2 | Record not from the search | the two-record search | a request picks `INHELN99999999` (phase 1: a CKYC number not listed) | "Please choose one of the CKYC records found for this PAN."; 0 OTPs | SC: Record not from the search | `misc/ckyc_kra_followups.feature` "Only a record from the search can be chosen" |

---

## 4. Failures and OTP limits — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Continue without | New KYC form | Continue without CKYC/KRA | KYC saved, no registry call | — (unchanged 1.0 behaviour) | `misc/ckyc_kra.feature` "Create KYC with CKYC enabled - Continue without verification" |
| H8 | Fields picked from CKYC | downloaded record | Meera picks name from CKYC, address from KRA, saves | only those values copied | — (unchanged 1.0 behaviour) | `misc/ckyc_kra_review.feature` "Picking each field from a different source copies only those values" |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E8 | Call log | a full lookup | search, OTP, download | the CKYC data's call log has 3 entries, each with request and answer | SC: Call log kept | `misc/ckyc_1_0_lookup.feature` |
| E9 | Limits on the server | OTP sent at 10:00 | ask again at 10:00:30; then at +2, +4, +6 min | "Please wait"; success; success; "Too many OTP requests"; registry asked for 3 OTPs; after 31 min a send succeeds | SC: Too soon; SC: Fourth OTP | `misc/ckyc_kra_errors.feature` "OTPs are limited on the server, not just by the page timer" |
| E10 | Allowance reset | 1 OTP sent | right OTP | 3 OTPs left | SC: Allowance reset | `misc/ckyc_kra_errors.feature` "A successful download resets the OTP allowance" |
| E11 | PAN changed | record downloaded | PAN changed to `ZZZZZ9999Z` | no CKYC number, no answer | — (fetch, change and re-fetch) | `misc/ckyc_kra_errors.feature` "Changing the PAN on CKYC data forgets the old CKYC number" |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X3 | Refresh on the OTP screen | OTP sent 1 minute ago | reload | "An OTP was already sent"; still 1 OTP asked | SC: Refresh on the OTP screen | `misc/ckyc_kra_errors.feature` "Refreshing the OTP screen does not send another OTP" |
| X4 | Not the registered mobile | registry refuses get_otp (phase 1: "Auth factor value does not match"; phase 2: "Download failed. Auth Factor does not match that registered in the KYC record") | fetch with `+91 98200 12345` | "••••••2345 isn't the mobile registered with CKYC" | SC: Not the registered mobile | `misc/ckyc_kra_errors.feature` "The registered-mobile mismatch is explained" |
| X5 | Failed download outline | OTP sent | download refused: invalid / expired | "That OTP is not correct" / "This OTP has expired" | SC: Wrong OTP; SC: Expired OTP | `misc/ckyc_kra_errors.feature` "A failed CKYC download is explained" |
| X6 | Wrong OTP stays | registry refuses as invalid | Submit `111111` | message, still on the OTP screen, 1 OTP asked | SC: Wrong OTP | `misc/ckyc_kra_errors.feature` "A wrong OTP keeps the user on the OTP screen" |
| X7 | Not in CKYC | search answers `success` false, "No record found" | Continue to CKYC for `ZZZZZ9999Z` | "No CKYC record was found for PAN ZZZZZ9999Z. Continue with KRA data if you have it, or fill the KYC by hand." | SC: Not in the registry | `misc/ckyc_1_0_lookup.feature` |
| X8 | Registry down | search times out / HTTP 502 HTML | Continue to CKYC | "The CKYC registry isn't responding right now…"; status `Unavailable` | SC: Registry not responding | `misc/ckyc_1_0_lookup.feature` |
| X9 | Unexpected failure after a call | the download raises after Digio answered | Submit | "Something went wrong while contacting CKYC…"; the call log still holds the answer | SC: Call log kept | `misc/ckyc_kra_followups.feature` "The registry call log is kept when something unexpected fails after the call" |

---

## 5. 2.0 dark — Phase 1

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E14 | KYC page | verified KYC, CKYC on | Meera opens it, then saves it | no Register with CKYC panel; no CKYC details action; no CKYC identity created | SC: KYC page; SC: Saving a KYC | `security/ckyc_2_0_dark.feature` |
| E15 | KYC list | CKYC on | open the list; then `?q[ckyc_status_eq]=not_registered` | no CKYC column, no "CKYC: Not registered" filter; the param filters nothing | SC: KYC list | `security/ckyc_2_0_dark.feature` |
| E16 | Admin menu | — | Arjun opens the admin menu | no "CKYC connections" | SC: Admin and users | `security/ckyc_2_0_dark.feature` |
| E17 | User form | company admin edits a user | submits `ckyc_officer_name` | no officer fields shown; the value is not saved | SC: Admin and users | `security/ckyc_2_0_dark.feature` |
| E18 | Consent e-sign hook | a document named as a CKYC consent form is signed | the e-sign callback runs | no CKYC submission is touched | SC: Direct address | `security/ckyc_2_0_dark.feature` |
| E19 | Jobs | — | `CkycStatusPollJob`, `CkycCertificateExpiryJob`, `CkycDecisionExpiryJob` run | no HTTP, no mail, no row changed (the connection holds no certificate; with one, see E34) | SC: Background jobs | `security/ckyc_2_0_dark.feature` |
| E24 | Enable CKYC | Acme with FI code `IN13819`; its CKYC connection missing, Not tested or Failed; then Live and Connected | Arjun switches CKYC on; then clears the FI code | refused: "CKYC needs a tested Live connection first"; with the tested connection it saves; without the FI code: "FI code is required to enable CKYC" | SC: No usable connection; SC: Tested connection; SC: No FI code | `security/ckyc_2_0_dark.feature` |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X10 | 2.0 addresses refused | outline: ckyc_details, update_ckyc_details, ckyc_register, ckyc_update, ckyc_districts, ckyc_consent, send_ckyc_consent_form, use_ckyc_uploaded_form, ckyc_face_auth, ckyc_submission matches/decide, ckyc_connections index/new/test | Meera / Arjun requests it directly | refused as not allowed; 0 registry calls | SC: Direct address | `security/ckyc_2_0_dark.feature` |
| X11 | Other firm's CKYC data | Beta Capital's KYC 880 CKYC data | Meera opens its OTP screen and choose page | refused | — (tenant isolation, unchanged) | `security/ckyc_2_0_dark.feature` |

---

## 6. Rows left on 2.0 — Phase 1

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E12 | 2.0 leftover row | KYC 7's CKYC data (`api_version` 2, no answer, no mobile) | Fetch CKYC Data with mobile `98200 12345`, Save | `api_version` 1; OTP screen "••••••2345"; no "CKYC has moved to a new service" | SC: Row prepared by 2.0 | `misc/ckyc_1_0_lookup.feature` |
| E13 | New CKYC Data under 1.0 | — | New CKYC Data, PAN `ABCDE1234A`, mobile `1234567890`, Save | row `api_version` 1; OTP screen; after download no "Fetched from CKYC 1.0" badge | SC: New CKYC data for another PAN; SC: Old 1.0 record badge | `misc/ckyc_1_0_lookup.feature` |

---

## 7. Digio v1.3 alignment — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H10 | Sample requests (HTTP) | Digio stubbed at `/digio-ckyc/v4/client/kyc/ckyc/*` | Continue to CKYC for Ravi | search body `{customer_id: "KYC-<id>", fi_code: "IN13819", id_values: [{id_no: "ABCDE1234F", id_type: "PAN"}]}`; get_otp body `{customer_id, fi_code: "IN13819", ckyc_id: "INHELN17011111", customer_type: "INDIVIDUAL", auth_values: [{auth_factor_type: "MOBILE_NO", auth_factor_value: "9820012345"}]}` | SC: OTP requested with the reference id | `misc/ckyc_1_0_lookup.feature` |
| H11 | Download read | OTP sent | Submit `474746`; download answers personal details, no `success` key | status `Success`; compare shows "Ravi Kumar", city "Mumbai", the photo; download body `{customer_id, fi_code: "IN13819", otp: "474746", request_id: "RQTQR89WVNH5RAHY", validate: "Y"}` | SC: Download answer recognised | `misc/ckyc_1_0_lookup.feature` |
| H12 | Resend | OTP sent at 10:00 | Resend OTP at 10:02; answer "OTP re-sent successfully to registered Mobile number XXXXXX2345. Remaining attempts= 2" | download called with `otp: ""` and `RQTQR89WVNH5RAHY`; "The OTP was sent again to ••••••2345."; 1 OTP left | SC: Resend | `misc/ckyc_1_0_lookup.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E25 | Choose screen | the two-record search | choose page | each record shows its masked CKYC number and "Mobile ••••6045" / "Mobile ••••2345"; radio values are `INHELN11111111`, `INHELN22222222` | SC: Mobile hint | `misc/ckyc_1_0_lookup.feature` |
| E26 | No mobile on the record | get_otp answers "Download failed. Mobile number is not registered in the KYC record. Please download using bulk file methods" | Continue to CKYC | "This CKYC record has no mobile number, so CKYC can't send an OTP. …"; status `Send OTP Failed` | SC: No mobile on the record | `misc/ckyc_1_0_lookup.feature` |
| E27 | Attempts left | download answers "Invalid OTP entered. Remaining attempts:2" | Submit `111111` | OTP screen stays: "That OTP is not correct (2 attempts left)…" | SC: Wrong OTP | `misc/ckyc_1_0_lookup.feature` |
| E28 | OTP cancelled | 1 OTP sent; download answers "Download failed as OTP validation was unsuccessful" | Submit | "That OTP was entered wrongly too many times, so CKYC cancelled it. …"; no pending OTP; 2 OTPs left (not 3); the next send calls get_otp again | SC: Wrong OTP too many times | `misc/ckyc_1_0_lookup.feature` |
| E29 | Resends used up | resend answers "Download failed. Number of attempts to resend OTP exceeded 3" | Resend OTP | "CKYC won't resend this OTP again. …"; no pending OTP | SC: CKYC refuses another resend | `misc/ckyc_1_0_lookup.feature` |
| E30 | Digio's own 90 s rule | resend answers "Resend OTP will be enabled after 90s from first request" | Resend OTP | "An OTP was sent a moment ago. Please wait …"; allowance unchanged | SC: Too soon | `misc/ckyc_1_0_lookup.feature` |
| E31 | Company KYC | Kumar Traders Pvt Ltd | Continue to CKYC | "CKYC lookup by OTP works only for individuals. …"; 0 registry calls | SC: Company KYC | `misc/ckyc_1_0_lookup.feature` |
| E32 | Fund's own service (HTTP) | the fund's connection: Live, Connected, URL `http://ckyc-test.test:1431`, API login `fund-app` / `fund-secret` | search | the call goes to `http://ckyc-test.test:1431/digio-ckyc/v4/client/kyc/ckyc/search` with that Basic login | SC: Fund's own CKYC service | `misc/ckyc_1_0_lookup.feature` |
| E33 | No usable connection | the fund's connection missing, Not tested, or Failed | Continue to CKYC | "CKYC isn't set up for this fund yet. …"; 0 registry calls | SC: No usable CKYC connection | `misc/ckyc_1_0_lookup.feature` |
| E34 | Fund's certificate about to expire | the fund's connection holds its `.cer` as the signing certificate, expiring in 30 days | the nightly check runs twice | 1 email to CapHive support naming the fund and "signing", pointing to `docs/operations/ckyc_1_3_setup.md`; none at 31 days or without a certificate; scheduled every night | SC: Fund's certificate about to expire; SC: Certificate not due yet; SC: No certificate on the connection; SC: Checked every night | `misc/ckyc_1_0_certificate_expiry.feature` |
| E35 | Key backup | the fund's `ckyc-keys/` (binary `private_key.jks` and its `.cer`) from the CKYC host | backup, then restore | the backup is encrypted; restore gives back the same bytes, owner-only; a tar without `private_key.jks` is refused | SC: Keystore backed up and restored; SC: Backup refused without the keystore | `misc/ckyc_1_0_key_backup.feature` |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X12 | Search refused (HTTP 400) | search answers 400 `{code: "BAD_REQUEST", message: "Provided Id no's is invalid"}` | Continue to CKYC | "No CKYC record was found for PAN … (Provided Id no's is invalid)"; status `Not Found`, not `Unavailable` | SC: Not in the registry | `misc/ckyc_1_0_lookup.feature` |
| X13 | Download only (HTTP) | Digio stubbed, any other path raises | a full lookup with a resend | only `…/search`, `…/get_otp`, `…/download` were called | SC: Full lookup | `misc/ckyc_1_0_lookup.feature` |
| X14 | 2.0 answer kept | KYC 7's row holds a 2.0 download (personal details) | Fetch CKYC Data on 1.0 | before the new download, the CKYC data page still shows the 2.0 name; after it, the new one | — (Rows left on 2.0: remains readable) | `misc/ckyc_1_0_lookup.feature` |

---

## 8. Robustness — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H9 | Mobile kept across a KRA retry | KRA answers "not found" for DOB `01/01/1995` | mobile `98200 12345`, Next; correct DOB on the KRA step; Continue to CKYC | OTP to "••••••2345", mobile not asked again | SC: Mobile kept across a KRA retry | `misc/ckyc_1_0_robustness.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E20 | Back then Next | OTP screen reached | Back to the lookup form, Next | 1 KYC for `ABCDE1234F` | SC: Back then Next | `misc/ckyc_1_0_robustness.feature` |
| E21 | No mobile in addresses | — | form → KRA step → OTP screen | no request path or query contains `9820012345` | SC: Mobile not in addresses | `misc/ckyc_1_0_robustness.feature` |
| E22 | Double-click | CKYC on | double-click Next; double-click Submit | 1 KYC, 1 search; 1 download; buttons show busy | SC: Double-click on Next | `misc/ckyc_1_0_robustness.feature` |
| E23 | Dev scrub | a CKYC row with phone `9820012345` | `DevPiiScrubber` runs | phone replaced by other digits, still 10 long | — (design Security 21) | `misc/ckyc_1_0_robustness.feature` |

---

## Coverage

| Spec scenario | Rows |
|---|---|
| Setting not present | H1 |
| Unexpected value | E1, E2 |
| Value 2 | E3 |
| One record found | H2 |
| OTP requested with the reference id | H10 |
| Fund's own CKYC service | E32 |
| No usable CKYC connection | E33 |
| Fund's certificate about to expire / Certificate not due yet / No certificate on the connection / Checked every night | E34 |
| Keystore backed up and restored / Backup refused without the keystore | E35 |
| Right OTP | H3 |
| KRA off | H4 |
| Download answer recognised | H11 |
| Call log kept | E8, X9 |
| Formatted number accepted | E4 |
| Short number refused | E5 |
| No mobile at the CKYC step | E6 |
| Field hidden when CKYC is off | E7 |
| Two records / Record picked | H6 |
| Mobile hint | E25 |
| Record not from the search | X2 |
| Not in the registry | X7, X12 |
| Not the registered mobile | X4 |
| No mobile on the record | E26 |
| Wrong OTP | X5, X6, E27 |
| Wrong OTP too many times | E28 |
| Expired OTP | X5 |
| Registry not responding | X8 |
| Too soon | E9, E30 |
| Fourth OTP | E9 |
| Resend | H12 |
| CKYC refuses another resend | E29 |
| Allowance reset | E10 |
| Refresh on the OTP screen | X3 |
| Change the mobile | X1 |
| New CKYC data for another PAN | E13 |
| Investor lookup | H5 |
| Row prepared by 2.0 | E12, X14 |
| Full lookup (download only) | X13 |
| Company KYC | E31 |
| No usable connection / Tested connection / No FI code | E24 |
| KYC page | E14 |
| KYC list | E15 |
| Admin and users | E16, E17 |
| Direct address | X10, E18 |
| Saving a KYC | E14 |
| Background jobs | E19 |
| Old 1.0 record badge | E13 |
| Double-click on Next | E22 |
| Back then Next | E20 |
| Mobile kept across a KRA retry | H9 |
| Mobile not in addresses | E21 |

- Restored `@ckyc` scenarios not named in a row also come back and must pass:
  - `ckyc_kra.feature`: "Create KYC with CKYC enabled - Input validations".
  - `ckyc_kra_review.feature`: "Empty KYC fields default to the CKYC values", "The whole-source buttons still copy
    everything from one source", "The lookup screens show where the user is", "The registries' email and phone are
    kept in custom fields named by their source".
- KRA-only scenarios in the same files stay exactly as KRA lookup phase 1 left them.

**Counts:** 12 happy · 32 edge · 14 error · 58 rows; 17 of them restored scenarios, 41 new across 3 feature
files.
