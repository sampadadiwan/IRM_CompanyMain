# Spec Delta

## MODIFIED Requirements

### Requirement: Connect Slack to one channel
Connecting Slack SHALL use Slack's sign-in and consent page for the firm's own Slack app (see
integrations/slack-app), where the admin picks one channel. CapHive SHALL request only the
permissions the app description lists: posting to that channel, the `/caphive` command and reading
users' emails. The connection SHALL show the workspace and channel names. CapHive SHALL NOT use a
Slack app shared between firms.

#### Scenario: Channel chosen
- **WHEN** Meera allows Alpha Capital's Slack app in Slack and picks #fund-ops
- **THEN** the connection is named "Slack · #fund-ops" and shows the workspace "Alpha Capital"

#### Scenario: No shared app
- **WHEN** a region has no Slack app keys in its settings
- **THEN** Slack is still offered to firms with Slack enabled, through "Set up your Slack app"

### Requirement: Test message
Every successful real (not simulated) connect and reconnect SHALL post the welcome message "CapHive is connected to this
channel. Alerts for <firm name> will appear here." followed, while saving from Slack is off for the connection (as it
is on every new connection), by "To save Slack messages to CapHive, a company admin first switches it on in CapHive:
Settings › Integrations › <connection name> › Capture. Then type /caphive help", and once it is on by "To check
saving to CapHive works, type /caphive help"; and record an activity entry. "Send test message" SHALL post the same
message and record an activity entry. It SHALL be refused for connections that are not Connected
or Sync failing. A welcome message that Slack refuses SHALL be handled as a refused test message;
the connection SHALL still be created.

#### Scenario: Welcome on connect
- **WHEN** Meera connects #fund-ops for Alpha Capital
- **THEN** #fund-ops receives "CapHive is connected to this channel. Alerts for Alpha Capital will appear here." and "To save Slack messages to CapHive, a company admin first switches it on in CapHive: Settings › Integrations › Slack · #fund-ops › Capture. Then type /caphive help", and Activity shows a test message entry

#### Scenario: Test message with saving on
- **WHEN** saving from Slack is on for #fund-ops and the admin clicks Send test message
- **THEN** #fund-ops receives the welcome ending "To check saving to CapHive works, type /caphive help"

#### Scenario: Test sent
- **WHEN** the admin clicks Send test message on a Connected Slack connection
- **THEN** the message is posted and the admin sees "Test message sent"

#### Scenario: Test refused by Slack
- **WHEN** Slack refuses the test message because the app was removed
- **THEN** the admin sees "Slack refused the message: CapHive's access was removed. Reconnect to fix this." and the connection becomes Needs reconnecting
