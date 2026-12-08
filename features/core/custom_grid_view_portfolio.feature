@form_custom_fields @core
Feature: Grid View Preferences — portfolio grids
  Can create custom grid views

Scenario Outline: Create custom grid view for PortfolioInvestments
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the form type page
  When I create a form type and custom grid view for "PortfolioInvestment"
  When I select each option and click Add
  And I visit PortfolioInvestment Page and find 6 columns in the grid
  When I visit Custom Grid View page and uncheck "amount"
  And I should not find "amount" column in the Portfolio Investment Grid

Examples:
  |user       |entity|
  |           |entity_type=Company|

Scenario Outline: Create custom AG grid view for PortfolioInvestments
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the form type page
  And I create a derived field "PortfolioInvestment"
  When I visit Portfolio Investment AG Grid and find the derived field

Examples:
  |user       |entity|
  |           |entity_type=Company|

Scenario Outline: Create custom grid view for PortfolioInvestments Reports
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the reports page
  When I create a report and custom grid view for "PortfolioInvestment"
  When I select each option and click Add
  And I visit PortfolioInvestment Page from reports
  When I visit Report Custom Grid View page and uncheck "amount"
  And I should not find "amount" column in the Report PI Grid

Examples:
  |user       |entity|
  |           |entity_type=Company|

Scenario Outline: Create custom grid view for AggregatePortfolioInvestments
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the form type page
  When I create a form type and custom grid view for "AggregatePortfolioInvestment"
  When I select each option and click Add
  And I visit AggregatePortfolioInvestment Page and find 6 columns in the grid
  When I visit Custom Grid View page and uncheck "investment_instrument_name"
  And I should not find "investment_instrument_name" column in the Investor Grid

Examples:
  |user       |entity|
  |           |entity_type=Company|
