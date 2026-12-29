@funds
Feature: Advisor LP onboarding
  A fund gives an advisor from another firm the Onboard permission on one fund (Onboarding Partners screen).
  The advisor then onboards LPs into that fund from Onboard LPs - the wizard or the onboarding sheet - becomes
  each LP's investor advisor, and sees nothing else of the fund.
  Design: openspec/changes/advisor-lp-onboarding/design.md (H/E/X ids in the scenario names).

# Alpha Capital (Meera, company admin) runs Alpha AIF I (Priya has Onboard) and Alpha AIF II (she has not).
# Priya Nair is an advisor at Wealthwise Advisors.
Background:
  Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true;name=Alpha Capital"
  And the user has role "company_admin"
  And there is a fund "name=Alpha AIF I" for the entity
  And there is a fund "name=Alpha AIF II" for the entity
  And "priya@wealthwise.example" is an advisor at "Wealthwise Advisors"

# H2, E1 - the grant, then the entry
Scenario: H2 The fund gives Onboard and the advisor sees the fund in Onboard LPs
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  Then "priya@wealthwise.example" should hold only the Onboard permission on "Alpha AIF I"
  When the advisor opens Onboard LPs
  Then the advisor should see the fund "Alpha AIF I" under "Alpha Capital"
  And the advisor should not see the fund "Alpha AIF II"

# H1, H5 - one LP through the wizard, the advisor becomes its advisor and sees only it
Scenario: H1 H5 The advisor onboards one LP and becomes its investor advisor
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And the fund admin has onboarded "Other LP" into "Alpha AIF I" without an advisor
  When the advisor onboards "Rahul Mehta" into "Alpha AIF I" through the wizard
  Then the advisor should be taken into her new client "Rahul Mehta"
  And "Rahul Mehta" should belong to "Alpha Capital" with a commitment in "Alpha AIF I"
  And the advisor should be the investor advisor of "Rahul Mehta"
  When the advisor opens the KYC list
  Then the advisor should see the stakeholder "Rahul Mehta" in the list
  And the advisor should not see the stakeholder "Other LP" in the list

# E2, E4
Scenario: E2 E4 An advisor without Onboard has no entry and cannot open the wizard
  When the advisor opens Onboard LPs
  Then the advisor should see "No fund has given you Onboard yet"
  And the advisor should no longer be able to onboard
  When the advisor opens the wizard for "Alpha AIF I"
  Then the advisor should be refused

# X3, X2
Scenario: X3 The advisor cannot open or post the wizard for a fund without Onboard
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  When the advisor opens the wizard for "Alpha AIF II"
  Then the advisor should be refused
  When the advisor posts the onboarding form for "Alpha AIF II"
  Then the advisor should be refused
  And there should be no stakeholder "Sneaky LP"

# E3 - removal
Scenario: E3 Removing Onboard stops new onboarding, the LPs stay with the advisor
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And the advisor onboards "Rahul Mehta" into "Alpha AIF I" through the wizard
  When the fund admin removes Onboard from "priya@wealthwise.example" on "Alpha AIF I"
  And the advisor opens Onboard LPs
  Then the advisor should no longer be able to onboard
  And the advisor should be the investor advisor of "Rahul Mehta"

# H3, H4 - the upload is for one fund, so the sheet needs no Fund column
Scenario: H3 H4 An advisor's sheet needs no fund: every row goes into the fund it was uploaded for
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email   | Category    | Fund Close  | Folio Id |
    | Sheet LP One     | one@example.com | Prospective | First Close | F-S1     |
    | Sheet LP Two     | two@example.com | Prospective | First Close | F-S2     |
  When the advisor uploads the sheet for "Alpha AIF I"
  Then the upload page should say the sheet is for "Alpha AIF I" and the Fund column is optional
  And the onboarding import should have imported 2 rows and failed 0
  And "Sheet LP One" should belong to "Alpha Capital" with a commitment in "Alpha AIF I"
  And "Sheet LP Two" should belong to "Alpha Capital" with a commitment in "Alpha AIF I"
  And the advisor should be the investor advisor of "Sheet LP One"
  And the advisor should be the investor advisor of "Sheet LP Two"

# E5, E13 - a row naming another fund is refused; naming the same fund is fine
Scenario: E5 E13 A row that names another fund fails, the rest import
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email   | Category    | Fund         | Fund Close  | Folio Id |
    | Sheet LP One     | one@example.com | Prospective | Alpha AIF I  | First Close | F-S1     |
    | Sheet LP Two     | two@example.com | Prospective | Alpha AIF II | First Close | F-S2     |
  When the advisor uploads the sheet for "Alpha AIF I"
  Then the onboarding import should have imported 1 row and failed 1
  And onboarding import row 3 should be reported with "this upload is for Alpha AIF I"
  And the advisor should see the failed rows and the Results file on the upload page
  And there should be no stakeholder "Sheet LP Two"

# X5
Scenario: X5 The advisor is refused any other import type
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  When the advisor opens the "Investor" import for "Alpha AIF I"
  Then the advisor should be refused

# X8 - nothing of the fund is visible
Scenario: X8 The advisor sees nothing else of the fund
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  When the advisor opens the funds list
  Then the advisor should not see the fund "Alpha AIF I"
  And the advisor should not see the fund "Alpha AIF II"

# X1 - only someone who may edit the fund gives Onboard
Scenario: X1 A user who cannot edit the fund cannot give Onboard
  Given "emp@alpha.example" is an employee of the company with no fund access
  When that employee opens the Onboarding Partners screen for "Alpha AIF I"
  Then the advisor should be refused

# X1b - the email must be an advisor login
Scenario: X1b Onboard cannot be given to an email that is not an advisor
  When the fund admin tries to give "nobody@nowhere.example" Onboard on "Alpha AIF I"
  Then the fund admin should see "No advisor found with that email"

# X2 - a fund of another company, even with a valid grant elsewhere
Scenario: X2 The advisor cannot onboard into another company's fund
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And there is a fund "Beta Fund" in another company
  When the advisor posts the onboarding form for "Beta Fund"
  Then the advisor should be refused
  And there should be no stakeholder "Sneaky LP"

# X4 - forged fields are ignored: the LP is made in the fund's company, not the advisor's firm
Scenario: X4 A forged company id is ignored
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  When the advisor posts the onboarding form for "Alpha AIF I" with their own firm as the company
  Then "Sneaky LP" should belong to "Alpha Capital" with a commitment in "Alpha AIF I"

# E8 - hand the LP to a colleague
Scenario: E8 The advisor gives the LP to a colleague, who becomes its advisor instead
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And "dev@wealthwise.example" is a colleague advisor at "Wealthwise Advisors"
  When the advisor onboards "Anita Rao" into "Alpha AIF I" through the wizard giving the LP to "dev@wealthwise.example"
  Then "Anita Rao" should have been onboarded into "Alpha Capital"
  And the colleague should be the investor advisor of "Anita Rao" and the advisor should not

# E9 - no advisor at all: the LP is created, the advisor cannot see it
Scenario: E9 With the advisor switched off the LP is created and the advisor has no link to it
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  When the advisor onboards "Solo LP" into "Alpha AIF I" through the wizard with no advisor
  Then "Solo LP" should have been onboarded into "Alpha Capital"
  And the advisor should not be the investor advisor of "Solo LP"

# E11 - the duplicate check tells the advisor only that the name exists
Scenario: E11 A name the fund company already has is refused without naming or linking the stakeholder
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And the fund admin has onboarded "Other LP" into "Alpha AIF I" without an advisor
  When the advisor types the name of the existing stakeholder "Other LP" in the wizard for "Alpha AIF I"
  Then the wizard should say the name is taken without linking to it

# E12 - query budget
Scenario: E12 Onboard LPs costs the same with many funds as with one
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And the advisor has been shown Onboard LPs once with the fund "Alpha AIF I"
  And the fund admin has given "priya@wealthwise.example" Onboard on 14 more funds
  When the advisor opens Onboard LPs
  Then Onboard LPs runs no more database queries than it did for one fund

# Review findings: the generic Access form keeps Onboard, and the grant is not access to the fund
Scenario: R5 Saving the grant on the generic Access form keeps Onboard and cannot add it
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  When the fund admin saves the access right of "priya@wealthwise.example" on "Alpha AIF I" with Read ticked
  Then "priya@wealthwise.example" should hold the permissions "onboard, read" on "Alpha AIF I"

Scenario: R2 An Onboard-only grant is not copied to the data room and notifies no one
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  Then "Alpha AIF I" should have no data room access for "priya@wealthwise.example"
  And "priya@wealthwise.example" should not be a notification recipient of "Alpha AIF I"

Scenario: R1 An advisor cannot delete an onboarding upload
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And the fund admin has an onboarding upload on "Alpha AIF I"
  When the advisor tries to delete the data of that upload
  Then the advisor should be refused

# E14 - only a colleague who already has a login, never a new user
Scenario: E14 An advisor cannot give the LP to someone who is not already a colleague in their firm
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  When the advisor onboards "Ghost LP" into "Alpha AIF I" through the wizard giving the LP to "stranger@elsewhere.example"
  Then the advisor should see "is not a colleague in your firm"
  And there should be no stakeholder "Ghost LP"

# Several advisors on one row, uploaded by an outside advisor: the E14 rule holds for each of them. A stranger who
# does have an advisor login elsewhere is refused in the same words as one with no login, so nothing is revealed.
Scenario: An advisor's sheet can name several advisors only from their own firm
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And "dev@wealthwise.example" is a colleague advisor at "Wealthwise Advisors"
  And there is an investor advisor "otto@elsewhere.example" named "Otto" "Else" at "Elsewhere Advisors"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email     | Category    | Fund Close  | Folio Id | Advisor Email                                    |
    | Shared LP        | one@example.com   | Prospective | First Close | F-S1     | priya@wealthwise.example, dev@wealthwise.example |
    | Stranger LP      | two@example.com   | Prospective | First Close | F-S2     | priya@wealthwise.example, otto@elsewhere.example |
    | Ghost LP         | three@example.com | Prospective | First Close | F-S3     | priya@wealthwise.example, ghost@nowhere.example  |
  When the advisor uploads the sheet for "Alpha AIF I"
  Then the onboarding import should have imported 1 row and failed 2
  And the advisor and the colleague should both be investor advisors of "Shared LP"
  And onboarding import row 3 should be reported with "otto@elsewhere.example is not a colleague in your firm who already has a login"
  And onboarding import row 4 should be reported with "ghost@nowhere.example is not a colleague in your firm who already has a login"
  And there should be no stakeholder "Stranger LP"
  And there should be no stakeholder "Ghost LP"

# Only the fund's own staff may add to a stakeholder that already exists: an advisor could otherwise make themselves
# the advisor of any of the company's stakeholders by typing its name and email
# Row 4 repeats row 2's ref: skipped, without saying whose it is.
Scenario: An advisor's sheet cannot add to a stakeholder that already exists
  Given the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email   | Category    | Import Ref | Fund Close  | Folio Id |
    | Sheet LP One     | one@example.com | Prospective | V1            | First Close | F-S1     |
    | Sheet LP One     | one@example.com | Prospective | V1.0          | First Close | F-S2     |
    | Sheet LP Two     | two@example.com | Prospective | V1            | First Close | F-S3     |
  When the advisor uploads the sheet for "Alpha AIF I"
  Then the onboarding import should have imported 2 rows and failed 1
  And onboarding import row 4 should be skipped with "Import Ref V1 was already imported"
  And there should be no stakeholder "Sheet LP Two"
  And onboarding import row 3 should be reported with "Stakeholder name is already the name of a stakeholder in your firm"
