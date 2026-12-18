# Spec Delta

## Purpose

Defines the form on which a fund user or investor corrects what CKYC or KRA is asked with (PAN, mobile, date of birth
or incorporation), and what such a correction may do to the investor's KYC.

## ADDED Requirements

### Requirement: The form explains its submit action beside the button
The CKYC and KRA data forms SHALL NOT show an information banner above their fields. When existing data is edited,
the explanation of what submitting does SHALL be available as a tooltip on an info icon beside the submit button,
worded for the source and KYC type. The CKYC submit button SHALL read "Save & send OTP" where submitting sends an OTP
to a typed mobile and "Save & fetch CKYC" otherwise. The KRA submit button SHALL keep reading "Fetch KRA data".

#### Scenario: Individual CKYC form
- **WHEN** a fund user opens the CKYC data form of an individual KYC that has CKYC data
- **THEN** no information banner is shown, the submit button reads "Save & send OTP", and the icon beside it carries "Saving fetches the CKYC record again (a new OTP is sent to the mobile). Changing the PAN or mobile clears the data fetched earlier."

#### Scenario: KRA form
- **WHEN** a fund user opens the KRA data form of an individual KYC that has KRA data
- **THEN** no information banner is shown, the submit button reads "Fetch KRA data", and the icon beside it carries "Saving fetches the KRA record again. Changing the PAN or date of birth clears the data fetched earlier."

### Requirement: A non-individual CKYC form asks for the date of incorporation
For a non-individual KYC on the live CKYC, the CKYC data form (new and edit) SHALL ask for the PAN and the date of
incorporation and SHALL NOT ask for a mobile number. The date SHALL be pre-filled from the data being edited, or from
the KYC when there is none, and SHALL be required. No text on the form SHALL say an OTP will be sent.

#### Scenario: Re-fetch after a wrong date
- **WHEN** a company's CKYC download failed on its date of incorporation and the user clicks "Re-fetch CKYC Data"
- **THEN** the form shows PAN and "Date of incorporation", no mobile field, and the button "Save & fetch CKYC"

#### Scenario: New CKYC data for a company
- **WHEN** a fund user opens "New CKYC Data" for a company KYC incorporated on 24 March 1987 and submits it
- **THEN** the date field was pre-filled with 24 March 1987 and CKYC is asked with that date

#### Scenario: Date cleared
- **WHEN** a user submits a company's CKYC form with the date of incorporation empty
- **THEN** nothing is saved, CKYC is not called, and "Date of incorporation is required: CKYC checks it against the company's record." is shown

#### Scenario: Wrong again
- **WHEN** a user submits a company's CKYC form with a date CKYC refuses
- **THEN** the same form opens again with "The date of incorporation doesn't match CKYC's record for PAN AAACK1234F. Check it against the company's documents, correct it and try again."

### Requirement: The review page names the fields a re-fetch will check
The Re-fetch action on the CKYC/KRA review page SHALL describe the fields its form asks for: PAN and mobile for an
individual's CKYC, PAN and date of birth for an individual's KRA, and PAN and date of incorporation for a
non-individual's CKYC or KRA.

#### Scenario: Company tooltip
- **WHEN** the review page shows a company's CKYC data that has no record
- **THEN** its Re-fetch action reads "Check the PAN and date of incorporation and fetch CKYC again"

### Requirement: A corrected date becomes the KYC's date
When a user submits a CKYC or KRA data form with a date of birth or incorporation that the lookup uses, and the data
is for the KYC's own PAN, the system SHALL save that date on the KYC, so later lookups use it. A date on data for a
different PAN SHALL NOT change the KYC. A date in the future SHALL be refused.

#### Scenario: Corrected date of incorporation
- **WHEN** a company KYC holds 14 March 1987 and the user submits its CKYC form with 24 March 1987
- **THEN** the KYC's date of incorporation is 24 March 1987 and CKYC is asked with 24 March 1987

#### Scenario: Corrected date of birth for KRA
- **WHEN** a KYC holds date of birth 16 August 1958 and the user submits its KRA form with 16 August 1985
- **THEN** the KYC's date of birth is 16 August 1985 and KRA is asked with 16 August 1985

#### Scenario: Next lookup keeps the correction
- **WHEN** a company's date of incorporation was corrected on the CKYC form, the record downloaded, and the CKYC lookup is run again from the KYC
- **THEN** CKYC is asked with the corrected date

#### Scenario: Data for another PAN
- **WHEN** a user changes the date on KRA data whose PAN differs from the KYC's PAN
- **THEN** the KYC's date of birth is unchanged

#### Scenario: Future date
- **WHEN** a user submits a KRA form with a date of birth after today
- **THEN** nothing is saved, KRA is not called, and "Date of birth can't be in the future" is shown

### Requirement: A verified KYC's PAN and date are locked
While a KYC is verified, the system SHALL refuse any submission of a CKYC or KRA data form that would change the PAN
of existing data, or that would change the KYC's date of birth or incorporation. It SHALL also refuse a submission of
the KYC lookup form that would change the verified KYC's PAN or date. A refused submission SHALL save nothing on the
KYC or the data, SHALL keep any downloaded record, and SHALL NOT call CKYC or KRA. The rule SHALL apply to every user,
and to API and direct requests as well as the screens. On the edit form of a verified KYC's data the locked fields
SHALL be read-only, with the reason shown.

#### Scenario: PAN changed on the data form
- **WHEN** a fund user submits the CKYC form of a verified individual KYC with a different PAN
- **THEN** "This KYC is verified, so its PAN can't be changed. The KYC has to be marked unverified first." is shown, the KYC's PAN is unchanged and no OTP is sent

#### Scenario: Date of incorporation changed on the data form
- **WHEN** a fund user submits the CKYC form of a verified company KYC with a different date of incorporation
- **THEN** "This KYC is verified, so its PAN and date of incorporation can't be changed. The KYC has to be marked unverified first." is shown, the KYC's date and the downloaded record are unchanged and CKYC is not called

#### Scenario: Date of birth changed on the KRA form
- **WHEN** a fund user submits the KRA form of a verified individual KYC with a different date of birth
- **THEN** "This KYC is verified, so its PAN and date of birth can't be changed. The KYC has to be marked unverified first." is shown and KRA is not called

#### Scenario: New data with a different date
- **WHEN** a fund user submits "New CKYC Data" for a verified company KYC with the KYC's PAN and a different date of incorporation
- **THEN** the submission is refused, no data is created and CKYC is not called

#### Scenario: The investor is refused too
- **WHEN** the signed-in investor submits a data form for their own verified KYC with a different PAN
- **THEN** the submission is refused and the KYC's PAN is unchanged

#### Scenario: PAN changed through the lookup form
- **WHEN** a direct request submits the lookup form for a verified KYC with a different PAN
- **THEN** the request is refused, the KYC's PAN is unchanged and no registry is called

#### Scenario: Date changed through the lookup form
- **WHEN** a direct request submits the lookup form for a verified KYC with a different date of birth
- **THEN** the request is refused, the KYC's date of birth is unchanged and no registry is called

#### Scenario: Lookup form with unchanged values
- **WHEN** the lookup form is submitted for a verified KYC with the PAN and date it already holds
- **THEN** the lookup proceeds as before

#### Scenario: Re-fetch with unchanged values
- **WHEN** a fund user submits a verified KYC's KRA form without changing the PAN or date of birth
- **THEN** the KRA lookup proceeds as before

#### Scenario: Mobile corrected
- **WHEN** a fund user submits a verified individual KYC's CKYC form with only the mobile changed
- **THEN** the OTP is sent to the new mobile

#### Scenario: Locked fields on the form
- **WHEN** a fund user opens the CKYC form of a verified company KYC
- **THEN** PAN and Date of incorporation are read-only and "This KYC is verified, so its PAN and date of incorporation can't be changed. The KYC has to be marked unverified first." is shown
