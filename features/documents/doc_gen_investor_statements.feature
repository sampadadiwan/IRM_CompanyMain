@doc_gen @documents @notification
Feature: Investor Statement Generation — investor statements
  Can create a Investor Statement for Capital Commitment

Scenario Outline: Generate Investor Statement for a Capital Commitment
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor"
  Given there is a fund "name=Test fund" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "2" capital call
  Given the capital calls are approved
  Given the fund has "2" capital distribution
  Given the capital distributions are approved
  Given the fund has a template "Commitment level Investor Statement" of type "Investor Statement Template"
  And we Generate Investor Statement for the first capital commitment
  Then the "Commitment level Investor Statement" is successfully generated

  Examples:
  	|user	    |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Generated Investor Statement must have templates permssions
    Given Im logged in as a user "<user>" for an entity "<entity>"
    Given the user has role "company_admin"
    Given there is an existing investor "entity_type=Family Office"
    Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor"
    Given there is a fund "name=Test fund" for the entity
    And another user is "<given>" fund advisor access to the fund
    And the access right has access "<crud>"
    Given the user has role "<role>"
    Given the fund has capital commitments from each investor
    And each Investor has an approved Investor Kyc
    Given the fund has "2" capital call
    Given the capital calls are approved
    Given the fund has "2" capital distribution
    Given the capital distributions are approved
    Given the fund has a template "Commitment level Investor Statement" of type "Investor Statement Template"
    And the template has permissions "<permissions>"
    And we Generate Investor Statement for the first capital commitment
    Then the "Commitment level Investor Statement" is successfully generated
    And the generated Investor Statement has permissions "<permissions>"

    Examples:
      |user	    |entity                         |role       |given  |should	|access | crud | permissions |
      |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |printing=true;orignal=true;download=true|
      |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |printing=true;orignal=false;download=true|
      |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |printing=false;orignal=true;download=false|

Scenario Outline: Unapproved Investor Statement is replaced for a Capital Commitment
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor"
  Given there is a fund "name=Test fund" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "2" capital call
  Given the capital calls are approved
  Given the fund has "2" capital distribution
  Given the capital distributions are approved
  Given the fund has a template "Commitment level Investor Statement" of type "Investor Statement Template"
  And we Generate Investor Statement for the first capital commitment
  Then the "Commitment level Investor Statement" is successfully generated
  And we Generate Investor Statement for the first capital commitment again
  Then the "Commitment level Investor Statement" is successfully generated
  And the unapproved Investor Statement is replaced
  Given the generated Investor Statement is approved
  Then we Generate Investor Statement for the first capital commitment again
  Then we get the email with approved document exists error
  Then we Generate Investor Statement for the first capital commitment with different time
  Then the "Commitment level Investor Statement" is successfully generated

  Examples:
    |user	    |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Generate Investor Statement duplicate emails
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
  Given there is a fund "name=Test fund898;esign_emails=abcg@demo.com" for the entity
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
  Given the first capital commitment has params "esign_emails=abcg@demo.com,xyz@demo.com"
  Given the template has esignatures "investor_signatories,fund_signatories,other:xyz@demo.com,other:mnop@demo.com"
  Then The document generation fails with error "E signatures contain duplicate emails: abcg@demo.com, xyz@demo.com"

  Examples:
  	|user	    |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Generated Investor Statement has as_of set to the statement end date
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor"
  Given there is a fund "name=Test fund" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "2" capital call
  Given the capital calls are approved
  Given the fund has "2" capital distribution
  Given the capital distributions are approved
  Given the fund has a template "Commitment level Investor Statement" of type "Investor Statement Template"
  And we Generate Investor Statement for the first capital commitment
  Then the "Commitment level Investor Statement" is successfully generated
  And the generated investor statement has as_of equal to end date

  Examples:
    |user      |entity                       |role     |given |access                       | crud                       |
    |          |entity_type=Investment Fund  |investor |yes   |show,edit,update,destroy     | create,read,update,destroy |
