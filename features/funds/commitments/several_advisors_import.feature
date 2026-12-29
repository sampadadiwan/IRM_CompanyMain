@funds @import
Feature: Several advisors on one onboarding row
  An advisor firm uploads its employees, so they all have investor advisor logins. A fund then names several
  of them in the Advisor Email cell of its onboarding sheet and each becomes an advisor of that stakeholder.
  Several emails never create a login or a firm, and one that cannot be added fails the whole row. A single
  email works as before.

Background:
  Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Onboard Fund" for the entity

Scenario: An advisor firm uploads its employees and a fund onboards a stakeholder with several of them
  Given the advisor firm "Nair Advisory LLP" has the company admin "nina@nair.com"
  And there is an investor advisor "ada@vise.com" named "Ada" "Vise" at "Vise Advisors"
  And an onboarding import sheet with the rows
    | First Name | Last Name | Email          |
    | Priya      | Nair      | priya@nair.com |
    | Raj        | Nair      | raj@nair.com   |
  When "nina@nair.com" uploads the sheet as her firm's employees
  Then "priya@nair.com, raj@nair.com" should be investor advisors at "Nair Advisory LLP"
  # Two from the firm, one from another firm; the repeat of Raj counts once, whatever its case
  Given I am signed in as the current user
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email   | Category    | Fund         | Fund Close  | Folio Id | Advisor Email                                               | Advisor Notification Topics | Send Kyc Email |
    | Many LP          | many@example.com | Prospective | Onboard Fund | First Close | F-1      | priya@nair.com, raj@nair.com, ada@vise.com, Raj@Nair.com    | Commitment, KYC             | Yes            |
  When I count the users and advisor firms
  And I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 1 imported and 0 failed
  Then "Many LP" should have exactly the investor advisors "priya@nair.com, raj@nair.com, ada@vise.com" with the topics "Commitment, KYC"
  And no user or advisor firm should have been created
  And "priya@nair.com" should receive the KYC required email
  And "raj@nair.com" should receive the KYC required email
  And the stakeholder page of "Many LP" should list "priya@nair.com, raj@nair.com, ada@vise.com"

# Rows 2-4 each have one good advisor and one that cannot be added. Row 5 has two bad ones, both named.
# Row 6 is good. The single new advisor of row 7 still gets a login and a firm.
Scenario: One advisor that cannot be added fails the whole row, and only that row
  Given I am signed in as the current user
  And there is an investor advisor "ada@vise.com" named "Ada" "Vise" at "Vise Advisors"
  And there is an investor advisor "bob@twin.com" named "Bob" "Twin" at "Twin Advisors"
  And "fundie@other.com" has a login but is not an investor advisor
  And "stray@other.com" is an investor advisor with no advisor firm
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email     | Category    | Fund         | Fund Close  | Folio Id | Advisor Email                      | Advisor First Name | Advisor Last Name | Advisor Firm |
    | Unknown LP       | unknown@example.com | Prospective | Onboard Fund | First Close | F-1      | ada@vise.com, nobody@vise.com      | No                 | Body              | Vise Advisors |
    | Role LP          | role@example.com  | Prospective | Onboard Fund | First Close | F-2      | ada@vise.com, fundie@other.com     |                    |                   |              |
    | Stray LP         | strayed@example.com | Prospective | Onboard Fund | First Close | F-3      | ada@vise.com, stray@other.com      |                    |                   |              |
    | Two Bad LP       | twobad@example.com | Prospective | Onboard Fund | First Close | F-4      | nobody@vise.com, fundie@other.com  |                    |                   |              |
    | Good LP          | good@example.com  | Prospective | Onboard Fund | First Close | F-5      | ada@vise.com, bob@twin.com         |                    |                   |              |
    | Single LP        | single@example.com | Prospective | Onboard Fund | First Close | F-6      | newbie@fresh.com                   | New                | Bie               | Fresh Advisors |
  When I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 2 imported and 4 failed
  Then onboarding import row 2 should be reported with "Investor advisor nobody@vise.com does not have a login"
  And onboarding import row 3 should be reported with "Investor advisor fundie@other.com is not set up as an investor advisor"
  And onboarding import row 4 should be reported with "Investor advisor stray@other.com: "
  And onboarding import row 5 should be reported with "nobody@vise.com does not have a login"
  And onboarding import row 5 should be reported with "fundie@other.com is not set up as an investor advisor"
  And nothing should be left of the stakeholders "Unknown LP, Role LP, Stray LP, Two Bad LP"
  And there should be no user "nobody@vise.com"
  And "Good LP" should have exactly the investor advisors "ada@vise.com, bob@twin.com" with the topics ""
  And "Single LP" should have exactly the investor advisors "newbie@fresh.com" with the topics ""
  And the advisor "newbie@fresh.com" should belong to the firm "Fresh Advisors"
