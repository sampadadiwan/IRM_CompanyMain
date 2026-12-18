@notification
Feature: Commitment notification topic
  A stakeholder user's Notification Topics (InvestorAccess#tag_list) say which emails they get: blank means
  every topic, otherwise only the topics listed. "Commitment" covers the documents on a commitment (the
  commitment agreement, sent with Send or emailed on upload) and fund notices sent once per commitment.

  Why: a firm wants e.g. only the investor (set to "Commitment") to receive the commitment agreement, not
  the accountant who is set to "CapitalCall" for the call notices.

  Example used below - one stakeholder with three approved contacts:
    contact 1: no topics             -> gets everything, as before
    contact 2: "Commitment, KYC"     -> gets the commitment emails
    contact 3: "CapitalCall"         -> no longer gets the commitment emails

Background:
  Given there is a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "3" users
  Given there is a fund "name=Topic Fund" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And the stakeholder's contacts are set to the notification topics
    | topics          |
    |                 |
    | Commitment, KYC |
    | CapitalCall     |

@rack_test
Scenario: A commitment document sent with Send reaches only contacts subscribed to Commitment
  Given the first commitment has an investor kyc with full_name "Topic Investor" and folio_id "FOLIO-T1"
  And there is a document "Commitment Agreement" owned by the commitment with file "CapHive - GST Certificate.pdf"
  Given there is a Custom Notification with commitment placeholders for the entity
  Then the commitment document's "who gets emailed" list should be the contacts set to "", "Commitment, KYC"
  When the commitment document is sent using that Custom Notification
  Then the email "Commitment Document with Placeholders" should reach only the contacts set to "", "Commitment, KYC"

@rack_test
Scenario: A per-commitment fund notice reaches only contacts subscribed to Commitment
  Given there is an adhoc custom notification for the fund with subject "Q4 Update"
  When the adhoc notification is triggered for all commitments
  Then the email "Q4 Update" should reach only the contacts set to "", "Commitment, KYC"

@rack_test
Scenario: The per-KYC fund notice is not filtered by the Commitment topic
  Given the first commitment has an investor kyc with full_name "Topic Investor" and folio_id "FOLIO-T1"
  And the fund has an ad-hoc KYC notification "Please finish your KYC"
  When the adhoc notification is triggered for all investor kycs
  Then the email "Please finish your KYC" should reach only the contacts set to "", "Commitment, KYC", "CapitalCall"

Scenario: Commitment is offered in the topics list
  Then the notification topics offered should include "Commitment"
