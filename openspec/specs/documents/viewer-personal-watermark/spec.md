# documents/viewer-personal-watermark Specification

## Purpose
Marks every page a reader sees in the document viewer, and every copy they download or print from it, with that reader's identity and the date-time, so a leaked copy can be traced to a person.

## Requirements

### Requirement: Watermark names the reader
The system SHALL watermark each page shown in the document viewer with the reader's full name, email address and the current date-time (in the reader's date format) for a logged-in reader, and with the link's email address and date-time for an emailed-link reader, drawn diagonally across the page and small in the page header.

#### Scenario: Logged-in LP opens a document
- **WHEN** Priya Shah (priya@sunrise.in) opens a document on 30/11/2026 at 16:10
- **THEN** each page shows "Priya Shah · priya@sunrise.in · 30/11/2026 16:10" diagonally and in the header

#### Scenario: Emailed-link reader opens a document
- **WHEN** a reader opens a document through a link emailed to legal@abc-law.com
- **THEN** each page shows "legal@abc-law.com · <date-time>"

### Requirement: Downloads from the viewer carry the watermark
The system SHALL stamp the reader's watermark, with the download date-time, onto every page of the PDF produced by any download action of the document viewer, and SHALL leave the stored file unchanged.

#### Scenario: Download from the page header
- **WHEN** a reader allowed to download clicks Download on the document page
- **THEN** the saved PDF shows the reader's watermark on every page when opened in any PDF reader

#### Scenario: Download from the viewer menu
- **WHEN** a reader downloads through the viewer's own menu
- **THEN** the saved PDF carries the same stamped watermark

#### Scenario: Converted Office document
- **WHEN** a reader downloads a Word document shown in the viewer
- **THEN** the saved file is the converted PDF with the watermark stamped on every page

### Requirement: Stamping failure never releases an unstamped copy
The system SHALL refuse a viewer download it cannot stamp and SHALL show the reader "This document could not be prepared for download. Please contact <firm name>."

#### Scenario: Stamping fails
- **WHEN** stamping the watermark onto the download fails
- **THEN** no file is saved and the reader sees the error message

### Requirement: Prints carry the watermark
The system SHALL print the reader's watermark on every printed page when a reader allowed to print prints from the viewer.

#### Scenario: Print from the viewer
- **WHEN** a reader allowed to print prints the document
- **THEN** every printed page shows the reader's watermark

### Requirement: Existing download and print settings are unchanged
The system SHALL keep honouring a document's Download, Print and Original format settings: no Download or Print action when not allowed, and a document with Original format on is downloaded exactly as uploaded without the viewer or a watermark.

#### Scenario: Download not allowed
- **WHEN** a document does not allow download
- **THEN** the viewer and page header offer no Download action

#### Scenario: Original format on
- **WHEN** a document has Original format on
- **THEN** Download gives the file exactly as uploaded, with no watermark
