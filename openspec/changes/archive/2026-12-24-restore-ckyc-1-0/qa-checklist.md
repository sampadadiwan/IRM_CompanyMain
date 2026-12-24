# Restore CKYC 1.0 — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the defect
> link in Notes. Row IDs match [business-rules.md](business-rules.md) (H/E/X) and the UI journeys (J), so a failure
> maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step
(J2.3 = journey 2, step 3) · **R** = Role sweep · **C** = Cross-cutting check

> **Live registry, real money.** Staging calls Digio's live CKYC, the same as production. Every search, OTP and
> download is a paid call on a real person's record. Use only the colleagues below, who agreed to it. Aim for
> fewer than 15 live lookups in a full run.
>
> - **Live:** run it on staging.
> - **If at hand:** needs a PAN whose registry record behaves a certain way (for example, two records). Run it only
>   if the team knows such a PAN; otherwise mark N/A ("automated").
> - **Developer:** a developer checks it on staging and tells you the result.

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
| Environment | staging (India). The CKYC version setting must be **unset** (ask a developer to confirm). |
| Fund | an entity with CKYC on, KRA on, and its **real** FI code (call it "Acme" below) |
| Second fund | another entity with CKYC on ("Beta"), with one KYC that has CKYC data |
| Accounts | Meera: Acme user who can edit KYCs · Arjun: CapHive support · Beta user: Beta's fund user · Ravi: a colleague acting as investor |
| Colleague A | real PAN, date of birth and the mobile registered with their bank (the OTP arrives there) |
| Colleague B | real PAN; a *different* mobile number to type on purpose (for the wrong-mobile row) |
| Company KYC | an Acme KYC of type Non Individual, any company PAN |
| Background work | the CKYC 2.0 scheduled jobs: ask a developer to run them by hand (row E19) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | CKYC 1.0 runs | setting unset | 1. Run H2 | the OTP screen talks about the investor's **registered mobile**, not "contacts" | | Live |
| ☐ | H2 | PAN + mobile reaches the OTP screen | Colleague A | 1. Investor KYCs › New KYC 2. PAN, date of birth, Colleague A's mobile 3. Next 4. KRA step › Continue to CKYC | "An OTP has been sent by CKYC to the investor's registered mobile ••••••NNNN" (last 4 of A's mobile); A receives an SMS | | Live |
| ☐ | H3 | Right OTP downloads | H2's screen | 1. Enter the OTP A reads out 2. Submit | "CKYC Data found for PAN: …"; compare screen with Select CKYC Data | | Live |
| ☐ | H4 | KRA off goes straight to the OTP | Acme with KRA off (ask support to switch it off for the run) | 1. New KYC, PAN + mobile, Next | the OTP screen, no KRA step | | Live; switch KRA back on |
| ☐ | H5 | Investor fills their own KYC | Acme sends Ravi (Colleague A's PAN) a KYC request | 1. Ravi opens the link 2. PAN, date of birth, mobile, Next 3. Continue to CKYC | same OTP screen as H2 | | Live |
| ☐ | H6 | Several records: pick one | a PAN with two CKYC records | 1. New KYC with that PAN, Next, Continue to CKYC 2. Pick a record 3. Send OTP to this record | choose page first ("CKYC has 2 records for PAN … Choose the investor's record to send the OTP."); then the OTP screen | | If at hand |
| ☐ | H7 | Continue without | — | 1. New KYC 2. Continue without CKYC/KRA | KYC saved; no OTP sent | | Live (no call) |
| ☐ | H8 | Pick fields from CKYC | after H3 | 1. On compare, take name from CKYC and address from KRA 2. Save | only those fields change | | Live |
| ☐ | H9 | Mobile kept across a KRA retry | Colleague A | 1. New KYC with a wrong date of birth + A's mobile, Next 2. On the KRA step correct the date, retry 3. Continue to CKYC | OTP goes to ••••••NNNN without asking for the mobile again | | Live |
| ☐ | H10 | Requests match Digio's document | — | Developer: read the call log of H2 | search, OTP request and download match the document's samples (reference id sent for the OTP) | | Developer |
| ☐ | H11 | Downloaded record is read | after H3 | 1. Open the KYC's Kyc Data tab › CKYC data | name, addresses and photo shown | | Live |
| ☐ | H12 | Resend OTP | an OTP sent more than 90 s ago | 1. Resend OTP | "The OTP was sent again to ••••••NNNN."; the SMS arrives; "1 more OTP…" | | Live |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Setting `v2` still runs 1.0 | — | — | — | | Developer (automated) |
| ☐ | E2 | Setting `true` / `1` still runs 1.0 | — | — | — | | Developer (automated) |
| ☐ | E3 | Setting `2` brings 2.0 back | — | — | — | | Developer (automated); never on staging |
| ☐ | E4 | Formatted mobile accepted | — | 1. New KYC, mobile `+91 98200 12345` 2. Next | no error; Kyc Data shows `9820012345` | | Live (stop before Continue to CKYC) |
| ☐ | E5 | Short mobile refused | — | 1. New KYC, mobile `123 456 789` 2. Next | "Mobile number must be a 10-digit mobile number"; no KYC saved | | No call |
| ☐ | E6 | Blank mobile | — | 1. New KYC, mobile blank, Next 2. Continue to CKYC | KYC saved; "A 10-digit mobile number is needed to send the CKYC OTP." | | No call |
| ☐ | E7 | CKYC off hides the mobile | Beta with CKYC switched off for the run | 1. New KYC | no Mobile number field | | No call |
| ☐ | E8 | Call log kept | after H3 | 1. CKYC data page › call log | search, OTP and download each listed with time | | Live |
| ☐ | E9 | OTP limits | an OTP just sent | 1. Resend OTP at once 2. Wait 2 min, Resend 3. Wait 2 min, Resend | 1: "An OTP was sent a moment ago. Please wait N seconds before requesting another." 3: "Too many OTP requests for this PAN. Please try again in N minutes, or continue without CKYC." | | Live (2 paid resends) |
| ☐ | E10 | Allowance reset | after H3 | 1. Re-fetch on the CKYC data page | a new OTP is allowed; "2 more OTPs…" after it | | Live |
| ☐ | E11 | Changing the PAN forgets the record | after H3 | 1. Edit the CKYC data, change the PAN, Save | old record and CKYC number gone | | No call until Save |
| ☐ | E12 | Lookup left on 2.0 works | a KYC whose CKYC lookup was tried on V9.3.17/18 (ask a developer to find one on staging) | 1. Fetch CKYC Data, add the mobile, Save | OTP screen; never "CKYC has moved to a new service" | | If at hand |
| ☐ | E13 | New CKYC Data | an existing KYC | 1. Kyc Data › New CKYC Data, PAN + mobile, Save | OTP screen; after download no "Fetched from CKYC 1.0" badge | | Live |
| ☐ | E14 | No CKYC panel | a verified KYC | 1. Open it 2. Save it | no "Register with CKYC" panel; no CKYC details in Actions | | No call |
| ☐ | E15 | No CKYC column or filter | — | 1. Investor KYCs list 2. Add `?q[ckyc_status_eq]=not_registered` to the address | no CKYC column, no "CKYC: Not registered" filter; the address change filters nothing | | No call |
| ☐ | E16 | No CKYC connections | Arjun | 1. Admin menu | no "CKYC connections" | | No call |
| ☐ | E17 | No CKYC officer fields | Acme company admin | 1. Edit a user | no CKYC verifying officer fields | | No call |
| ☐ | E18 | Consent form signing does nothing CKYC | — | — | — | | Developer (automated) |
| ☐ | E19 | 2.0 jobs do nothing | — | Developer runs the three CKYC 2.0 jobs | nothing sent, nothing changed; the jobs are not in Sidekiq's cron list | | Developer |
| ☐ | E20 | Back then Next | Colleague A | 1. Reach the OTP screen 2. Browser Back to the form 3. Next | still one KYC for that PAN in the list | | Live |
| ☐ | E21 | Mobile not in addresses | Colleague A | 1. Form → KRA step → OTP screen, watching the address bar | the mobile number never appears in the address | | Live |
| ☐ | E22 | Double-click | — | 1. Double-click Next 2. On the OTP screen double-click Submit | one KYC; buttons show busy after one click | | Live |
| ☐ | E23 | Mobile scrubbed in dev copies | — | — | — | | Developer (automated) |
| ☐ | E24 | Enable CKYC needs a tested connection | Arjun (super user), an entity with an FI code, CKYC off, no CKYC connection | 1. Admin › Entity › Enable CKYC, Save 2. Add the connection, Test → Connected, Enable CKYC, Save 3. Clear the FI code, Save | 1: "CKYC needs a tested Live connection first"; 2 saves; 3: "FI code is required to enable CKYC" | | No call; restore the entity |
| ☐ | E25 | Choose page shows the mobile hint | H6's PAN | 1. Open the choose page | each record shows "Mobile ••••NNNN" and a masked CKYC number | | If at hand |
| ☐ | E26 | Record without a mobile | a PAN whose CKYC record has no mobile | 1. Continue to CKYC | "This CKYC record has no mobile number, so CKYC can't send an OTP. Continue with KRA data if you have it, or fill the KYC by hand." | | If at hand |
| ☐ | E27 | Wrong OTP shows attempts left | OTP screen (Colleague A) | 1. Enter `111111` | "That OTP is not correct (2 attempts left). Please check it with the investor and try again."; still on the OTP screen | | Live |
| ☐ | E28 | Three wrong OTPs | after E27 | 1. Enter `111111` twice more | "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to get a new OTP." | | Live |
| ☐ | E29 | CKYC refuses another resend | — | — | "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP." | | Developer (automated; our own limit stops it first) |
| ☐ | E30 | Digio's own 90 s rule | — | — | — | | Developer (automated) |
| ☐ | E31 | Company KYC | the Non Individual KYC | 1. Fetch CKYC Data | "CKYC lookup by OTP works only for individuals. Continue with KRA data if you have it, or fill the KYC by hand." | | No call |
| ☐ | E32 | Calls go to the fund's service | Demo Fund's UAT connection Connected | Developer: CKYC host's `docker compose -p ckyc-<code> logs` during H2 | the search reached the fund's service | | Developer |
| ☐ | E33 | Fund without a connection | a fund with CKYC on and no CKYC connection | 1. Fetch CKYC Data | "CKYC isn't set up for this fund yet. …"; KRA and manual entry still work | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Change the mobile | Colleague B with the wrong mobile on the OTP screen (see X4) | 1. Change it 2. Enter B's real mobile, Save | new OTP to ••••••NNNN of the real mobile | | Live |
| ☐ | X2 | Record not from the search | — | — | "Please choose one of the CKYC records found for this PAN." | | Developer (automated) |
| ☐ | X3 | Refresh on the OTP screen | OTP screen | 1. Reload the page | "An OTP was already sent to ••••••NNNN. Enter it below, or use Resend OTP."; no new SMS | | Live |
| ☐ | X4 | Wrong mobile | Colleague B, typing the wrong number | 1. New KYC with B's PAN + the wrong mobile, Next, Continue to CKYC | "••••••NNNN isn't the mobile registered with CKYC for this PAN. Ask the investor which number they gave their bank or registry, then change it and try again." | | Live |
| ☐ | X5 | Expired OTP | an OTP older than CKYC allows | 1. Enter it | "This OTP has expired. Use Resend OTP to get a new one." | | If at hand (depends on CKYC's expiry) |
| ☐ | X6 | Wrong OTP keeps the screen | = E27 | | | | Covered by E27 |
| ☐ | X7 | PAN not in CKYC | a valid-format PAN not in CKYC | 1. New KYC with it, Next, Continue to CKYC | "No CKYC record was found for PAN …. Continue with KRA data if you have it, or fill the KYC by hand." | | Live |
| ☐ | X8 | Registry down | — | — | "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it." | | Developer (automated) |
| ☐ | X9 | Unexpected failure | — | — | "Something went wrong while contacting CKYC…"; call log kept | | Developer (automated) |
| ☐ | X10 | 2.0 pages refused by direct link | Meera; Arjun | 1. Open each address a developer gives you (CKYC details, consent, face check, register, possible duplicates, CKYC connections) | each is refused like any page you may not open | | No call |
| ☐ | X11 | Other fund's CKYC data | Beta user | 1. Open the address of Acme's OTP screen or choose page (from a developer) | refused | | No call |
| ☐ | X12 | Search refused by CKYC | — | — | the "No CKYC record…" message with CKYC's reason in brackets | | Developer (automated) |
| ☐ | X13 | Nothing written to CKYC | — | Developer: after the run, list the CKYC addresses called | only search, OTP request and download | | Developer |
| ☐ | X14 | Old 2.0 record still shown | — | — | — | | Developer (automated) |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | New KYC (CKYC on) | open | intro mentions the OTP to the investor's mobile; Mobile number field with +91 and ⓘ tooltip | | |
| ☐ | J1.2 | New KYC | Next | busy indicator; KRA step with "Continue to CKYC" | | |
| ☐ | J1.3 | KRA step | Continue to CKYC | OTP screen; step indicator on "CKYC OTP" | | |
| ☐ | J1.4 | OTP screen | look | masked mobile, OTP box, Submit, Resend OTP with countdown, "N more OTPs can be sent in the next 30 minutes", "Wrong mobile number? Change it", Skip for now | | |
| ☐ | J1.5 | OTP screen | Submit the right OTP | compare screen; step indicator on "Review" | | |
| ☐ | J2.1 | KYC page › Actions | Fetch CKYC Data | form with PAN and Mobile number | | |
| ☐ | J2.2 | CKYC data form | Save | OTP screen | | |
| ☐ | J2.3 | CKYC data page | Re-fetch | a new OTP is sent | | |
| ☐ | J3.1 | Choose record | look | each record: photo, name, father/spouse, age, masked CKYC no., mobile hint, KYC date; "Send OTP to this record", Skip | | If at hand |
| ☐ | J4.1 | KYC page | look | no CKYC panel; Actions has View CKYC Data / Fetch CKYC Data / Assign CKYC/KRA Data | | |
| ☐ | J4.2 | KYC list | look | no CKYC column or filter | | |
| ☐ | J4.3 | Admin menu, user form | look | no CKYC connections; no officer fields | | |

---

## Role Sweep

✓ = allowed and works · ✗ = correctly blocked · ! = wrong

| ID | Screen / action | Acme fund user (Meera) | Investor on own KYC (Ravi) | Beta fund user | CapHive support (Arjun) |
|---|---|---|---|---|---|
| R1 | New KYC with mobile, Continue to CKYC | | | | |
| R2 | OTP screen: Submit, Resend | | | ✗ expected on Acme's | |
| R3 | Choose record page | | | ✗ expected on Acme's | |
| R4 | Fetch CKYC Data / Re-fetch | | n/a | ✗ expected on Acme's | |
| R5 | Any CKYC 2.0 page by direct link | ✗ expected | ✗ expected | ✗ expected | ✗ expected |
| R6 | Enable CKYC on an entity | ✗ expected | ✗ expected | ✗ expected | ✓ expected (FI code only) |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | no new emails; the on-screen "Searching CKYC Data…" alerts appear; the only investor message is CKYC's own SMS | | |
| ☐ | C2 | Dates on changed screens | KYC date on the choose page in the locale format | | If at hand |
| ☐ | C3 | Narrow / mobile width | New KYC form, OTP screen and choose page usable on a phone width; no sideways scroll | | |
| ☐ | C4 | Tenant isolation | = X11, R2–R4 | | |
| ☐ | C5 | Regression on modified screens | KRA-only fund (CKYC off): New KYC → KRA → review works as before; Edit and re-fetch KRA with a new date of birth works | | |
| ☐ | C6 | Empty states | N/A — no new list | | |
| ☐ | C7 | Looks like the rest of CapHive | changed screens look as they did before V9.3.17 | | |
| ☐ | C8 | Direct link without the role | = X10, R5 | | |
| ☐ | C9 | Support signed in as a client | Arjun signed in as Meera can run a lookup (no privileged action involved) | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money or payout change | | |
| ☐ | C11 | Names with HTML | a CKYC record name shown as text (if a record has unusual characters) | | If at hand |
| ☐ | C12 | Security events | Enabling CKYC records no "CKYC connection changed" event | | |
| ☐ | C13 | No full page reloads for small actions | N/A — these screens are full-page forms, as before | | |
| ☐ | C14 | Explains itself | Mobile number ⓘ tooltip; OTP screen explains where the OTP went | | |
| ☐ | C15 | Speed on a large entity | KYC list on the largest test entity opens in under ~2 s | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | staging_in | | | |
