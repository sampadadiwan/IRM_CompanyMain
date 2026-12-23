@import
Feature: Employee import
  A company admin creates logins for many employees from a sheet on the Users page. A bad row fails alone,
  an existing user is never changed, and nobody else may upload the sheet.

Scenario: A company admin imports employees, and bad rows fail on their own
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  And the user has role "company_admin"
  And another firm already has the user "taken@example.com"
  And an onboarding import sheet with the rows
    | First Name | Last Name | Email             | Country Code | Phone      | Department | Roles                   | Tags        | WhatsApp Enabled |
    | Asha       | Rao       | Asha@example.com  | IN(91)       | 9876543210 | Finance    | approver, Company Admin | Kpi, FundOps | Yes              |
    | Ben        | Shah      | ben@example.com   |              |            |            |                         |             |                  |
    | Tara       | Ken       | taken@example.com |              |            |            |                         |             |                  |
    | Sue        | Perr      | sue@example.com   |              |            |            | super                   |             |                  |
    | Paul       | Hone      | paul@example.com  | 91           | 123        |            |                         |             |                  |
    | Cky        | Cer       | cky@example.com   |              |            |            |                         | CkycOfficer |                  |
    | Noe        | Mail      |                   |              |            |            |                         |             |                  |
  When I open the employee upload from the users page
  And I upload the onboarding sheet from the browser
  And the queued onboarding import runs with 2 imported and 5 failed
  Then the users page lists "Asha, Ben" but not "Tara, Sue, Paul, Cky, Noe"
  And the employee "asha@example.com" has the roles "approver, company_admin, employee" and my modules
  And the employee "asha@example.com" has the details "call_code=91;phone=9876543210;dept=Finance;tag_list=Kpi,FundOps;whatsapp_enabled=true"
  And the employee "ben@example.com" has the roles "employee" and my modules
  And "taken@example.com" still belongs to the other firm
  And onboarding import row 4 should be reported with "already exists"
  And onboarding import row 5 should be reported with "Unknown role 'super'"
  And onboarding import row 6 should be reported with "not a valid phone number"
  And onboarding import row 7 should be reported with "CkycOfficer"
  And onboarding import row 8 should be reported with "Email must be specified"

Scenario: An employee who is not a company admin cannot upload employees
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Then the users page has no employee upload
  And opening the employee upload directly is refused

Scenario: An admin who loses the role before the import runs creates nobody
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  And the user has role "company_admin"
  And an onboarding import sheet with the rows
    | First Name | Last Name | Email            |
    | Late       | Comer     | late@example.com |
  When I open the employee upload from the users page
  And I upload the onboarding sheet from the browser
  And my company admin role is removed
  And the queued onboarding import runs with 0 imported and 1 failed
  Then onboarding import row 2 should be reported with "Only a company admin"
