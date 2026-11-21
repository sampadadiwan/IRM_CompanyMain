# Xero Connector: Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

## Contents

- [How to read this](#how-to-read-this) · [Shared setup](#shared-setup) · [1. Connect](#1-connect) · [2. Mapping](#2-mapping) · [3. Fetch and KPIs](#3-fetch-and-kpis) · [4. Review](#4-review) · [5. Agent](#5-agent) · [6. Simulated Xero](#6-simulated-xero) · [7. Showcase](#7-showcase) · [Coverage](#coverage)

## How to read this

```mermaid
flowchart LR
    P1["Phase 1<br/>§6 Simulated Xero<br/>§1 Connect"] --> P2["Phase 2<br/>§2 Mapping<br/>§3 Fetch and KPIs"]
    P2 --> P3["Phase 3<br/>§4 Review §5 Agent<br/>§7 Showcase"]
```

- **H** happy · **E** edge · **X** error. Spec short names: **XE** integrations/xero, **FM** field-mapping,
  **CM** crm-matching (review), **SH** showcase.
- Scenarios run the real connector against the simulated Xero; only Xero's real OAuth hosts are stubbed (H4).

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on |
| Entity | Beta Partners | Integrations on |
| User | Meera Shah | Alpha, company admin |
| User | Raj Iyer | Alpha, employee (portfolio team) |
| Portfolio company | Rhea Tech | Alpha; KPIs Revenue, COGS, Operating expenses, Cash |
| Portfolio company | Orbit Labs | Alpha; no KPIs |
| Portfolio company | Nova (Beta) | Beta |
| Simulated Xero | organisations | Rhea Tech Pvt Ltd; Rhea Holdings (a second one Kiran can see) |
| Accounts | Rhea Tech Pvt Ltd | 200 Sales (REVENUE), 260 Other revenue (OTHERINCOME), 310 Cost of goods sold (DIRECTCOSTS), 477 Wages (EXPENSE), 493 Travel (EXPENSE), 090 Business bank (BANK) |
| Amounts | Oct 2026 | Sales 11,90,000; Other revenue 50,000; COGS 4,10,000; Wages 3,20,000; Travel 45,000; Bank 58,00,000 |
| Clock | Nov 20, 2026 | |

## 1. Connect

Feature: `features/integrations/xero_connect.feature` unless stated.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Link sent | Meera on Rhea Tech | Send connect link to kiran@rheatech.in | One email with the link; "Connect link sent to kiran@rheatech.in (valid until Nov 27, 2026)"; link row by Meera | XE: Link sent | xero_connect |
| H2 | Founder connects (one organisation) | Kiran sees one organisation | Opens the link, allows | Connection for Rhea Tech, connected via link; link used; "Rhea Tech's Xero is connected. You can close this page."; security event integration.connected | XE: Founder connects | xero_connect |
| H3 | Choose among two | Kiran sees 2 organisations | Opens the link, allows, picks Rhea Tech Pvt Ltd | Only that organisation connected | XE: Several organisations | xero_connect |
| H4 | Admin connects directly (real hosts stubbed) | Region credentials | Meera: Connect myself; Xero grants | Connected for Rhea Tech, connected by Meera | XE: Founder connects (admin half) | xero_connect |
| E1 | Expired link | Link 8 days old | Kiran opens it | "This link has expired. Ask Alpha Capital for a new one."; nothing connected | XE: Expired or used link | xero_connect |
| E2 | Used link | H2 done | Opens it again | Same message | XE: Expired or used link | xero_connect |
| E3 | Link page shows names only | Rhea Tech has KPIs and documents | Kiran opens the link | Page shows only "Alpha Capital" and "Rhea Tech"; a name with `<b>` shows as text | XE: Founder connects | features/security/integrations_xero.feature |
| E4 | Cancelled at Xero | — | Kiran cancels on Xero's page | "Connection cancelled. Nothing was saved."; link still valid | XE: Founder connects | xero_connect |
| X1 | Organisation already connected | Orbit Labs connected to Rhea Tech Pvt Ltd | Link for Rhea Tech, Kiran picks it | "That Xero organisation is already connected to Orbit Labs." | XE: Organisation already connected | xero_connect |
| X2 | Employee can't send links | Raj | POST send link directly | Refused; no email | XE: Link sent | features/security/integrations_xero.feature |
| X3 | Tampered token | — | Open /integrations/connect/<random> | Expired message; nothing else | XE: Expired or used link | features/security/integrations_xero.feature |
| X4 | Support can't send links | Support signed in as Meera | Send link (UI and POST) | Refused "Connect links can't be sent while CapHive support is signed in as you." | XE: Link sent | features/security/integrations_xero.feature |
| X5 | Another firm's company | Meera | POST send link for Nova (Beta) | Refused; no link | XE: Link sent | features/security/integrations_xero.feature |

## 2. Mapping

Feature: `features/integrations/xero_mapping.feature`.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H5 | Suggest and confirm | Rhea connected, one fetch done (accounts seen) | Mapping › Suggest › Confirm | 200, 260 → Revenue; 310 → COGS; 477, 493 → Operating expenses; 090 → Cash; "6 accounts mapped" | FM: Suggestions | xero_mapping |
| H6 | Sum of accounts | H5 | Fetch | Oct Revenue 12,40,000 (11,90,000 + 50,000); Opex 3,65,000 | FM: Several accounts to one KPI | xero_mapping |
| E5 | Ignore | — | 493 Travel → Ignore; fetch | Opex 3,20,000; Travel not listed as Not mapped | FM: Ignore | xero_mapping |
| E6 | New account | Mapped; accountant adds 270 Interest income | Fetch | 270 listed Not mapped with its amount; Revenue unchanged | FM: New account appears | xero_mapping |
| E7 | Add standard KPIs | Orbit Labs connected, no KPIs | Add standard KPIs | Revenue, COGS, Gross profit, Operating expenses, Net profit, Cash exist for Orbit Labs | FM: Add standard KPIs | xero_mapping |
| X6 | Another company's KPI | Meera | POST mapping 200 → Orbit Labs' Revenue | Refused; unchanged | FM: Only admins map | features/security/integrations_xero.feature |
| X7 | Employee maps | Raj | POST confirm directly | Refused | FM: Employee posts a mapping | features/security/integrations_xero.feature |

## 3. Fetch and KPIs

Feature: `features/integrations/xero_fetch.feature`.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Three closed months | Mapped | Daily fetch Nov 20 | Aug, Sep, Oct monthly Actual reports; 4 KPIs each, unapproved, from Xero; Activity "read 3 · written 12" | XE: Months fetched | xero_fetch |
| H8 | Cash from the balance sheet | Mapped | Fetch | Oct Cash 58,00,000 | XE: Months fetched | xero_fetch |
| E8 | Current month not read | — | Fetch Nov 20 | No Nov report | XE: Current month not read | xero_fetch |
| E9 | Unapproved updated | Oct unapproved | Oct Sales → 12,40,000; fetch | Oct Revenue 12,90,000, still unapproved | XE: Unapproved updated | xero_fetch |
| E10 | Approved changed | Oct approved | Oct Sales → 12,40,000; fetch | Oct Revenue stays 12,40,000 approved; Review item 12,40,000 → 12,90,000 | XE: Approved changed in Xero | xero_fetch |
| E11 | Uploaded figure | Oct Revenue uploaded 12,00,000 | Fetch | Upload untouched; Review item 12,00,000 → 12,40,000 | XE: Approved changed in Xero | xero_fetch |
| E12 | Unchanged skipped | H7 done | Fetch again | written 0, skipped 12 | XE: Months fetched | xero_fetch |
| E13 | Unmapped not imported | Only Revenue mapped | Fetch | Only Revenue KPIs | FM: New account appears | xero_fetch |
| E14 | Renewal stores the rotated token | Access expired | Fetch | One token call; new access and new renewal stored; Completed | XE: Renewal | xero_fetch |
| E15 | Two renewals at once | Access expired | Two renewals after the same failed call | One token call | XE: Renewal | xero_fetch |
| E16 | Daily limit low | 4,600 of 5,000 used | Due fetch | Skipped "Xero API limit low (8% left)" | XE: Months fetched | xero_fetch |
| E17 | Paused not fetched | Paused | Sweep | No pass | XE: Months fetched | xero_fetch |
| X8 | Access removed | Kiran removed CapHive (403) | Fetch | Failed "Xero refused CapHive's access"; Needs reconnecting; one alert | XE: Access removed | xero_fetch |
| X9 | Renewal refused | Renewal token revoked | Fetch | Failed "Xero refused CapHive's access"; Needs reconnecting | XE: Renewal | xero_fetch |
| X10 | Rate limited | 429 once | Fetch | Completed, attempts 2 | XE: Months fetched | xero_fetch |

## 4. Review

Feature: `features/integrations/xero_review.feature` unless stated.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H9 | Apply | E10 item | Apply | Oct Revenue 12,90,000, unapproved, from Xero; item Accepted by Meera | CM: Apply | xero_review |
| H10 | Dismiss | E10 item | Dismiss | Oct Revenue 12,40,000 approved; item Dismissed | CM: Dismiss | xero_review |
| E18 | Dismissed returns on a new change | H10 | Sales → 13,00,000; fetch | Item back to To review with 13,50,000 | CM: Dismiss | xero_review |
| X11 | Another firm's item | Beta admin | POST Apply for Alpha's item | Refused; unchanged | CM: Apply | features/security/integrations_xero.feature |

## 5. Agent

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E19 | Xero month counts as reported | Oct fetched (unapproved) | Portfolio company agent checks Oct (monthly) | "KPIs submitted"; no chase | XE: Months fetched | xero_fetch |

## 6. Simulated Xero

Feature: `features/integrations/simulated_xero.feature` unless stated.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H11 | Edit an amount, Sync now | Simulated, mapped, fetched | Console › Monthly amounts › Oct Sales 12,40,000; Sync now | Oct Revenue 12,90,000 (unapproved) | XE: Edit an amount and fetch | simulated_xero |
| E20 | Report shape | — | Client reads P&L for Oct with 2 prior periods | 3 month columns; rows carry account ids; summary rows ignored | XE: Simulated Xero | simulated_xero |
| X12 | Never the network | Simulated | Connect, fetch | No request left CapHive | XE: Simulated Xero | features/security/integrations_xero.feature |

## 7. Showcase

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H12 | Portco books → KPIs | Showcase prepared (adds Showcase Portco + simulated Xero) | Run all `portco_books_to_kpis` | passed: mapped, 3 months unapproved, approved, correction → review, applied | SH: Portco books → KPIs | showcase |

## Coverage

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Connect | 4 | 4 | 5 | xero_connect, security (E3, X2–X5) |
| 2 Mapping | 2 | 3 | 2 | xero_mapping, security (X6, X7) |
| 3 Fetch | 2 | 10 | 3 | xero_fetch |
| 4 Review | 2 | 1 | 1 | xero_review, security (X11) |
| 5 Agent | 0 | 1 | 0 | xero_fetch |
| 6 Simulated | 1 | 1 | 1 | simulated_xero, security (X12) |
| 7 Showcase | 1 | 0 | 0 | showcase |
| **Total** | **12** | **20** | **12** | **44 scenarios** |
