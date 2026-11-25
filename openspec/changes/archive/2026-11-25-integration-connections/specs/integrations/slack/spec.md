# Spec Delta

## Purpose

The Slack connector: connects a firm to one Slack channel, posts the subscribed business events to
it as short messages linking back to CapHive, and is the first connector built on the shared
integrations foundation.

## ADDED Requirements

### Requirement: Connect Slack to one channel
Connecting Slack SHALL use Slack's sign-in and consent page, where the admin picks one channel.
CapHive SHALL request only permission to post to that channel, and SHALL show the workspace and
channel names on the connection.

#### Scenario: Channel chosen
- **WHEN** Meera allows CapHive in Slack and picks #fund-ops
- **THEN** the connection is named "Slack · #fund-ops" and shows the workspace "Alpha Capital"

### Requirement: Event messages
For each subscribed event, the Slack connector SHALL post one message to the channel, in the
formats below, with dates in the outgoing-message format ("Dec 15, 2026", the same as emails) and amounts in the fund's currency,
ending with an "Open in CapHive" link to the record:
- Capital call approved: "Capital call *<call name>* approved for *<fund name>*: <currency> <call amount> due on <due date>."
- Investor payment received in full: "A payment was received in full on *<call name>* (<fund name>): <paid> of <total> investors paid."
- Distribution approved: "Distribution *<distribution name>* approved for *<fund name>*: <currency> <distribution amount>."

#### Scenario: Call approved message
- **WHEN** "Q3 2026 Drawdown" for Alpha Growth Fund I, INR 25,00,00,000 due 15 Dec 2026, is approved
- **THEN** #fund-ops receives "Capital call *Q3 2026 Drawdown* approved for *Alpha Growth Fund I*: INR 25,00,00,000 due on Dec 15, 2026." with an "Open in CapHive" link

#### Scenario: Paid count message
- **WHEN** the 14th of 20 remittances on the call becomes Paid
- **THEN** #fund-ops receives "… 14 of 20 investors paid."

#### Scenario: Names with formatting characters
- **WHEN** a fund is named "<b>Alpha</b> & *Co*"
- **THEN** the message shows the name as literal text and Slack applies no formatting or links from it

### Requirement: Investor names and amounts are opt-in per connection
Each Slack connection SHALL have a setting "Include investor names and amounts", off by default.
Only a company admin of the entity, not while CapHive support is signed in as them, SHALL be able
to switch it on, and only after confirming "Everyone in <channel> will see investor names and
amounts, including guests and shared-channel members. Messages stay in Slack after you
disconnect. Include them?". When it is on, the "Investor payment received in full" message SHALL
be "*<investor name>* paid <currency> <amount paid> in full on *<call name>* (<fund name>): <paid>
of <total> investors paid." Other event messages SHALL be unchanged. Each change SHALL be recorded
as a security event with the person, and the connection page SHALL show who switched it on and
when. A change SHALL apply from the next message and SHALL NOT re-send past events.

#### Scenario: Default message has no investor details
- **WHEN** Rhea Family Trust's remittance becomes Paid on a connection with the setting off
- **THEN** the message does not contain "Rhea Family Trust" or the amount

#### Scenario: Message with investor details
- **WHEN** Meera has switched the setting on and Rhea Family Trust's INR 1,25,00,000 remittance becomes Paid
- **THEN** #fund-ops receives "*Rhea Family Trust* paid INR 1,25,00,000 in full on *Q3 2026 Drawdown* (Alpha Growth Fund I): 14 of 20 investors paid."

#### Scenario: Switching on is recorded
- **WHEN** Meera confirms switching the setting on
- **THEN** a security event "Slack investor details switched on" names Meera and the connection, and the page shows "Investor names and amounts: On, switched on by Meera Shah on 20/11/2026"

#### Scenario: Support cannot switch it on
- **WHEN** CapHive support signed in as Meera tries to switch the setting on
- **THEN** the request is refused with "Investor details can't be switched on while CapHive support is signed in as you." and the setting stays off

#### Scenario: Call approved message unchanged
- **WHEN** a capital call is approved on a connection with the setting on
- **THEN** the message is the fund-level "Capital call approved" message with no investor names

#### Scenario: Switching off
- **WHEN** Meera switches the setting off
- **THEN** the next payment message has no investor details and a security event records the change

### Requirement: Test message
"Send test message" SHALL post "CapHive is connected to this channel." and record an activity
entry. It SHALL be refused for connections that are not Connected or Sync failing.

#### Scenario: Test sent
- **WHEN** the admin clicks Send test message on a Connected Slack connection
- **THEN** the message is posted and the admin sees "Test message sent"

#### Scenario: Test refused by Slack
- **WHEN** Slack refuses the test message because the app was removed
- **THEN** the admin sees "Slack refused the message: CapHive's access was removed. Reconnect to fix this." and the connection becomes Needs reconnecting

### Requirement: Slack refusals and outages
A Slack answer that the channel or app access is gone SHALL be treated as a refusal of access.
Server errors, timeouts and rate limits SHALL be treated as transient.

#### Scenario: Channel archived
- **WHEN** Slack answers that the channel is archived or the webhook is gone
- **THEN** the delivery is Failed with "Slack refused CapHive's access" and the connection becomes Needs reconnecting

### Requirement: Disconnect revokes at Slack
Disconnecting a Slack connection SHALL ask Slack to revoke CapHive's token before deleting the
stored access.

#### Scenario: Disconnect Slack
- **WHEN** the admin disconnects the Slack connection
- **THEN** CapHive asks Slack to revoke the token, deletes the stored access, and no further messages are posted
