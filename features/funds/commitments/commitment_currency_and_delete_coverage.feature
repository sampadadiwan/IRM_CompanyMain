@funds @import
Feature: Commitment amounts across folio currencies, and after deleting a paid folio
  A folio in a foreign currency keeps two committed amounts: one in the folio currency and one
  in the fund currency. Unit transfers and Top Up adjustments must move both by the right,
  converted, amounts; deleting a folio must take exactly its own amounts out of the fund totals.
  Data: fund_ratios sample files — Demo Fund 2 (INR), folio TSTF21 INR 50,00,00,000 and folio
  TSTF22 USD 1,25,00,000 (INR 1,00,00,00,000), both committed 2023-04-01 when USD→INR was 80;
  USD→INR is 85 from 2025-03-31.

# COMMITMENTS-COV-1 — a 50% unit transfer from an INR folio to a USD folio is refused or moves converted amounts
Scenario: Transfer half the units from an INR folio to a USD folio through the screen
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Demo Fund 2;currency=INR;unit_types=A1,A2" for the entity
  And Given import file "fund_ratios/exchange_rates.xlsx" for "ExchangeRate"
  And Given import file "fund_ratios/investors.xlsx" for "Investor"
  And Given import file "fund_ratios/valuations.xlsx" for "Valuation"
  And Given import file "fund_ratios/investor_kycs.xlsx" for "InvestorKyc"
  And Given import file "fund_ratios/capital_commitments.xlsx" for "CapitalCommitment"
  And Given import file "fund_ratios/capital_distributions.xlsx" for "CapitalDistribution"
  And Given import file "fund_ratios/portfolio_investments.xlsx" for "PortfolioInvestment"
  And Given import file "fund_ratios/account_entries.xlsx" for "AccountEntry"
  And Given import file "fund_ratios/capital_calls.xlsx" for "CapitalCall"
  Given the capital calls are approved
  And Given import file "fund_ratios/capital_remittance_payments.xlsx" for "CapitalRemittancePayment"
  Given the units are generated
  Given I note the committed amounts of folios "TSTF21" and "TSTF22" and the fund before the currency check
  When I transfer 50 percent of folio "TSTF21"'s units to folio "TSTF22" from the Fund Units transfer screen
  Then the cross-currency transfer is either refused or moves the converted committed amounts

# COMMITMENTS-COV-2 — a Top Up in USD on a USD folio of an INR fund converts at the as-of rate (85)
Scenario: Top Up adjustment on a USD folio in an INR fund through the screen
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Demo Fund 2;currency=INR;unit_types=A1,A2" for the entity
  And Given import file "fund_ratios/exchange_rates.xlsx" for "ExchangeRate"
  And Given import file "fund_ratios/investors.xlsx" for "Investor"
  And Given import file "fund_ratios/investor_kycs.xlsx" for "InvestorKyc"
  And Given import file "fund_ratios/capital_commitments.xlsx" for "CapitalCommitment"
  Given I note the committed amounts of folios "TSTF21" and "TSTF22" and the fund before the currency check
  When I add a "Top Up" adjustment of "1000000" as of "2025-03-31" to folio "TSTF22" from the commitment adjustment screen
  Then folio "TSTF22" committed rose by "100000000" folio cents and "8500000000" fund cents, and so did the fund

# COMMITMENTS-COV-3 — deleting a folio with paid, verified remittances takes exactly its amounts out of the fund totals
Scenario: Deleting a commitment that has paid remittances
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Demo Fund 2;currency=INR;unit_types=A1,A2" for the entity
  And Given import file "fund_ratios/exchange_rates.xlsx" for "ExchangeRate"
  And Given import file "fund_ratios/investors.xlsx" for "Investor"
  And Given import file "fund_ratios/investor_kycs.xlsx" for "InvestorKyc"
  And Given import file "fund_ratios/capital_commitments.xlsx" for "CapitalCommitment"
  And Given import file "fund_ratios/capital_calls.xlsx" for "CapitalCall"
  Given the capital calls are approved
  And Given import file "fund_ratios/capital_remittance_payments.xlsx" for "CapitalRemittancePayment"
  Given I note the fund totals and folio "TSTF21"'s paid amounts before deleting it
  When I delete folio "TSTF21" from its commitment page
  Then the fund's committed, called and collected totals dropped by exactly folio "TSTF21"'s amounts
  And folio "TSTF22" is now 100 percent of the fund
