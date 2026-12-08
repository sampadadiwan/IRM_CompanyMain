@documents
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

# A pattern saved before patterns were checked on save (or written around the form) is still caught at generation
Scenario: An invalid pattern falls back to the default name
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And the template "Commitment Agreement Template2" has the unchecked document name pattern "{call_name} - {investor}"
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

# Which tokens each type of document gets: the record it is attached to plus what its generator passes.
# A token that does not apply leaves the document with its default name.
Scenario: Each type of document gets only the tokens that apply to it
  Then document name patterns should resolve like this:
    | document                       | pattern                                     | name                               |
    | commitment agreement           | {template} {fund} {investor} {folio_id}     | Tpl Alpha Fund Asha Rao F-1        |
    | commitment agreement           | {template} {as_of}                          | (default name)                     |
    | commitment agreement           | {template} {start_date}                     | (default name)                     |
    | commitment-level statement     | {folio_id} {start_date} to {end_date:%d %b %Y} | F-1 2026-01-01 to 31 Mar 2026   |
    | commitment-level statement     | {fund} {as_of}                              | Alpha Fund 2026-03-31              |
    | KYC-level statement            | {investor} {start_date} to {end_date}       | Asha Rao 2026-01-01 to 2026-03-31  |
    | KYC-level statement            | {investor} {folio_id}                       | (default name)                     |
    | KYC-level statement            | {fund} {investor}                           | (default name)                     |
    | KYC-level statement            | {investor}                                  | Asha Rao 2026-01-01 to 2026-03-31  |
    | call notice                    | {call_name} {folio_id} {investor} {as_of}   | Call 1 F-1 Asha Rao 2026-02-01     |
    | call notice                    | {distribution_name}                         | (default name)                     |
    | call notice                    | {start_date}                                | (default name)                     |
    | distribution notice            | {distribution_name} {fund} {folio_id}       | Dist 1 Alpha Fund F-1              |
    | distribution notice            | {call_name}                                 | (default name)                     |
    | fund document for a period     | {fund} {start_date} to {end_date}           | Alpha Fund 2026-01-01 to 2026-03-31 |
    | fund document for a period     | {fund} {investor}                           | (default name)                     |
    | fund document without a period | {fund} {as_of}                              | (default name)                     |
    | portfolio report               | {company} {start_date} to {end_date}        | Ace Limited 2026-01-01 to 2026-03-31 |
    | portfolio report               | {investor}                                  | (default name)                     |
    | portfolio report               | {company}                                   | Ace Limited 2026-01-01 to 2026-03-31 |
    | portfolio report               | {fund}                                      | (default name)                     |

# FundDocGenerator itself, end to end: it used to raise on undefined locals before reaching the name
Scenario: A fund document generated for a period can use the period's dates
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  Given the fund has a "Fund Template" template "Fund Report" from "FundDocVariables.docx"
  And the template "Fund Report" has the document name pattern "{template} {fund} {start_date} to {end_date:%d %b %Y}"
  When the fund document is generated from "Fund Report" for "2026-01-01" to "2026-03-31"
  Then the fund should have a generated document named "Fund Report Test fund 2026-01-01 to 31 Mar 2026"

Scenario Outline: The token list follows the template's type
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund" for the entity
  And the entity's documents have a "document_name_pattern" field shown only on templates
  Given the fund has a "<tag>" template "Some Template"
  When I open the edit form of that template
  Then the document name pattern tokens should be exactly "<tokens>"

  Examples:
    | tag                         | tokens                                                                   |
    | Commitment Template         | {template}, {fund}, {investor}, {folio_id}                               |
    | Investor Statement Template | {template}, {fund}, {investor}, {folio_id}, {start_date}, {end_date}, {as_of} |
    | Call Template               | {template}, {fund}, {investor}, {folio_id}, {as_of}, {call_name}         |
    | Distribution Template       | {template}, {fund}, {investor}, {folio_id}, {as_of}, {distribution_name} |
    | Fund Template               | {template}, {fund}, {start_date}, {end_date}, {as_of}                    |

Scenario: A template whose type the form cannot tell lists every token with where it works
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund" for the entity
  And the entity's documents have a "document_name_pattern" field shown only on templates
  Given the fund has a "Other Template" template "Some Template"
  When I open the edit form of that template
  Then the document name pattern tokens should list every token with where it works

Scenario Outline: Templates whose documents keep their built-in names say the pattern does not apply
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has a "<tag>" template "Some Template"
  When I open the edit form of that template
  Then the document name pattern help should say the pattern does not apply

  Examples:
    | tag                        |
    | Contract Note Template     |
    | Redemption Advice Template |
    | Offer Template             |

# The pattern is checked when the template is saved, against the tokens of its type
Scenario Outline: A pattern that cannot work on the template's type is refused on save
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund" for the entity
  And the entity's documents have a "document_name_pattern" field shown only on templates
  Given the fund has a "<tag>" template "Some Template"
  When I open the edit form of that template
  And I enter the document name pattern "<pattern>" and try to save
  Then I should see the document name pattern error "<error>"
  And the template "Some Template" should have no document name pattern

  Examples:
    | tag                         | pattern                 | error                                                         |
    | Call Template               | {folio_id} {bogus}      | {bogus} is not a token                                        |
    | Call Template               | {company}               | {company} does not work on call notices                       |
    | Commitment Template         | {investor:%Y}           | {investor} does not take a format                             |
    | Investor Statement Template | {investor} - {template} | Investor statements are generated per period - include {start_date}, {end_date} or {as_of} |

# A bulk run warns once about a pattern that cannot be filled in, not once per document
Scenario: An unusable pattern warns once for the whole run
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "1" capital call
  Given the capital calls are approved
  Given the fund has capital call template
  And the template "Call Doc" has the unchecked document name pattern "{company} - {folio_id}"
  And document generation alerts are recorded
  When the call notices are generated for the first 2 remittances
  Then those call notices should have their default names
  And I should have been warned once about the document name pattern

# The token list follows the "Document For" tag as it is picked, keeping what was typed
Scenario: Changing the template's tag reloads the token list
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund" for the entity
  And the entity's documents have a "document_name_pattern" field shown only on templates
  When I open the new template form for the fund
  And I turn on the document's Template toggle
  Then the document name pattern tokens should list every token with where it works
  When I pick "Call Template" as the document's tag
  Then the document name pattern tokens should be exactly "{template}, {fund}, {investor}, {folio_id}, {as_of}, {call_name}"
  When I type the document name pattern "{folio_id} - {investor}"
  And I pick "Distribution Template" as the document's tag
  Then the document name pattern tokens should be exactly "{template}, {fund}, {investor}, {folio_id}, {as_of}, {distribution_name}"
  And the document name pattern input should contain "{folio_id} - {investor}"

