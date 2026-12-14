# Template Check on upload, the template card and Check now
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md#1-upload-and-card--phase-1
Feature: Template Check on upload
  A Word template is checked against the merge engine's rules whenever its file is uploaded or replaced,
  and refused when a field would print placeholder text, keep a hidden section or break generation

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Golden Angels;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Alpha AIF I" for the entity

# H1 — Happy path: a template with "=" on four conditions and two shared control lines is refused, with 7 rows
Scenario: Upload refused
  When I upload "fatca_broken" as a new template "FATCA check" for the fund
  Then the template "FATCA check" is not saved
  And I should see "This template has 7 problems the merge engine cannot handle."
  And the template check lists 7 problems

# H2 — Happy path: a clean template is saved; its card shows no problems, the checked time and the counts
Scenario: Clean upload
  When I upload "clean" as a new template "Commitment letter" for the fund
  Then the template "Commitment letter" is saved
  When I open the template "Commitment letter"
  Then the template check card shows "✓ No problems found"
  And the template check card shows "7 values, 3 conditions, 1 loop"
  And the template check card shows "checked"

# H4 — Happy path: Check now on a template stored before the release shows its problems without a reload
Scenario: Check now on a stored template
  Given the fund has the template "FATCA check" made from "fatca_broken"
  When I open the template "FATCA check"
  Then the template check card shows "Not checked yet"
  When I click Check now
  Then the template check card shows "⚠ 7 problems found"
  And the template check lists 7 problems

# E1 — Edge case: replacing a clean template's file with a broken one is refused and keeps the stored file
Scenario: Replace with a broken file
  Given the fund has the checked template "Clean T" made from "clean"
  When I replace the file of the template "Clean T" with "fatca_broken"
  Then I should see "This template has 7 problems the merge engine cannot handle."
  And the template "Clean T" still has the file "clean"
  When I open the template "Clean T"
  Then the template check card shows "✓ No problems found"

# E2 — Edge case: renaming a stored template with problems saves; its card is unchanged
Scenario: Rename only
  Given the fund has the template "FATCA check" made from "fatca_broken"
  When I open the template "FATCA check"
  And I click Check now
  Then the template check card shows "⚠ 7 problems found"
  When I rename the template "FATCA check" to "FATCA check v1"
  And I open the template "FATCA check v1"
  Then the template check card shows "⚠ 7 problems found"
  And the template "FATCA check v1" has 1 stored check

# E3 — Edge case: a PDF marked as a template is not checked and has no card
Scenario: PDF template
  When I upload "Offer_1_SPA.pdf" as a new template "Signed SPA" for the fund
  Then the template "Signed SPA" is saved
  When I open the template "Signed SPA"
  Then the page has no template check card

# E4 — Edge case: a broken Word file that is not a template is saved without a check
Scenario: Non-template Word document
  When I upload "fatca_broken" as a new non-template document "FATCA form copy" for the fund
  Then the template "FATCA form copy" is saved
  When I open the template "FATCA form copy"
  Then the page has no template check card

# E5 — Edge case: exactly 50 problems are all listed, with no "more" line
Scenario: Fifty problems
  When I upload "fifty" as a new template "Fifty" for the fund
  Then the template check lists 50 problems
  And I should not see "more problem"

# E6 — Edge case: the 51st problem is counted, not listed
Scenario: Fifty-one problems
  When I upload "fifty_one" as a new template "Fifty one" for the fund
  Then the template check lists 50 problems
  And I should see "…and 1 more problem"

# E7 — Edge case: a file over 25 MB is refused as too large to check
Scenario: Over 25 MB
  When I upload "too_large" as a new template "Huge" for the fund
  Then the template "Huge" is not saved
  And I should see "too large to check (over 25 MB)"

# E8 — Edge case: markup typed in the template shows as text in the "where" column
Scenario: Markup shows as text
  When I upload "markup" as a new template "Markup" for the fund
  Then the template check lists these problems:
    | Where        | Field            | Problem                        |
    | <b>Total</b> | investor_kyc.PAN | Field with no = and no keyword |

# E30 — Edge case: two clicks on Check now within a minute check once
Scenario: Check now twice
  Given the fund has the template "FATCA check" made from "fatca_broken"
  When I open the template "FATCA check"
  And I click Check now
  Then the template check card shows "⚠ 7 problems found"
  When I click Check now
  Then the template check card shows "⚠ 7 problems found"
  And the template "FATCA check" has 1 stored check

# E65 — Edge case: Check now while an earlier click's check is still queued (none has finished since) shows
# "Checking…", not the stored result
Scenario: Check now while one is queued
  Given the fund has the template "FATCA check" made from "fatca_broken"
  When I open the template "FATCA check"
  Then the template check card shows "Not checked yet"
  Given a Check now of the template "FATCA check" is already queued
  When I click Check now
  Then the template check card shows "Checking…"
  And the template "FATCA check" has 0 stored checks

# X1 — Error case: a text file renamed .docx is refused as unreadable
Scenario: Not a Word file
  When I upload "not_a_word_file" as a new template "Fake" for the fund
  Then the template "Fake" is not saved
  And I should see "The file is not a readable Word document"

# X2 — Error case: re-uploading the same broken file on a template stored before the release is refused
Scenario: Stored template, same broken file again
  Given the fund has the template "FATCA check" made from "fatca_broken"
  When I replace the file of the template "FATCA check" with "fatca_broken"
  Then I should see "This template has 7 problems the merge engine cannot handle."
  And the template "FATCA check" has 0 stored checks

# X3 — Error case: a zip with no document body is refused as unreadable
Scenario: Zip without a document body
  When I upload "zip_without_body" as a new template "Empty zip" for the fund
  Then the template "Empty zip" is not saved
  And I should see "The file is not a readable Word document"

# X7 — Error case: the user lost edit rights before Check now's job ran: nothing is stored
Scenario: Rights removed before the job runs
  Given the fund has the template "FATCA check" made from "fatca_broken"
  When Check now's job runs for the template "FATCA check" after my edit rights are removed
  Then the template "FATCA check" has 0 stored checks
