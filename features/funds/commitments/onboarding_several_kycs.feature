@funds @import
Feature: Several KYCs and commitments for one stakeholder in the onboarding import
  Stakeholder Name and Primary Email are only the stakeholder's; the user is First Name, Last Name and Email.
  A row whose name AND primary email are a stakeholder the firm already has adds a new KYC and commitment to it
  (InvestorOnboarding#reused_stakeholder). A row matching only one of them is refused.

Background:
  Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Onboard Fund" for the entity
  Given I am signed in as the current user

# Row 2 creates Sharma Trust. Rows 3 and 4 add to it: a second commitment with the same user and advisor, then a KYC
# alone. Rows 5-8 are refused: name only, email only, a folio already used, a user with no Email.
Scenario: Rows with the same stakeholder add KYCs and commitments to it
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email    | Category    | Tags  | First Name | Last Name | Email           | Fund         | Fund Close  | Folio Id | Advisor Email | Advisor First Name | Advisor Last Name | Advisor Firm  |
    | Sharma Trust     | s@sharma.com     | Prospective | First | Asha       | Sharma    | asha@sharma.com | Onboard Fund | First Close | F-1      | ada@vise.com  | Ada                | Vise              | Vise Advisors |
    | Sharma Trust     | s@sharma.com     | Prospective | Other | Asha       | Sharma    | asha@sharma.com | Onboard Fund | First Close | F-2      | ada@vise.com  | Ada                | Vise              | Vise Advisors |
    | Sharma Trust     | s@sharma.com     | Prospective |       |            |           |                 |              |             |          |               |                    |                   |               |
    | Sharma Trust     | other@sharma.com | Prospective |       |            |           |                 | Onboard Fund | First Close | F-3      |               |                    |                   |               |
    | Sharma Family    | s@sharma.com     | Prospective |       |            |           |                 | Onboard Fund | First Close | F-4      |               |                    |                   |               |
    | Sharma Trust     | s@sharma.com     | Prospective |       |            |           |                 | Onboard Fund | First Close | F-1      |               |                    |                   |               |
    | No Email LP      | noemail@lp.com   | Prospective |       | No         | Email     |                 |              |             |          |               |                    |                   |               |
  When I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 3 imported and 4 failed
  Then "Sharma Trust" should be one stakeholder with 3 KYCs and the folios "F-1, F-2", each on its own KYC
  And the stakeholder "Sharma Trust" should still have the tags "First"
  And the stakeholder "Sharma Trust" should have exactly the users "asha@sharma.com, ada@vise.com"
  And "ada@vise.com" should be an investor advisor of "Sharma Trust" in the fund
  And there should be no user "s@sharma.com"
  And the onboarding results should mark only rows "3, 4" with the warning "Added to the existing stakeholder Sharma Trust"
  And onboarding import row 5 should be reported with "Stakeholder name is already the name of a stakeholder in your firm"
  And onboarding import row 6 should be reported with "Primary email is already the primary email of a stakeholder in your firm"
  And onboarding import row 7 should be reported with "Folio has already been taken"
  And onboarding import row 8 should be reported with "Email can't be blank when a user is added"
  And there should be no stakeholder "No Email LP"

# A later upload for a stakeholder the firm already has. Deleting that upload's data leaves the stakeholder and what it had.
Scenario: A later upload adds to an existing stakeholder, and deleting it removes only what it added
  Given my firm has the stakeholders "Old LP"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email      | Category    | First Name | Last Name | Email       | Fund         | Fund Close  | Folio Id |
    | Old LP           | old-lp@example.com | Prospective | Olga       | Dee       | olga@lp.com | Onboard Fund | First Close | F-9      |
  When I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 1 imported and 0 failed
  Then "Old LP" should be one stakeholder with 1 KYCs and the folios "F-9", each on its own KYC
  And the stakeholder "Old LP" should have exactly the users "olga@lp.com"
  When the imported data is deleted
  Then "Old LP" should be one stakeholder with 0 KYCs and the folios "", each on its own KYC

Scenario: The sample sheet has the Email column and a guide to every column
  Then the onboarding sample sheet should have Email right after Last Name and a comment on every heading
