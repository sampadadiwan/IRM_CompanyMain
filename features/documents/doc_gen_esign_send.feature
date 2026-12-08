@doc_gen @documents @notification
Feature: Investor Statement Generation — sending for eSign
  Can create a Investor Statement for Capital Commitment


Scenario Outline: Send Generated Investor Statement for Esign
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
  Given there is a fund "name=Test fund898" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "2" capital call
  Given the capital calls are approved
  Given the fund has "2" capital distribution
  Given the capital distributions are approved
  Given the fund has a template "Investor Statement Template" of type "Investor Statement Template"
  And we Generate Investor Statement for the first capital commitment
  Then the "Investor Statement Template" is successfully generated
  Then when the document is approved
  And the document has "2" e_signatures
  And the document is signed by the signatories
  Then the esign log is present
  Then the esign completed document is present


  Examples:
  	|user	    |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Send Generated Investor Statement for Esign with status requested
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
  Given there is a fund "name=Test fund895" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "2" capital call
  Given the capital calls are approved
  Given the fund has "2" capital distribution
  Given the capital distributions are approved
  Given the fund has a template "Investor Statement Template" of type "Investor Statement Template"
  And we Generate Investor Statement for the first capital commitment
  Then the "Investor Statement Template" is successfully generated
  Then when the document is approved
  And the document has "2" e_signatures with status "requested"
  And the document is signed by the signatories
  Then the esign completed document is present


  Examples:
  	|user	    |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Send Generated Investor Statement for Esign with status empty
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
  Given there is a fund "name=Test fund838" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "2" capital call
  Given the capital calls are approved
  Given the fund has "2" capital distribution
  Given the capital distributions are approved
  Given the fund has a template "Investor Statement Template" of type "Investor Statement Template"
  And we Generate Investor Statement for the first capital commitment
  Then the "Investor Statement Template" is successfully generated
  Then when the document is approved
  And the document has "2" e_signatures with status ""
  And the document is signed by the signatories
  Then the esign completed document is present


  Examples:
  	|user	    |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Send Generated Investor Statement for Esign with callbacks
    Given Im logged in as a user "<user>" for an entity "<entity>"
    Given the user has role "company_admin"
    Given there is an existing investor "entity_type=Family Office"
    Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
    Given there is a fund "name=Test fund828" for the entity
    And another user is "<given>" fund advisor access to the fund
    And the access right has access "<crud>"
    Given the user has role "<role>"
    Given the fund has capital commitments from each investor
    And each Investor has an approved Investor Kyc
    Given the fund has "2" capital call
    Given the capital calls are approved
    Given the fund has "2" capital distribution
    Given the capital distributions are approved
    Given the fund has a template "Investor Statement Template" of type "Investor Statement Template"
    And we Generate Investor Statement for the first capital commitment
    Then the "Investor Statement Template" is successfully generated
    Then when the document is approved
    And the document has "2" e_signatures
    And the document get digio callbacks
    Then the esign completed document is present


    Examples:
      |user	    |entity                         |role       |given  |should	|access | crud |
      |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |
