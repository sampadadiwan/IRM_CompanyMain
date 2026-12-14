@kyc
Feature: An investor advisor fills an investor's KYC from documents and sends it to the fund
  As an investor advisor acting for an investor
  I want to upload the investor's documents, review what was read off them, and send the KYC to the fund
  So that the investor does not have to fill the KYC, and the fund sees what the document check found

  # The whole journey through the real screens; only the LLM is faked (it answers by prompt, see the steps file).
  # Design: docs/kyc_doc_extractor/extract_before_form_verify_on_save.md
  # Jobs run inline in tests, so reading the documents and checking them have finished when the next page loads.

  Background:
    Given Im logged in as a user "first_name=FundAdmin;email=fundadmin@advisorkyc.example" for an entity "name=AdvisorKycFund;entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is an existing investor "name=AdvisedInvestor" with "1" users
    And there is a fund "name=Advised Fund" for the entity
    And there is a KYC form type "IndividualKyc" for the entity with file custom fields:
      | label |
      | CML   |
    And the entity has kyc_doc_first_wizard enabled
    And the KYC doc extractor reads, validates and cross-checks the PAN, address and CML documents
    And the investor has a blank KYC for their commitment to the fund
    And the fund admin adds the advisor "asha@wealthdesk.example" to the commitment
    And the email queue is cleared

  # Happy path: every document is what its label says, the CML shows the same PAN and the address proof is recent
  Scenario: The documents are clean and the advisor sends the KYC to the fund
    Given the advisor's documents are in order
    When the advisor "asha@wealthdesk.example" logs in and switches to "AdvisedInvestor"
    And the advisor opens Advisor KYC Status on their dashboard
    # Nothing read yet: no extraction columns
    Then the Advisor KYC Status report has exactly these columns and values:
      | Advisor Entity         | Wealth Desk             |
      | Advisor Name           | Asha Rao                |
      | Stakeholder            | AdvisedInvestor         |
      | Investing Entity       | AdvisedInvestor         |
      | Folio                  | A-101                   |
      | Fund Name              | Advised Fund            |
      | Commitment Amount      | ₹25,00,000.00           |
      | KYC Status             | Link sent               |
      | KYC Agent Check Status | Pending                 |
      | Agent Result           | —                       |
      | KYC Type               | Individual              |
      | KYC Link Sent On       | 01/12/2026              |
      | KYC Submitted On       | —                       |
      | KYC Expiry Date        | 31/12/2099              |
      | Advisor Email          | asha@wealthdesk.example |
    When the advisor opens the investor's KYC from the KYC list and presses Edit
    And the advisor uploads the PAN, address proof and CML and continues to the form
    Then the KYC form is filled with what was read off the documents
    When the advisor completes the rest of the KYC form
    And I click "Submit KYC"
    Then the "Send To Fund?" popup is open
    And the investor kyc submission_status should be "draft_saved"
    And the popup's "Send To Fund" button is disabled
    When I tick the send confirmation
    And I press "Send To Fund" in the open popup
    Then I should see "KYC sent to the fund"
    And the document check bar says "Sent to the fund on"
    And the investor kyc submission_status should be "completed"
    And the KYC is saved with what was read off the documents
    And the send is recorded for the advisor "asha@wealthdesk.example" with the issues ""
    And the advisor can no longer edit the KYC
    When the advisor opens Advisor KYC Status on their dashboard
    Then the Advisor KYC Status report has exactly these columns and values:
      | Advisor Entity         | Wealth Desk             |
      | Advisor Name           | Asha Rao                |
      | Stakeholder            | AdvisedInvestor         |
      | Investing Entity       | AdvisedInvestor         |
      | Folio                  | A-101                   |
      | Fund Name              | Advised Fund            |
      | Commitment Amount      | ₹25,00,000.00           |
      | KYC Status             | Completed               |
      | KYC Agent Check Status | Pending                 |
      | Document Extraction    | No Issues               |
      | Agent Result           | —                       |
      | Extraction To Review   | —                       |
      | Extraction Counts      | 1 verified, 5 extracted |
      | Last Extracted On      | today                   |
      | KYC Type               | Individual              |
      | KYC Link Sent On       | 01/12/2026              |
      | KYC Submitted On       | today                   |
      | KYC Expiry Date        | 31/12/2099              |
      | Advisor Email          | asha@wealthdesk.example |
    When I log out
    And I log in with email "fundadmin@advisorkyc.example"
    Then the fund admin receives a KYC submission notification email
    When I open the KYC page as the fund admin
    Then the document check bar says "Sent to the fund on"
    # The fund's own report also says whether the advisor's access is approved
    When I open Advisor KYC Status from the fund's Reports menu
    Then the Advisor KYC Status report has exactly these columns and values:
      | Advisor Entity         | Wealth Desk             |
      | Advisor Name           | Asha Rao                |
      | Stakeholder            | AdvisedInvestor         |
      | Investing Entity       | AdvisedInvestor         |
      | Folio                  | A-101                   |
      | Fund Name              | Advised Fund            |
      | Commitment Amount      | ₹25,00,000.00           |
      | KYC Status             | Completed               |
      | KYC Agent Check Status | Pending                 |
      | Document Extraction    | No Issues               |
      | Agent Result           | —                       |
      | Extraction To Review   | —                       |
      | Extraction Counts      | 1 verified, 5 extracted |
      | Last Extracted On      | today                   |
      | Access Approved        | Yes                     |
      | KYC Type               | Individual              |
      | KYC Link Sent On       | 01/12/2026              |
      | KYC Submitted On       | today                   |
      | KYC Expiry Date        | 31/12/2099              |
      | Advisor Email          | asha@wealthdesk.example |

  # Error path: one issue of each kind — the CML is another document (Invalid Doc), it shows another PAN (Mismatch)
  # and the address proof is too old (Stale Doc). Sending needs the tick AND the typed "confirm", and the fund sees
  # what the advisor acknowledged
  Scenario: The documents have issues and the advisor sends the KYC anyway
    Given the advisor's documents have a wrong CML showing the PAN "ZZZZZ9999Z" and an old address proof
    When the advisor "asha@wealthdesk.example" logs in and switches to "AdvisedInvestor"
    And the advisor opens the investor's KYC from the KYC list and presses Edit
    And the advisor uploads the PAN, address proof and CML and continues to the form
    Then the KYC form is filled with what was read off the documents
    When the advisor completes the rest of the KYC form
    And I click "Submit KYC"
    Then the "Before you send your KYC" popup is open
    And the open popup lists:
      | Invalid Doc — CML does not look like the CML |
      | Mismatch — PAN does not match CML            |
      | Stale Doc — Upload Address Proof             |
    And the investor kyc submission_status should be "draft_saved"
    When I press "Send anyway…" in the open popup
    Then the "Send To Fund anyway?" popup is open
    When I tick the send confirmation
    Then the popup's "Send To Fund anyway" button is disabled
    When I type "confirm" in the send confirmation
    And I press "Send To Fund anyway" in the open popup
    Then I should see "KYC sent to the fund"
    And the investor kyc submission_status should be "completed"
    And the send is recorded for the advisor "asha@wealthdesk.example" with the issues "Invalid Doc: CML, Mismatch: PAN, Stale Doc: Upload Address Proof"
    And the advisor can no longer edit the KYC
    When the advisor opens Advisor KYC Status on their dashboard
    Then the Advisor KYC Status report has exactly these columns and values:
      | Advisor Entity         | Wealth Desk                                                      |
      | Advisor Name           | Asha Rao                                                         |
      | Stakeholder            | AdvisedInvestor                                                  |
      | Investing Entity       | AdvisedInvestor                                                  |
      | Folio                  | A-101                                                            |
      | Fund Name              | Advised Fund                                                     |
      | Commitment Amount      | ₹25,00,000.00                                                    |
      | KYC Status             | Completed                                                        |
      | KYC Agent Check Status | Pending                                                          |
      | Document Extraction    | Invalid Doc                                                      |
      | Agent Result           | —                                                                |
      | Extraction To Review   | Invalid Doc: CML; Mismatch: PAN; Stale Doc: Upload Address Proof |
      | Extraction Counts      | 1 invalid doc, 1 mismatch, 1 stale doc, 2 extracted              |
      | Last Extracted On      | today                                                            |
      | KYC Type               | Individual                                                       |
      | KYC Link Sent On       | 01/12/2026                                                       |
      | KYC Submitted On       | today                                                            |
      | KYC Expiry Date        | 31/12/2099                                                       |
      | Advisor Email          | asha@wealthdesk.example                                          |
    When I log out
    And I log in with email "fundadmin@advisorkyc.example"
    Then the fund admin receives a KYC submission notification email
    When I open the KYC page as the fund admin
    Then the document check bar says "with 3 acknowledged issues: Invalid Doc: CML · Mismatch: PAN · Stale Doc: Upload Address Proof"
    When I press View details on the document check bar
    And I click the "Mismatches" badge pill
    Then the Extraction Report's mismatches show the PAN "ABCDE1234F" against the CML's "ZZZZZ9999Z"
    # The fund's own report also says whether the advisor's access is approved
    When I open Advisor KYC Status from the fund's Reports menu
    Then the Advisor KYC Status report has exactly these columns and values:
      | Advisor Entity         | Wealth Desk                                                      |
      | Advisor Name           | Asha Rao                                                         |
      | Stakeholder            | AdvisedInvestor                                                  |
      | Investing Entity       | AdvisedInvestor                                                  |
      | Folio                  | A-101                                                            |
      | Fund Name              | Advised Fund                                                     |
      | Commitment Amount      | ₹25,00,000.00                                                    |
      | KYC Status             | Completed                                                        |
      | KYC Agent Check Status | Pending                                                          |
      | Document Extraction    | Invalid Doc                                                      |
      | Agent Result           | —                                                                |
      | Extraction To Review   | Invalid Doc: CML; Mismatch: PAN; Stale Doc: Upload Address Proof |
      | Extraction Counts      | 1 invalid doc, 1 mismatch, 1 stale doc, 2 extracted              |
      | Last Extracted On      | today                                                            |
      | Access Approved        | Yes                                                              |
      | KYC Type               | Individual                                                       |
      | KYC Link Sent On       | 01/12/2026                                                       |
      | KYC Submitted On       | today                                                            |
      | KYC Expiry Date        | 31/12/2099                                                       |
      | Advisor Email          | asha@wealthdesk.example                                          |
