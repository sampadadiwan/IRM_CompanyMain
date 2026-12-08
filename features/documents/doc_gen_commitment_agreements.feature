@doc_gen @documents @notification
Feature: Investor Statement Generation — commitment agreements and templates
  Can create a Investor Statement for Capital Commitment

Scenario Outline: Generate Commitment Agreement for a Capital Commitment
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
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And we Generate Commitment Agreement for the first capital commitment
  Then the "Commitment Agreement Template2" is successfully generated

  Examples:
  	|user	    |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: No Commitment template for a Capital Commitment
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
    And we Generate All Documents for the first capital commitment
    Then we get the email with error "No templates found"

    Examples:
      |user	    |entity                         |role       |given  |should	|access | crud |
      |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |

Scenario Outline: Only Unapproved Commitment Agreement is replaced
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
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And we Generate Commitment Agreement for the first capital commitment
  Then the "Commitment Agreement Template2" is successfully generated
  Then we Generate Commitment Agreement for the first capital commitment again
  Then the "Commitment Agreement Template2" is successfully generated
  And the original document is replaced
  Then the last generated document is approved
  Then we Generate Commitment Agreement for the first capital commitment again
  Then we get the email with approved document exists error


  Examples:
    |user	    |entity                         |role       |given  |should	|access | crud |email|
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |Approved document already exists for|

Scenario Outline: Footer error in Generating Commitment Agreement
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
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  And we Generate Commitment Agreement for the first capital commitment
  Then the "Commitment Agreement Template2" is successfully generated
  Given the commitment has a corrupted footer for the template
  Then we Generate Commitment Agreement for the first capital commitment with corrupt "header"
  Then we get the email with error "<footer_error>"
  Given the commitment has a corrupted header for the template
  Then we Generate Commitment Agreement for the first capital commitment with corrupt "footer"
  Then we get the email with error "<header_error>"

  Examples:
    |user	    |entity                         |role       |given  |should	|access | crud |email|footer_error|header_error|
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |Approved document already exists for|Error adding Footer:|Error adding Header:|

Scenario Outline: Broken merge field in a template names the specific field in the error email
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
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  Given the template "Commitment Agreement Template2" has a corrupted merge field
  And we Generate Commitment Agreement for the first capital commitment
  Then we get the email with error "<merge_field_error>"
  And we get the email with error "<broken_field>"

  Examples:
    |user	    |entity                         |role       |given  |should	|access | crud |merge_field_error|broken_field|
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |Error evaluating template field|investor_kyc.full_name.gsub|

Scenario Outline: Check header footer and append documents merging in Generating Commitment Agreement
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
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  Given the template "Commitment Agreement Template2" has attrs "template_docs_to_append=image doc"
  Given the KYC associated with the commitment has the document "image doc" with file "merge test image.jpeg"
  Given the commitment has document "Commitment Agreement Template2 Header" with file "CapHive - CERTIFICATE OF INCORPORATION.PDF"
  And the commitment has document "Commitment Agreement Template2 Header" with file "CapHive - GST Certificate.pdf"
  And the commitment has document "Commitment Agreement Template2 Footer" with file "TEST DOC 3 - 24 Oct 25 - 2.pdf"
  And the commitment has document "Commitment Agreement Template2 Footer" with file "pdf sample with images.pdf"
  And we Generate Commitment Agreement for the first capital commitment
  Then the "Commitment Agreement Template2" is successfully generated
  # from CapHive - CERTIFICATE OF INCORPORATION.PDF
  And the document should contain the text "This certificate only evidences incorporation of the company on the basis of documents"
  # from CapHive - GST Certificate.pdf
  And the document should contain the text "The registration certificate is required to be prominently displayed at all places of business in the State"
  # from pdf sample with images text
  And the document should contain the text "Adobe Acrobat PDF Files"
  # from TEST DOC 3 - 24 Oct 25 - 2.pdf
  And the document should contain the text "Total Commitment Amount (In Words)"
  # from Commitment Agreement Template2
  And the document should contain the text "THIS CONTRIBUTION AGREEMENT (hereinafter referred to as this “Agreement”)"
  # from merge test image.jpeg
  And the document should contain an image with dimensions 1200x800

  Examples:
    |user	    |entity                         |role       |given  |should	|access | crud |email|
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |Approved document already exists for|

  Scenario Outline: Generate document from funds template
    Given Im logged in as a user "<user>" for an entity "<entity>"
    Given the user has role "company_admin"
    Given there is an existing investor "entity_type=Family Office"
    Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor555"
    Given there is a fund "name=Test fund868" for the entity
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


    Examples:
    |user	      |entity                         |role       |given  |should	|access | crud |
    |  	        |entity_type=Investment Fund  |investor   |yes   |true   |show,edit,update,destroy     | create,read,update,destroy |
