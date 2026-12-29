@funds @import
Feature: Advisor firms are shared across companies
  A new advisor joins the advisor firm of the name typed for them, even when another company added that
  firm. Only when no advisor firm has the name is a new one created (CreateInvestorAdvisorEntity). The
  same rule holds on all four ways in: onboarding import, onboarding wizard, Add Investor Advisor, and
  the investor advisor import.

Background:
  Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Onboard Fund" for the entity
  Given I am signed in as the current user
  # Ada's firm was added by Beta Capital; the current company has never worked with it
  Given the company "Beta Capital" works with the advisor "ada@vise.com" of a firm "Vise Advisors"

# One upload, one row per rule:
#   Raj, Meena - a firm nobody has: the first row creates it, the second joins it
#   Vera       - Beta Capital's advisor firm (with stray spaces): joins it
#   Carl       - only a fund manager has this name: a new firm, never the fund manager's company
#   Otto       - already has a login: stays in his own firm whatever the cell says
Scenario: The onboarding import puts each new advisor in the right firm
  Given another company called "Acme Partners" is on CapHive
  And there is an investor advisor "otto@elsewhere.com" named "Otto" "Else" at "Elsewhere Advisors"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email    | Category    | Fund         | Fund Close  | Folio Id | Advisor Email      | Advisor First Name | Advisor Last Name | Advisor Firm      |
    | Raj LP           | r-lp@example.com | Prospective | Onboard Fund | First Close | F-1      | raj@nair.com       | Raj                | Nair              | Nair Advisory LLP |
    | Meena LP         | m-lp@example.com | Prospective | Onboard Fund | First Close | F-2      | meena@nair.com     | Meena              | Nair              | Nair Advisory LLP |
    | Vera LP          | v-lp@example.com | Prospective | Onboard Fund | First Close | F-3      | vera@vise.com      | Vera               | Vise              |  Vise  Advisors   |
    | Carl LP          | c-lp@example.com | Prospective | Onboard Fund | First Close | F-4      | carl@acme.com      | Carl               | Acme              | Acme Partners     |
    | Otto LP          | o-lp@example.com | Prospective | Onboard Fund | First Close | F-5      | otto@elsewhere.com | Otto               | Else              | Vise Advisors     |
  When I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 5 imported and 0 failed
  Then the advisors "raj@nair.com" and "meena@nair.com" should be in the same firm "Nair Advisory LLP"
  And the advisors "vera@vise.com" and "ada@vise.com" should be in the same firm "Vise Advisors"
  And the advisor "carl@acme.com" should belong to a new firm "Acme Partners", not to that company
  And the advisor "otto@elsewhere.com" should belong to the firm "Elsewhere Advisors"
  And there should be 1 advisor firm named "Vise Advisors"

# The wizard step picks "Other (enter name)" and types "Vise Advisors"
Scenario: A firm typed in the onboarding wizard joins the one another company added
  When I onboard "Zed Capital" with email "zed@example.com" through the wizard with a commitment and the advisor "vera@vise.com"
  Then I should see the onboarding notice "Stakeholder, user, KYC, commitment, and investor advisor created."
  And the advisors "vera@vise.com" and "ada@vise.com" should be in the same firm "Vise Advisors"
  And there should be 1 advisor firm named "Vise Advisors"

# Duplicates exist from when each company got its own copy: a company keeps using its own (Tina's),
# and with none of its own takes the oldest (Ada's, from the Background)
Scenario: Add Investor Advisor picks one firm when several share the name
  Given the fund has a commitment with folio id "F-ADD"
  And the company "Gamma Capital" works with the advisor "gus@vise.com" of a firm "Vise Advisors"
  And the company "Beta Capital" works with the advisor "bob@twin.com" of a firm "Twin Advisors"
  And my own company works with the advisor "tina@twin.com" of a firm "Twin Advisors"
  When I go to Add Investor Advisor page for commmitment
  And I add the new advisor "vera@vise.com" of the firm "Vise Advisors"
  Then Investor Advisor is successfully created
  And the advisors "vera@vise.com" and "ada@vise.com" should be in the same firm "Vise Advisors"
  When I go to Add Investor Advisor page for commmitment
  And I add the new advisor "tom@twin.com" of the firm "Twin Advisors"
  Then Investor Advisor is successfully created
  And the advisors "tom@twin.com" and "tina@twin.com" should be in the same firm "Twin Advisors"

Scenario: The investor advisor import joins the firm another company added
  Given my firm has the stakeholders "Topic Inv"
  And a "InvestorAdvisor" import sheet with the rows
    | Email         | Stakeholder | Add To | Name         | Advisor Entity | First Name | Last Name | Allowed Roles |
    | vera@vise.com | Topic Inv   | Fund   | Onboard Fund | Vise Advisors  | Vera       | Vise      | investor      |
  When I upload the investor advisor sheet from the fund page
  And the queued onboarding import runs with 1 imported and 0 failed
  Then the advisors "vera@vise.com" and "ada@vise.com" should be in the same firm "Vise Advisors"
  And there should be 1 advisor firm named "Vise Advisors"
