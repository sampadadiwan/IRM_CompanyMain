@import
Feature: Notification Topics in the Stakeholder Users and Investor Advisors imports
  The "Notification Topics" column sets the imported user's topics (InvestorAccess#tag_list): comma
  separated, any case, saved with the canonical spelling. Blank means every topic. An unknown topic fails
  only its own row - a user with topics set gets only those, so a typo would quietly cut them off.

Background:
  Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Topic Fund" for the entity
  Given my firm has the stakeholders "Topic Inv, Other Inv"

Scenario: Stakeholder Users import sets the topics, and an unknown topic fails only its row
  Given a "InvestorAccess" import sheet with the rows
    | Stakeholder | First Name | Last Name | Email               | Email Enabled | Cc | Country Code | Phone      | WhatsApp Enabled | Approved | Notification Topics |
    | Topic Inv   | Com        | Mit       | commit@example.com  | Yes           |    | 91           | 9999999991 | No               | Yes      | commitment, kyc     |
    | Topic Inv   | All        | Topics    | all@example.com     | Yes           |    | 91           | 9999999992 | No               | Yes      |                     |
    | Other Inv   | Ty         | Po        | typo@example.com    | Yes           |    | 91           | 9999999993 | No               | Yes      | Comitment           |
  When the "InvestorAccess" sheet is imported
  Then the onboarding import should have imported 2 rows and failed 1
  And "commit@example.com" on "Topic Inv" should have the notification topics "Commitment, KYC"
  And "all@example.com" on "Topic Inv" should have no notification topics
  And onboarding import row 4 should be reported with "Unknown notification topic 'Comitment'"
  And "Other Inv" should have no user "typo@example.com"

Scenario: A sheet made before the Notification Topics column still imports
  Given a "InvestorAccess" import sheet with the rows
    | Stakeholder | First Name | Last Name | Email             | Email Enabled | Cc | Country Code | Phone      | WhatsApp Enabled | Approved |
    | Topic Inv   | Old        | Sheet     | old@example.com   | Yes           |    | 91           | 9999999994 | No               | Yes      |
  When the "InvestorAccess" sheet is imported
  Then the onboarding import should have imported 1 row and failed 0
  And "old@example.com" on "Topic Inv" should have no notification topics

Scenario: Investor Advisors import sets the topics on the advisor's access to the stakeholder
  Given a "InvestorAdvisor" import sheet with the rows
    | Email               | Stakeholder | Add To | Name       | Advisor Entity | First Name | Last Name | Allowed Roles | Notification Topics |
    | adv1@example.com    | Topic Inv   | Fund   | Topic Fund | Adv Firm One   | Ad         | One       | investor      | Commitment          |
    | adv2@example.com    | Other Inv   | Fund   | Topic Fund | Adv Firm Two   | Ad         | Two       | investor      | Comitment           |
    | adv3@example.com    | Other Inv   |        |            | Adv Firm Three | Ad         | Three     | investor      | Commitment          |
  When the "InvestorAdvisor" sheet is imported
  Then the onboarding import should have imported 1 row and failed 2
  And "adv1@example.com" on "Topic Inv" should have the notification topics "Commitment"
  And onboarding import row 3 should be reported with "Unknown notification topic 'Comitment'"
  And onboarding import row 4 should be reported with "Notification Topics need 'Add To' and 'Name'"
  And there should be no investor advisor "adv2@example.com"
  And there should be no investor advisor "adv3@example.com"
