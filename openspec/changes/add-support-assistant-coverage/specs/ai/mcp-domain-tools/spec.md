# Spec Delta — ai/mcp-domain-tools

## Purpose

Read-only MCP lookups that let AI clients — the in-app Support Assistant and external ones — answer "why"
questions about deals, open-ended funds, side letters, fund fees, the fund ledger and financial statements,
tasks and notes, and email templates, always as the asking user and within that user's visibility.

## ADDED Requirements

### Requirement: Every new lookup only reads, as the asking user
Every lookup in this capability SHALL only read; it SHALL return only records the asking user may see on
the matching screen, and named fields only. A record outside the user's visibility SHALL read exactly like
a missing one ("not found or no access").

#### Scenario: Another firm's record
- **WHEN** a Golden Angels user asks any new lookup about a Blue Peak deal, order, obligation, journal, task or template by id
- **THEN** the answer is "not found or no access", the same as for an id that does not exist

#### Scenario: Nothing changes
- **WHEN** any new lookup is called with any arguments
- **THEN** no record in CapHive is created, changed or deleted

### Requirement: Deal and pipeline lookups
The lookups SHALL list the user's deals (name, status, dates, amount, currency), a deal's pipeline rows
(investor, step, status, amounts, last interaction, days idle) and a deal's steps (title, status, due date,
order), for deals the user may open.

#### Scenario: Why is a deal stuck
- **WHEN** Meera asks for Nova Robotics Series B's pipeline
- **THEN** she gets each investor's current step, amount and days since the last interaction, for that deal only

### Requirement: Open-ended fund lookups
The lookups SHALL list a fund's NAVs (date, class, NAV per unit, units outstanding, status), subscription
and redemption orders (investor, kind, status, amount, units, dealing day), dealing days (date, cut-off,
status, gate applied), and the fund's open-ended terms (calendars, notice, lock-up, gates, minimums,
early-redemption fee), for funds the user may open. Draft NAVs SHALL be labelled draft. Payment
instructions SHALL never be returned. Investors SHALL never be listed dealing days.

#### Scenario: Part-filled redemption
- **WHEN** Meera asks about Ravi's redemption order on the 31 Dec dealing day
- **THEN** she gets requested and dealt units, the gate on that day and the NAV per unit used

#### Scenario: Terms without bank details
- **WHEN** the open-ended terms of a fund are looked up
- **THEN** the result has no payment instructions

### Requirement: Side letter lookups
The lookups SHALL list side letters (investor, commitment, executed date, extraction status) and their
obligations (type, title, owner team, trigger, next due date, review status, status, fulfilments), within
the user's firm.

#### Scenario: What is due under a side letter
- **WHEN** Meera asks what is due under Ravi's side letter
- **THEN** she gets each obligation with its next due date, owner team and status

### Requirement: Fund fee lookups
The lookups SHALL list fee rates per unit class of a fund (management fee, setup fee, carry), the fees set
on a capital call (name, type, date range), and, for one capital remittance, the fee lines that were added
together into its fee amounts.

#### Scenario: Why is a call fee this amount
- **WHEN** Meera asks why Ravi's fee on Capital Call 3 is ₹1,18,000
- **THEN** she gets the class rate, the call's fee period and the remittance's fee lines that sum to ₹1,18,000

### Requirement: Fund ledger and financial statement lookups
The lookups SHALL list a fund's financial statements (period, status, failed and passed checks, unmapped
count) and ledger journals (date, kind, status, preparer, approver, total, imbalance, lines by account).
Statement lookups SHALL list only funds the user may open.

#### Scenario: Why a statement can't be locked
- **WHEN** Meera asks why the Q3 statement of Golden Angels Fund I can't be locked
- **THEN** she gets the checks that failed on that statement

### Requirement: Task and note lookups
The lookups SHALL list tasks (title, status, due date, category, assignee, what it is about) and notes
(date, author, what it is about, first 300 characters, any reminder date) the user may see. Reminder email
lists SHALL never be returned.

#### Scenario: What is overdue for an investor
- **WHEN** Meera asks what is overdue for Ravi Menon
- **THEN** she gets Ravi's overdue tasks and latest notes, without any reminder email addresses

### Requirement: Email template lookups
The lookups SHALL list email templates (subject, kind, mailer action, enabled, what owns it) and, for one
capital call, distribution, fund or deal and one kind of notice, name the template that applies — the
record's own, else its fund's — with its subject and first 500 characters of text. The attachment-password
setting SHALL never be returned.

#### Scenario: Which template a call notice used
- **WHEN** Meera asks which template Capital Call 3's notice used
- **THEN** she gets the call's own template if it has one, else the fund's, with its subject and first lines

### Requirement: More record types for notifications, history and workflow
The notifications, change-history and workflow-status lookups SHALL also accept Deal, Deal pipeline row,
Valuation, Portfolio investment, Investor access, Remittance payment, Subscription/redemption order,
Dealing day, Side-letter obligation, Task, Fund ledger journal, Financial statement and Email template,
each only when its area is on and the record is one the user may open.

#### Scenario: Who was notified about a pipeline move
- **WHEN** Meera asks who was notified when Ravi moved to "Due diligence" on a deal
- **THEN** she gets the notifications about that pipeline row

### Requirement: Lists stay within the firm
The task, note, dealing-day and financial-statement lists — for screens and lookups alike — SHALL show
only the user's firm's records: tasks assigned to the user in another firm are not listed, a non-admin's
own notes in another firm are not listed, dealing days are not listed to investors, and financial
statements are listed only for funds the user may open.

#### Scenario: Task assigned in another firm
- **WHEN** an advisor who was assigned a task at Blue Peak lists tasks while working in Golden Angels
- **THEN** the Blue Peak task is not listed

#### Scenario: Statement of a fund without access
- **WHEN** an employee with access to Golden Angels Fund I only lists financial statements
- **THEN** only Fund I's statements are listed

#### Scenario: Note written in another firm
- **WHEN** a non-admin who wrote a note at Blue Peak lists notes while working in Golden Angels
- **THEN** the Blue Peak note is not listed

#### Scenario: Dealing days not listed to investors
- **WHEN** an investor of an open-ended fund lists that fund's dealing days
- **THEN** the list is empty, while the fund's team still sees every dealing day
