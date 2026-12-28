# Spec Delta

## Purpose

Lets each firm connect Slack through its own Slack app: CapHive gives the app description, the firm saves the app's keys, and CapHive shows whether Slack's requests reach it.

## ADDED Requirements

### Requirement: App description for the firm's own Slack app
Integrations › Slack SHALL offer "Set up your Slack app" to a company admin of a firm with
Integrations on and Slack enabled, until the firm has saved app details. The "Your Slack app" page
SHALL give the firm an app description (Slack app manifest, YAML) through a "Create app in Slack"
link that opens Slack's create-app page with the description prefilled, a "Copy description"
button and a "Download (.yaml)" link, all with the same content. The description SHALL name the
app "CapHive", request the posting, slash command and user email permissions, define the
`/caphive` command and the "Save to CapHive" message shortcut, and point Slack's requests to the
firm's own CapHive address in the current region and its sign-in return to the current region's
CapHive address. The firm's address SHALL be created when the page is first opened and SHALL stay
the same for the firm.

#### Scenario: Create app in Slack
- **WHEN** Meera, a company admin of Alpha Capital, opens Integrations › Slack › Set up your Slack app and clicks Create app in Slack
- **THEN** Slack's create-app page opens with CapHive's app description prefilled

#### Scenario: Description names the firm's address
- **WHEN** Meera copies the description on the IN region
- **THEN** the description's request addresses are Alpha Capital's own address on the IN region's CapHive host, and the sign-in return is the IN region's CapHive host

#### Scenario: Same address on every visit
- **WHEN** Meera opens the page again a week later
- **THEN** the description names the same firm address as before

#### Scenario: Not an admin
- **WHEN** an employee who is not a company admin opens the page by URL
- **THEN** the request is refused

### Requirement: Saving the app's keys
A company admin SHALL be able to save the app's Client ID, Client Secret and Signing Secret,
all three required. Client ID SHALL be digits, a dot and digits; Client Secret and Signing Secret
SHALL each be exactly 32 lowercase letters or digits. A value in the wrong format SHALL be refused
with a message under its field and nothing saved. Saved secrets SHALL be stored encrypted and SHALL
never be displayed again; the page SHALL show the Client ID, masked secrets, who saved them and
when. Saving, replacing or removing SHALL be refused while CapHive support is signed in as the
admin, with "Slack app details can't be changed while CapHive support is signed in as you." Each
save SHALL be recorded as a security event.

#### Scenario: Keys saved
- **WHEN** Meera enters Client ID 4829301746.7712093384 and two 32-character secrets and clicks Save app details
- **THEN** she sees "Slack app details saved. Next: connect a channel." and the page shows "Client ID 4829301746.7712093384 · Client Secret •••• · Signing Secret •••• · saved by Meera Shah on 10 Dec 2026"

#### Scenario: Wrong format
- **WHEN** Meera enters a 20-character Client Secret
- **THEN** she sees "Client Secret should be 32 letters and numbers — copy it from Basic Information › App Credentials in Slack." and nothing is saved

#### Scenario: Secrets never shown
- **WHEN** Meera opens the page after saving
- **THEN** neither secret's value appears on the page or in its source

#### Scenario: Support signed in
- **WHEN** CapHive support signed in as Meera clicks Save app details
- **THEN** the request is refused with "Slack app details can't be changed while CapHive support is signed in as you." and nothing is saved

#### Scenario: Save recorded
- **WHEN** Meera saves the app details
- **THEN** the Security Events screen shows "Slack app details saved" with Meera

### Requirement: Connect needs the firm's app
"Connect a channel" SHALL be offered only once the firm has saved app details; a direct connect
request without them SHALL be refused with "Set up your Slack app first: Integrations › Slack ›
Set up." Sign-in SHALL use the firm's own Client ID and Client Secret. When Slack refuses them the
admin SHALL see "Slack didn't accept your app's Client ID or Client Secret. Check them on Your
Slack app, then click Connect again." and no connection SHALL be created. The first successful
connect SHALL fix the firm's Slack workspace; a later connect that returns a different workspace
SHALL be refused with "This Slack app is set up for the <workspace> workspace. Connect from that
workspace, or remove the app and set up a new one." and no connection SHALL be created.

#### Scenario: No app details
- **WHEN** a company admin of a firm with no app details posts a Slack connect request directly
- **THEN** it is refused with "Set up your Slack app first: Integrations › Slack › Set up."

#### Scenario: Slack refuses the keys
- **WHEN** Meera's saved Client Secret is wrong and she completes Slack's consent
- **THEN** she sees "Slack didn't accept your app's Client ID or Client Secret. Check them on Your Slack app, then click Connect again." and no connection exists

#### Scenario: Second channel same workspace
- **WHEN** Meera connects #ir-team after #fund-ops in the Alpha Capital workspace
- **THEN** a second connection is created through the same app

#### Scenario: Other workspace
- **WHEN** a connect for Alpha Capital returns the workspace "Alpha Sandbox" while the app is fixed to "Alpha Capital"
- **THEN** she sees "This Slack app is set up for the Alpha Capital workspace. Connect from that workspace, or remove the app and set up a new one." and no connection is created

### Requirement: Saving check
Once the firm has a Slack connection, the "Your Slack app" page and each Slack connection's
Capture tab SHALL show the Saving check: "Saving from Slack: not checked yet. Type /caphive help in
Slack to check." until a genuine request from the firm's app arrives; then "Saving from Slack:
working · checked <date time>" with the time of the latest genuine request. When the latest
request to the firm's address failed the signature check after the latest genuine one, it SHALL
show "Slack's last request couldn't be verified (<date time>). The Signing Secret saved here is
probably wrong — replace it."

#### Scenario: Not checked yet
- **WHEN** Meera has connected #fund-ops and nobody has used CapHive in Slack
- **THEN** the page shows "Saving from Slack: not checked yet. Type /caphive help in Slack to check."

#### Scenario: Working
- **WHEN** Raj types `/caphive help` in Alpha Capital's Slack at 14:02 on 10 Dec 2026
- **THEN** the page shows "Saving from Slack: working · checked 10 Dec 2026 14:02"

#### Scenario: Signing Secret wrong
- **WHEN** a request to Alpha Capital's address at 14:05 fails the signature check after the 14:02 genuine request
- **THEN** the page shows "Slack's last request couldn't be verified (10 Dec 2026 14:05). The Signing Secret saved here is probably wrong — replace it."

### Requirement: Saving from Slack shown per channel
Saving from Slack starts switched off on every Slack connection. The "Your Slack app" page SHALL show, for each
connected channel, "saving from Slack is on" or "saving from Slack is off: switch it on", the link opening that
connection's Capture tab. While no channel has it on, the Saving check step SHALL say "Saving from Slack starts
switched off. Switch it on for a channel above (its Capture tab), then check." The page's "What happens next" list
SHALL include "Switch on saving from Slack on the channel's Capture tab." before the `/caphive help` step.

#### Scenario: Saving off shown
- **WHEN** Meera opens Your Slack app with #fund-ops connected and saving from Slack off
- **THEN** she sees "Slack · #fund-ops (Connected) · saving from Slack is off: switch it on", the link opening its Capture tab

#### Scenario: Saving on shown
- **WHEN** saving from Slack is switched on for #fund-ops
- **THEN** the page shows "saving from Slack is on" for it and no longer says it starts switched off

### Requirement: Replacing the app's secrets
A company admin SHALL be able to replace the Client Secret and the Signing Secret, with the same
format checks. Replacing either SHALL reset the Saving check to not checked yet, show "Slack app
secrets replaced. Type /caphive help in Slack to check saving still works." and be recorded as a
security event. Changing the Client ID SHALL be refused while any Slack connection of the firm is
not disconnected, with "Disconnect your Slack channels before switching to a different Slack
app." A different Client ID SHALL need both new secrets: "Enter the new app's Client Secret and
Signing Secret too."

#### Scenario: Replace Signing Secret
- **WHEN** Meera replaces the Signing Secret
- **THEN** the Saving check shows not checked yet and a security event "Slack app secrets replaced" names Meera

#### Scenario: Different Client ID with channels
- **WHEN** Meera enters a different Client ID while #fund-ops is connected
- **THEN** she sees "Disconnect your Slack channels before switching to a different Slack app." and nothing changes

#### Scenario: Different Client ID without channels
- **WHEN** Meera enters a different Client ID after disconnecting every Slack channel
- **THEN** the new app details are saved and the firm's workspace is cleared

### Requirement: Removing the app
"Remove app" SHALL ask "Remove your Slack app from CapHive? This disconnects <n> Slack channels
and deletes the app's details from CapHive. Messages already posted stay in Slack." On confirm it
SHALL disconnect every Slack connection of the firm (each asking Slack to revoke its token), delete
the app's keys and workspace, show "Slack app removed. <n> channels disconnected." and record a
security event. The firm's address SHALL be replaced, so the old description no longer reaches
CapHive.

#### Scenario: Remove with two channels
- **WHEN** Meera removes the app while #fund-ops and #ir-team are connected
- **THEN** both connections are Disconnected with their tokens revoked, the keys are deleted, she sees "Slack app removed. 2 channels disconnected." and a security event "Slack app removed" names her

#### Scenario: Old address after removal
- **WHEN** a request arrives at Alpha Capital's old address after the app was removed
- **THEN** it is refused and nothing is logged against any firm
