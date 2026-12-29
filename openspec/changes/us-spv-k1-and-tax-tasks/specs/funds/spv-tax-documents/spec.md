# Spec Delta

## Purpose

Delivers accountant-prepared K-1s and related tax documents to the investors of a US SPV, and records consent, delivery and opens. The system does not prepare tax documents.

## ADDED Requirements

### Requirement: Bulk upload and matching
The system SHALL let a user who can edit a US SPV upload a ZIP of PDFs for one tax year and SHALL match each file to an investor by folio number, from the file name or an optional index sheet. A file that matches no investor or more than one MUST stay unmatched until a person chooses.

#### Scenario: Files matched by folio
- **WHEN** a ZIP is uploaded whose file names contain folio numbers of the SPV
- **THEN** each file is listed with its investor and how it was matched

#### Scenario: Unclear file
- **WHEN** a file name contains no folio, or folios of different investors
- **THEN** the file is listed as needing an investor and cannot be released

#### Scenario: Unusable file
- **WHEN** a file is not a PDF or points outside the upload
- **THEN** it is refused with a reason and the other files continue

### Requirement: Nothing is visible before release
The system MUST NOT show, notify about or serve a tax document to an investor before a user who can edit the SPV releases it. Release SHALL cover matched files only, and an investor SHALL have at most one current document per tax year, kind and state.

#### Scenario: Hidden until released
- **WHEN** an investor opens their tax documents, or a direct link, before release
- **THEN** the document is not shown and the link is refused

#### Scenario: Released
- **WHEN** matched files are released
- **THEN** each investor can open their own and their approved contacts are notified once

#### Scenario: Duplicate
- **WHEN** a second document is released for the same investor, year, kind and state without being a correction
- **THEN** it is refused and the user is told to upload a correction

### Requirement: Investors see only their own
The system SHALL show a released tax document only to staff who can see the SPV and to people allowed to see that investor's commitment.

#### Scenario: Another investor
- **WHEN** an investor requests another investor's tax document by any link
- **THEN** access is refused

### Requirement: Consent to electronic delivery
The system SHALL record an investor's consent, and its withdrawal, with the person, time and wording shown. A released document SHALL count as delivered only when consent was in force and a contact was notified, or when a paper copy is recorded as posted.

#### Scenario: With consent
- **WHEN** a document is released to an investor who has consented
- **THEN** it counts as delivered on the day of the notice

#### Scenario: Without consent
- **WHEN** a document is released to an investor who has not consented
- **THEN** it shows "Paper copy needed" until a posting date is recorded

#### Scenario: Consent changes
- **WHEN** consent is given after release
- **THEN** the notice is sent and the document counts as delivered from then
- **AND** a later withdrawal does not undo a completed delivery

### Requirement: Who has opened
The system SHALL show, per document, which people on the investor's side opened it and when first and last. Opens by the firm's staff MUST NOT count.

#### Scenario: Investor opens
- **WHEN** an investor contact opens a released document
- **THEN** the list shows it as opened with the name and dates

#### Scenario: Staff preview
- **WHEN** fund staff open the document
- **THEN** it still shows as not opened

### Requirement: Correction and withdrawal
The system SHALL let an editor release a corrected document that replaces the earlier one, and withdraw a released document with a reason. Earlier versions, opens and reasons MUST be kept.

#### Scenario: Corrected document
- **WHEN** a correction is released
- **THEN** it becomes current, the earlier one is marked replaced, and the investor is notified

#### Scenario: Withdrawn
- **WHEN** a released document is withdrawn
- **THEN** the investor can no longer open it and staff see who had opened it
