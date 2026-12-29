# Spec Delta: CKYC 1.0 lookup

## ADDED Requirements

### Requirement: Lookups are signed, encrypted and verified
Every CKYC 1.0 call SHALL go straight to CERSAI's v1.3 Secured Search or Secured Download API (testbed for a UAT connection, live for a Live one) in the form CERSAI's v1.3 documents give; no CKYC 1.0 call SHALL go to a Digio service. Each request SHALL carry the fund's FI code, a request number of at most 8 digits, and the current time. Each search and each download request SHALL take a number the fund has not used before; an OTP validation or resend SHALL repeat the number of the download request it belongs to, as CERSAI requires. The investor's details in each request SHALL be encrypted so that only CERSAI can read them, and each request SHALL be signed with the fund's signing key. An answer that carries investor data SHALL have its signature checked against CERSAI's public certificate before anything in it is used; an answer whose signature fails the check, or that carries investor data without a signature, SHALL be treated as "registry not responding" and its contents SHALL NOT be stored or shown. An error answer CERSAI does not sign SHALL be used only to choose the message shown, never stored as record data. Calls SHALL leave from CapHive's fixed IP, the one registered on the CKYC portal.

#### Scenario: Calls go straight to CERSAI
- **WHEN** a lookup runs for a fund whose Connected connection's environment is Live
- **THEN** the search, download and OTP calls go to CERSAI's live v1.3 addresses and no call goes to a Digio service

#### Scenario: Request numbers never repeat
- **WHEN** a fund runs 2 searches and 3 downloads on 16 December 2026 and 1 search on 17 December 2026
- **THEN** the 6 requests carry 6 different request numbers, each at most 8 digits

#### Scenario: OTP validation repeats its download's number
- **WHEN** a download asked for the OTP with request number "00000042" and the user then enters the OTP
- **THEN** the OTP validation request carries request number "00000042" too

#### Scenario: Unverifiable answer
- **WHEN** an answer arrives whose signature does not verify with CERSAI's certificate
- **THEN** the user sees "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it." and nothing from the answer is stored

#### Scenario: Unsigned error answer only chooses the message
- **WHEN** CERSAI answers a search with an unsigned error "The given IP does not match with the institution's registered IP." and no investor data
- **THEN** the fund-setup message is shown with CERSAI's text in brackets, and nothing else from the answer is used

#### Scenario: No secret in the call log
- **WHEN** a lookup searches, sends an OTP and downloads
- **THEN** the CKYC data's call log holds each step's request details and CERSAI's answer, and never the signing key, the session key, the signature or the encrypted payload

### Requirement: CERSAI's answers fill the same screens
A record found or downloaded from CERSAI SHALL be shown, compared and copied into the KYC on the existing screens: the same search results, OTP screen, comparison and Select CKYC Data, with the same fields (name, father's or spouse's name, gender, date of birth, PAN, permanent and correspondence addresses, mobile, email, photo).

#### Scenario: Downloaded record compared
- **WHEN** a download returns name "RAHUL K MEHTA", date of birth "16-08-1985" and permanent address "12 Lake View, Andheri, Mumbai, Maharashtra, 400053"
- **THEN** the comparison screen shows those values beside the KYC's own

#### Scenario: Several records from a search
- **WHEN** a search returns 2 records for the PAN
- **THEN** the choice screen lists both with photo, name, father's or spouse's name, age, masked CKYC number and KYC date, and no OTP is sent

## MODIFIED Requirements

### Requirement: CKYC 1.0 lookup by PAN and registered mobile
With CKYC 1.0 in use and CKYC enabled for the KYC's entity, a CKYC lookup SHALL search CERSAI by the PAN. When
exactly one record is found, it SHALL ask CERSAI for that record's download with the mobile number the user entered
(auth factor type "03"), which makes CERSAI send the OTP to the record's registered mobile. After the right OTP is
entered, it SHALL download the record and store it as the KYC's CKYC data. The calls SHALL follow the requirement
"Lookups are signed, encrypted and verified". With no usable connection, no call SHALL be made and the user SHALL be
told CKYC isn't set up for the fund. Every call SHALL send the entity's FI code. The request and answer of every call
SHALL be kept in the CKYC data's call log.

#### Scenario: One record found
- **WHEN** a fund user enters PAN "ABCDE1234F" and mobile "98200 12345", clicks Next, then Continue to CKYC
- **THEN** the OTP screen says "An OTP has been sent by CKYC to the investor's registered mobile ••••••2345"

#### Scenario: OTP requested with the reference id
- **WHEN** the search answers with one record, reference id "INHELN17011111", and the user entered mobile "98200 12345"
- **THEN** CERSAI's download is asked for "INHELN17011111" with auth factor type "03" (mobile) "9820012345"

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

#### Scenario: Call log kept
- **WHEN** a lookup searches, sends an OTP and downloads
- **THEN** the CKYC data's call log holds each request and answer, including the registry's own error text on a failure

### Requirement: Choosing between several records
When the registry returns more than one record for the PAN, no OTP SHALL be sent. The user SHALL be shown each
record's photo, name, father's or spouse's name, age, masked CKYC number and KYC date. CERSAI's search does not
return a mobile number, so no mobile line and no "No mobile on record" SHALL be shown. The OTP SHALL be sent for the
reference id of the record the user picks. Only a record from that search SHALL be accepted.

#### Scenario: Two records
- **WHEN** the registry finds records with reference ids "INHELN11111111" and "INHELN22222222" for the PAN
- **THEN** "CKYC has 2 records for PAN … Choose the investor's record to send the OTP." is shown and 0 OTPs are requested

#### Scenario: No mobile line
- **WHEN** a search returns 2 records
- **THEN** neither record shows a mobile line, and neither shows "No mobile on record"

#### Scenario: Record picked
- **WHEN** the user picks "INHELN22222222" and clicks Send OTP to this record
- **THEN** 1 OTP is requested, for reference id "INHELN22222222", and the OTP screen is shown

#### Scenario: Record not from the search
- **WHEN** a request picks "INHELN99999999"
- **THEN** it fails with "Please choose one of the CKYC records found for this PAN."

### Requirement: Failures explained
A failed CKYC 1.0 step SHALL show a message naming the cause and the next action, with the registry's own text kept
in brackets. Technical exception text SHALL NOT be shown. A wrong or expired OTP SHALL keep the user on the OTP
screen with the same OTP request. CERSAI's refusals of the fund's setup (IP, signature, public key, FI code, request
time) SHALL be shown as the fund's CKYC setup needing CapHive support, never as a problem with the investor's PAN or
mobile, and SHALL alert CapHive operations once per fund per day.

#### Scenario: Not in the registry
- **WHEN** the search finds nothing for "ZZZZZ9999Z"
- **THEN** "No CKYC record was found for PAN ZZZZZ9999Z. Continue with KRA data if you have it, or fill the KYC by hand." is shown

#### Scenario: Not the registered mobile
- **WHEN** CERSAI refuses the OTP request with "Authentication Failed: Mobile number entered does not match with the CKYC Reference ID INHELN17011111" for mobile "+91 98200 12345"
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
- **WHEN** a CKYC call times out, answers with an error page the registry did not sign, or answers with something that is not CERSAI's XML
- **THEN** "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it." is shown

#### Scenario: Fund setup refused
- **WHEN** CERSAI refuses a lookup with "The given IP does not match with the institution's registered IP."
- **THEN** "CKYC isn't working for this fund right now because of its CKYC setup. CapHive support has been told. Continue with KRA data if you have it, or fill the KYC by hand." is shown, the PAN and mobile are not blamed, and CapHive operations get one alert for the fund that day

### Requirement: OTP limits and pending OTP
At most 3 OTPs SHALL be sent for a CKYC lookup in 30 minutes, at least 90 seconds apart. The limits SHALL be checked
by the server before calling the registry. A successful download SHALL reset the allowance. While an OTP sent in the
last 10 minutes is pending, opening the CKYC step again (refresh, Back, a link) SHALL show the OTP screen without
sending another OTP. Only Resend OTP SHALL ask for another; it SHALL ask CERSAI to resend the pending OTP with its OTP
validation call and an empty OTP, as CERSAI's v1.3 download document describes, and SHALL count as a send.

#### Scenario: Too soon
- **WHEN** the user asks for another OTP 30 seconds after the last one
- **THEN** "An OTP was sent a moment ago. Please wait … seconds before requesting another." is shown and the registry is not called

#### Scenario: Fourth OTP
- **WHEN** 3 OTPs were sent in the last 30 minutes and the user asks for another
- **THEN** "Too many OTP requests for this PAN. …" is shown and the registry is not called

#### Scenario: Resend
- **WHEN** the user clicks Resend OTP 2 minutes after the OTP was sent and CERSAI answers "OTP re-sent successfully to registered Mobile number XXXXXX2345. Remaining attempts= 1"
- **THEN** "The OTP was sent again to ••••••2345." is shown and 1 OTP is left

#### Scenario: CKYC refuses another resend
- **WHEN** CERSAI answers a resend with "Download failed. Number of attempts to resend OTP exceeded 3"
- **THEN** "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP." is shown and the pending OTP is forgotten

#### Scenario: Allowance reset
- **WHEN** a download succeeds
- **THEN** the CKYC data has 3 OTPs left

#### Scenario: Refresh on the OTP screen
- **WHEN** the user refreshes the OTP screen 1 minute after the OTP was sent
- **THEN** "An OTP was already sent to ••••••2345. Enter it below, or use Resend OTP." is shown and no OTP is sent

### Requirement: Download only
CKYC 1.0 SHALL only search, request OTPs and download. It SHALL NOT register, upload or update a CKYC record. It SHALL
call no CERSAI address other than the v1.3 search (verify), download and OTP validation addresses.

#### Scenario: Full lookup
- **WHEN** a lookup runs from search to a successful download
- **THEN** exactly CERSAI's search, download and OTP validation addresses were called, in that order

### Requirement: Individuals only
An individual's CKYC record SHALL be downloaded only after the OTP sent to its registered mobile is entered. A company
or other non-individual KYC SHALL be downloaded without an OTP, by checking its date of incorporation against the
record, sent as CERSAI's auth factor type "01" in DD-MM-YYYY form; without a date of incorporation on the KYC, no
registry call SHALL be made and the user SHALL be told to add it.

#### Scenario: Company KYC
- **WHEN** a fund user starts a CKYC lookup on a non-individual KYC incorporated on 14 June 2011
- **THEN** no OTP is sent and the record is downloaded by checking "14-06-2011" against it

#### Scenario: Company KYC without a date of incorporation
- **WHEN** a fund user starts a CKYC lookup on a non-individual KYC with no date of incorporation
- **THEN** "Add the date of incorporation to the KYC first: CKYC checks it instead of sending an OTP for a company or other entity." is shown and no registry call is made

#### Scenario: Company date doesn't match
- **WHEN** CERSAI answers a company download with "Date of birth does not match with the given CKYC Reference ID"
- **THEN** the user is told the date of incorporation doesn't match the CKYC record and to check it, with CERSAI's text in brackets
