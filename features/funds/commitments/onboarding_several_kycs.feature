@funds @import
Feature: Several KYCs and commitments for one stakeholder in the onboarding import
  Stakeholder Name and Primary Email are only the stakeholder's; the user is First Name, Last Name and Email.
  A row whose name AND primary email are a stakeholder the firm already has adds a new KYC and commitment to it when it
  has a new Import Ref (InvestorOnboarding#reused_stakeholder), and is skipped as a duplicate when it has none. A row
  whose ref was already imported is skipped (InvestorOnboarding#skip_reason_for_row). A row matching only the name or
  only the email is refused.

Background:
  Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Onboard Fund" for the entity
  Given I am signed in as the current user

# Row 2 creates Sharma Trust. Rows 3 and 4 add to it, each with its own ref: a second commitment with the same user and
# advisor, then a KYC alone. Rows 5-8 are refused: name only, email only, a folio already used, a user with no Email.
Scenario: Rows with the same stakeholder and their own refs add KYCs and commitments to it
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email    | Category    | Tags  | Import Ref | First Name | Last Name | Email           | Fund         | Fund Close  | Folio Id | Advisor Email | Advisor First Name | Advisor Last Name | Advisor Firm  |
    | Sharma Trust     | s@sharma.com     | Prospective | First |               | Asha       | Sharma    | asha@sharma.com | Onboard Fund | First Close | F-1      | ada@vise.com  | Ada                | Vise              | Vise Advisors |
    | Sharma Trust     | s@sharma.com     | Prospective | Other | SHARMA-2      | Asha       | Sharma    | asha@sharma.com | Onboard Fund | First Close | F-2      | ada@vise.com  | Ada                | Vise              | Vise Advisors |
    | Sharma Trust     | s@sharma.com     | Prospective |       | SHARMA-3      |            |           |                 |              |             |          |               |                    |                   |               |
    | Sharma Trust     | other@sharma.com | Prospective |       |               |            |           |                 | Onboard Fund | First Close | F-3      |               |                    |                   |               |
    | Sharma Family    | s@sharma.com     | Prospective |       | SHARMA-4      |            |           |                 | Onboard Fund | First Close | F-4      |               |                    |                   |               |
    | Sharma Trust     | s@sharma.com     | Prospective |       | SHARMA-5      |            |           |                 | Onboard Fund | First Close | F-1      |               |                    |                   |               |
    | No Email LP      | noemail@lp.com   | Prospective |       |               | No         | Email     |                 |              |             |          |               |                    |                   |               |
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

# The heading import_ref_id is read as Import Ref.
# A later upload for a stakeholder the firm already has. Deleting that upload's data leaves the stakeholder and what it had.
Scenario: A later upload adds to an existing stakeholder, and deleting it removes only what it added
  Given my firm has the stakeholders "Old LP"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email      | Category    | import_ref_id | First Name | Last Name | Email       | Fund         | Fund Close  | Folio Id |
    | Old LP           | old-lp@example.com | Prospective | OLD-1         | Olga       | Dee       | olga@lp.com | Onboard Fund | First Close | F-9      |
  When I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 1 imported and 0 failed
  Then "Old LP" should be one stakeholder with 1 KYCs and the folios "F-9", each on its own KYC
  And the stakeholder "Old LP" should have exactly the users "olga@lp.com"
  When the imported data is deleted
  Then "Old LP" should be one stakeholder with 0 KYCs and the folios "", each on its own KYC

# The first upload: row 4 has no ref for a stakeholder row 2 just created, row 5 repeats row 3's ref, row 6 fails.
# The second upload is the same sheet with row 6 corrected: only that row is imported. Its ref was not used up by failing.
Scenario: Uploading the same sheet again skips the rows already imported
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email | Category    | Import Ref | Fund         | Fund Close  | Folio Id |
    | Sharma Trust     | s@sharma.com  | Prospective |               | Onboard Fund | First Close | F-1      |
    | Sharma Trust     | s@sharma.com  | Prospective | 1002          |              |             |          |
    | Sharma Trust     | s@sharma.com  | Prospective |               | Onboard Fund | First Close | F-2      |
    | Repeat LP        | r@lp.com      | Prospective | 1002          |              |             |          |
    | Fixed LP         | fixed@lp.com  | Prospective | FIXED-1       | Not A Fund   | First Close | F-3      |
  When I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 4 handled, of which 2 skipped, and 1 failed
  Then onboarding import row 4 should be skipped with "Sharma Trust already exists. To add another KYC or commitment to it, enter a new Import Ref on the row"
  And onboarding import row 5 should be skipped with "Import Ref 1002 was already imported for Sharma Trust"
  And the upload page should say "2 imported, 2 skipped as duplicates, 1 failed"
  And there should be no stakeholder "Repeat LP"
  And "Sharma Trust" should be one stakeholder with 2 KYCs and the folios "F-1", each on its own KYC
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email | Category    | Import Ref | Fund         | Fund Close  | Folio Id |
    | Sharma Trust     | s@sharma.com  | Prospective |               | Renamed Fund | First Close | F-1      |
    | Sharma Trust     | s@sharma.com  | Prospective | 1002          |              |             |          |
    | Fixed LP         | fixed@lp.com  | Prospective | FIXED-1       | Onboard Fund | First Close | F-3      |
  When I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 3 handled, of which 2 skipped, and 0 failed
  Then the upload page should say "1 imported, 2 skipped as duplicates, 0 failed"
  And "Sharma Trust" should be one stakeholder with 2 KYCs and the folios "F-1", each on its own KYC
  And "Fixed LP" should be one stakeholder with 1 KYCs and the folios "F-3", each on its own KYC
  # Deleting that upload's data frees FIXED-1
  When the imported data is deleted
  And I open the onboarding wizard and click Import from Excel
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 3 handled, of which 2 skipped, and 0 failed
  Then "Fixed LP" should be one stakeholder with 1 KYCs and the folios "F-3", each on its own KYC

Scenario: The sample sheet has the Email column and a guide to every column
  Then the onboarding sample sheet should have Email right after Last Name and a comment on every heading
