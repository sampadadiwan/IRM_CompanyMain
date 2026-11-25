# Integrations at Portfolio Scale: Business Rules

## § 1 Copy a mapping

- Features: `features/integrations/mapping_copy.feature` (H1, E1–E3), `features/integrations/xero_ledger_connect.feature` (H3),
  security `features/security/integrations_xero.feature` (X8, X9).
- Setup: Alpha Capital, Meera (company admin); Rhea Tech (KPIs Revenue, COGS, Operating expenses, Cash) mapped by suggestion
  with 493 Travel ignored; Orbit Labs (KPIs Revenue, COGS, Operating expenses) on a second simulated Xero organisation.

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Copy from a sibling | Orbit's accounts all Not mapped | Copy mapping from Rhea's Xero | 5 copied (200, 260 → Revenue; 310 → COGS; 477 → Operating expenses; 493 Ignored), all targets Orbit's own KPIs; 090 Not copied (no Cash KPI) and named |
| H2 (ledger H3) | Copy a fund's mapping | Alpha AIF I: 404 → Professional fees, 270 → Interest income (From Xero), clearing Xero clearing / 899; Alpha AIF II has Professional fees and Xero clearing only | Copy on Alpha AIF II | 404 mapped From Xero to II's Professional fees; 270 Not copied and named; clearing accounts carried over |
| E1 | Choices here are kept | Orbit's 200 set to Ignore | Copy | 4 copied; 200 still Ignored |
| E2 | Copy twice | Copied once | Copy again | 0 copied; 090 still listed |
| E3 | Which are offered | — | Open Orbit's Mapping tab | Only Rhea's Xero (same system, same firm, has a mapping) |
| X1 (X8) | Another firm's | Beta Partners' Nova has a mapped Xero | POST copy with Nova's connection | "Choose a connection to copy from"; nothing changed |
| X2 (X9) | Employee | — | An employee POSTs copy | Refused; nothing changed |

## § 2 Connect links in bulk

- Feature: `features/integrations/portfolio_links.feature`.
- Setup: Alpha Capital, Meera; portfolio companies Rhea Tech (simulated Xero connected), Orbit Labs (link sent to cfo@orbit.example, opened), Nova Foods.

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H4 | Statuses | — | Open Xero · portfolio companies | Nova Not sent; Orbit Link opened; Rhea Connected; Connected count 1 |
| H5 | Send to many | — | Select Orbit and Nova (founder@nova.example), Send | "2 links sent."; one email each; both Link sent; Orbit's earlier link no longer works |
| E4 | Opened | Nova's link sent | Founder opens it | Nova Link opened |
| E5 | Expired, filter | Orbit's link expired | Filter Link expired | Only Orbit |
| E6 | Invalid email | — | Nova with "not-an-email" | "1 link sent; no valid email for Nova Foods." |
| X3 | Connected | — | POST Rhea directly | "0 links sent; already connected: Rhea Tech." |
| X4 | Employee | Not a company admin | POST Nova | No link |
| X5 | Another firm's company | Beta Partners' Zeta | POST Zeta | No link |
