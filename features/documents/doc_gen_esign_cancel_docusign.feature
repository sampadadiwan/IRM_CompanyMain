@doc_gen @documents @notification
Feature: Investor Statement Generation — cancelling eSign and DocuSign
  Can create a Investor Statement for Capital Commitment

Scenario Outline: Cancel Esign for a document
    Given Im logged in as a user "<user>" for an entity "<entity>"
    Given the user has role "company_admin"
    Given there is an existing investor "entity_type=Family Office"
    Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
    Given there is a fund "name=Test fund8685" for the entity
    And another user is "<given>" fund advisor access to the fund
    And the access right has access "<crud>"
    Given the user has role "<role>"
    Given the fund has capital commitments from each investor
    And each Investor has an approved Investor Kyc
    Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
    Given the template has esigns setup
    And we Generate Commitment Agreement for the first capital commitment
    And the "Commitment Agreement Template2" is successfully generated
    Then when the document is approved
    Then the document has esignatures based on the template
    And the document is partially signed
    And the document esign is cancelled
    Then the document and esign status is cancelled
    Then the document can be resent for esign


    Examples:
    |user	      |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Docusign Esign for a document
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
  Given there is a fund "name=Test fund898" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the esign provider is "Docusign"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Investor Statement Template" of type "Investor Statement Template"
  And we Generate Investor Statement for the first capital commitment
  Then the "Investor Statement Template" is successfully generated
  Then when the document is approved
  And the document has "2" e_signatures by Docusign
  And the document is signed by the docusign signatories
  Then the docusign esign completed document is present

  Examples:
  |user	      |entity                         |role       |given  |should	|access | crud |
  |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Docusign Esign for a document
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
  Given there is a fund "name=Test fund898" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the esign provider is "Docusign"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has a template "Investor Statement Template" of type "Investor Statement Template"
  And we Generate Investor Statement for the first capital commitment
  Then the "Investor Statement Template" is successfully generated
  Then when the document is approved
  And the document is partially signed by Docusign
  And the docusign document esign is cancelled
  Then the docusign document can be resent for esign

  Examples:
  |user	      |entity                         |role       |given  |should	|access | crud |
  |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |
