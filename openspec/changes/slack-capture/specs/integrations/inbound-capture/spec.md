# Spec Delta

## Purpose

Lets a person in another system (Slack first) explicitly save something into CapHive as a record
(an investor note now; tasks and calendar events later), acting as their own CapHive user, under
CapHive's existing permission rules, once per source item, with every attempt logged.

## ADDED Requirements

### Requirement: Only genuine requests are accepted
The system SHALL accept a capture request only when the sending system's signature verifies and
the request timestamp is within 5 minutes. Other requests SHALL be rejected with no record created
and no information returned.

#### Scenario: Bad signature
- **WHEN** a capture request arrives with a signature that does not verify
- **THEN** it is rejected and nothing is created or logged against any connection

#### Scenario: Stale request
- **WHEN** a correctly signed request carries a timestamp older than 5 minutes
- **THEN** it is rejected

### Requirement: The request is tied to exactly one firm's connection
The system SHALL find the connection from the sending system's account id (for Slack, the
workspace). Only connections with capture switched on SHALL be considered. If none exists, the
sender SHALL be told the workspace isn't connected or capture is off. If connections in more than
one entity match, the request SHALL be refused. Several matching connections in one entity SHALL
use the oldest.

#### Scenario: Workspace not connected
- **WHEN** a request comes from a workspace with no CapHive connection
- **THEN** the sender sees "This Slack workspace isn't connected to CapHive."

#### Scenario: Capture switched off
- **WHEN** the workspace's connections all have capture switched off
- **THEN** the sender sees "Saving from Slack isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations."

#### Scenario: Two firms share a workspace
- **WHEN** connections of two entities with capture on match the workspace
- **THEN** the sender sees "This Slack workspace is connected to more than one CapHive firm, so CapHive can't tell where to save. Ask CapHive support." and nothing is saved

#### Scenario: Unhealthy connection
- **WHEN** the matching connection is Paused, Needs reconnecting or Disconnected
- **THEN** the sender sees "CapHive's Slack connection needs attention. Ask a CapHive company admin to check Settings › Integrations."

#### Scenario: Firm's integrations switched off
- **WHEN** the connection's entity has Integrations switched off
- **THEN** the sender sees "CapHive integrations are switched off for your firm."

### Requirement: The sender acts as their own CapHive user
The system SHALL match the sender to an active CapHive user of the connection's entity by the
email the sending system reports, and SHALL refuse senders with no match. A match SHALL be
remembered and re-checked at least every 24 hours.

#### Scenario: No matching user
- **WHEN** a sender whose email is sam@contractor.io has no active user in the entity
- **THEN** the sender sees "Your Slack email (sam@contractor.io) doesn't match an active CapHive user at Alpha Capital." and nothing is saved

#### Scenario: Deactivated user
- **WHEN** the sender's email belongs to a deactivated CapHive user
- **THEN** the sender is refused with the same message

#### Scenario: User of another firm
- **WHEN** the sender's email belongs to a user of a different entity
- **THEN** the sender is refused with the same message

#### Scenario: Remembered match re-checked
- **WHEN** a remembered match is older than 24 hours
- **THEN** the email is looked up again and the match updated or removed

### Requirement: Investor choices come from the sender's own access
Investor search SHALL return only investors of the connection's entity that the matched user can
see in CapHive, matching the typed text case-insensitively, at most 20. A save naming any other
investor SHALL be refused with "You don't have access to that investor in CapHive."

#### Scenario: Search hides inaccessible investors
- **WHEN** Raj searches "Rhea" and can see Rhea Family Trust and Rhea Capital LLP but not Nadia Holdings
- **THEN** exactly those two are offered

#### Scenario: Crafted investor id
- **WHEN** a save names an investor the user can't see, or one from another entity
- **THEN** it is refused with "You don't have access to that investor in CapHive." and nothing is saved

### Requirement: Records are created under CapHive's own rules
The system SHALL create the record as the matched user and SHALL save it only if CapHive's
existing permission rule for that record type allows that user to create it. A note SHALL be
saved on the investor with the user as author, the chosen date, the source system's tag, the text
as plain text, and a source line naming the place, original poster, date and a link back. Text
SHALL be 1 to 10,000 characters.

#### Scenario: Note saved
- **WHEN** Raj saves "Rhea called: wants to increase commitment by 50L in Fund II" onto Rhea Family Trust dated Nov 20, 2026
- **THEN** a note exists on Rhea Family Trust by Raj, dated 20 Nov 2026, tagged `slack`, with that text and the source line

#### Scenario: Text is never active content
- **WHEN** the saved text contains `<script>` or HTML tags
- **THEN** the note shows them as literal text

#### Scenario: Too long
- **WHEN** the text exceeds 10,000 characters
- **THEN** it is refused with "Notes saved from Slack are limited to 10,000 characters."

#### Scenario: Empty
- **WHEN** the text is empty after trimming
- **THEN** it is refused with "Add some text to save as a note."

### Requirement: A source item is saved once
The system SHALL remember which source item became which record. Saving the same item again SHALL
update that record, unless the record was changed in CapHive after it was last saved, in which case
it SHALL be left unchanged and the sender told "That note was edited in CapHive, so it wasn't changed."

#### Scenario: Saved again
- **WHEN** Raj saves the same Slack message a second time with edited text
- **THEN** the same note is updated and no second note exists

#### Scenario: Edited in CapHive since
- **WHEN** the note was edited in CapHive and the message is saved again
- **THEN** the note is unchanged and the sender sees "That note was edited in CapHive, so it wasn't changed."

### Requirement: Record types come from a fixed catalogue
The system SHALL create only record types in CapHive's capture catalogue that are switched on for
the connection. This change provides Note. A request for any other type SHALL be refused with
"That isn't something CapHive can save from Slack yet."

#### Scenario: Unknown record type
- **WHEN** a request asks to save a "task"
- **THEN** it is refused with that message and nothing is created

### Requirement: Admins switch capture on per connection
A company admin of the entity SHALL be able to switch capture on or off per connection, off by
default, and only when the connector reports it has the permissions capture needs. Each change
SHALL be recorded as a security event.

#### Scenario: Switch on
- **WHEN** Meera switches on Allow saving from Slack
- **THEN** capture is on, she sees "People in Alpha Capital's Slack can now save messages to CapHive.", and a security event is recorded

#### Scenario: Missing permissions
- **WHEN** the connection lacks the permissions capture needs
- **THEN** the switch is not offered, a direct request is refused, and the tab says "Reconnect Slack to allow saving messages into CapHive."

#### Scenario: Not an admin
- **WHEN** an employee who is not a company admin tries to switch capture on
- **THEN** the request is refused

### Requirement: Every capture attempt is logged
Each save SHALL add an Activity entry "Note saved · <investor> · by <user>"; each refusal after the
request was verified SHALL add a Skipped entry with the reason.

#### Scenario: Refusal logged
- **WHEN** Sam's request is refused for having no CapHive user
- **THEN** Activity shows "Skipped · no CapHive user for sam@contractor.io"

### Requirement: Capture requests are rate limited
The system SHALL accept at most 60 capture requests per minute per workspace and refuse the rest.

#### Scenario: Burst
- **WHEN** a workspace sends its 61st request within a minute
- **THEN** it is refused as too many requests
