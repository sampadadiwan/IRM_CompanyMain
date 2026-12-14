# US fund-CFO advisor search: EDGAR pull (2024 – Nov 2026)

Goal: find recently retired CFOs of US private-fund managers (PE, VC, private credit) to approach
as a US go-to-market lead for CapHive. Hire type: operator / "Head of Fund CFO Relations".

## Verified candidates (read from the filing itself)

| Person | Firm | What the filing says | Fit |
|---|---|---|---|
| Matthew Stadler | Cohen & Steers (real assets and alternatives manager) | Gave notice 17 Oct 2023 of intent to retire in 2024. Successor Raja Dakkuri joined June 2024. Stadler stays on as EVP through the transition, then retires after 19 years. [8-K ex. 99.1, 24 Jun 2024](https://www.sec.gov/Archives/edgar/data/1284812/000128481224000238/cns-8kx62424exhibit991.htm) | Medium. 19-year CFO at a large alts-adjacent manager; listed real assets, so less private-fund operations than a PE or VC fund CFO. |
| Christopher Mathieu | TriplePoint Venture Growth BDC | Retired as CFO effective 9 Aug 2024; advisor through year-end. [8-K, 14 Jun 2024](https://www.sec.gov/Archives/edgar/data/1580345/000158034524000032/pressreleasedatedjune142024.htm) | Good. Venture debt means VC and private credit exposure, and the BDC has fund-style reporting. |

## Leads that are not retirements (kept for reference)

- Walter Tsin, Investcorp Credit Management BDC: resigned as CFO, 16 Jul 2025.
- Focus Financial Partners: James Shanahan retired as CFO and consulted through fall 2025. Wealth advisory, weak fit.
- Caliber (CFO Jade Leung left Jun 2026) and Grayscale (CFO Edward McGee left Jul 2026): departures, not retirements.
- Reinet Investments (Luxembourg): CFO Diane Longden retiring, announced Nov 2026. Not US.

## What the EDGAR pull covered, and its limits

- Full-text search of 8-Ks, 1 Jan 2024 to 6 Nov 2026, for "chief financial officer" + retire/retirement.
- Kept only filers with SIC codes 6282, 6726, 6799, 6211, 6199, 6770, 6722 (297 filings).
- Opened the ones belonging to alternative or asset managers: Cohen & Steers, P10, Cohen & Co,
  Silvercrest, Marblegate, Diamond Hill, Apollo and Brookfield. Only Cohen & Steers was a CFO retirement.
  The rest were annual-meeting results, employment agreements, director changes or earnings releases.
- **Not verified:** Apollo's other 8-Ks, KKR's four, Blackstone Infrastructure Strategies, Virtus, Artisan, AMG and
  Janus Henderson. The 8-Ks were chosen by SIC code, not by reading them, so the list is probably incomplete.
- The pull also made several requests that timed out. The BDCs I'd want did not show up, probably because many BDCs
  have no SIC code in this index, so the filter dropped them.
- Direct `curl` to sec.gov returns 403 without a declared contact in the User-Agent, so filings were read
  through WebFetch instead.

## Why this is low-yield

Only public managers and BDCs file 8-Ks. Most private GPs never announce a CFO retirement, so the
best candidates (CFOs and COOs of mid-market PE and VC firms) won't appear on EDGAR at all.

## Next steps

1. LinkedIn Sales Navigator: past title CFO / COO / "Head of Fund Finance" at investment management or venture
   capital and private equity firms; current role Advisor / Board / Retired; profile change in the last 24 months.
2. PEFCOO and ILPA speaker and panel lists from 2022–2025 (people who were visible before retiring).
3. Warm intros from US auditors, fund administrators and existing clients.
4. If wanted: rerun EDGAR for BDCs by filer name (not SIC) using Item 5.02 filings.
