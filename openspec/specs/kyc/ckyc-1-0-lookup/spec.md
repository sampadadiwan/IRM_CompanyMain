# kyc/ckyc-1-0-lookup Specification

## Purpose
Lets a fund user (or an investor on their own KYC) pre-fill a KYC from the CKYC registry through Digio's v1.3 CKYC
API ("CKYC 1.0"): PAN and the investor's registered mobile, an OTP to that mobile, and the record downloaded. CKYC
1.0 only reads records; it never registers or updates one. It also fixes which CKYC version a server runs and keeps
CKYC 2.0 out of reach while 1.0 is in use.

## Requirements

### Requirement: CKYC version is chosen per server
The CKYC version SHALL be chosen by a single server setting. The value `2` SHALL select CKYC 2.0. Any other value,
or no value, SHALL select CKYC 1.0. Every CKYC screen, action, check and background job SHALL follow the same
setting. Production and staging SHALL run CKYC 1.0 with identical behaviour, each calling the fund's own CKYC service.

#### Scenario: Setting not present
- **WHEN** the setting is not present on the server and a fund user starts a CKYC lookup
- **THEN** the lookup runs on CKYC 1.0

#### Scenario: Unexpected value
- **WHEN** the setting holds `v2`, `true` or `1`
- **THEN** CKYC 1.0 is used

#### Scenario: Value 2
- **WHEN** the setting is `2`
- **THEN** CKYC 2.0 screens and lookups are used instead of 1.0

### Requirement: CKYC 1.0 lookup by PAN and registered mobile
With CKYC 1.0 in use and CKYC enabled for the KYC's entity, a CKYC lookup SHALL search the registry by the PAN.
When exactly one record is found, it SHALL request an OTP for that record's CKYC reference id, to the mobile number
the user entered. After the right OTP is entered, it SHALL download the record and store it as the KYC's CKYC data.
The calls SHALL follow the sample requests of Digio's v1.3 document (`docs/operations/ckyc_1_3_digio/digio_digickyc_guide.md`) and go to
the fund's own DigiCKYC service, at the address and with the API login on the fund's CKYC connection. With no usable
connection, no call SHALL be made and the user SHALL be told CKYC isn't set up for the fund. Every call (search, OTP request, download) SHALL send the entity's FI code. The request and answer of
every call SHALL be kept in the CKYC data's call log.

#### Scenario: One record found
- **WHEN** a fund user enters PAN "ABCDE1234F" and mobile "98200 12345", clicks Next, then Continue to CKYC
- **THEN** the OTP screen says "An OTP has been sent by CKYC to the investor's registered mobile ••••••2345"

#### Scenario: OTP requested with the reference id
- **WHEN** the search answers with one record, CKYC number "XXXXXXXXXX5555" and reference id "INHELN17011111"
- **THEN** the OTP request names "INHELN17011111", customer type "INDIVIDUAL" and auth factor MOBILE_NO "9820012345"

#### Scenario: Fund's own CKYC service
- **WHEN** a lookup runs for a fund whose CKYC connection is usable
- **THEN** it calls that connection's service URL with its API login

#### Scenario: No usable CKYC connection
- **WHEN** a lookup runs for a fund whose CKYC connection is missing, not tested or failed
- **THEN** no registry call is made and the user sees "CKYC isn't set up for this fund yet."

#### Scenario: Right OTP
- **WHEN** the user enters the OTP the investor received and clicks Submit
- **THEN** the record is downloaded, "CKYC Data found for PAN: ABCDE1234F" is shown, and the comparison screen
  offers Select CKYC Data

#### Scenario: KRA off
- **WHEN** KRA is off, CKYC is on, and the user clicks Next with a PAN and mobile
- **THEN** the OTP screen is shown without a KRA step

#### Scenario: Download answer recognised
- **WHEN** the download answers with personal details and no "success" field
- **THEN** it is treated as a successful download

#### Scenario: Call log kept
- **WHEN** a lookup searches, sends an OTP and downloads
- **THEN** the CKYC data's call log holds each request and answer, including the registry's own error text on a failure

### Requirement: Mobile number entry
With CKYC 1.0 in use and CKYC enabled, the new KYC lookup form and the CKYC data form SHALL offer a "Mobile number"
field with a +91 prefix, explaining that CKYC sends the OTP there. Spaces, `+91` and dashes SHALL be removed before
the number is checked. Anything other than 10 digits SHALL be refused before anything is saved. A CKYC data row for
CKYC 1.0 SHALL NOT save without a 10-digit mobile.

#### Scenario: Formatted number accepted
- **WHEN** the user enters "+91 98200 12345"
- **THEN** it is stored as "9820012345"

#### Scenario: Short number refused
- **WHEN** the user enters "123 456 789" and clicks Next
- **THEN** "Mobile number must be a 10-digit mobile number" is shown and no KYC is saved

#### Scenario: No mobile at the CKYC step
- **WHEN** the CKYC step starts for a KYC whose CKYC lookup has no mobile
- **THEN** "A 10-digit mobile number is needed to send the CKYC OTP." is shown and no registry call is made

#### Scenario: Field hidden when CKYC is off
- **WHEN** CKYC is off for the entity
- **THEN** the new KYC form shows no mobile number field

### Requirement: Choosing between several records
When the registry returns more than one record for the PAN, no OTP SHALL be sent. The user SHALL be shown each
record's photo, name, father's or spouse's name, age, masked CKYC number, the last 4 digits of its registered mobile
and KYC date. The OTP SHALL be sent for the reference id of the record the user picks. Only a record from that
search SHALL be accepted.

#### Scenario: Two records
- **WHEN** the registry finds records with reference ids "INHELN11111111" and "INHELN22222222" for the PAN
- **THEN** "CKYC has 2 records for PAN … Choose the investor's record to send the OTP." is shown and 0 OTPs are requested

#### Scenario: Mobile hint
- **WHEN** a record's registered mobile is "XXXXXX2345"
- **THEN** that record shows "Mobile ••••2345"

#### Scenario: Record picked
- **WHEN** the user picks "INHELN22222222" and clicks Send OTP to this record
- **THEN** 1 OTP is requested, for reference id "INHELN22222222", and the OTP screen is shown

#### Scenario: Record not from the search
- **WHEN** a request picks "INHELN99999999"
- **THEN** it fails with "Please choose one of the CKYC records found for this PAN."

### Requirement: Failures explained
A failed CKYC 1.0 step SHALL show a message naming the cause and the next action, with the registry's own text kept
in brackets. Technical exception text SHALL NOT be shown. A wrong or expired OTP SHALL keep the user on the OTP
screen with the same OTP request.

#### Scenario: Not in the registry
- **WHEN** the search finds nothing for "ZZZZZ9999Z"
- **THEN** "No CKYC record was found for PAN ZZZZZ9999Z. Continue with KRA data if you have it, or fill the KYC by hand." is shown

#### Scenario: Not the registered mobile
- **WHEN** the registry refuses the OTP request with "Download failed. Auth Factor does not match that registered in the KYC record" for mobile "+91 98200 12345"
- **THEN** "••••••2345 isn't the mobile registered with CKYC" is shown

#### Scenario: No mobile on the record
- **WHEN** the registry refuses the OTP request with "Download failed. Mobile number is not registered in the KYC record. …"
- **THEN** "This CKYC record has no mobile number, so CKYC can't send an OTP. Continue with KRA data if you have it, or fill the KYC by hand." is shown

#### Scenario: Wrong OTP
- **WHEN** the registry refuses the download with "Invalid OTP entered. Remaining attempts:2"
- **THEN** the OTP screen stays, saying "That OTP is not correct (2 attempts left). Please check it with the investor and try again."

#### Scenario: Wrong OTP too many times
- **WHEN** the registry refuses the download with "Download failed as OTP validation was unsuccessful"
- **THEN** "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to get a new OTP." is shown and the pending OTP is forgotten

#### Scenario: Expired OTP
- **WHEN** the registry refuses the download as expired
- **THEN** "This OTP has expired. Use Resend OTP to get a new one." is shown

#### Scenario: Registry not responding
- **WHEN** a CKYC call times out or answers with a non-JSON error page
- **THEN** "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it." is shown

### Requirement: OTP limits and pending OTP
At most 3 OTPs SHALL be sent for a CKYC lookup in 30 minutes, at least 90 seconds apart. The limits SHALL be checked
by the server before calling the registry. A successful download SHALL reset the allowance. While an OTP sent in the
last 10 minutes is pending, opening the CKYC step again (refresh, Back, a link) SHALL show the OTP screen without
sending another OTP. Only Resend OTP SHALL ask for another; it SHALL ask CKYC to resend the pending OTP (a download
with an empty OTP, as the v1.3 document describes) and SHALL count as a send.

#### Scenario: Too soon
- **WHEN** the user asks for another OTP 30 seconds after the last one
- **THEN** "An OTP was sent a moment ago. Please wait … seconds before requesting another." is shown and the registry is not called

#### Scenario: Fourth OTP
- **WHEN** 3 OTPs were sent in the last 30 minutes and the user asks for another
- **THEN** "Too many OTP requests for this PAN. …" is shown and the registry is not called

#### Scenario: Resend
- **WHEN** the user clicks Resend OTP 2 minutes after the OTP was sent
- **THEN** CKYC is asked to resend the pending OTP, "The OTP was sent again to ••••••2345." is shown, and 1 OTP is left

#### Scenario: CKYC refuses another resend
- **WHEN** CKYC answers a resend with "Download failed. Number of attempts to resend OTP exceeded 3"
- **THEN** "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP." is shown and the pending OTP is forgotten

#### Scenario: Allowance reset
- **WHEN** a download succeeds
- **THEN** the CKYC data has 3 OTPs left

#### Scenario: Refresh on the OTP screen
- **WHEN** the user refreshes the OTP screen 1 minute after the OTP was sent
- **THEN** "An OTP was already sent to ••••••2345. Enter it below, or use Resend OTP." is shown and no OTP is sent

### Requirement: Fetch, change and re-fetch CKYC data
On a KYC, Fetch CKYC Data SHALL open the CKYC data form with PAN and mobile number. Saving SHALL start the lookup.
On the CKYC data page, Re-fetch SHALL search again and send a new OTP. Changing the PAN or the mobile of CKYC data
SHALL forget its stored record and CKYC number, so the next lookup starts afresh. On the OTP screen, "Wrong mobile
number? Change it" SHALL open that form.

#### Scenario: Change the mobile
- **WHEN** the user clicks Change it on the OTP screen, enters "98200 54321" and saves
- **THEN** the OTP screen shows a new OTP sent to "••••••4321"

#### Scenario: New CKYC data for another PAN
- **WHEN** the user adds New CKYC Data with PAN "ABCDE1234A" and mobile "1234567890" and saves
- **THEN** the OTP screen is shown, and the right OTP gives "CKYC Data found"

### Requirement: Investor completes their own KYC
An investor completing a KYC sent to them SHALL get the same CKYC 1.0 lookup, with the mobile field and the OTP
screen, wherever the fund user would.

#### Scenario: Investor lookup
- **WHEN** an investor opens the KYC request, enters PAN, date of birth and mobile, and clicks Next
- **THEN** the KRA step, then the CKYC OTP screen, are shown as for a fund user

### Requirement: Lookups left on CKYC 2.0 continue on 1.0
A CKYC data row that a CKYC 2.0 lookup prepared SHALL be moved back to CKYC 1.0 when a 1.0 lookup starts on it. Its
stored 2.0 answer, if any, SHALL remain readable until a 1.0 download replaces it. Such a row SHALL NOT show "CKYC
has moved to a new service".

#### Scenario: Row prepared by 2.0
- **WHEN** a KYC has CKYC data prepared by a 2.0 lookup (no answer, no mobile) and the user fetches CKYC again with mobile "98200 12345"
- **THEN** the lookup runs on 1.0 and the OTP screen is shown

### Requirement: Download only
CKYC 1.0 SHALL only search, request OTPs and download. It SHALL NOT register, upload or update a CKYC record, and
SHALL call no Digio CKYC address other than search, get OTP and download.

#### Scenario: Full lookup
- **WHEN** a lookup runs from search to a successful download
- **THEN** exactly the search, get OTP and download addresses were called

### Requirement: Individuals only
CKYC's OTP works only for individual records, so a CKYC 1.0 lookup on a company KYC SHALL make no registry call and
SHALL say why.

#### Scenario: Company KYC
- **WHEN** a fund user starts a CKYC lookup on a non-individual KYC
- **THEN** "CKYC lookup by OTP works only for individuals. Continue with KRA data if you have it, or fill the KYC by hand." is shown and no registry call is made

### Requirement: Enabling CKYC needs only the FI code
With CKYC 1.0 in use, switching CKYC on for an entity SHALL require only an FI code. No CKYC connection or region
check SHALL apply.

#### Scenario: No connection
- **WHEN** a support user switches CKYC on for an entity with FI code "IN13819" and no CKYC connection
- **THEN** the entity saves with CKYC on

#### Scenario: No FI code
- **WHEN** CKYC is switched on without an FI code
- **THEN** it is refused with "FI code is required to enable CKYC"

### Requirement: CKYC 2.0 hidden and unreachable under 1.0
While CKYC 1.0 is in use, no CKYC 2.0 screen, menu item, column, filter, field or action SHALL be shown. Each 2.0
address opened directly SHALL be refused as not allowed. Saving a KYC SHALL create no CKYC 2.0 records, and no CKYC
2.0 background job SHALL contact a CKYC service or send mail, except the certificate-expiry email, which watches
the certificates saved on each fund's connection under both versions. Records CKYC 2.0 already holds SHALL be kept unchanged.

#### Scenario: KYC page
- **WHEN** a fund user opens a verified KYC with CKYC on
- **THEN** there is no Register with CKYC panel and no CKYC details action

#### Scenario: KYC list
- **WHEN** a fund user opens the KYC list with CKYC on
- **THEN** there is no CKYC column and no "CKYC: Not registered" filter

#### Scenario: Admin and users
- **WHEN** a support user opens the admin menu, and a company admin edits a user
- **THEN** there is no CKYC connections entry and no CKYC verifying officer fields

#### Scenario: Direct address
- **WHEN** a user opens a CKYC details, consent, face check, register, update, possible duplicates or CKYC connection address
- **THEN** the request is refused as not allowed and no registry call is made

#### Scenario: Saving a KYC
- **WHEN** a KYC with a PAN is saved
- **THEN** no CKYC identity is created or linked

#### Scenario: Background jobs
- **WHEN** the CKYC status or duplicate-decision schedule runs
- **THEN** it does nothing

#### Scenario: Certificate expiry under 1.0
- **WHEN** the nightly certificate check runs and a fund's connection holds a certificate expiring within 30 days
- **THEN** CapHive support gets one email naming the fund, pointing to the 1.0 setup guide

#### Scenario: Old 1.0 record badge
- **WHEN** a CKYC data page shows a record fetched by CKYC 1.0
- **THEN** no "Fetched from CKYC 1.0" badge is shown

### Requirement: CKYC screens resist double-clicks, Back and retries
With CKYC enabled, Next on the lookup form, Submit and Resend OTP on the OTP screen, Send OTP to this record, and
the Continue to CKYC action SHALL be disabled with a busy indicator from the click until the page changes. Going
Back to the new KYC lookup form and submitting it again SHALL update the KYC it already created, not create
another. The investor's mobile number SHALL NOT appear in any page address. It SHALL be kept with the KYC's CKYC
lookup from the moment it is entered, so a KRA retry, a refresh or Back does not lose it.

#### Scenario: Double-click on Next
- **WHEN** the user double-clicks Next on the new KYC form with CKYC on
- **THEN** one KYC is created and one CKYC search is made

#### Scenario: Back then Next
- **WHEN** the user reaches the OTP screen, presses Back to the lookup form and clicks Next again
- **THEN** no second KYC is created for that PAN

#### Scenario: Mobile kept across a KRA retry
- **WHEN** the user enters mobile "98200 12345", the KRA lookup fails, the user corrects the date of birth on the KRA step, then clicks Continue to CKYC
- **THEN** the OTP is sent to "••••••2345" without asking for the mobile again

#### Scenario: Mobile not in addresses
- **WHEN** the user goes from the lookup form through the KRA step to the OTP screen
- **THEN** no request address contains the mobile number
