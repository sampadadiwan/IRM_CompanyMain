# Spec Delta

## Purpose

Lets support and firm admins prepare a firm for integration demos and run scripted, two-sided
scenarios (CapHive and the simulated vendor) that are also the automated tests of the integrations.

## ADDED Requirements

### Requirement: Showcase seed
A firm admin for their own firm, or CapHive staff under the Simulators rule, SHALL be able to prepare
a showcase after confirming. Preparing SHALL create, through CapHive's normal services, a fund
"Showcase Fund I" with 20 sample LPs and commitments, a portfolio company, and a simulated Slack
connection whose simulated Slack users mirror the firm's active CapHive users by email. Preparing
again SHALL create nothing new and say so.

#### Scenario: Prepare
- **WHEN** Meera confirms Prepare showcase for Alpha Capital
- **THEN** Alpha has "Showcase Fund I" with 20 LPs and commitments, a portfolio company, a simulated Slack connection with simulated users for Alpha's active users, and Meera sees "Showcase prepared"

#### Scenario: Prepare again
- **WHEN** Prepare runs for a firm already prepared
- **THEN** nothing is created and the message is "Showcase already prepared (Showcase Fund I)"

#### Scenario: Not allowed
- **WHEN** an employee who is not a company admin, or another firm's admin, asks to prepare Alpha
- **THEN** the request is refused

### Requirement: Scenario catalogue
The Scenarios tab SHALL list every scenario with its milestone, title and readiness. Scenarios of a
milestone not yet built SHALL show "Coming in <milestone>" and SHALL NOT run. Ready checks that fail
SHALL be listed with the action that fixes them.

#### Scenario: Catalogue
- **WHEN** Meera opens Scenarios before preparing
- **THEN** M1 scenarios show "Needs the showcase seed" with Prepare, and M2 and M3 scenarios show "Coming in M2" / "Coming in M3"

### Requirement: Running scenarios
A scenario SHALL run step by step or all at once. Each step SHALL perform its action through
CapHive's normal services or the simulated vendor, then check its expected outcome, and show the
result in the CapHive or vendor column with links. A failed check SHALL stop the run and show what was
expected and what happened. Reset run SHALL let the scenario start again. One run per scenario and
firm SHALL be active at a time.

#### Scenario: Step through
- **WHEN** Meera clicks Step twice on "Call approved → Slack"
- **THEN** step 1 shows the created call with a link, and step 2 shows the approval in CapHive and the message in the simulated #simulated channel

#### Scenario: Run all
- **WHEN** Meera clicks Run all on a ready scenario
- **THEN** every step runs in order and each shows ✓

#### Scenario: A step fails
- **WHEN** a step's expected outcome does not happen
- **THEN** that step shows ✗ with "Expected: … · Got: …" and later steps don't run

#### Scenario: Reset run
- **WHEN** Meera clicks Reset run on a finished or failed run
- **THEN** the scenario can be stepped from the start again

### Requirement: Scenarios touch only showcase data
Scenario steps SHALL create or change only records belonging to the showcase fund, its LPs, the
showcase portfolio company and the simulated connection; real funds, investors and connections of
the firm SHALL be unchanged.

#### Scenario: Real data untouched
- **WHEN** Alpha has a real fund and investors and all M1 scenarios run
- **THEN** the real fund's calls, remittances and investors' notes are unchanged

### Requirement: Scenarios are the tests
Every scenario available in the codebase SHALL run in the automated suite through the same runner
and SHALL pass.

#### Scenario: Suite runs scenarios
- **WHEN** the showcase feature runs
- **THEN** each available scenario runs all its steps through the runner and passes

### Requirement: M1 scenarios
The following M1 scenarios SHALL exist, available as their features are built:
"Call approved → Slack", "LP pays → Slack", "Slack message → note", "Slack command → task",
"Slack command → event", and "Access removed → reconnect".

#### Scenario: Access removed → reconnect
- **WHEN** "Access removed → reconnect" runs
- **THEN** the simulated Slack refuses CapHive's access, the connection shows Needs reconnecting with one alert, a simulated reconnect completes, and a test message is delivered again
