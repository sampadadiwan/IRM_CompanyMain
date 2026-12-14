# Spec Delta — ai/mcp-feature-gating

## Purpose

Offers each MCP lookup — to the in-app Support Assistant and to external AI clients — only when the part
of CapHive it reads is switched on for the user's firm and open to the user, so no AI client looks in or
points to an area the firm or user does not have.

## ADDED Requirements

### Requirement: Every lookup declares the area it reads
Every MCP lookup SHALL declare the CapHive area it belongs to (Funds, Deals, Investors, Documents, KYC,
Approvals, Portfolio, KPIs, Cap table, Imports, Workflows, Open-ended funds, Fund ledger, Financial
statements, Side letters), or declare that it belongs to no switchable area (notifications, email bounces,
change history, email templates, tasks). A lookup without a declaration SHALL be treated as an error when
the lookup catalogue loads.

#### Scenario: A lookup without an area is refused at load
- **WHEN** the lookup catalogue holds a lookup with no area declaration
- **THEN** loading the catalogue fails with a message naming that lookup

### Requirement: A lookup is offered only when its area is on for the firm and the user
A lookup SHALL be offered only when its area is on for the user's firm AND open to the user, decided by
the same switches that show or hide that area's screens: the user's module access where one exists (it
already requires the firm's switch), the firm's switch alone where no user switch exists, and the firm's
side-letter agent switch for side letters. A lookup that belongs to no area SHALL always be offered.

#### Scenario: Firm without Deals
- **WHEN** a user of a firm whose Deals feature is off asks the Support Assistant a question
- **THEN** no deal lookup is offered to the AI for that question

#### Scenario: User without Deals in a firm with Deals
- **WHEN** a user whose module access has no Deals asks a question, in a firm with Deals on
- **THEN** no deal lookup is offered; a colleague with Deals is offered them

#### Scenario: Firm-only area
- **WHEN** a firm has Open-ended funds off
- **THEN** no open-ended lookup is offered to any of its users, whatever their module access

### Requirement: External AI clients get the same gate
The MCP endpoint SHALL list only the lookups the gate offers the calling user, and SHALL answer a call to
any other lookup exactly as it answers an unknown lookup name.

#### Scenario: Gated lookup over MCP
- **WHEN** an external AI client of a user without Deals lists lookups, then calls a deal lookup by name
- **THEN** the list has no deal lookups, and the call is answered as an unknown lookup

### Requirement: Record-type lookups refuse a type whose area is off
The notifications, change-history and workflow-status lookups SHALL refuse a record type whose area is
off for the firm or closed to the user, with the same answer as a record that does not exist.

#### Scenario: Deal history in a firm without Deals
- **WHEN** a user of a firm with Deals off asks for the change history of a Deal by id
- **THEN** the answer is "not found or no access", the same as for a missing record

### Requirement: The gate is decided per question
The gate SHALL be decided when each question starts; a switch changed while a conversation is open SHALL
apply from the next question, never part-way through an answer.

#### Scenario: Feature switched on mid-conversation
- **WHEN** CapHive switches Open-ended funds on while a user's conversation is open
- **THEN** the user's next question is offered the open-ended lookups; the answer in progress is unchanged

### Requirement: The assistant does not explain a closed area
When a question needs an area the user has no lookups for, the Support Assistant SHALL say it cannot look
up those records here and offer to pass the question to CapHive support, without naming switches or
explaining access.

#### Scenario: Deal question without Deals
- **WHEN** a user without Deals asks why a deal is stuck
- **THEN** the answer says it cannot look up deal records here and offers escalation, and quotes no figures
