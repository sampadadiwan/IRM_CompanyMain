@rack_test @funds @import
Feature: A fund unit transfer never deletes the source commitment's records
  FundUnitTransferService copies a share of the source commitment's remittances, payments and
  distribution payments to the destination and reduces the originals; it never deletes them.
  The existing "adjusted upon fund unit transfer" steps only check the records that still exist,
  so they would pass even if a transfer deleted them — this feature guards that.

@import
Scenario Outline: Transfer keeps every source record and adds one "out" unit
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
  And Given import file "fund_ratios/capital_commitments_inr_buyer.xlsx" for "CapitalCommitment"
  Given I note the records of the transfer's from and to commitments
  # B2 decision 2 — the retained and the copied payment keep no share working: "pct of total = amount" would be false for both
  And the from commitment's distribution payments carry a share working
  When fund units are transferred "<transfer>"
  Then no record of the from commitment is deleted by the transfer
  And no distribution payment of the from or the to commitment carries a share working
  And the from commitment gains exactly one fund unit
  And the to commitment gains a copy of every from commitment remittance, payment and distribution payment
  # The units moved in one block. Allocate Units and Redeem Units, pressed again later, must not issue or redeem them a second time
  And allocating and redeeming units again changes nothing for either commitment
  And only what the to commitment pays after the transfer is given units

Examples:
  | transfer                                                                                      |
  | price=100,premium=10,transfer_ratio=1,transfer_account_entries=true,account_entries_excluded=nil    |
  | price=1000,premium=100,transfer_ratio=.5,transfer_account_entries=false,account_entries_excluded=nil |
