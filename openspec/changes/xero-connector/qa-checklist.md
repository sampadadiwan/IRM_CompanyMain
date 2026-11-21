# Xero Connector: QA Checklist

> Run on staging with the simulated Xero (Simulators › Xero) or a staging Xero app. Rows use the IDs of
> [business-rules.md](business-rules.md). Trigger the daily fetch with **Sync now**.

## Contents

[Legend](#legend) · [Connect](#connect) · [Mapping](#mapping) · [Fetch](#fetch-and-kpis) · [Corrections](#corrections) · [Simulated](#simulated-xero) · [Showcase](#showcase) · [Journeys](#journeys) · [Role sweep](#role-sweep) · [Cross-cutting](#cross-cutting) · [Sign-off](#sign-off)

## Legend

H happy · E edge · X error · J journey · R role · C cross-cutting.

## Connect

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H1 | Send link | Portfolio company › Misc › Connect Xero › Send link | "Connect link sent to … (valid until …)"; email arrives, date Mon dd, yyyy | |
| ☐ | H2 | Founder connects | Open the email link in a private window › Connect Xero › Allow | "<Company>'s Xero is connected. You can close this page." | |
| ☐ | H3 | Two organisations | As H2 with a login that sees 2 | Picker; only the chosen one connects | |
| ☐ | E1/E2 | Expired / used | Open an old or used link | "This link has expired. Ask <fund> for a new one." | |
| ☐ | E3 | Names only | Open a link | Only fund and company names; no menus | |
| ☐ | X1 | Duplicate organisation | Connect the same books to a second company | "That Xero organisation is already connected to <company>." | |

## Mapping

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H5 | Suggest | Mapping › Suggest › Confirm | "6 accounts mapped" | |
| ☐ | H6 | Sums | After a fetch | Revenue = Sales + Other revenue | |
| ☐ | E5 | Ignore | Set Travel to Ignore; Sync now | Opex excludes Travel | |
| ☐ | E7 | Standard KPIs | On a company without KPIs | Six KPIs added | |

## Fetch and KPIs

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H7 | Three months | Sync now | One import "Xero · <company> · <months>" under Imports; 3 monthly reports, KPIs unapproved | |
| ☐ | E8 | Current month | Sync now | No current-month report | |
| ☐ | E9 | Unapproved updated | Change an amount; Sync now | Figure updated | |
| ☐ | E10 | Approved | Approve a month; change it; Sync now | Approved stays; new value unapproved beside it | |
| ☐ | X8 | Access removed | Faults › Access refused (every); Sync now | Needs reconnecting; one alert | |

## Corrections

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H9 | Approve correction | KPI report › approve the unapproved value | New value approved; no copy left | |
| ☐ | H10 | Leave correction | Don't approve; Sync now | Approved value kept; no new import | |

## Simulated Xero

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H11 | Edit and sync | Console › Monthly amounts › edit; Sync now | KPI follows | |

## Showcase

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H12 | Portco books → KPIs | Scenarios › Run all | passed | |

## Journeys

| ☐ | ID | Step | Expected |
|---|---|---|---|
| ☐ | J1.1 | Send link | email |
| ☐ | J1.2 | Founder connects | done page |
| ☐ | J1.3 | Map | mapped |
| ☐ | J1.4 | Sync now | reports |
| ☐ | J1.5 | Approve | approved (existing screen) |

## Role sweep

| ☐ | ID | Role | Send link | Map | Approve correction | Expected |
|---|---|---|---|---|---|---|
| ☐ | R1 | Company admin | ✓ | ✓ | ✓ | allowed |
| ☐ | R2 | Employee (direct link) | ✗ | ✗ | ✗ | Access denied |
| ☐ | R3 | Other firm's admin | ✗ | ✗ | ✗ | Access denied |
| ☐ | R4 | Support as admin | ✗ (message) | ✓ | ✓ | as stated |

## Cross-cutting

| ☐ | ID | Check | Expected |
|---|---|---|---|
| ☐ | C1 | Screen dates | locale format |
| ☐ | C2 | Email date | Mon dd, yyyy |
| ☐ | C3 | Narrow width | founder pages usable on a phone |
| ☐ | C4 | Name with HTML | text |
| ☐ | C5 | Regression: KPI report screen, approval | unchanged |
| ☐ | C6 | Agent | a Xero month counts as reported |

## Sign-off

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
