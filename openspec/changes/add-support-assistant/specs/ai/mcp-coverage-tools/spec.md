# Spec Delta — ai/mcp-coverage-tools

## Purpose

New MCP data tools that let AI clients — external ones such as Claude and ChatGPT, and the in-app Support
Assistant — answer "why" questions about investors, KYC, notifications, email bounces, allocation runs,
formulas, ledger entries, approvals, workflows, imports and record history, always as the asking user.

## ADDED Requirements

### Requirement: Each new tool returns only the user's rows
The MCP server SHALL offer these tools, each returning only rows the asking user may see and only named fields:
`list_investors`, `list_investor_kycs`, `list_notifications`, `list_email_bounces`, `list_allocation_runs`,
`list_fund_formulas` (phase 1); `explain_fund_formula`, `explain_account_entry`, `list_approvals`,
`get_workflow_status`, `list_import_uploads` (phase 2); `list_record_history` (phase 3). Every filter, sort and
aggregate a tool advertises SHALL work. A record outside the user's access SHALL be reported exactly like a
missing one ("not found or no access").

#### Scenario: Each tool returns the user's rows only
- **WHEN** a Golden Angels user calls each tool, or uses each advertised filter, sort and aggregate
- **THEN** only Golden Angels' rows are returned, with named fields, and no advertised option is silently ignored

### Requirement: Large tables need a narrowing filter
Tools over large tables SHALL refuse a call without the narrowing input they require, naming it, instead of
reading the table.

#### Scenario: Large tables need a narrowing filter
- **WHEN** `list_email_bounces` is called without a date window, or with one longer than 90 days
- **THEN** the call is refused with the rule

### Requirement: Notifications and history are read through one record
`list_notifications` and `list_record_history` SHALL require a record type from an allowed list of business records
and a record id; the record SHALL be one the user may see; the result SHALL be that record's notifications, or its
latest 50 changes (by anyone, including jobs and LPs) without fields the record keeps out of its history.

#### Scenario: Notifications and history are read through one record
- **WHEN** they are called for the user's own record, without a record, with a disallowed type such as User, or for another firm's record (including one an advisor edited while acting for that firm)
- **THEN** the first returns the record's notifications or latest 50 changes; the others are refused or return "not found or no access"

### Requirement: Explain tools take one record
`explain_fund_formula`, `explain_account_entry` and `get_workflow_status` SHALL take exactly one record the user may
see and return a plain-language explanation or the record's current step.

#### Scenario: Explain tools take one record
- **WHEN** they are called for one of the user's records, with no id or a list of ids, or for another firm's record
- **THEN** the first is explained; the second is refused; the third returns "not found or no access"

### Requirement: No tool returns secret fields
No new tool SHALL return a field holding a key, token, password or secret.

#### Scenario: No tool returns secret fields
- **WHEN** any new tool's full output is inspected
- **THEN** no field name matches a key, token, password or secret

### Requirement: External clients get the tools behind the same gate
External AI clients SHALL get the new tools under the same switches and refusal messages as the existing tools;
they SHALL never be offered the Support Assistant's code tools.

#### Scenario: External clients get the tools behind the same gate
- **WHEN** an external client calls a new tool with any switch off, or lists tools
- **THEN** it gets today's refusal message unchanged, and the tool list has no code tools
