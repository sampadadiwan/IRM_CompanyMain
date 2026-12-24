# kyc/registry-status-filters Specification

## Purpose
Makes the latest CKYC and KRA answers for every KYC available as filterable fields, so the KYC list can be filtered and saved as a report by registry status and number.

## Requirements

### Requirement: Four read-only registry fields on the KYC
Each KYC form type SHALL carry four text fields: "CKYC Status" (`ckyc_status`), "KRA Status" (`kra_status`), "CKYC Number" (`ckyc_number`) and "KRA Number" (`kra_app_no`). Each field SHALL be read-only and have "Show in filter" ticked. Values SHALL be kept with the KYC's other custom field values.

#### Scenario: Fields appear after the first lookup
- **WHEN** a KRA or CKYC lookup finishes for a KYC whose form type does not yet have the four fields
- **THEN** the form type gains all four fields, labelled as above, read-only, with Show in filter ticked

#### Scenario: Fields cannot be edited by hand
- **WHEN** a user submits the KYC form with a value for any of the four fields
- **THEN** the stored value is not changed

#### Scenario: A field that already exists is left alone
- **WHEN** the form type already has a field with one of these names
- **THEN** that field is kept as it is, and no second field is created

### Requirement: Fields are written after every lookup
The system SHALL update the four fields from the KYC's latest CKYC and KRA lookups every time a lookup is saved, whatever its outcome (answered, failed, waiting for an OTP, not found, not set up, unavailable). The latest lookup of a source is the one for the KYC's current PAN.

#### Scenario: KRA lookup updates the KYC
- **WHEN** a KRA lookup is saved with a record
- **THEN** the KYC's KRA Status and KRA Number change to match that record

#### Scenario: A later lookup replaces the values
- **WHEN** a CKYC lookup moves from "OTP Sent" to "Success"
- **THEN** the KYC's CKYC Status changes from "OTP Sent" to "Success"

#### Scenario: A verified KYC is still updated
- **WHEN** a lookup is saved for a verified KYC
- **THEN** the four fields are updated and the KYC stays verified, with no other field changed

### Requirement: KRA Status and KRA Number
KRA Status SHALL be the registry's own status text for the record, exactly as returned (for example "Validated (held by NDML)" or "Registered (held by NDML)"). When the registry returned no status, it SHALL be the lookup's own status ("Failed", "Not Configured" or "Unavailable"). KRA Number SHALL be the application number of the KRA record, and blank when the record has none.

#### Scenario: Validated record
- **WHEN** KRA returns a Validated record held by NDML with application number 1234567890
- **THEN** KRA Status is "Validated (held by NDML)" and KRA Number is "1234567890"

#### Scenario: Registered but not validated record
- **WHEN** KRA returns a Registered record held by NDML and the lookup is recorded as Failed
- **THEN** KRA Status is "Registered (held by NDML)", not "Failed"

#### Scenario: No record or an error
- **WHEN** a KRA lookup ends as Failed, Not Configured or Unavailable with no registry status
- **THEN** KRA Status is that lookup status and KRA Number is blank

#### Scenario: Record from the earlier KRA provider
- **WHEN** a stored KRA record has a status of Validated and no application number
- **THEN** KRA Status is "Validated" and KRA Number is blank

### Requirement: CKYC Status and CKYC Number
CKYC Status SHALL be the lookup's status as recorded ("OTP Sent", "Success", "Not Found", "Failed", "Send OTP Failed", "Multiple Found", "Unavailable" or any other value the lookup records). CKYC Number SHALL be the CKYC number of a downloaded record, and blank otherwise.

#### Scenario: Record downloaded
- **WHEN** a CKYC record is downloaded with CKYC number 50012345678901
- **THEN** CKYC Status is "Success" and CKYC Number is "50012345678901"

#### Scenario: No record at CKYC
- **WHEN** CKYC finds no record for the PAN
- **THEN** CKYC Status is "Not Found" and CKYC Number is blank

#### Scenario: Waiting for the OTP
- **WHEN** an OTP has been sent and not yet entered
- **THEN** CKYC Status is "OTP Sent" and CKYC Number is blank

### Requirement: Statuses are stored as given
The system SHALL store a status exactly as the registry or lookup gave it, with no list, mapping or translation, so a status not seen before is saved and can be filtered.

#### Scenario: A status never seen before
- **WHEN** KRA returns a record with the status "Suspended (held by CAMS)"
- **THEN** KRA Status is "Suspended (held by CAMS)" and the KYC can be filtered by it

### Requirement: Values are cleared when the answer is cleared
The system SHALL blank a source's fields when that source has no lookup for the KYC's current PAN: the lookup was reset, deleted, or the KYC's PAN changed.

#### Scenario: Lookup reset by a corrected PAN or date
- **WHEN** the PAN or date on a lookup is corrected so that its answer is cleared
- **THEN** that source's two fields on the KYC are blank

#### Scenario: KYC's PAN changed
- **WHEN** the PAN on the KYC itself is changed to one with no lookup
- **THEN** the KYC's four fields are blank

#### Scenario: Lookup deleted
- **WHEN** a lookup is deleted
- **THEN** that source's two fields on the KYC are blank

### Requirement: Filtering and saved reports
The four fields SHALL be available in the KYC list filter without any setup by the fund, with "equals", "contains" and "is blank" conditions, and a filter on them SHALL be saved and reopened like any other KYC filter.

#### Scenario: Filter by contains
- **WHEN** a user filters the KYC list with KRA Status contains "Validated"
- **THEN** KYCs whose status is "Validated" or "Validated (held by NDML)" are listed, and others are not

#### Scenario: Equals matches the whole text
- **WHEN** a user filters with KRA Status equals "Validated"
- **THEN** a KYC whose status is "Validated (held by NDML)" is not listed

#### Scenario: Not looked up
- **WHEN** a user filters with CKYC Status is blank
- **THEN** KYCs that were never looked up at CKYC are listed

#### Scenario: Saved filter
- **WHEN** a user saves a filter on KRA Status with the heart and opens it again
- **THEN** the same filter and results come back

#### Scenario: Other funds are not shown
- **WHEN** a user filters on a registry field
- **THEN** only KYCs of the user's own fund entity are listed

### Requirement: Shortcuts in the New KYC menu
The New KYC menu on the KYC list SHALL offer a CKYC submenu and a KRA submenu, each with three shortcuts: "Success", "Not done" and "Failed". Each shortcut SHALL open the KYC list filtered to that group. The CKYC submenu SHALL show only when the fund has CKYC switched on, and the KRA submenu only when it has KRA switched on. The shortcuts SHALL sit between the "Send Status" shortcuts and the "Onboarding Agent" shortcuts, and SHALL NOT be shown to investors.

The groups SHALL be:
- CKYC Done: CKYC Status is "Success".
- CKYC Failed: CKYC Status is "Failed", "Send OTP Failed", "OTP Failed", "Face Check Failed" or "Unavailable".
- KRA Done: KRA Status starts with "Validated" (whoever holds the record).
- KRA Failed: KRA Status is "Failed", "Not Configured" or "Unavailable".
- Not done (either registry): every KYC that is not in that registry's Done group, including KYCs whose status is blank.

#### Scenario: KRA done
- **WHEN** a user opens New KYC › KRA › Success
- **THEN** KYCs whose KRA Status is "Validated" or "Validated (held by NDML)" are listed, and no others

#### Scenario: KRA registered is not done
- **WHEN** a KYC has KRA Status "Registered (held by NDML)"
- **THEN** it is not in KRA › Success, and is in KRA › Not done

#### Scenario: Not done includes never looked up
- **WHEN** a user opens New KYC › KRA › Not done and some KYCs were never looked up at KRA
- **THEN** those KYCs are listed together with KYCs whose KRA Status is anything other than Validated

#### Scenario: KRA failed or error
- **WHEN** a user opens New KYC › KRA › Failed
- **THEN** KYCs whose KRA Status is "Failed", "Not Configured" or "Unavailable" are listed, and a KYC with "Registered (held by NDML)" is not

#### Scenario: CKYC groups
- **WHEN** KYCs have CKYC Status "Success", "Not Found", "OTP Sent", "Send OTP Failed" and blank
- **THEN** CKYC › Done lists only "Success"; CKYC › Failed lists only "Send OTP Failed"; CKYC › Not done lists "Not Found", "OTP Sent", "Send OTP Failed" and blank

#### Scenario: A status never seen before
- **WHEN** a KYC has a registry status that is in no group above
- **THEN** it is in Not done, and in neither Done nor Failed

#### Scenario: Saved shortcut
- **WHEN** a user opens a shortcut and saves the list with the heart, then opens it again
- **THEN** the same group of KYCs is listed

#### Scenario: Menu follows the fund's setup
- **WHEN** a fund has CKYC switched off and KRA switched on
- **THEN** the New KYC menu shows the KRA submenu and no CKYC submenu

#### Scenario: Investors do not see the shortcuts
- **WHEN** an investor opens the KYC list
- **THEN** the New KYC menu has no CKYC or KRA submenu

#### Scenario: Unknown shortcut value
- **WHEN** the KYC list is opened with a shortcut group other than done, not done or failed
- **THEN** no KYCs are listed

#### Scenario: Other funds are not shown in shortcuts
- **WHEN** a user opens a shortcut
- **THEN** only KYCs of the user's own fund entity are listed

### Requirement: A form type is created when the fund has none
When a KYC's fund has no form type for that KYC's kind (Individual or Non-Individual), the system SHALL create a default one before adding the fields, so the KYC gets its values.

#### Scenario: Individual KYC, no form type
- **WHEN** a lookup is saved for an individual KYC and the fund has no Individual KYC form type
- **THEN** a default Individual KYC form type is created, holds the four fields, and the KYC shows its values

#### Scenario: Company KYC, no form type
- **WHEN** a lookup is saved for a non-individual KYC and the fund has no Non-Individual KYC form type
- **THEN** a default Non-Individual KYC form type is created and holds the four fields

#### Scenario: Existing form type is kept
- **WHEN** the fund already has a form type for the KYC
- **THEN** no new form type is created and the fields are added to the existing one

### Requirement: Earlier lookups are filled by a one-off script
A script, documented outside the app, SHALL fill the four fields for KYCs looked up before this change, from their stored answers, and SHALL be safe to run more than once.

#### Scenario: Filling earlier KYCs
- **WHEN** the script is run for KYCs that have stored lookups and no registry fields
- **THEN** each gets the same values a new lookup would have given

#### Scenario: Running twice
- **WHEN** the script is run again
- **THEN** no value changes

### Requirement: The CKYC 2.0 list filter is not offered
The system SHALL NOT offer the CKYC 2.0 list column, the "CKYC: Not registered" shortcut or the `ckyc_status_eq` list filter. A filter on `ckyc_status` SHALL always use the CKYC Status field, whether or not CKYC 2.0 is switched on. The shortcuts' own filters are named differently from every field, so no name is shared.

#### Scenario: CKYC 2.0 switched on
- **WHEN** CKYC 2.0 is switched on and a user filters the KYC list on CKYC Status equals "Success"
- **THEN** the list is filtered by the CKYC Status field

### Requirement: A failed update never breaks a lookup
If updating the KYC's fields fails, the lookup and its answer SHALL still be saved, and the failure SHALL be logged.

#### Scenario: Update fails
- **WHEN** a lookup is saved and updating the KYC's fields raises an error
- **THEN** the lookup is saved as usual and the user sees the normal lookup result
