# kyc/registry-last-updated Specification

## Purpose
Tells fund users how fresh an investor's CKYC or KRA record is: the dates the registry gives for when the record
was last updated and first created, kept with each fetched record and shown on its page and in the KYC list Excel.

## Requirements

### Requirement: A fetched KRA record keeps KRA's last-modified and created dates
When a KRA fetch succeeds, the record SHALL keep, from the PAN inquiry of that same fetch, KRA's last-modified
date (`APP_MODDT`) as its "last updated" date and KRA's creation date (`APP_ENTRYDT`) as its "created" date. KRA's
status date (`APP_STATUSDT`) SHALL NOT be used for either. A date KRA leaves blank, or gives as a placeholder
(`01-01-1900`, `00-00-0000`), SHALL be kept as no date. Day-first dates SHALL be read with either `-` or `/` as
separator, with or without a time of day.

#### Scenario: Modified record
- **WHEN** KRA's inquiry gives last modified `01-11-2025 08:10:00`, created `14-02-2008 00:00:00` and status date `16-10-2026 12:40:00`, and the fetch succeeds
- **THEN** the record's last updated date is 1 November 2025 and its created date is 14 February 2008

#### Scenario: Never modified
- **WHEN** KRA's inquiry gives a blank last modified and created `21-03-2016 08:38:08`
- **THEN** the record has no last updated date and its created date is 21 March 2016

#### Scenario: Record found but not validated
- **WHEN** KRA's inquiry gives dates but the record's status is not Validated, so the fetch is recorded as failed
- **THEN** the record has no last updated and no created date

### Requirement: A fetched CKYC record keeps CKYC's last-updated and KYC dates
When a CKYC 1.0 download succeeds, the record SHALL keep, from the CKYC search that found it, CKYC's "Last Updated
on" date (`UPDATED_DATE`) as its "last updated" date and its "KYC Generation Date" (`KYC_DATE`) as its "created"
date. When the search found several records, the dates SHALL be those of the record that was downloaded. CKYC 2.0
records SHALL have no dates from this requirement.

#### Scenario: One record found
- **WHEN** CKYC's search finds one record with KYC date `19-01-2017` and Last Updated on `07-06-2022`, and its download succeeds
- **THEN** the record's last updated date is 7 June 2022 and its created date is 19 January 2017

#### Scenario: Several records found
- **WHEN** CKYC's search finds two records with different dates and the user picks the second, and its download succeeds
- **THEN** the record's dates are those of the second record

### Requirement: The dates go with the record they came from
A record's dates SHALL always describe the answer it holds now. They SHALL be set only when a fetch saves a
successful record, and only from that same fetch's logged registry answer, never from an earlier one. They SHALL
be cleared whenever the answer is replaced by anything else (a failed or refused KRA fetch) or cleared (the PAN,
or the date of birth / incorporation the fetch used, is corrected). An answer that is kept (a failed CKYC
download, which leaves the earlier record in place, or a KRA answer shown again inside its reuse window) SHALL keep
its dates. Users SHALL NOT be able to enter or edit the dates.

#### Scenario: KRA refused after an earlier success
- **WHEN** a KRA record with dates is re-fetched and the fund's KRA account refuses the call
- **THEN** the record has no last updated and no created date, and no date is taken from the earlier fetch's logged answer

#### Scenario: Failed CKYC download keeps the earlier record
- **WHEN** a CKYC record with dates is downloaded again and the download fails
- **THEN** the earlier record and its dates stay

#### Scenario: PAN corrected
- **WHEN** a KRA record with dates has its PAN changed
- **THEN** it has no last updated and no created date until it is fetched again

#### Scenario: Re-fetch after the investor updated their record
- **WHEN** a record is re-fetched and the registry now gives a newer last-updated date
- **THEN** the record shows the newer date

### Requirement: The KYC Data page shows both dates
The CKYC Data and KRA Data pages SHALL show a row "Record last updated at CKYC" (or "at KRA") and a row "Record
created at CKYC" (or "at KRA"), after the CKYC number (CKYC) or KRA status (KRA). Each row SHALL show its own date
in the app's date format, or "Not available" when the record has none. The created date SHALL NOT be shown in the
last-updated row. Each label SHALL carry the hint "As CKYC (or KRA) reported it when this record was fetched".

#### Scenario: Both dates known
- **WHEN** a user opens the KRA Data page of a record last updated 1 November 2025 and created 14 February 2008
- **THEN** "Record last updated at KRA" shows 01/11/2025 and "Record created at KRA" shows 14/02/2008

#### Scenario: Never modified
- **WHEN** a user opens the KRA Data page of a record with no last updated date, created 21 March 2016
- **THEN** "Record last updated at KRA" shows "Not available" and "Record created at KRA" shows 21/03/2016

### Requirement: The KYC list Excel shows each registry's last-updated date
The KYC list's Excel download SHALL add a "CKYC Last Updated" column when CKYC is enabled for the downloading
user's entity, and a "KRA Last Updated" column when KRA is enabled, CKYC first, as the last columns of the sheet,
after every other column including the custom-field columns, so no existing column moves. Both sheets (IndividualKyc, NonIndividualKyc) SHALL
have them. Each cell SHALL hold, as an Excel date shown as `dd-mmm-yyyy`, the last updated date of the KYC's own
lookup for that registry: the newest one for the KYC's current PAN. The cell SHALL be empty when there is no such
lookup or it has no last updated date. Building these columns SHALL NOT read the stored registry answers, and SHALL
take a fixed number of database queries per sheet whatever the number of KYCs.

#### Scenario: Both registries on
- **WHEN** CKYC and KRA are enabled and a KYC's CKYC record was last updated 7 June 2022 and its KRA record 1 November 2025
- **THEN** the KYC's row shows 07-Jun-2022 under "CKYC Last Updated" and 01-Nov-2025 under "KRA Last Updated", and they are the sheet's last two columns

#### Scenario: Only KRA on
- **WHEN** only KRA is enabled
- **THEN** the download has "KRA Last Updated" and no "CKYC Last Updated"

#### Scenario: Neither on
- **WHEN** neither CKYC nor KRA is enabled
- **THEN** the download has neither column

#### Scenario: No date
- **WHEN** a KYC has no KRA lookup, or its KRA record has no last updated date
- **THEN** its "KRA Last Updated" cell is empty

#### Scenario: Lookup for an old PAN
- **WHEN** a KYC's only KRA lookup is for a PAN other than the KYC's current PAN
- **THEN** its "KRA Last Updated" cell is empty

### Requirement: Records fetched before release get their dates once
A one-off script, run by hand and not part of the app, SHALL fill the two dates of every record fetched before
release from that record's own stored call log, by the same rules as a new fetch. It SHALL change nothing else on
the record or its KYC, and running it twice SHALL give the same result.

#### Scenario: Older KRA record
- **WHEN** the script runs over a KRA record fetched before release whose logged inquiry gives last modified `18-09-2024 19:03:51`
- **THEN** the record's last updated date is 18 September 2024 and nothing else on it changes
