# integrations/document-storage Specification

## Purpose

Copies approved investor documents into a firm's own SharePoint / OneDrive, Google Drive or Box, filed by fund and investor, with versions and a catch-up.

## Requirements

### Requirement: Connect
A company admin SHALL be able to connect SharePoint / OneDrive, Google Drive or Box by signing in with OAuth; the
grant SHALL be stored encrypted, and a reconnect SHALL be refused when it signs in to a different account.

#### Scenario: Connect
- **WHEN** Meera connects SharePoint and Microsoft grants her account
- **THEN** a connected connection exists with no folder chosen and the default kinds, and a security event is recorded

### Requirement: Folder
The system SHALL copy nothing until a company admin chooses a folder by browsing the connected account's storage,
and SHALL save a folder only after the vendor confirms it exists.

#### Scenario: No folder yet
- **WHEN** a document is ready before a folder is chosen
- **THEN** its Activity entry fails with "Choose the folder CapHive copies into on the Storage tab first"

### Requirement: Kinds
The system SHALL copy capital call notices, distribution notices, statements and agreements by default, and KYC and
fund documents only when switched on; templates and documents of other owners SHALL never be copied.

#### Scenario: KYC off by default
- **WHEN** a KYC document is uploaded on a new connection
- **THEN** it is not copied and Activity says KYC documents are switched off

### Requirement: Copy
The system SHALL copy a ready document (uploaded, or generated and approved) to `<folder>/<Fund>/<Investor>/<kind>/`
once, and SHALL skip a re-delivery of unchanged content.

#### Scenario: Call notice on approval
- **WHEN** a generated call notice is approved
- **THEN** it is in `<folder>/<Fund>/<Investor>/Capital call notices/`

### Requirement: Versions
A document whose file is replaced in CapHive SHALL become a new version of the same remote file; a copy deleted in
storage SHALL be copied again as a new file on the next change.

#### Scenario: Replaced
- **WHEN** the file of a copied document is replaced
- **THEN** storage holds one file, at version 2, with the new content

### Requirement: Deletions
Deleting a document in CapHive SHALL be recorded in Activity and SHALL NOT delete or change the copy in storage.

#### Scenario: Deleted in CapHive
- **WHEN** a copied document is deleted
- **THEN** the file stays and Activity records the deletion with its date

### Requirement: Names
File and folder names SHALL be made acceptable to the vendor, and a file CapHive didn't create SHALL never be
overwritten: this document's copy takes `<name> (<document id>)` instead.

#### Scenario: Name taken
- **WHEN** someone else's file already has the document's name
- **THEN** their file is untouched and the copy is named with the document id

### Requirement: Large files
Files above the vendor's single-request limit SHALL be uploaded through its resumable upload session.

#### Scenario: Large file
- **WHEN** a document larger than the limit is copied
- **THEN** it is sent in chunks and the stored size matches

### Requirement: Backfill
Copy all now SHALL queue one Activity entry per document of the switched-on kinds not yet copied or queued; an hourly
pass SHALL do the same for documents changed since the last pass and check access and the folder once a day.

#### Scenario: Copy all now twice
- **WHEN** Copy all now is clicked twice
- **THEN** the second queues nothing

### Requirement: Failures
Temporary vendor errors SHALL be retried with back-off; a refused or revoked permission SHALL move the connection
to Needs reconnecting with one email to the firm's company admins.

#### Scenario: Permission revoked
- **WHEN** the vendor refuses CapHive's access
- **THEN** the connection needs reconnecting and admins get one alert

### Requirement: Admins only
Only company admins of the connection's own firm with Integrations on SHALL see or change the Storage tab or start
Copy all now.

#### Scenario: Another firm
- **WHEN** another firm's admin requests the Storage tab or posts to it
- **THEN** the request is refused and nothing changes

### Requirement: Isolation
A storage connection SHALL only ever copy documents of its own firm.

#### Scenario: Forged entry
- **WHEN** an Activity entry names another firm's document
- **THEN** it is skipped and nothing is copied

### Requirement: Simulators
Each vendor SHALL have an in-process simulator with a folder tree in the console, faults and contract checks; a
simulated connection SHALL never contact the vendor.

#### Scenario: Unknown token
- **WHEN** a request with an unknown token reaches a simulator
- **THEN** it answers 401 and no request leaves CapHive
