Feature: Generated document names from the template's document name pattern
  A template's "document_name_pattern" custom field (Document form type, shown only while
  "Template" is on) names the documents generated from it - see GeneratedDocumentName.
  Without a pattern, or with an invalid one, the name stays the default.

Scenario: Without the field, turning on Template explains how to set it up
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund" for the entity
  When I open the new template form for the fund
  Then the document name pattern help should be hidden
  When I turn on the document's Template toggle
  Then the document name pattern help should offer to set up document naming
  When I turn off the document's Template toggle
  Then the document name pattern help should be hidden

Scenario: One click sets up document naming without leaving the template
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  When I open the edit form of the template "Commitment Agreement Template2"
  Then the document name pattern help should offer to set up document naming
  When I click "Set up document naming" in the document name pattern help
  Then the document name pattern field should appear without a page reload
  And the firm's Document custom form should have the document name pattern field shown only on templates
  When I enter the document name pattern "{folio_id} - {investor} - {template}" and save
  Then the template "Commitment Agreement Template2" should have the document name pattern "{folio_id} - {investor} - {template}"

Scenario: The document name pattern field shows only on templates
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund" for the entity
  And the entity's documents have a "document_name_pattern" field shown only on templates
  When I open the new template form for the fund
  Then the document name pattern field should be hidden
  When I turn on the document's Template toggle
  Then the document name pattern field should be visible
  And the document name pattern help should list the tokens
  And I can hide and show the document name pattern tokens
  When I turn off the document's Template toggle
  Then the document name pattern field should be hidden

Scenario: A commitment agreement is named by its template's pattern
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And the template "Commitment Agreement Template2" has the document name pattern "{folio_id} - {investor} - {template} ({fund})"
  And the first capital commitment is ready for document generation
  When the commitment's document is generated
  Then the generated commitment document should be named "{folio_id} - {investor} - Commitment Agreement Template2 (Test fund)"

Scenario: An invalid pattern falls back to the default name
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And the template "Commitment Agreement Template2" has the document name pattern "{call_name} - {investor}"
  And the first capital commitment is ready for document generation
  When the commitment's document is generated
  Then the generated commitment document should have the default name

Scenario: Regenerating with a pattern replaces the earlier document
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And the template "Commitment Agreement Template2" has the document name pattern "{investor} {template}"
  And the first capital commitment is ready for document generation
  When the commitment's document is generated
  And the commitment's document is generated
  Then the commitment should have only one document named "{investor} Commitment Agreement Template2"

Scenario: An investor statement pattern can use the statement dates
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "2" capital call
  Given the capital calls are approved
  Given the fund has a template "Commitment level Investor Statement" of type "Investor Statement Template"
  And the template "Commitment level Investor Statement" has the document name pattern "{template} {investor} {folio_id} {start_date} to {end_date:%d %b %Y}"
  And we Generate Investor Statement for the first capital commitment
  Then the "Commitment level Investor Statement" is successfully generated
  And the generated commitment document should be named "Commitment level Investor Statement {investor} {folio_id} 2020-01-01 to 01 Jan 2021"

Scenario: A call notice is named by its template's pattern
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "1" capital call
  Given the capital calls are approved
  Given the fund has capital call template
  And the template "Call Doc" has the document name pattern "{call_name} - {folio_id} - {investor}"
  When the call notice is generated for the first remittance
  Then the generated call notice should be named "{call_name} - {folio_id} - {investor}"

Scenario: A distribution notice is named by its template's pattern
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "1" capital distribution
  Given the capital distributions are approved
  Given the fund has a distribution template "Distribution Template"
  And the template "Distribution Template" has the document name pattern "{distribution_name} - {folio_id}"
  When the distribution notice is generated for the first payment
  Then the generated distribution notice should be named "{distribution_name} - {folio_id}"
