@doc_gen @documents @notification
Feature: Investor Statement Generation — the page updates when a document is generated
  Can create a Investor Statement for Capital Commitment

# A generated document shows up on the page without a refresh (DocumentGeneratedAlert,
# generated_document_controller.js): the toast names it as a link, and an open Documents list for
# its owner gets the new row at the top. The job runs in the test thread while the page is open.
Scenario: A generated document appears at the top of the open commitment page's Documents list
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And the first capital commitment is ready for document generation
  When I open the first capital commitment's page
  And the commitment's document is generated while the page is open
  Then without reloading, the toast should link to the generated document
  And without reloading, the generated document should be the first row of the Documents list
  And the toast should say the document is at the top of the Documents list

Scenario: Regenerating takes the replaced document's row off the open list
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And the first capital commitment is ready for document generation
  And the commitment's document was generated before the page was opened
  When I open the first capital commitment's page
  Then the earlier generated document should be listed
  When the commitment's document is generated while the page is open
  Then without reloading, the generated document should be the first row of the Documents list
  And without reloading, the earlier generated document's row should be gone

Scenario: On a page without the owner's Documents list the toast links to the document
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And the first capital commitment is ready for document generation
  When I open the fund's page
  And the commitment's document is generated while the page is open
  Then without reloading, the toast should link to the generated document
  And the toast should tell me to click the document's name to open it

Scenario: The job's toast replaces the "started in the background" notice
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And we Generate Commitment Agreement for the first capital commitment
  Then I should see the "started in the background" notice
  When the commitment's document is generated while the page is open
  Then without reloading, the toast should link to the generated document
  And the "started in the background" notice should be gone

# A job that finishes with errors (ApplicationJob#send_errors_notification) toasts the summary with a
# "Show/Hide Errors" toggle. The toast goes through SafeHtml.toast, which strips id/data-bs-* - a
# Bootstrap collapse button there did nothing (prod bug, 2026-11-18), so it is a <details> toggle now.
Scenario: The error toast's Show/Hide Errors toggles the error list
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  And the first capital commitment is ready for document generation
  When I open the first capital commitment's page
  And the commitment's document generation finishes with an error while the page is open
  Then without reloading, the error toast should say "Document generation completed with 1 errors."
  And the error toast should hide the error details
  When I click "Show/Hide Errors" in the error toast
  Then the error toast should show the error details
  When I click "Show/Hide Errors" in the error toast
  Then the error toast should hide the error details

@rack_test
Scenario: Another company's document row cannot be fetched
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a document belonging to another company
  When I load that document's list row directly
  Then I should not see that document's row
