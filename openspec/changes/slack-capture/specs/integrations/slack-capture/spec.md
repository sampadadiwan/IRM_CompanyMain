# Spec Delta

## Purpose

Slack's ways into capture: a "Save to CapHive" message shortcut with a form, and a `/caphive`
slash command, plus the extra Slack permissions they need and how existing connections get them.

## ADDED Requirements

### Requirement: Save to CapHive message shortcut
The Slack app SHALL offer "Save to CapHive" on messages. Choosing it SHALL open a form with
Investor (search), Date (default today, in the region's time zone) and Note (prefilled with the
message as plain text, editable), and a line "Posted by <poster> in #<channel>". Submitting SHALL
save through capture and replace the form with "Saved to <investor> · Open in CapHive".

#### Scenario: Form opens
- **WHEN** Raj chooses Save to CapHive on Asha's message "Rhea called: wants to increase commitment by 50L in Fund II" in #fund-ops
- **THEN** the form opens prefilled with that text, today's date, and "Posted by Asha Menon in #fund-ops"

#### Scenario: Saved from the form
- **WHEN** Raj picks Rhea Family Trust and submits
- **THEN** the note is saved and the form shows "Saved to Rhea Family Trust · Open in CapHive"

#### Scenario: Already saved
- **WHEN** Raj opens Save to CapHive on a message already saved to Rhea Family Trust on Nov 20, 2026
- **THEN** the form shows "Already saved to Rhea Family Trust on Nov 20, 2026. Saving again updates that note." with Rhea preselected

### Requirement: Slack text becomes plain text
Slack formatting SHALL be converted to plain text: user mentions to "@<display name>", channel
mentions to "#<channel>", links to "<label> (<url>)", and formatting marks removed. Attached files
SHALL NOT be imported; the note SHALL end "(<n> attachments in Slack not saved)" when there are any.
The source line SHALL be "Saved from Slack: #<channel>, posted by <poster>, <date>" with a link to
the message, dates in the outgoing-message format.

#### Scenario: Mentions and links
- **WHEN** the message is "*Call* <@U0RAJ> re <https://docs.example.com/x|the deck>"
- **THEN** the note text is "Call @Raj Iyer re the deck (https://docs.example.com/x)"

#### Scenario: Attachments
- **WHEN** the message has 2 files attached
- **THEN** the note text ends "(2 attachments in Slack not saved)"

### Requirement: /caphive slash command
`/caphive note <investor>: <text>` SHALL save directly when exactly one investor the sender can
see has that name (case-insensitive), replying privately "Saved to <investor> as a note dated
<date>. Open in CapHive". With zero or several matches it SHALL open the form with the text filled
in and the matches offered, or the hint "No investor you can access matches “<name>”." Without a
colon it SHALL reply "Use /caphive note <investor>: <text>". `/caphive help` SHALL reply with usage.
All replies SHALL be visible only to the sender.

#### Scenario: Exact match
- **WHEN** Raj sends `/caphive note Rhea Family Trust: met at the AGM, keen on Fund II`
- **THEN** a note is saved on Rhea Family Trust and Raj privately sees "Saved to Rhea Family Trust as a note dated Nov 20, 2026. Open in CapHive"

#### Scenario: Several matches
- **WHEN** Raj sends `/caphive note Rhea: called back`
- **THEN** the form opens with "called back" and Rhea Family Trust and Rhea Capital LLP to choose from

#### Scenario: No match
- **WHEN** Raj sends `/caphive note Zeta: hello`
- **THEN** the form opens with the hint "No investor you can access matches “Zeta”."

#### Scenario: No colon
- **WHEN** Raj sends `/caphive note Rhea Family Trust met at AGM`
- **THEN** Raj privately sees "Use /caphive note <investor>: <text>"

#### Scenario: Help
- **WHEN** anyone sends `/caphive help`
- **THEN** they privately see how to use the shortcut and the command

### Requirement: Extra Slack permissions and reconnect
Capture SHALL require the Slack permissions for commands and for reading users' emails, in
addition to posting. New Slack connections SHALL request them. A connection made without them
SHALL show "Reconnect Slack to allow saving messages into CapHive." on its Capture tab, and a
capture request through it SHALL get "CapHive needs extra Slack permissions to save messages. Ask a
CapHive company admin to reconnect Slack." Reconnecting SHALL keep the connection's events,
settings and history.

#### Scenario: Old connection
- **WHEN** Raj uses Save to CapHive in a workspace whose connection has only the posting permission
- **THEN** he sees the extra-permissions message and nothing is saved

#### Scenario: Reconnect grants permissions
- **WHEN** Meera reconnects that connection and approves in Slack
- **THEN** the Capture switch becomes available and events and history are unchanged
