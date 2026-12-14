# documents/viewer-reading-stats Specification

## Purpose
Records which pages of a document each reader opened in the viewer and for how long, shows it to the owning firm's staff on the document's Viewed by tab, and tells outside readers that their reading is visible.

## Requirements

### Requirement: Reading time is recorded per reader per page
The system SHALL record, for every reader of a document in the viewer - fund staff, LPs, other users and emailed-link readers - the total time each page was the current page while the browser tab was in the foreground, keeping one running total per reader per page.

#### Scenario: LP reads a page
- **WHEN** an LP keeps page 6 on screen with the tab in front for 4 minutes 10 seconds across one or more visits
- **THEN** that LP's record for page 6 totals 4 minutes 10 seconds

#### Scenario: Background tab not counted
- **WHEN** a reader switches to another browser tab for an hour with the document open
- **THEN** that hour is not added to any page's time

#### Scenario: Emailed-link reader recorded
- **WHEN** a reader reads through an emailed view-only link
- **THEN** their reading is recorded against that link and shown under the link's email address

### Requirement: Reading updates are bounded and authorised
The system SHALL accept a reading update only for a document the sender is currently allowed to view (or the emailed link they opened), SHALL count at most 60 seconds per page per update, and SHALL ignore page numbers outside the document.

#### Scenario: Oversized update capped
- **WHEN** a reading update claims 600 seconds for one page
- **THEN** at most 60 seconds are added

#### Scenario: Update for an unviewable document refused
- **WHEN** a user sends a reading update for a document they cannot view
- **THEN** the update is refused and nothing is recorded

### Requirement: Fund-side users see reading activity
The system SHALL show, on the document's Viewed by tab (visible only to the owning firm's users, as today), one table with one row per person who opened or read the document - reader, number of opens, pages read as "n of total", total time as minutes:seconds, last read - sorted by latest activity newest first, where each row with reading time expands to time per page and lists pages never opened; a person who opened the document but read nothing in the viewer is listed with dashes for pages, time and last read.

#### Scenario: Fund manager checks a 12-page LPA
- **WHEN** Meera opens the Viewed by tab after Priya read pages 1-9 for a total of 840 seconds
- **THEN** Priya's row shows "9 of 12", "14:00" and her last read time, and expanding it lists per-page times that add up to 840 seconds and pages 10-12 as not opened

#### Scenario: Outside reader cannot see stats
- **WHEN** an LP opens the document page
- **THEN** no Viewed by tab or reading activity is shown

### Requirement: Outside readers are told their reading is visible
The system SHALL show LPs, other outside users and emailed-link readers, above the viewer, the fixed notice "Your reading activity on this document is visible to <firm name>.", and SHALL NOT show it to fund-side users of the owning firm.

#### Scenario: LP sees the notice
- **WHEN** an LP opens a document owned by Golden Capital
- **THEN** the viewer shows "Your reading activity on this document is visible to Golden Capital."

#### Scenario: Fund-side user does not see the notice
- **WHEN** a Golden Capital employee opens the same document
- **THEN** no reading notice is shown

### Requirement: Reading records follow the document
The system SHALL delete a document's reading records when the document is deleted.

#### Scenario: Document deleted
- **WHEN** a document with reading records is deleted
- **THEN** its reading records no longer exist
