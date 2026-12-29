@funds @import
Feature: Onboard Stakeholder import
  One spreadsheet row does what the Onboard Stakeholder wizard does (ImportInvestorOnboarding). The
  columns come from InvestorOnboarding::COLUMNS and the rules from InvestorOnboarding itself, so
  the import and the form cannot disagree. A row is all or nothing; the other rows still import.

# No browser login here: the importer is a service, and logging in visits a page, which starts Puma
# and Chromium (headed under BROWSER=1) for every scenario. Only the browser scenario signs in.
Background:
  Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Onboard Fund" for the entity

Scenario: A full row onboards the stakeholder, user, KYC and commitment like the wizard
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email  | Category    | First Name | Last Name | Email          | Fund         | Fund Close  | Folio Id | Committed Amount |
    | Import LP        | lp@example.com | Prospective | Imp        | Orter     | lp@example.com | Onboard Fund | First Close | F-IMP-1  | 0                |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 1 row and failed 0
  And the stakeholder "Import LP" should have an approved user "lp@example.com"
  And the stakeholder "Import LP" should have a blank "Individual" KYC
  And the stakeholder "Import LP" should have a commitment of 0 in the fund linked to its KYC
  And everything onboarded for "Import LP" should be stamped with the upload

# H-FT3 — Happy path: a blank Form Tag gives the LP the Default KYC form, not the latest one. With
# Non Individual forms Default + Gift (Gift newest), a blank row used to get Gift with no warning;
# an explicit tag still picks its own form. Same rule as the KYC and commitment imports.
Scenario: H-FT3 A blank Form Tag uses the Default KYC form, a named tag its own form
  Given my firm has "NonIndividualKyc" form types tagged "Default, Gift"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email       | Category    | Kyc Type       | Form Tag |
    | Blank Form LP    | blankform@example.com | Prospective | Non Individual |          |
    | Gift Form LP     | giftform@example.com  | Prospective | Non Individual | gift     |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 2 rows and failed 0
  And the stakeholder "Blank Form LP" KYC should be on the form tagged "Default"
  And the stakeholder "Gift Form LP" KYC should be on the form tagged "Gift"

Scenario: Only the stakeholder columns are needed, and sections switch on from their columns
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email  | Category    |
    | Bare LP          | bare@example.com | Prospective |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 1 row and failed 0
  And the stakeholder "Bare LP" should have a blank "Individual" KYC
  And the stakeholder "Bare LP" should have no commitments

Scenario: A bad row is reported with the wizard's message and leaves nothing behind
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email   | Category    | Fund        |
    | Good LP          | good@example.com | Prospective |             |
    | Lost LP          | lost@example.com | Prospective | Not A Fund  |
    | Good LP          | other@example.com | Prospective |            |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 1 row and failed 2
  And onboarding import row 3 should be reported with "fund 'Not A Fund' not found"
  And onboarding import row 4 should be reported with "Stakeholder name is already the name of a stakeholder in your firm"
  And there should be no stakeholder "Lost LP"

Scenario: An advisor without a commitment is refused as in the wizard
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email      | Category    | Advisor Email   | Advisor First Name | Advisor Last Name | Advisor Firm |
    | Adv LP           | adv@example.com    | Prospective | ad@example.com  | Ad                 | Visor             | New Firm LLP |
  When the onboarding sheet is imported
  Then onboarding import row 2 should be reported with "needs a commitment"
  And there should be no stakeholder "Adv LP"

Scenario: Investor signatory emails go on the KYC and the commitment, and the chosen template on the commitment
  Given the onboarding fund has commitment templates "Class A Agreement" and "Class B Agreement"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email     | Category    | Investor Signatory Emails        | Fund         | Fund Close  | Folio Id | Commitment Template |
    | Signed LP        | signed@example.com | Prospective | s1@example.com, s2@example.com  | Onboard Fund | First Close | F-SIGN-1 | class b agreement   |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 1 row and failed 0
  And the KYC and the commitment of "Signed LP" should have the signatories "s1@example.com,s2@example.com"
  And the commitment of "Signed LP" should be set to generate only "Class B Agreement"
  And generating commitment documents for the fund should use only "Class B Agreement" for "Signed LP"

Scenario: Several comma-separated commitment templates are all kept for the commitment, and an unknown one refuses the row
  Given the onboarding fund has commitment templates "Class A Agreement" and "Class B Agreement"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email        | Category    | Fund         | Fund Close  | Folio Id | Commitment Template                       |
    | Both LP          | both@example.com     | Prospective | Onboard Fund | First Close | F-BOTH-1 | class b agreement, Class A Agreement      |
    | Typo LP          | typo@example.com     | Prospective | Onboard Fund | First Close | F-BOTH-2 | Class A Agreement, Class C Agreement      |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 1 row and failed 1
  And the commitment of "Both LP" should be set to generate all of "Class B Agreement" and "Class A Agreement"
  And generating commitment documents for the fund should use "Class A Agreement" and "Class B Agreement" for "Both LP"
  And onboarding import row 3 should be reported with "'Class C Agreement' is not a commitment template of Onboard Fund"

Scenario: A template the fund does not have and a bad signatory email are refused
  Given the onboarding fund has commitment templates "Class A Agreement" and "Class B Agreement"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email      | Category    | Investor Signatory Emails | Fund         | Fund Close  | Folio Id | Commitment Template |
    | Wrong Tpl LP     | wrongtpl@example.com | Prospective |                           | Onboard Fund | First Close | F-WT-1   | Class C Agreement   |
    | Bad Sign LP      | badsign@example.com  | Prospective | s1@example.com, not-email |              |             |          |                     |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 0 row and failed 2
  And onboarding import row 2 should be reported with "'Class C Agreement' is not a commitment template of Onboard Fund"
  And onboarding import row 3 should be reported with "Investor signatory emails contains invalid email(s): not-email"
  And there should be no stakeholder "Wrong Tpl LP"
  And there should be no stakeholder "Bad Sign LP"

# Pan/Tax Id (same header as the KYC import) goes on the KYC's PAN. A number-typed cell (an SSN or
# EIN without dashes) is read back without Excel's ".0"; a too-long one fails only its own row.
Scenario: The Pan/Tax Id column goes on the KYC, whatever kind of tax id it is
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email       | Category    | Pan/Tax Id       |
    | Pan LP           | pan@example.com     | Prospective | abcde1234f       |
    | Ssn LP           | ssn@example.com     | Prospective | 123456789        |
    | Ein LP           | ein@example.com     | Prospective | 12-3456789       |
    | Long LP          | long@example.com    | Prospective | 1234567890123456 |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 3 row and failed 1
  And the KYC of "Pan LP" should have the Tax ID "ABCDE1234F"
  And the KYC of "Ssn LP" should have the Tax ID "123456789"
  And the KYC of "Ein LP" should have the Tax ID "12-3456789"
  And onboarding import row 5 should be reported with "is too long (maximum is 15 characters)"
  And there should be no stakeholder "Long LP"

# Generate Document = Yes generates the row's Commitment Template for the new commitment once the row
# is saved (commitment documents only). A template that generates only for verified KYCs (the default)
# is skipped for the new, unverified KYC: the row still imports, with a warning on the upload.
Scenario: Generate Document = Yes generates the commitment template's document right after the row is imported
  Given the onboarding fund has commitment templates "Class A Agreement" and "Class B Agreement"
  And the fund's template "Class A Agreement" generates for unverified KYCs
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email       | Category    | Fund         | Fund Close  | Folio Id | Commitment Template | Generate Document |
    | Gen LP           | gen@example.com     | Prospective | Onboard Fund | First Close | F-GEN-1  | Class A Agreement   | Yes               |
    | Later LP         | later@example.com   | Prospective | Onboard Fund | First Close | F-GEN-2  | Class A Agreement   | No                |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 2 row and failed 0
  And the commitment of "Gen LP" should have a generated "Class A Agreement" document
  And the commitment of "Gen LP" should have no generated "Class B Agreement" document
  And the commitment of "Later LP" should have no generated "Class A Agreement" document

Scenario: A template that generates only for verified KYCs is not generated, and the upload says so
  Given the onboarding fund has commitment templates "Class A Agreement" and "Class B Agreement"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email       | Category    | Fund         | Fund Close  | Folio Id | Commitment Template | Generate Document |
    | Locked LP        | locked@example.com  | Prospective | Onboard Fund | First Close | F-LOCK-1 | Class B Agreement   | Yes               |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 1 row and failed 0
  And the commitment of "Locked LP" should have no generated "Class B Agreement" document
  And the onboarding import status should be "Imported, but the commitment document was not generated for 1 stakeholder (Locked LP). The results file says why for each row."
  And the uploader should have a warning alert containing "commitment document was not generated"

Scenario: Generate Document needs a Commitment Template, and No on a row without a commitment asks for nothing
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email      | Category    | Fund         | Fund Close  | Folio Id | Generate Document |
    | No Tpl LP        | notpl@example.com  | Prospective | Onboard Fund | First Close | F-NT-1   | Yes               |
    | Plain LP         | plain@example.com  | Prospective |              |             |          | No                |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 1 row and failed 1
  And onboarding import row 2 should be reported with "Commitment template is needed to generate the document"
  And there should be no stakeholder "No Tpl LP"
  And the stakeholder "Plain LP" should have no commitments

Scenario: A column that is not part of the import is rejected up front
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email    | Category    | Favourite Colour |
    | Typo LP          | typo@example.com | Prospective | Blue             |
  When the onboarding sheet is imported
  Then the onboarding import status should be "Column(s) not recognised: Favourite Colour"
  And there should be no stakeholder "Typo LP"

Scenario Outline: Commitment dates are read in the app's locale
  Given the app locale is "<locale>"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email     | Category    | First Name | Last Name | Email             | Fund         | Fund Close  | Folio Id | Commitment Date |
    | Dated LP         | dated@example.com | Prospective | Da         | Ted       | dated@example.com | Onboard Fund | First Close | F-DATED  | <cell>          |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 1 row and failed 0
  And the commitment of "Dated LP" should be dated "<date>"

  Examples:
    | locale | cell       | date       |
    | en     | 03/12/2026 | 2026-12-03 |
    | en-US  | 03/12/2026 | 2026-03-12 |
    | en     | 2026-12-03 | 2026-12-03 |
    | en-US  | 2026-12-03 | 2026-12-03 |

Scenario: Delete Imported Data takes back everything the upload created
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email    | Category    | First Name | Last Name | Email            | Fund         | Fund Close  | Folio Id |
    | Undo LP          | undo@example.com | Prospective | Un         | Do        | undo@example.com | Onboard Fund | First Close | F-UNDO   |
  When the onboarding sheet is imported
  And the imported data is deleted
  Then there should be no stakeholder "Undo LP"
  And the onboarding upload should have no imported records

Scenario: Import from Excel in the browser, with good and bad rows, from the wizard's button to the results page
  Given the onboarding fund has commitment templates "Class A Agreement" and "Class B Agreement"
  And an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email         | Category    | First Name | Last Name | Email             | Investor Signatory Emails | Fund         | Fund Close  | Folio Id | Commitment Template |
    | Browser One      | one@example.com       | Prospective | Bro        | One       | one@example.com   | sig1@example.com          | Onboard Fund | First Close | F-BROW-1 | Class A Agreement   |
    | Browser Two      | two@example.com       | Prospective |            |           |                   |                           |              |             |          |                     |
    | Browser Three    | three@example.com     | Prospective | Bro        | Three     | three@example.com |                           |              |             |          |                     |
    | Browser Bad Fund | badfund@example.com   | Prospective |            |           |                   |                           | Not A Fund   |             |          |                     |
    | Browser One      | duplicate@example.com | Prospective |            |           |                   |                           |              |             |          |                     |
  And I am signed in as the current user
  When I open the onboarding wizard and click Import from Excel
  Then I see the onboarding upload page with its help and sample
  When I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 3 imported and 2 failed
  Then the stakeholder "Browser One" should have an approved user "one@example.com"
  And the stakeholder "Browser One" should have a commitment of 0 in the fund linked to its KYC
  And the KYC and the commitment of "Browser One" should have the signatories "sig1@example.com"
  And the commitment of "Browser One" should be set to generate only "Class A Agreement"
  And the stakeholder "Browser Two" should have no commitments
  And the stakeholder "Browser Three" should have an approved user "three@example.com"
  And there should be no stakeholder "Browser Bad Fund"
  And the upload page shows 3 imported and 2 failed rows, listing "Browser One", "Browser Two" and "Browser Three" but not "Browser Bad Fund"

Scenario: Every field of the wizard is either importable or explicitly excluded
  Then every onboarding form attribute should be an import column or listed as excluded
  And the onboarding sample sheet should have the columns "Investor Signatory Emails" and "Commitment Template" filled in its full example
  And the onboarding sample sheet should have the columns "Pan/Tax Id" and "Kyc Type" filled in its full example

# Notification Topics: the user's and the advisor's InvestorAccess#tag_list, e.g. "Commitment" so they are
# sent only the commitment agreement and the commitment notices. An unknown topic fails only its row.
Scenario: Notification Topics go on the user's and the advisor's access, and an unknown topic fails only its row
  Given an onboarding import sheet with the rows
    | Stakeholder Name | Primary Email       | Category    | First Name | Last Name | Email               | Notification Topics | Fund         | Fund Close  | Folio Id | Advisor Email         | Advisor First Name | Advisor Last Name | Advisor Firm   | Advisor Notification Topics |
    | Topic LP         | topic@example.com   | Prospective | Top        | Ic        | topic@example.com   | commitment, kyc     | Onboard Fund | First Close | F-TOP-1  | topadv@example.com    | Top                | Adv               | Topic Advisors | Commitment                  |
    | All LP           | all@example.com     | Prospective | Al         | L         | all@example.com     |                     |              |             |          |                       |                    |                   |                |                             |
    | Typo LP          | typo@example.com    | Prospective | Ty         | Po        | typo@example.com    | Comitment           |              |             |          |                       |                    |                   |                |                             |
    | Adv Typo LP      | advtypo@example.com | Prospective | Ad         | Typo      | advtypo@example.com |                     | Onboard Fund | First Close | F-TOP-2  | advtypo-a@example.com | Ad                 | Typo              | Topic Advisors | Comitment                   |
  When the onboarding sheet is imported
  Then the onboarding import should have imported 2 rows and failed 2
  And the stakeholder "Topic LP" user "topic@example.com" should have the notification topics "Commitment, KYC"
  And the stakeholder "Topic LP" user "topadv@example.com" should have the notification topics "Commitment"
  And the stakeholder "All LP" user "all@example.com" should have no notification topics
  And onboarding import row 4 should be reported with "Notification Topics: Unknown notification topic 'Comitment'"
  And onboarding import row 5 should be reported with "Advisor Notification Topics: Unknown notification topic 'Comitment'"
  And there should be no stakeholder "Typo LP"
  And there should be no stakeholder "Adv Typo LP"
