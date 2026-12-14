# Spec Delta

## Purpose

Lets a fund produce the bank's own bulk-payment file for an approved capital distribution: a NACHA ACH file or the
bank's mapped Excel/CSV template. Each file is kept as a payout batch, so no LP is paid twice and only confirmed
bank details are paid.

## ADDED Requirements

### Requirement: Fund payout file format setup
A fund SHALL have at most one payout file format, set on the fund's "Payout File Format" page reached from the
fund's Actions menu. The page and its save SHALL be available only to users who may update the fund. The format
SHALL be either NACHA or Bank template. NACHA SHALL be offered only when the fund's currency is USD; for any other
currency the NACHA choice SHALL be disabled with the tooltip "NACHA files are for US dollar payments only".

#### Scenario: Admin opens an unset fund
- **WHEN** a user who may update a USD fund opens Payout File Format on a fund with no format
- **THEN** the page shows the status "No format" and the choices NACHA and Bank template

#### Scenario: NACHA disabled for a non-USD fund
- **WHEN** the user opens Payout File Format on an INR fund
- **THEN** the NACHA choice is disabled with the tooltip "NACHA files are for US dollar payments only" and Bank template is selectable

#### Scenario: NACHA refused on a non-USD fund by direct request
- **WHEN** a request saves format NACHA for an INR fund without using the page
- **THEN** the save is refused with "NACHA files are for US dollar payments only" and nothing is stored

#### Scenario: User without fund update rights
- **WHEN** a user who may view but not update the fund requests the Payout File Format page or its save
- **THEN** access is refused and nothing is stored

### Requirement: NACHA settings
A NACHA format SHALL store the fund bank's routing number (9 digits passing the ABA checksum), the bank name (1–23
characters), the Company ID (1–10 letters or digits), the company name (1–16 characters, defaulting to the fund name
cut to 16), the entry description (1–10 characters, default "DISTRIB"), the LP routing number source (the KYC's
IFSC/SWIFT box or a KYC text field marked as a bank-code payout field), and an account-type map giving each of the
firm's KYC account types one of Checking, Savings or Not ACH. The map SHALL be pre-filled with Savings for a type
containing "saving", Checking for a type containing "current" or "checking", and Not ACH otherwise (case-insensitive).
An optional balancing debit SHALL, when on, require the fund's own account number (4–17 letters or digits).

#### Scenario: Valid NACHA settings saved
- **WHEN** the admin saves routing 021000021, bank "FIRST BANK OF AUSTIN", Company ID 1234567890, company "ALPHA GROWTH I", description "DISTRIB" and source "ABA Routing Number"
- **THEN** the format is stored as NACHA with status Awaiting confirmation

#### Scenario: Routing number fails the checksum
- **WHEN** the admin saves the bank routing number 021000022
- **THEN** the save is refused with "021000022 is not a valid ABA routing number"

#### Scenario: Over-long company name
- **WHEN** the admin saves a 17-character company name
- **THEN** the save is refused with "Company name is too long (maximum is 16 characters)"

#### Scenario: Account types pre-filled
- **WHEN** the firm's account types are "Savings Account", "Current Account" and "NRO Account" and the admin opens NACHA settings for the first time
- **THEN** they are pre-set to Savings, Checking and Not ACH respectively

#### Scenario: Routing source must be a bank-code payout field
- **WHEN** a request names a KYC custom field that is not marked as a bank-code payout field as the routing source
- **THEN** the save is refused with "Routing number field must be the IFSC/SWIFT box or a bank-code payout field"

#### Scenario: Balancing debit needs the fund account
- **WHEN** the admin turns on the balancing debit and leaves the fund account number blank
- **THEN** the save is refused with "Fund account number can't be blank"

### Requirement: Bank template settings
A Bank template format SHALL store an uploaded sample file (.xlsx or .csv, at most 2 MB), a header row number (1–20,
default 1), and, for each non-blank column name in that header row, one filling: a CapHive value, a fixed value (at
most 100 characters) or blank. The CapHive values SHALL be: Investor name (KYC), Investing entity, Account number,
Routing number source, Account type, Bank name, Net payable, Effective date, Folio number, Distribution title and
Fund name. Date fillings SHALL take one of the output formats MM/DD/YYYY, DD/MM/YYYY, YYYY-MM-DD or YYYYMMDD. Account
type SHALL take one of the outputs Checking/Savings, C/S, 22/32 or the KYC's own wording. A save SHALL be refused
unless at least one column is filled with Net payable and at least one with Account number. The page SHALL show an
example row worked out for the fund's first payment-eligible LP.

#### Scenario: Template uploaded and columns read
- **WHEN** the admin uploads bulk_ach_upload.xlsx whose row 1 holds "Payee Name, Routing No, Account No, Acct Type, Amount, Payment Method, Effective Date, Reference, Memo"
- **THEN** the page lists those nine columns, each with a "Fill with" choice

#### Scenario: Header row below a preamble
- **WHEN** the admin sets header row 3 on a file whose rows 1–2 are a bank title and a blank line
- **THEN** the columns are read from row 3 and rows 1–2 are kept as the file's preamble

#### Scenario: Unknown source refused
- **WHEN** a request fills a column with a source that is not one of the listed CapHive values (for example "investor.user.email")
- **THEN** the save is refused with "Payee Name: unknown value to fill with" and nothing is stored

#### Scenario: Missing amount column
- **WHEN** the admin saves a mapping with no column filled with Net payable
- **THEN** the save is refused with "Map at least one column to Net payable"

#### Scenario: Wrong file type
- **WHEN** the admin uploads a .pdf or a file over 2 MB
- **THEN** the upload is refused with "Upload the bank's .xlsx or .csv template (up to 2 MB)"

#### Scenario: Header row with fewer than two names
- **WHEN** the chosen header row has fewer than two non-blank cells
- **THEN** the save is refused with "Row 1 doesn't look like a header row — choose the row with the column names"

#### Scenario: Example row shown
- **WHEN** the mapping fills "Amount" with Net payable and "Payment Method" with fixed value ACH
- **THEN** the example row shows the first LP's net payable under Amount and "ACH" under Payment Method

### Requirement: Payout format confirmation by a second person
Saving any change to a fund's payout file format SHALL set its status to Awaiting confirmation and record who
changed it and when. Only a user with the Approver role who may update the fund and who is not the person who made
the change SHALL be able to confirm it, which sets the status to Active and records the confirmer and time. When the
firm has no other active Approver who may update the fund, the maker SHALL be able to confirm and the confirmation
SHALL be recorded as by the person who made the change. The confirm popup SHALL list as action cards the format,
every column or setting whose value changed (old → new), every fixed value, and the maker. Every status change SHALL
be audited.

#### Scenario: Another approver confirms
- **WHEN** Meera saves a change and Anil, an Approver who may update the fund, clicks Confirm Format and confirms the popup
- **THEN** the format becomes Active, showing "confirmed by Anil Rao" with the date

#### Scenario: Maker cannot confirm
- **WHEN** Meera, who made the change, views the format while Anil is also an Approver
- **THEN** Confirm Format is greyed out with "You changed this format. Another approver must confirm it." and a direct confirm request from Meera is refused

#### Scenario: Only approver confirms own change
- **WHEN** Meera made the change and is the firm's only Approver who may update the fund
- **THEN** she can confirm after the popup states "You are the only approver at <firm> — this is recorded as confirmed by the person who made the change." and the confirmation is stored as only-approver

#### Scenario: Popup shows fixed values
- **WHEN** the pending change fills "Account No" with the fixed value 99999999
- **THEN** the confirm popup shows a card "Account No is filled with the same value for every LP: 99999999"

#### Scenario: Change after confirmation
- **WHEN** an Active format is edited and saved
- **THEN** its status returns to Awaiting confirmation and downloads are refused until confirmed again

#### Scenario: User without Approver role
- **WHEN** a user who may update the fund but lacks the Approver role requests a confirm
- **THEN** it is refused and the status stays Awaiting confirmation

### Requirement: Download Payout File availability
The distribution's Actions menu SHALL show "Download Payout File" to users who may update the distribution. It
SHALL be refused, both in the menu and on direct request, when the distribution is not approved ("Approve the
distribution before downloading a payout file"), when the fund has no payout file format ("Set up this fund's payout
file format first", linking to the setup page), or when the format awaits confirmation ("This fund's payout file
format is awaiting confirmation").

#### Scenario: Approved distribution with an active format
- **WHEN** a user who may update an approved distribution of a fund with an Active format opens Actions
- **THEN** "Download Payout File" is enabled and opens the preview popup

#### Scenario: Unapproved distribution
- **WHEN** the distribution is not approved
- **THEN** the item is greyed with "Approve the distribution before downloading a payout file" and a direct download request is refused

#### Scenario: Fund without a format
- **WHEN** the fund has no payout file format
- **THEN** the item reads "Set up this fund's payout file format first" and links to the Payout File Format page

#### Scenario: Format awaiting confirmation
- **WHEN** the fund's format is Awaiting confirmation
- **THEN** the item is greyed with "This fund's payout file format is awaiting confirmation" and a direct download request is refused

#### Scenario: Investor or other firm refused
- **WHEN** an investor user, or a user of another firm, requests the preview or download of the distribution's payout file
- **THEN** the request is refused and no batch is created

### Requirement: Payout preview with ready and left-out payments
The preview SHALL list every payment of the distribution either as ready (investor, routing, account last 4,
account type, net payable) or left out with the first matching reason, checked in this order: "Already completed";
"Already in open Batch #n"; "Nothing to pay" (net payable zero or less); "No KYC on this folio"; "Bank change
awaiting a second approver"; "Account number missing" or "Account number … is not valid" (NACHA: 4–17 letters or
digits); for NACHA, "Routing number missing" or "Routing number … is not valid" (9 digits plus the ABA checksum); for
NACHA, "Account type '<type>' is not set up for ACH"; for NACHA, "Amount over $99,999,999.99 is too large for one ACH
entry". The preview SHALL show the totals of both lists and an effective
date picker that defaults to the next weekday after today and refuses a date before today. When nothing is ready the
download button SHALL be disabled with the text "Nothing ready to pay".

#### Scenario: Mixed ready and left-out payments
- **WHEN** an approved distribution of 6 payments has 3 ready LPs totalling $1,000,000.00 and Blue Pine (bank change awaiting), Harbor (routing 02100002) and Cedar (account type "NRO Account", mapped to Not ACH) left out
- **THEN** the preview lists 3 ready with total $1,000,000.00 and 3 left out with their reasons and total $250,000.00

#### Scenario: Reason order
- **WHEN** a payment is both completed and has an awaiting bank change
- **THEN** it is listed with the reason "Already completed" only

#### Scenario: Zero net payable
- **WHEN** a payment's net payable is $0.00
- **THEN** it is left out with "Nothing to pay"

#### Scenario: Account type not set up for ACH
- **WHEN** a NACHA format maps "NRO Account" to Not ACH and an LP's KYC has that type
- **THEN** that LP is left out with "Account type 'NRO Account' is not set up for ACH"

#### Scenario: Amount too large for one ACH entry
- **WHEN** a NACHA format is active and a payment's net payable is $120,000,000.00
- **THEN** it is left out with "Amount over $99,999,999.99 is too large for one ACH entry"

#### Scenario: Default effective date over a weekend
- **WHEN** the preview is opened on Friday, Dec 11, 2026
- **THEN** the effective date defaults to Monday, Dec 14, 2026

#### Scenario: Past effective date refused
- **WHEN** the user picks an effective date before today and downloads
- **THEN** the download is refused with "Effective date can't be in the past" and no batch is created

#### Scenario: Nothing ready
- **WHEN** every payment is left out
- **THEN** the download button is disabled with "Nothing ready to pay" and a direct download request is refused

#### Scenario: Bank template has no routing check
- **WHEN** the fund uses a Bank template and an LP's routing source is blank but the account number is present
- **THEN** the LP is ready (the template's own columns decide what the bank needs)

### Requirement: NACHA file contents
A NACHA payout file SHALL be a 94-character-per-line ACH file containing a file header (immediate destination =
fund bank routing, immediate origin = Company ID, creation date and time, destination and origin names), one PPD
batch for payments whose KYC is an individual and one CCD batch for all other payments (a batch is omitted when it
has no entries), entry detail records with transaction code 22 for Checking and 32 for Savings, the receiving
routing number and check digit, the account number, the amount in cents, the investor's KYC full name (cut to 22
characters) and a trace number; and batch and file control records whose entry counts, entry hashes and credit
totals match the entries. Amounts SHALL be the payment's net payable truncated to whole cents. The effective entry
date SHALL be the chosen effective date. When the balancing debit is on, each batch SHALL also contain one debit
(code 27) to the fund's own account for that batch's total. The file SHALL be padded with lines of 9s to a multiple of
10 lines.

#### Scenario: Two batches in one file
- **WHEN** a NACHA file is downloaded for Meera Shah (individual, checking, $400,000.00), R. Iyer (individual, savings, $250,000.00) and Oak Trust LLC (trust, checking, $350,000.00) with effective date Dec 11, 2026
- **THEN** the file has a PPD batch with two entries (codes 22 and 32) totalling 65000000 cents, a CCD batch with one entry (code 22) of 35000000 cents, effective date 261211, and a file control showing 2 batches, 3 entries and 100000000 cents credit

#### Scenario: Fractional cents truncated
- **WHEN** a payment's net payable is 1234.567
- **THEN** its entry amount is 0000123456

#### Scenario: Long name cut
- **WHEN** the KYC full name is "Harbor Family Office Holdings LLC"
- **THEN** the entry's name field holds its first 22 characters

#### Scenario: Line length and blocking
- **WHEN** any NACHA file is produced
- **THEN** every line is exactly 94 characters and the line count is a multiple of 10

#### Scenario: Balancing debit
- **WHEN** the balancing debit is on and the PPD batch credits total $650,000.00
- **THEN** the PPD batch also holds a code-27 entry to the fund's account for 65000000 cents and its control shows debit and credit totals of 65000000

### Requirement: Bank template file contents
A bank-template payout file SHALL have the same file type as the uploaded template. It SHALL copy the template's rows
above and including the header row unchanged, and then hold one row per ready payment in which each mapped column
holds its filling: CapHive values in the chosen format, fixed values as entered, blank where mapped blank. Unmapped
columns SHALL stay blank. Amounts SHALL be the net payable truncated to whole cents with two decimals and no currency
symbol or thousands separator.

#### Scenario: Mapped row written
- **WHEN** a template file is downloaded with the mapping from the proposal for Meera Shah with effective date Dec 11, 2026
- **THEN** her row reads "Meera Shah | 021000021 | 12884421 | C | 400000.00 | ACH | 12/11/2026 | AGF-0012 | (blank)"

#### Scenario: CSV template stays CSV
- **WHEN** the uploaded template is a .csv
- **THEN** the downloaded payout file is a .csv with the same header line

#### Scenario: Preamble kept
- **WHEN** the template's header row is 3
- **THEN** the downloaded file's rows 1–3 equal the template's rows 1–3 and payments start on row 4

### Requirement: Payout batches
Each successful download SHALL record a payout batch with a per-distribution number starting at 1, the user, the
time, the format, the effective date, the payments it holds (with each payment's investor name, routing, account last
4 and amount as written), its total, and the exact file, and SHALL return that file. A batch SHALL be Open while any of its
payments is not completed, Closed once all are completed, and Cancelled once cancelled. A payment in an Open batch
SHALL be left out of later files. Two downloads of the same distribution at the same moment SHALL NOT both include the
same payment; the later one SHALL see the earlier batch and report "Batch #n was just created by <name> — refresh to
see what is left". Every download SHALL be recorded as a data export security event naming the distribution and the
batch.

#### Scenario: Batch recorded
- **WHEN** Meera downloads the file with 3 ready payments totalling $1,000,000.00
- **THEN** Batch #1 is recorded as Open by Meera with 3 payments, total $1,000,000.00, and the file name "alpha-growth-fund-i-q3-2026-income-batch-1.ach"

#### Scenario: Second download leaves batch LPs out
- **WHEN** Meera opens the preview again while Batch #1 is Open
- **THEN** its 3 payments are listed as "Already in open Batch #1" and only newly ready payments can be downloaded

#### Scenario: Simultaneous downloads
- **WHEN** two users download for the same distribution at the same moment
- **THEN** one Batch #1 holds the 3 payments and the other request creates no batch and shows "Batch #1 was just created by Meera Shah — refresh to see what is left"

#### Scenario: Security event
- **WHEN** a batch is downloaded
- **THEN** a "Data exported" security event is recorded for the user naming the distribution and the batch number

#### Scenario: Payment deleted after batching
- **WHEN** a payment in Batch #1 is later deleted
- **THEN** Batch #1 still lists the investor name and amount with the note "Payment deleted"

### Requirement: Cancel a payout batch
A user who may update the distribution SHALL be able to cancel an Open batch with a reason of 10–500 characters. On
cancel, the batch SHALL become Cancelled, keep its stored file and payment list, and show the reason, the canceller and the
time; its not-completed payments SHALL no longer be held by it. Closed and Cancelled batches SHALL NOT be cancellable.

#### Scenario: Cancel frees unpaid payments
- **WHEN** Batch #1 holds Meera and Iyer (completed) and Oak Trust (not completed) and Meera cancels it with "Oak Trust returned R03"
- **THEN** Batch #1 shows Cancelled with that reason, and Oak Trust is no longer left out as "Already in open Batch #1"

#### Scenario: Reason too short
- **WHEN** the cancel reason is "returned"
- **THEN** the cancel is refused with "Reason is too short (minimum is 10 characters)"

#### Scenario: Closed batch
- **WHEN** a cancel is requested for a Closed batch
- **THEN** it is refused and the Cancel Batch button is not shown

### Requirement: Mark a batch's payments completed
A user who may update an approved distribution SHALL be able to mark an Open batch's payments completed from the
batch through a popup that lists its not-completed payments, all ticked. Confirming SHALL mark each ticked payment
completed with payment date = the batch's effective date, through the same update as ticking Completed on a payment,
so roll-ups, the distribution journey and notifications behave as they do today. Unticked payments SHALL stay not
completed and in the batch.

#### Scenario: Mark two of three
- **WHEN** Meera opens Mark Completed on Batch #1, unticks Oak Trust and confirms
- **THEN** Meera Shah and R. Iyer are Completed with payment date Dec 11, 2026, Oak Trust stays not completed, and Batch #1 stays Open showing "2 of 3 completed"

#### Scenario: All completed closes the batch
- **WHEN** every payment of a batch is completed (from the batch or by hand)
- **THEN** the batch shows Closed

#### Scenario: Cancelled batch
- **WHEN** Mark Completed is requested for a Cancelled batch
- **THEN** it is refused and the button is not shown

### Requirement: Payout Files tab and stored file
The distribution page SHALL show a "Payout Files" tab to users who may update the distribution when the fund has a
payout file format or the distribution has a batch. It SHALL list batches newest first with number, created by,
created at, format, effective date, payment count, total and status (with the cancel reason for Cancelled). Opening a
batch SHALL show its payments (investor, routing, account last 4, amount, completed) and a "Download again" button
that returns the stored file byte for byte. A re-download SHALL be recorded as a data export security event.

#### Scenario: Tab lists batches
- **WHEN** the distribution has Batch #1 (Cancelled) and Batch #2 (Open)
- **THEN** the Payout Files tab lists #2 then #1, with #1 showing "Cancelled — Oak Trust returned R03"

#### Scenario: Download again returns the stored file
- **WHEN** the fund's format is changed after Batch #1 was created and the user clicks Download again on Batch #1
- **THEN** the file returned is identical to the file first downloaded

#### Scenario: Tab hidden
- **WHEN** the fund has no format and the distribution has no batch
- **THEN** the Payout Files tab is not shown

### Requirement: Payout notifications to approvers
CapHive SHALL email and notify in-app, once per event, the fund's users with the Approver role who may update the fund,
except the person who acted, when a payout file format is saved and awaits confirmation ("Payout file format for
<fund> needs a second approver") and when a payout batch is downloaded ("Payout file downloaded for <distribution> —
<n> payments, <total>"). Saving a format, downloading and cancelling a batch SHALL NOT notify any investor; marking a
batch's payments completed SHALL notify investors exactly as completing those payments one by one does today.

#### Scenario: Format change notifies approvers
- **WHEN** Meera saves a format change and Anil and Ravi are Approvers who may update the fund
- **THEN** Anil and Ravi each receive one email and one in-app notification, and Meera receives none

#### Scenario: Download notifies approvers
- **WHEN** Meera downloads Batch #1 with 3 payments totalling $1,000,000.00
- **THEN** each other Approver receives "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00"

#### Scenario: Investors not notified of format or file
- **WHEN** a format is saved, or a batch is downloaded or cancelled
- **THEN** no investor or investor advisor receives an email or notification

#### Scenario: Completion notifies as today
- **WHEN** a batch's payments are marked completed on a distribution whose "Send Notification On Complete" is on
- **THEN** each completed payment's investors are notified exactly as when that payment's Completed box is ticked by hand: not at completion, but when the distribution's notices are sent
