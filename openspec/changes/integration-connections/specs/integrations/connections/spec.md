# Spec Delta

## Purpose

Lets a firm connect CapHive to accounts in other systems by signing in to them, see whether each
connection is working, and pause, reconnect or disconnect it, through one shared mechanism that
every connector uses.

## ADDED Requirements

### Requirement: Integrations are switched on per firm
The system SHALL show and allow connections only for entities with the Integrations feature
switched on. An entity with a market data feature (FX rates, prices or derivatives) but without
Integrations SHALL see the Integrations page with only the built-in data feeds section. Every
other entity SHALL be refused every integrations page and action, including direct requests.

#### Scenario: Firm with the feature off
- **WHEN** a company admin of an entity with neither Integrations nor any market data feature opens the Integrations page by URL
- **THEN** the request is refused and no integrations data is shown

#### Scenario: Market-data-only firm
- **WHEN** a company admin of an entity with Market FX rates on but Integrations off opens the Integrations page
- **THEN** only the Built-in data feeds section is shown, with no systems, connections or Connect buttons, and connection actions are refused

#### Scenario: Background work skips firms with the feature off
- **WHEN** scheduled sync or event delivery runs for a connection whose entity has Integrations switched off
- **THEN** nothing is sent or fetched for that connection

### Requirement: Only company admins manage connections
The system SHALL allow only active company admins of the owning entity to view, connect,
reconnect, pause, resume, test, change events of, or disconnect connections. Users of other
entities SHALL never see or reach another entity's connections.

#### Scenario: Employee without admin role
- **WHEN** an employee who is not a company admin opens the Integrations page or posts to a connection action
- **THEN** the request is refused

#### Scenario: Other firm's admin
- **WHEN** a company admin of another entity requests a connection by its id
- **THEN** the request is refused and nothing about the connection is revealed

### Requirement: Available systems are listed from a fixed catalogue
The system SHALL list available systems only from a catalogue defined by CapHive. A system SHALL
offer Connect only when its connector is available and configured for the current region;
otherwise it SHALL show "Coming soon" without a Connect button.

#### Scenario: Catalogue shown
- **WHEN** a company admin opens the Integrations page
- **THEN** Slack shows a Connect button and systems not yet built show "Coming soon"

#### Scenario: Unknown system requested
- **WHEN** a request names a system that is not in the catalogue
- **THEN** the request is refused and no connection is created

### Requirement: Connecting by signing in to the other system
The system SHALL connect by sending the admin to the other system's sign-in and consent page
with a one-time state value bound to that user, entity and system, valid for 10 minutes. On
return, the system SHALL create the connection only when the state value is valid, unexpired and
belongs to the signed-in user. CapHive SHALL store only the access the other system grants,
encrypted, and never the user's password.

#### Scenario: Successful connect
- **WHEN** the admin allows access on the other system and returns within 10 minutes
- **THEN** a Connected connection is created, recorded with who connected it and when, and the admin sees "<System> connected to <account>", for example "Slack connected to #fund-ops"

#### Scenario: Cancelled on the other system
- **WHEN** the admin cancels on the other system's consent page
- **THEN** no connection is created and the admin sees "Connection cancelled. Nothing was saved."

#### Scenario: Expired or foreign state value
- **WHEN** the return carries a state value older than 10 minutes, already used, or started by a different user
- **THEN** no connection is created and the admin sees "That connection link has expired or isn't yours. Please click Connect again."

#### Scenario: Sign-in code rejected by the other system
- **WHEN** the other system rejects the returned sign-in code
- **THEN** no connection is created and the admin sees "<System> didn't accept the sign-in. Please click Connect again."

#### Scenario: Several connections to one system
- **WHEN** the admin connects Slack a second time choosing another channel
- **THEN** a second, independent connection is created

### Requirement: A connection belongs to the firm, a fund or a portfolio company
Each connection SHALL belong to exactly one owner in its entity: the entity itself, one of its
funds, or one of its portfolio companies. The connector SHALL declare which owner kinds it
accepts, and the system SHALL refuse any other owner kind or an owner from another entity.

#### Scenario: Owner kind not accepted by the connector
- **WHEN** a connection for a connector that accepts only the firm is requested with a fund as owner
- **THEN** no connection is created

#### Scenario: Owner from another firm
- **WHEN** a connection is requested with a fund that belongs to another entity
- **THEN** no connection is created

### Requirement: No connecting while support is signed in as a client
The system SHALL refuse Connect and Reconnect while CapHive support is signed in as the user,
with "Connections can't be made while CapHive support is signed in as you." Viewing, pausing,
resuming and disconnecting SHALL remain allowed.

#### Scenario: Support clicks Connect as a client
- **WHEN** support signed in as a company admin clicks Connect or Reconnect
- **THEN** the request is refused with that message and no sign-in is started

#### Scenario: Support pauses a connection as a client
- **WHEN** support signed in as a company admin pauses a connection
- **THEN** the connection is paused

### Requirement: Connection health
Each connection SHALL have exactly one health state: Connected, Sync failing, Needs
reconnecting, Paused or Disconnected. Work SHALL be sent or fetched only for Connected and Sync
failing connections.

#### Scenario: Access refused by the other system
- **WHEN** the other system rejects CapHive's access (revoked, expired, invalid)
- **THEN** the connection becomes Needs reconnecting and no further work runs for it until reconnected

#### Scenario: Failures for 24 hours
- **WHEN** a connection's work has failed for transient reasons with no success for more than 24 hours
- **THEN** the connection becomes Sync failing and work continues to be attempted

#### Scenario: Recovery from Sync failing
- **WHEN** work for a Sync failing connection succeeds
- **THEN** the connection becomes Connected

### Requirement: One alert per health transition
The system SHALL notify all active company admins of the owning entity, by email and in-app,
exactly once each time a connection enters Needs reconnecting or Sync failing. Returning to
Connected SHALL NOT notify.

#### Scenario: Repeated refusals
- **WHEN** a connection enters Needs reconnecting and three more deliveries are then refused
- **THEN** admins receive exactly one alert

#### Scenario: Alert wording
- **WHEN** Alpha Capital's Slack connection enters Needs reconnecting
- **THEN** the alert reads "Alpha Capital's Slack connection needs to be reconnected" and links to the connection

### Requirement: Reconnect keeps configuration
Reconnect SHALL repeat the sign-in for a Needs reconnecting or Sync failing connection and, on
success, replace the stored access, return the connection to Connected, and keep its
subscriptions, matched records and history.

#### Scenario: Reconnect after access was removed
- **WHEN** the admin reconnects a Needs reconnecting Slack connection
- **THEN** the same connection is Connected again with its events and Activity unchanged

### Requirement: Pause and resume
Pause SHALL stop all sending and fetching for the connection immediately without contacting the other system,
and record who paused it and when. Resume SHALL return it to Connected.

#### Scenario: Event while paused
- **WHEN** a subscribed event happens while the connection is Paused
- **THEN** nothing is sent and an Activity entry records it as Skipped (paused)

### Requirement: Disconnect deletes stored access and keeps history
Disconnect SHALL ask for confirmation, ask the other system to revoke CapHive's access where it
supports this, delete the stored access, and mark the connection Disconnected. Activity history
SHALL be kept. A failure to revoke at the other system SHALL NOT block the disconnect.

#### Scenario: Disconnect
- **WHEN** the admin confirms Disconnect
- **THEN** the stored access is deleted, the connection shows Disconnected, history is still visible, and the admin sees "<System> (<account>) disconnected. Its activity history is kept."

#### Scenario: Revoke fails at the other system
- **WHEN** the other system errors on the revoke request during Disconnect
- **THEN** the connection is still Disconnected and its stored access deleted

### Requirement: Built-in data feeds are listed read-only
The Integrations page SHALL list, in a Built-in data feeds section, one row per market data feed
the entity has switched on in its Market Data settings: FX rates per selected FX provider (with
Market FX rates on); prices per selected price provider among NSE, BSE and AMFI (with Market
prices on); NSE F&O (with NSE F&O selected and derivatives on); NSE corporate actions (with NSE
selected). Each row SHALL show the feed, its schedule, the date and status of its latest run
(Healthy for ok, Partial, No data for empty, Failed, Running, or Not run yet), and loaded and
missing counts. It SHALL link to the Market Data settings page. Rows SHALL offer no connect,
pause or disconnect actions. Feeds whose latest run is Partial, No data or Failed SHALL count
towards "need attention".

#### Scenario: Feeds listed with status
- **WHEN** Alpha has the ECB FX feed (last run Nov 19, ok, 14 loaded) and NSE prices (last run Nov 19, partial, 2 missing)
- **THEN** the section shows "ECB · FX rates · Healthy · 14 loaded" and "NSE · Prices · Partial · 2 missing", and "need attention" includes the NSE row

#### Scenario: Only feeds in use
- **WHEN** Alpha's price providers are NSE and AMFI and derivatives are off
- **THEN** no BSE row and no NSE F&O row are shown

#### Scenario: Not run yet
- **WHEN** a selected feed has no runs
- **THEN** its row shows "Not run yet"

#### Scenario: Other firm's feed runs
- **WHEN** Beta's ECB run failed today
- **THEN** Alpha's page shows only Alpha's runs

### Requirement: Every connector has a simulator
Every connector in the catalogue that can be connected SHALL have a simulator that behaves like it
without contacting the other system. CapHive staff SHALL be able to create a simulated connection
for any entity id in any environment with a command that defaults to a dry run and only acts when
told to execute. A simulated connection SHALL be marked "Simulated" wherever it is shown, SHALL
make no network calls, and SHALL support the same actions and health states as a real one,
including commands that make it fail as refused or as temporarily unavailable. Creating one SHALL
be recorded as a security event.

#### Scenario: Simulated Slack connection for an entity
- **WHEN** staff run the simulate-connect command for Slack and Alpha Capital's entity id with execute on
- **THEN** Alpha has a Connected connection "Slack · #simulated (simulated)" badged Simulated, and a security event records it

#### Scenario: Dry run by default
- **WHEN** the same command runs without execute
- **THEN** it reports what it would create and nothing is created

#### Scenario: Simulated refusal
- **WHEN** staff run the simulate-fail command with "refused" for that connection
- **THEN** the connection becomes Needs reconnecting and admins get the usual single alert

#### Scenario: No network calls
- **WHEN** a simulated connection is connected, reconnected, failed or disconnected
- **THEN** no request leaves CapHive

#### Scenario: Unknown entity or system
- **WHEN** the command names an entity id that doesn't exist or a system that isn't connectable
- **THEN** it stops with an error and creates nothing

#### Scenario: Every connector has one
- **WHEN** the catalogue is checked
- **THEN** every connectable connector names a simulator

### Requirement: Simulators page for firm admins and CapHive staff
The system SHALL provide a Simulators page with one tab per connector that has a simulator. A company
admin of an entity with Integrations switched on SHALL be able to use it for their own entity only,
with no entity choice. CapHive staff acting as themselves SHALL choose the entity by id. For the chosen entity each tab SHALL list only
simulated connections of that connector, and SHALL let staff create one, make one fail as refused or
as temporarily unavailable, recover it, or remove it after confirming. A super user SHALL be able to
choose any entity. A support user SHALL be able to choose only entities they have an enabled support
mapping for. Everyone else SHALL be refused. A request naming a connection that is not a simulated
connection of that entity and connector SHALL be refused and change nothing.

#### Scenario: Staff create a simulated connection from the page
- **WHEN** a super user enters Alpha Capital's entity id and clicks "Create simulated Slack connection" on the Slack tab
- **THEN** the tab lists "Slack · #simulated (simulated)" as Connected and the page says it was created

#### Scenario: Staff make it fail and recover
- **WHEN** the super user clicks Refusal and then Recover on that connection
- **THEN** it shows Needs reconnecting, Alpha's admins get one alert, and after Recover it shows Connected

#### Scenario: Staff remove it
- **WHEN** the super user removes that connection and confirms
- **THEN** it shows Disconnected

#### Scenario: Only simulated connections are listed
- **WHEN** Alpha also has a real Slack connection
- **THEN** the Slack tab does not list it

#### Scenario: Integrations off for the firm
- **WHEN** the chosen entity has Integrations switched off
- **THEN** the page warns "Integrations is off for this firm" and creating a simulated connection still works

#### Scenario: Mapped support user
- **WHEN** a support user with an enabled support mapping for Alpha enters Alpha's entity id
- **THEN** the Slack tab is shown and they can create a simulated connection

#### Scenario: Company admin simulates for own firm
- **WHEN** Alpha Capital's company admin opens the Simulators page from the Integrations page and creates a simulated Slack connection
- **THEN** the page shows no entity choice and Alpha Capital has a simulated connection connected by that admin

#### Scenario: Company admin targets another firm
- **WHEN** Alpha Capital's company admin sends a create request for another entity
- **THEN** the request is refused and nothing is created

#### Scenario: Employee without admin role
- **WHEN** an employee who is not a company admin opens the Simulators page
- **THEN** the request is refused

#### Scenario: Unmapped support user
- **WHEN** a support user without a mapping for Alpha enters Alpha's entity id or posts a create request for it
- **THEN** the page says they can't simulate for Alpha and nothing is created

#### Scenario: Real connection named in a request
- **WHEN** a request asks the page to fail a real (not simulated) Slack connection
- **THEN** it is refused with "That is not a simulated Slack connection of Alpha Capital" and the connection is unchanged

#### Scenario: Unknown connector tab
- **WHEN** a staff user opens the tab for a connector that doesn't exist
- **THEN** it is not found

#### Scenario: Support signed in as a client
- **WHEN** CapHive support signed in as a company admin opens the Simulators page
- **THEN** the page is fixed to that admin's own entity, with no entity choice

### Requirement: Security events for connection changes
The system SHALL record a security event when a connection is connected, reconnected or
disconnected, naming the system and the person.

#### Scenario: Connect recorded
- **WHEN** an admin connects Slack
- **THEN** the Security Events screen shows "Integration connected" with the system and the admin
