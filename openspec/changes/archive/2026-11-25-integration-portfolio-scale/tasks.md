# Tasks

## 1. Copy a mapping
- [x] 1.1 `IntegrationAccountMapping.copy_from!`, `copy_sources`, clearing carry-over; controller `copy`, route, partial on both mapping tabs.
- [x] 1.2 Features `mapping_copy.feature` (H1, E1–E3), `xero_ledger_connect.feature` H3, security X8, X9 — green.

## 2. Connect links in bulk
- [x] 2.1 Portfolio companies page per company-owned connector: Connected / Link opened / Link sent / Link expired / Not sent,
  counts as filters; send links to many (≤ 100) with each founder's email; a new link replaces the earlier one.
- [x] 2.2 `integration_connect_links.opened_at` (migration 20261127110000), set when the founder first opens the link.
- [x] 2.3 Feature `portfolio_links.feature` (H4, H5, E4–E6, X3–X5) green.

## 3. HubSpot and Dynamics read-back
- [ ] 3.1 `read_back?` for HubSpot and Dynamics — built separately as openspec change `crm-two-way-read-back`.

## 4. QA
- [ ] 4.1 Staging QA (people).
