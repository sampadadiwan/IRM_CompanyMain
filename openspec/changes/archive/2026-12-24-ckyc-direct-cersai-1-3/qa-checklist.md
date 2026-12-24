# CKYC Lookups Direct to CERSAI (API v1.3) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md) (H/E/X) and the
> design's UI journey (J), so a failure maps straight to the automated scenario with the same ID.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step (J1.3 = journey 1, step 3) · **R** = Role sweep · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in, after the post-deploy steps `proxy-install` … `clock-tls` are done there and the staging CKYC host's IP is approved on CERSAI's **testbed** |
| Accounts | CapHive super user (Priya's role); fund employee with KYC rights in the test fund (Meera's role); fund admin of a second fund (Anil's role); a support user who can sign in as a client |
| Second entity | A second India fund, for isolation and the CERSAI-certificate alert |
| Seed data | A test fund with an FI code approved on the testbed; its signing key (PEM) and certificate from the staging CKYC host (ask ops); KYCs: one individual with a PAN and mobile that the testbed holds, one company with a date of incorporation. Use only CERSAI's published test data, never a real investor |
| Example values | Names, PANs, numbers and dates in the rows come from the automated scenarios. On the testbed, use its test record's own values in their place |
| Old connection | One connection saved before this release, with no signing key, for E9 |
| Background work | Expiry alerts: ask a developer to run `CkycCertificateExpiryJob` now. Ops emails: check the `SUPPORT_EMAIL_TO` inbox on staging |
| Developer-assisted rows | Some rows need a CERSAI answer the testbed won't give on demand (a clock refusal, an unsigned answer, a timeout), or a look at the call log, request numbers or server logs. They say "Developer-assisted" in Notes. Mark them "Checked via CI scenario <ID>" after a developer shows the green run |
| Existing lookup checks | The CKYC 1.0 lookup scenarios that ran against Digio before now run against CERSAI. C5 checks the screens by hand |

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Create a connection | Acme Capital, no connection | 1. Priya saves UAT, key + cert acme-test | Saved, "Not tested", signing key "••••••••" | |  |
| ☐ | H2 | UAT test passes on "No records found" | H1 saved | 1. Priya clicks Test connection; testbed answers signed "No records found" | "Connected", test time recorded; the call went to the testbed address | |  |
| ☐ | H3 | Live test passes on a record | Live connection, Not tested | 1. Test connection; live answers one signed record | "Connected"; the call went to the live address | |  |
| ☐ | H4 | Replacing key and certificate | Connected connection | 1. Priya replaces key + cert with a new matching pair | "Not tested"; Security Events shows "CKYC connection changed" with change "signing_key" | |  |
| ☐ | H5 | Blank key on edit keeps it | Connected connection | 1. Priya saves the form with the key field blank | Key unchanged; the next test is signed with acme-test and passes | |  |
| ☐ | H6 | One record found | CERSAI holds Rahul's record | 1. Meera enters PAN `ABCDE1234F`, mobile `98200 12345`, Next, Continue to CKYC | "An OTP has been sent by CKYC to the investor's registered mobile ••••••2345" | |  |
| ☐ | H7 | Calls go straight to CERSAI live | H6 | 1. The search and OTP run | Both went to CERSAI's live v1.3 addresses; no Digio address called | | Developer-assisted |
| ☐ | H8 | OTP requested with the reference id | Search found `INHELN17011111` | 1. The OTP is requested | CERSAI's download asked for `INHELN17011111` with auth factor `03` `9820012345` | | Developer-assisted |
| ☐ | H9 | Right OTP | OTP pending | 1. Meera enters `482913`, Submit | "CKYC Data found for PAN: ABCDE1234F"; comparison offers Select CKYC Data | |  |
| ☐ | H10 | Downloaded record compared | CERSAI returns "RAHUL K MEHTA", DOB `16-08-1985`, perm `12 Lake View`, `Andheri`, `Mumbai`, state code `27`, PIN `400053` | 1. Download completes | Comparison shows "RAHUL K MEHTA", "16-08-1985", "12 Lake View, Andheri, Mumbai, Maharashtra, 400053" beside the KYC's values | |  |
| ☐ | H11 | Several records | CERSAI holds `INHELN17011111`, `INHELN22222222` | 1. Meera clicks Next | Choice screen lists both with photo, name, father's name, age, masked number, KYC date; 0 OTPs sent | |  |
| ☐ | H12 | Record picked | H11 | 1. Meera picks `INHELN22222222`, Send OTP to this record | 1 download for `INHELN22222222`; OTP screen shown | |  |
| ☐ | H13 | Fund setup refused | CERSAI answers "The given IP does not match with the institution's registered IP." | 1. Meera clicks Next | "CKYC isn't working for this fund right now because of its CKYC setup. CapHive support has been told. Continue with KRA data if you have it, or fill the KYC by hand." + text; one email "CKYC setup refused for Acme Capital" to ops with no PAN | | Developer-assisted |
| ☐ | H14 | Resend | OTP sent 11:40:00 | 1. Resend at 11:42:00; CERSAI "OTP re-sent successfully to registered Mobile number XXXXXX2345. Remaining attempts= 1" | "The OTP was sent again to ••••••2345."; 1 OTP left | |  |
| ☐ | H15 | Full lookup | One record | 1. Search → OTP → right OTP | Exactly verify, download, ValidateOTP were called, in that order | | Developer-assisted |
| ☐ | H16 | Call log without secrets | H15 | 1. Open the KYC's CKYC call log | Each step's request details and CERSAI's answer are there; no signing key, session key, signature or encrypted payload | | Developer-assisted |
| ☐ | H17 | Company KYC | Lakeview Traders, DOI 14 Jun 2011, one record | 1. Meera starts the lookup | No OTP; download with auth factor `01` `14-06-2011`; record on review | |  |
| ☐ | H18 | Golden signature | Fixed search request (FI `IN13819`, number `00000001`, time `16-12-2026 11:39:58`, fixed PID bytes) and key acme-test | 1. Signed | `SignatureValue` equals the stored one produced by `xmlsec1` | | Developer-assisted |
| ☐ | H19 | Our signature verifies | Any search request | 1. Signed and sent to the fake | The fake verifies it with acme-test's certificate and answers | | Developer-assisted |
| ☐ | H20 | Envelope opens at CERSAI | Search for `ABCDE1234F` | 1. Sealed | The fake decrypts the session key with cersai-test and reads PAN `ABCDE1234F` | | Developer-assisted |
| ☐ | H21 | Signed answer opened | The fake signs an answer with cersai-test and encrypts it to acme-test | 1. Read | Signature verified; PID decrypted; record available | | Developer-assisted |
| ☐ | H22 | CERSAI's certificate expiring | CERSAI cert expires 24 Sep 2027; Acme and Beta have connections; date 25 Aug 2027 | 1. Nightly job | One email to ops naming CERSAI's certificate, "Sep 24, 2027", Acme Capital and Beta Ventures | | Developer-assisted |
| ☐ | H23 | Fund's signing certificate expiring | Acme cert expires 07 Dec 2028; date 07 Nov 2028 | 1. Nightly job | Ops alerted once; connection page "Expires in 30 days" | | Developer-assisted |
| ☐ | H24 | Download the signing certificate | Acme's connection | 1. Priya clicks Download next to the signing certificate | The certificate downloads; its valid-until date shows beside it | |  |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Secrets never shown back | Saved connection | 1. Priya opens show, edit, the record's JSON, its audit | Key masked with "Replace"; not in any page, JSON or audit; no field for a CERSAI consumer secret | |  |
| ☐ | E2 | Switching environment resets | Connected UAT | 1. Priya switches to Live | "Not tested" | |  |
| ☐ | E3 | Old Digio fields ignored | Connection that still holds a service URL and API login from before | 1. Test connection | Only CERSAI's address is called; the service URL is not | | Developer-assisted |
| ☐ | E4 | Key with Windows line endings | acme-test PEM with CRLF line endings | 1. Priya saves it | Saved; test passes | | Developer-assisted |
| ☐ | E5 | Each test takes the next number | Last number 0 | 1. Priya tests twice | Request numbers `00000001` then `00000002` | | Developer-assisted |
| ☐ | E6 | Test allowed before CKYC is enabled | Not tested, CKYC off | 1. Test connection | The test runs and records its result | |  |
| ☐ | E7 | Development scrub empties the key | Saved connection | 1. `DevPiiScrubber` runs | `signing_private_key` empty; the certificate kept | | Developer-assisted |
| ☐ | E8 | Fund name with HTML shown as text | Entity named `<b>Acme</b>` | 1. Priya opens the connection | Shows `<b>Acme</b>` literally | |  |
| ☐ | E9 | Connection from before, without a key | Connected connection saved before this change, no signing key | 1. Meera clicks Next on a CKYC lookup | "CKYC isn't set up for this fund yet."; no call; the connection page shows the key as missing | |  |
| ☐ | E10 | Request numbers never repeat | Last number 0 | 1. 2 searches and 3 downloads on 16 Dec, 1 search on 17 Dec | 6 different numbers, `00000001`–`00000006` | | Developer-assisted |
| ☐ | E11 | OTP validation repeats its number | Download asked for the OTP with `00000042` | 1. Meera enters the OTP | ValidateOTP carries `00000042` | | Developer-assisted |
| ☐ | E12 | Resend repeats its number | Download `00000042` pending | 1. Resend | ValidateOTP with empty OTP carries `00000042`; no new number taken | | Developer-assisted |
| ☐ | E13 | Funds count separately | Acme at 5, Beta at 0 | 1. Beta searches | Beta's number `00000001`; Acme still 5 | | Developer-assisted |
| ☐ | E14 | Counter wraps after 8 digits | Acme at 99,999,999 | 1. A search | Number `00000001` | | Developer-assisted |
| ☐ | E15 | Unsigned error only picks the message | CERSAI answers unsigned "The given IP does not match…" with no investor data | 1. Meera clicks Next | Setup message + CERSAI's text in brackets; nothing else from the answer used | | Developer-assisted |
| ☐ | E16 | No mobile line | 2 records | 1. Choice screen | Neither record shows a mobile line or "No mobile on record" | |  |
| ☐ | E17 | Two records, no OTP | 2 records | 1. Meera clicks Next | "CKYC has 2 records for PAN ABCDE1234F. Choose the investor's record to send the OTP."; 0 downloads | |  |
| ☐ | E18 | Mobile normalised | Mobile entered `+91 98200 12345` | 1. OTP requested | Auth factor value `9820012345` | | Developer-assisted |
| ☐ | E19 | Codes mapped | Perm state `27`, country `IN`; corr state `99` (unknown), country `AE` | 1. Download completes | Perm "Maharashtra", "India"; corr state `99`, country `AE` kept as codes | | Developer-assisted |
| ☐ | E20 | Too soon | OTP sent 30 s ago | 1. Meera clicks Resend | "An OTP was sent a moment ago. Please wait … seconds before requesting another."; CERSAI not called | |  |
| ☐ | E21 | Fourth OTP | 3 OTPs sent in the last 30 minutes | 1. Meera asks again | "Too many OTP requests for this PAN. …"; CERSAI not called | |  |
| ☐ | E22 | Refresh on the OTP screen | OTP sent 1 minute ago | 1. Refresh | "An OTP was already sent to ••••••2345. Enter it below, or use Resend OTP."; no call | |  |
| ☐ | E23 | Allowance reset | 2 OTPs sent | 1. Download succeeds | 3 OTPs left | |  |
| ☐ | E24 | One alert a day | Setup refusal already alerted on 16 Dec | 1. A second refusal at 15:00, then one at 09:00 on 17 Dec | No email at 15:00; one email on 17 Dec | | Developer-assisted |
| ☐ | E25 | Status left alone | Connected connection | 1. A setup refusal during a lookup | Status still "Connected" | | Developer-assisted |
| ☐ | E26 | KRA off | KRA off, CKYC on | 1. Meera clicks Next | OTP screen without a KRA step | |  |
| ☐ | E27 | No usable connection | Connection "Not tested" | 1. Meera clicks Next | "CKYC isn't set up for this fund yet."; CERSAI not called | |  |
| ☐ | E28 | Photo shown | Download has a JPEG photo in its image details | 1. Review | The photo shows on the comparison | |  |
| ☐ | E29 | Company with several records | Lakeview Traders, 2 records | 1. Meera picks one | Download with `01` `14-06-2011` for the picked reference; no OTP | |  |
| ☐ | E30 | Fresh session key | Two identical searches | 1. Both sealed | Different session keys and different encrypted PIDs | | Developer-assisted |
| ☐ | E31 | Time in IST | Server clock 06:09:58 UTC | 1. Request built | Header time `16-12-2026 11:39:58` | | Developer-assisted |
| ☐ | E32 | XML characters escaped | Company name `A&B <Traders>` in the PID | 1. Sealed and signed | The fake reads `A&B <Traders>` and the signature verifies | | Developer-assisted |
| ☐ | E33 | Change after signing | Signed request with one space added after signing | 1. Sent to the fake | The fake answers "Digital signature cannot be verified" | | Developer-assisted |
| ☐ | E34 | No private key download | Acme's connection | 1. Priya opens the connection | "Download" only for the signing certificate, none for the key; a direct request for the key is refused | |  |
| ☐ | E35 | CERSAI alert not repeated | H22 sent | 1. The job runs the next night | No email | | Developer-assisted |
| ☐ | E36 | New fund after the alert | H22 sent; a third fund gets a connection | 1. Next night | No email; the memo is written on the new connection | | Developer-assisted |
| ☐ | E37 | No connections | No CKYC connections | 1. Nightly job on 25 Aug 2027 | No CERSAI email | | Developer-assisted |
| ☐ | E38 | Through the proxy | `CKYC_EGRESS_PROXY=http://10.9.9.9:8888` (test value) | 1. A search | The request goes via that proxy to CERSAI's host | | Developer-assisted |
| ☐ | E39 | TLS 1.3 only | — | 1. The transport opens a connection | Minimum TLS version 1.3, peer verification on | | Developer-assisted |
| ☐ | E40 | No retry | CERSAI times out | 1. A search | Exactly 1 call made | | Developer-assisted |
| ☐ | E41 | Test connection query budget | 3 other connections exist | 1. Test connection | Runs at most 8 database queries | | Developer-assisted |
| ☐ | E42 | Search step query budget | Acme with 20 KYCs | 1. One search step | Runs at most the baseline recorded on main before this change + 3 queries | | Developer-assisted |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Key and certificate don't match | — | 1. Priya saves key stray-test, cert acme-test | "The signing key does not match the signing certificate" | |  |
| ☐ | X2 | No key | — | 1. Saves a new connection with a cert only | "A CKYC connection needs the fund's signing key and certificate" | |  |
| ☐ | X3 | No certificate | — | 1. Saves a new connection with a key only | Same message | |  |
| ☐ | X4 | Unreadable key | — | 1. Saves a passphrase-protected PEM | "The signing key could not be read" | | Developer-assisted |
| ☐ | X5 | Expired certificate | Cert expired 01 Dec 2026 | 1. Saves it | "The signing certificate has expired" | | Developer-assisted |
| ☐ | X6 | Entity without an FI code | FI code blank | 1. Priya creates a connection | "Set the entity's FI code first" | |  |
| ☐ | X7 | Second connection refused | Acme already has one | 1. Priya creates another | "This entity already has a CKYC connection" | |  |
| ☐ | X8 | Test: IP not configured | UAT | 1. Test; "Please configure your IP address." | Failed: "CERSAI doesn't accept CapHive's IP for this fund yet. The fund's CKYC admins must register it on the CKYC portal and approve it." + CERSAI's text in brackets | | Developer-assisted |
| ☐ | X9 | Test: IP mismatch | UAT | 1. Test; "The given IP does not match with the institution's registered IP." | Same message + text | | Developer-assisted |
| ☐ | X10 | Test: signature | UAT | 1. Test; "Digital signature cannot be verified" | Failed: "CERSAI couldn't verify the fund's signature. Check that the certificate approved on the CKYC portal is the one on this connection." + text | | Developer-assisted |
| ☐ | X11 | Test: public key missing | UAT | 1. Test; "Public key not available in the server. Please upload key" | Same as X10 | | Developer-assisted |
| ☐ | X12 | Test: FI code | UAT | 1. Test; "Institution does not exists" | Failed: "CERSAI doesn't recognise the fund's FI code" + text | | Developer-assisted |
| ☐ | X13 | Test: clock | UAT | 1. Test; "Time difference should be less than 5 minutes" | Failed: "CERSAI refused the request time. CapHive's server clock needs checking." | | Developer-assisted |
| ☐ | X14 | Not in the registry | PAN `ZZZZZ9999Z`; CERSAI "No records found" | 1. Next | "No CKYC record was found for PAN ZZZZZ9999Z. Continue with KRA data if you have it, or fill the KYC by hand." | |  |
| ☐ | X15 | Not the registered mobile | CERSAI "Authentication Failed: Mobile number entered does not match with the CKYC Reference ID INHELN17011111" | 1. OTP request | "••••••2345 isn't the mobile registered with CKYC…" | |  |
| ☐ | X16 | No mobile on the record | CERSAI "Download failed. Mobile number is not registered in the KYC record. Please download using bulk file methods" | 1. OTP request | "This CKYC record has no mobile number, so CKYC can't send an OTP. Continue with KRA data if you have it, or fill the KYC by hand." | |  |
| ☐ | X17 | Wrong OTP | CERSAI "Invalid OTP entered. Remaining attempts:2" | 1. Meera submits `111111` | OTP screen stays: "That OTP is not correct (2 attempts left). Please check it with the investor and try again." | |  |
| ☐ | X18 | Too many wrong OTPs | CERSAI "Download failed as OTP validation was unsuccessful" | 1. Submit | "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to get a new OTP."; pending OTP forgotten | |  |
| ☐ | X19 | Expired OTP | CERSAI answers the OTP expired | 1. Submit | "This OTP has expired. Use Resend OTP to get a new one." | |  |
| ☐ | X20 | Resends used up | CERSAI "Download failed. Number of attempts to resend OTP exceeded 3" | 1. Resend | "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP."; pending OTP forgotten | |  |
| ☐ | X21 | CERSAI's own 90 s rule | CERSAI "Resend OTP will be enabled after 90s from first request" | 1. Resend at 95 s by our clock | "An OTP was sent a moment ago. Please wait … seconds before requesting another." | | Developer-assisted |
| ☐ | X22 | Record not from the search | Search found 2 records | 1. A request picks `INHELN99999999` | "Please choose one of the CKYC records found for this PAN."; no call | | Developer-assisted |
| ☐ | X23 | Company date doesn't match | CERSAI "Date of birth does not match with the given CKYC Reference ID" | 1. Company download | "The date of incorporation doesn't match CKYC's record for PAN AAACL1234K. …" + text | |  |
| ☐ | X24 | Company without a date of incorporation | Lakeview Traders, DOI blank | 1. Start lookup | "Add the date of incorporation to the KYC first: CKYC checks it instead of sending an OTP for a company or other entity."; no call | |  |
| ☐ | X25 | Signature refused in a lookup | CERSAI "Digital signature cannot be verified" | 1. Next | Setup message (as H13), PAN and mobile not blamed; ops alerted once | | Developer-assisted |
| ☐ | X26 | Registry times out | CERSAI doesn't answer within 30 s | 1. Next | "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it." | | Developer-assisted |
| ☐ | X27 | Answer signature fails | Answer signed by stray-test, not CERSAI | 1. A lookup reads it | "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it."; nothing stored | | Developer-assisted |
| ☐ | X28 | Test: answer not from CERSAI | Same answer during Test connection | 1. Test | Failed: "The answer could not be verified as coming from CERSAI" | | Developer-assisted |
| ☐ | X29 | Record without a signature | Unsigned answer carrying a record | 1. A lookup reads it | Registry-not-responding message; nothing stored | | Developer-assisted |
| ☐ | X30 | Answer encrypted to another key | Signed answer whose PID is encrypted to stray-test | 1. A lookup reads it | Registry-not-responding message; nothing stored | | Developer-assisted |
| ☐ | X31 | CERSAI certificate unreadable | The certificate file can't be parsed | 1. Nightly job | Error logged; the funds' own expiry alerts still sent | | Developer-assisted |
| ☐ | X32 | Test can't reach CERSAI | No answer within the timeout | 1. Test connection | Failed: "CERSAI is not responding. Please try again later." | | Developer-assisted |
| ☐ | X33 | Proxy refuses with an HTML page | 403 HTML from the proxy | 1. Lookup | Registry-not-responding message | | Developer-assisted |
| ☐ | X34 | CERSAI 500 | HTTP 500 | 1. Lookup | Same | | Developer-assisted |
| ☐ | X35 | Not XML | Body `OK` | 1. Lookup | Same | | Developer-assisted |
| ☐ | X36 | Fund admin refused | Anil signed in | 1. Opens Admin › CKYC connections, and POSTs `test_connection` by URL | Both refused; nothing changes | |  |
| ☐ | X37 | No cross-fund use | Acme and Beta each have a connection with their own key | 1. Meera looks up a KYC of Acme | Acme's key and counter used; Beta's counter unchanged | | Developer-assisted |
| ☐ | X38 | Protected fields not settable | Priya | 1. An update sends `status=connected`, `request_number=99`, `setup_alerted_on`, `entity_id` of Beta | None of them change | | Developer-assisted |
| ☐ | X39 | Key never logged | Priya saves a key | 1. The request is logged | The log shows `[FILTERED]` for the key; no PEM text in the log | | Developer-assisted |
| ☐ | X40 | Support signed in as a client | A support user impersonating Meera | 1. Opens Admin › CKYC connections | Refused | |  |

---

## UI Journeys

Journey 1: ops connect a fund to CERSAI and run its first lookup (design › What users see).

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Admin › CKYC connections › test fund › Edit | Keep environment UAT | UAT selected; a Signing key field with a hint; Service URL and API login present but optional | | |
| ☐ | J1.2 | Same form | Paste the PEM signing key, leave Service URL and API login blank, Save | Saved. The key shows as "••••••••" with "Replace", never the PEM | | |
| ☐ | J1.3 | Same form | Upload the matching certificate, Save | Its "valid until" date shows. A non-matching one is refused with "The signing key does not match the signing certificate" | | |
| ☐ | J1.4 | Connection show page | Click Test connection | Status "Connected" with the test time, or a cause from the Error Cases (X8–X13) | | |
| ☐ | J1.5 | KYC › the testbed individual › CKYC | Enter PAN and mobile, Next, Continue to CKYC | "An OTP has been sent by CKYC to the investor's registered mobile …" | | |
| ☐ | J1.6 | Same, OTP screen | Enter the testbed OTP, Submit | "CKYC Data found for PAN: …"; the comparison screen shows the record | | |

---

## Role Sweep

✓ = allowed and works, ✗ = correctly blocked, ! = wrong.

| ID | Screen / action | CapHive super user | Support signed in as a client | Fund admin | Fund employee | Investor | Other-entity user |
|---|---|---|---|---|---|---|---|
| R1 | Open Admin › CKYC connections (menu and pasted URL) | | | | | | |
| R2 | Edit a connection; change the environment or key | | | | | | |
| R3 | Test connection (button and direct POST by URL) | | | | | | |
| R4 | See the signing key in clear anywhere | | | | | | |
| R5 | Download the signing certificate | | | | | | |
| R6 | Download the signing key (any URL) | | | | | | |
| R7 | Run a CKYC lookup on the test fund's KYC | | | | | | |

Expected: R1–R3 and R5 ✓ only for the super user. R4 and R6 ✗ for everyone. R7 ✓ for the fund's
own users with KYC rights (as today) and ✗ for the other entity.

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts sent by this feature arrive | "CKYC setup refused for <fund>" and "CERSAI certificate expiring" reach `SUPPORT_EMAIL_TO`; dates shown like `Sep 24, 2027`; no PAN or investor name in them | | |
| ☐ | C2 | Dates on changed screens | Connection test time and certificate dates follow the user's locale format (e.g. `16/12/2026` for en) | | |
| ☐ | C3 | Narrow / mobile width | The connection form and the CKYC lookup steps have no horizontal scroll; buttons reachable | | |
| ☐ | C4 | Tenant isolation | A user of the second fund can't see the test fund's connection, its KYCs or their CKYC data, even with a direct URL | | |
| ☐ | C5 | Regression on the lookup screens | A full lookup on the test fund (search, OTP, wrong OTP, right OTP, review, Use selected) looks and reads as before this change | | |
| ☐ | C6 | Empty states | A fund with no connection, and the old connection without a key: the lookup says "CKYC isn't set up for this fund yet." | | |
| ☐ | C7 | Looks like the rest of CapHive | The connection form and show page look like the other Administrate admin pages; nothing new or unstyled | | |
| ☐ | C8 | Direct link without the role | A fund admin pasting the connection or Test connection URL is refused | | |
| ☐ | C9 | Support signed in as a client | Can't open CKYC connections while signed in as the client | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money or payout details change | | |
| ☐ | C11 | Names with HTML | A fund named `<b>Test</b>` shows the tags as text on the connection pages and in the ops emails | | |
| ☐ | C12 | Security events | Replacing the key shows "CKYC connection changed" on Security Events with a sensible "What to do" | | |
| ☐ | C13 | No full page reloads for small actions | N/A — Administrate pages only; the lookup steps are unchanged | | |
| ☐ | C14 | Explains itself | The signing-key field has a hint; the lookup messages name the next step | | |
| ☐ | C15 | Speed | A lookup step answers in a few seconds (CERSAI's own time) | | |
| ☐ | C16 | Messages verbatim | Every message checked above matches the proposal's Behavior Rules and Validation Rules word for word | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | staging_in | | | |
