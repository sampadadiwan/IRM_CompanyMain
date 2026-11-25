# Salesforce Connector: QA Checklist

> **For:** a tester who knows CapHive's screens. Run on a deployed build (staging), with a staging
> Salesforce connected app **or** a simulated Salesforce connection (Simulators › Salesforce).
> Rows use the same IDs as [business-rules.md](business-rules.md).

## Contents

- [ID legend](#id-legend) · [Setup](#setup) · [1. Scheduled fetch](#1-scheduled-fetch) · [2. Matches and review](#2-matches-and-review) · [3. Salesforce](#3-salesforce) · [4. Simulated Salesforce](#4-simulated-salesforce) · [5. Showcase](#5-showcase) · [Journeys](#journeys) · [Role sweep](#role-sweep) · [Cross-cutting](#cross-cutting) · [Sign-off](#sign-off)

## ID legend

H happy path · E edge · X error · J journey step · R role sweep · C cross-cutting.

## Setup

- A firm with Integrations on, a company admin (Meera) and an employee (Raj).
- A fund with a few commitments; Sidekiq running.
- To trigger the hourly fetch by hand: the connection's **Sync now**.

## 1. Scheduled fetch

The test-fetcher rows (H1–H2, E1–E8, X1–X4) are developer-run (Cucumber). QA checks the Salesforce equivalents:

| ☐ | ID | Check | Steps | Expected | P/F | Notes |
|---|---|---|---|---|---|---|
| ☐ | E3 | Sync now twice | Click Sync now twice quickly | Activity: one Completed, one Skipped "Already running" | | |
| ☐ | X2 | Access removed | Simulated console › Faults › Access refused, every call; Sync now | Activity "Salesforce refused CapHive's access"; connection Needs reconnecting; one alert | | |

## 2. Matches and review

| ☐ | ID | Check | Steps | Expected | P/F | Notes |
|---|---|---|---|---|---|---|
| ☐ | H3 | Suggest and confirm | Matches › Suggest matches › Confirm selected | "N investors matched" | | |
| ☐ | H4 | Pick an Account | Unmatched row › Pick Account › search › choose | Row Matched | | |
| ☐ | E9 | Ambiguous name | Two Accounts with one investor's name | No suggestion for it | | |
| ☐ | X5 | Already matched | Pick an Account matched to another investor | "That Salesforce Account is already matched to <investor>." | | |
| ☐ | H5 | Item appears | Mark an opportunity Closed Won; Sync now | Review: the item with amount and date | | |
| ☐ | H6 | Accept as new | Accept › new investor name and email › fund › amount › folio › Save | "<Investor> and a <amount> commitment to <fund> were created"; commitment shows onboarding not completed | | |
| ☐ | H7 | Accept onto existing | Accept › choose existing investor | Only a commitment created | | |
| ☐ | X6 | Folio used | Accept with an existing folio | The commitment's own error; nothing created | | |
| ☐ | E12/E13 | Dismiss | Dismiss; Sync now; change amount in Salesforce; Sync now | Stays dismissed, then returns to To review | | |
| ☐ | E14 | Changed after accept | Change an accepted opportunity's amount; Sync now | "Changed in Salesforce since you accepted it"; commitment unchanged | | |

## 3. Salesforce

| ☐ | ID | Check | Steps | Expected | P/F | Notes |
|---|---|---|---|---|---|---|
| ☐ | H8 | Connect | Integrations › Salesforce › Connect › Allow | "Salesforce connected …"; Security Events shows "Integration connected" | | |
| ☐ | H11 | Send all figures | Matches › Send all figures | Activity "N sent"; in Salesforce each Account shows CapHive commitments | | |
| ☐ | E15 | Again | Send all figures again | "0 sent · N skipped" | | |
| ☐ | H9 | Payment | Record an LP's full payment | Their record: paid and unfunded updated (unfunded = committed − called) | | |
| ☐ | H10 | Call approved | Approve a call on the fund | All matched LPs' records updated | | |
| ☐ | E16 | Unmatched | Unmatch one; approve a call | "1 not matched" in Activity | | |
| ☐ | X10 | Object missing | Org without the object (or ask a developer) | "Install the CapHive commitment object in Salesforce first" | | |
| ☐ | X11 | Field rejected | Console › Faults › Field rejected; record a payment | "Salesforce rejected field …"; still Connected | | |
| ☐ | E18 | Limit low | Ask a developer to set the org's usage to 92% | Skipped "Salesforce API limit low (8% left)" | | |
| ☐ | H13 | Alert | Win 3 opportunities; Sync now | One bell + email "3 won opportunities to review in Salesforce" (date in Mon dd, yyyy) | | |

## 4. Simulated Salesforce

| ☐ | ID | Check | Steps | Expected | P/F | Notes |
|---|---|---|---|---|---|---|
| ☐ | H14 | Mark Closed Won | Console › Opportunities › Mark Closed Won; Sync now | In Review; API log shows the query | | |
| ☐ | X12 | No network | (developer) | Confirmed by the security feature | | |

## 5. Showcase

| ☐ | ID | Check | Steps | Expected | P/F | Notes |
|---|---|---|---|---|---|---|
| ☐ | H15 | LP pays → CRM | Scenarios › LP pays → CRM updated › Run all | passed; Salesforce side shows Paid | | |
| ☐ | H16 | Won → draft LP | Scenarios › Opportunity won → draft LP › Run all | passed; links open the new investor and commitment | | |

## Journeys

| ☐ | ID | Step | Expected |
|---|---|---|---|
| ☐ | J1.1 | Connect | Connection page with Matches, Review, Events, Activity tabs |
| ☐ | J1.2 | Matches › Suggest › Confirm | counts match the grid |
| ☐ | J1.3 | Send all figures | Activity entry |
| ☐ | J1.4 | Payment → Salesforce | figure updated |
| ☐ | J1.5 | Won → Review → Accept | investor + commitment created |

## Role sweep

| ☐ | ID | Role | Matches | Review accept | Sync now | Expected |
|---|---|---|---|---|---|---|
| ☐ | R1 | Company admin | ✓ | ✓ | ✓ | allowed |
| ☐ | R2 | Employee (direct link) | ✗ | ✗ | ✗ | Access denied |
| ☐ | R3 | Another firm's admin (direct link) | ✗ | ✗ | ✗ | Access denied |
| ☐ | R4 | Support signed in as admin | view | ✓ | ✓ | Connect refused (as M1) |

## Cross-cutting

| ☐ | ID | Check | Expected |
|---|---|---|---|
| ☐ | C1 | Dates on screens | locale format |
| ☐ | C2 | Alert email date | Mon dd, yyyy |
| ☐ | C3 | Narrow width | tabs and grids usable |
| ☐ | C4 | A name with HTML (`<b>Orion</b>`) | shown as text |
| ☐ | C5 | Regression: connection page, Slack connection | unchanged |
| ☐ | C6 | Investors not emailed by Accept | no investor emails |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
