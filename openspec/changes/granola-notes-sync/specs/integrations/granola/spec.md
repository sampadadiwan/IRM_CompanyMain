# Spec Delta

## Purpose

Reads meeting notes from Granola, one way, and files each as an internal note on the investor the meeting was with. Uncertain meetings wait for a person, and meetings with no investor contact are never filed.

## ADDED Requirements

### Requirement: One-way read from Granola
The system SHALL only read from Granola. It SHALL NOT create, change or delete anything in Granola, including notes and webhook registrations.

#### Scenario: Only read requests
- **WHEN** a connection is made, synced, reviewed and disconnected
- **THEN** every request sent to Granola is a read

### Requirement: Connect Granola with an API key
The system SHALL let a company admin connect one live workspace connection per firm, and a fund team member one live personal connection, by entering an API key. The key SHALL be checked with Granola before saving, stored encrypted, and never shown in full afterwards. Connecting SHALL need Integrations and Granola switched on for the firm, and SHALL be refused while CapHive support is signed in as the user.

#### Scenario: Workspace key accepted
- **WHEN** a company admin enters a workspace key that Granola accepts
- **THEN** a Connected Granola connection belonging to the firm exists and a first sync is queued
- **AND** the key is shown only as its last 4 characters

#### Scenario: Personal key accepted
- **WHEN** a fund team member enters their own key on My profile
- **THEN** a Connected connection belonging to that person exists

#### Scenario: Listed in Integrations
- **WHEN** a Granola connection exists
- **THEN** Settings › Integrations lists it and its page shows its health, details and Activity

#### Scenario: Reconnect keeps the connection
- **WHEN** a new key is entered for a connection that needs reconnecting
- **THEN** the same connection is Connected again with its history

#### Scenario: Simulated connection
- **WHEN** Granola is off for the firm and a company admin tries a simulated connection
- **THEN** it is connected, marked Simulated, and nothing is sent to Granola

#### Scenario: Key rejected
- **WHEN** Granola rejects the key
- **THEN** nothing is saved and the user sees "Granola rejected this API key. Check it and try again."

#### Scenario: Already connected
- **WHEN** the firm or person already has a live Granola connection
- **THEN** a second one is refused

#### Scenario: Not allowed to connect
- **WHEN** someone who isn't a company admin asks for a workspace connection, or support is signed in as the user, or Granola is off for the firm
- **THEN** the request is refused and nothing is saved

#### Scenario: Disconnect keeps notes
- **WHEN** a Granola connection is disconnected
- **THEN** its key is erased and every imported note remains

### Requirement: Regular reading of meetings
The system SHALL read meetings created or changed since the last complete sync about every 15 minutes and on Sync now. The first sync SHALL cover meetings created in the 90 days before connecting, and older meetings SHALL never be read. Each meeting SHALL be held once per firm, whichever connection reads it.

#### Scenario: New meeting read
- **WHEN** Granola has a new meeting and a sync runs
- **THEN** the meeting is matched and Activity shows the counts

#### Scenario: Nothing new
- **WHEN** a sync finds nothing changed
- **THEN** no note changes and no meeting is fetched again

#### Scenario: Same meeting from two connections
- **WHEN** the workspace connection and the meeting owner's personal connection both return a meeting
- **THEN** one note per investor exists, and the owner's personal connection keeps it up to date

#### Scenario: Older meeting edited
- **WHEN** a meeting created before the 90-day window is edited in Granola
- **THEN** it is not read

#### Scenario: Large first sync
- **WHEN** the first sync finds more meetings than one sync may fetch
- **THEN** the next syncs continue until all are read, with none missed or repeated

#### Scenario: One meeting fails
- **WHEN** one meeting can't be saved
- **THEN** the others are saved, Activity shows Failed with the count, and it is tried again on the next sync

#### Scenario: Connected again
- **WHEN** Granola is disconnected and later connected again
- **THEN** meetings already filed are recognised and not filed twice

#### Scenario: Another connection ends
- **WHEN** one of the firm's Granola connections is disconnected and another can read its meetings
- **THEN** the other connection takes them over at its next sync, even when they have not changed

#### Scenario: Unreadable answer
- **WHEN** Granola's answer can't be read
- **THEN** the sync is tried again and no meeting is passed over

### Requirement: Match attendees to investors
The system SHALL compare attendee emails, ignoring case, with approved investor contacts and investors' primary emails in the same firm. Firm staff SHALL NOT count, and stakeholders merged into another SHALL NOT match.

#### Scenario: One investor
- **WHEN** every known attendee belongs to one investor
- **THEN** the meeting is filed on that investor without review

#### Scenario: Several investors
- **WHEN** attendees belong to two or more investors
- **THEN** the meeting waits for review with those investors suggested and no note is created

#### Scenario: Domain only
- **WHEN** no attendee is known but one shares an investor's primary email domain
- **THEN** the meeting waits for review with that investor suggested

#### Scenario: Public email domain
- **WHEN** the only overlap is a public domain such as gmail.com
- **THEN** the meeting is ignored

#### Scenario: Nobody known
- **WHEN** no attendee matches, or only firm staff attended
- **THEN** the meeting is ignored and its summary is not kept

#### Scenario: Merged stakeholder
- **WHEN** an attendee's email is the primary email of a stakeholder merged into another
- **THEN** that stakeholder is not matched

#### Scenario: Author without access
- **WHEN** one investor matches but the note's author can't open that investor
- **THEN** the meeting waits for review

### Requirement: Filed note
A filed meeting SHALL create one internal note per investor with the title, summary, meeting date, matched contact, tag `granola` and a link to Granola. Private notes SHALL be added when Granola returns them. The author SHALL be the meeting's owner when they are an active user of the firm, otherwise the person who connected. The investor's last interaction date SHALL become the meeting date and SHALL NOT move backwards.

#### Scenario: Note content
- **WHEN** "Q3 check-in" of 28 Sep 2026 with Jane Doe of Acme Pension is filed
- **THEN** Acme Pension has a note with those details, tagged `granola`, linking to Granola

#### Scenario: Private notes
- **WHEN** the meeting owner's own key returns private notes
- **THEN** the note has them under "Private notes"

#### Scenario: Owner without a login
- **WHEN** the meeting's owner is not a user of the firm
- **THEN** the author is the person who connected and the note names the owner

#### Scenario: Old meeting
- **WHEN** a meeting older than the investor's last interaction is filed
- **THEN** the last interaction date does not change

#### Scenario: Unsafe content
- **WHEN** a summary contains HTML or a script link
- **THEN** it is shown as plain text and never runs

### Requirement: Review meetings
The system SHALL list meetings to review, ignored, filed and discarded. Company admins SHALL see every connection's meetings in the firm. Others SHALL see only those of their own connection. A user SHALL be able to file to one or more investors they can open, discard, or re-match.

#### Scenario: Meetings on the connection page
- **WHEN** a user opens a Granola connection they may see
- **THEN** its Meetings tab lists that connection's meetings with the same actions

#### Scenario: File to one investor
- **WHEN** a user chooses an investor and clicks File
- **THEN** the note is created and the meeting records who filed it

#### Scenario: File to several investors
- **WHEN** a user chooses two investors
- **THEN** each gets its own note

#### Scenario: Discard
- **WHEN** a user discards a meeting
- **THEN** later syncs never bring it back

#### Scenario: Re-match
- **WHEN** a contact is added and Re-match is clicked on an ignored meeting they attended
- **THEN** the meeting is filed on that investor

#### Scenario: Waiting meetings stay waiting
- **WHEN** a meeting to review changes in Granola and now matches one investor
- **THEN** its suggestions are updated and it still waits

#### Scenario: Who sees which meetings
- **WHEN** a non-admin opens the page
- **THEN** only their own connection's meetings are listed

#### Scenario: Another firm's investor or meeting
- **WHEN** a request names an investor or meeting of another firm
- **THEN** it is refused and nothing is created

#### Scenario: Connection gone
- **WHEN** a meeting's connection is not working
- **THEN** File and Re-match are refused and the user is told to reconnect

### Requirement: CapHive edits win
When a filed meeting changes in Granola, the system SHALL update its notes, except notes edited in CapHive. Deleted notes SHALL NOT be created again. Every imported note SHALL say that this is how it works.

#### Scenario: Unedited note
- **WHEN** the summary changes and the note was not edited
- **THEN** the note is updated

#### Scenario: Edited note
- **WHEN** the summary changes and the note was edited in CapHive
- **THEN** the note is unchanged and Activity counts it as skipped

#### Scenario: Note that can't be updated
- **WHEN** the summary changes and the note's contact is no longer a contact of the investor
- **THEN** the note is unchanged, Activity counts it as skipped, and later syncs carry on

#### Scenario: Deleted note
- **WHEN** the note was deleted and the summary changes
- **THEN** no note is created

### Requirement: Granola connection health
When Granola refuses the key, the connection SHALL become Needs reconnecting with a plain reason. Reconnecting SHALL continue from the last complete sync. Temporary failures SHALL be retried, and SHALL be alerted once after 24 hours.

#### Scenario: Key revoked
- **WHEN** Granola refuses the key during a sync
- **THEN** the connection shows Needs reconnecting, syncing stops and one alert is sent

#### Scenario: Subscription lapsed
- **WHEN** Granola says the subscription is not active
- **THEN** the connection shows that reason

#### Scenario: Reconnect
- **WHEN** a valid new key is entered
- **THEN** meetings since the last complete sync are read

#### Scenario: Long outage
- **WHEN** no sync has worked for 24 hours
- **THEN** one Sync failing alert is sent
