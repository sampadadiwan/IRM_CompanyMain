@notification @core @import
Feature: CustomNotifications — KYC notifications and previews
  Test behavior of the Custom Notifications


@rack_test
Scenario Outline: KYC Notifications - not investor_user
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "name=Investor 1" with "1" users
  Given there is a custom notification "<custom_notification_new>" in place for the KYC 
  Given there is a custom notification "<custom_notification_reminder>" in place for the KYC 
  Given a InvestorKyc is created with details "<kyc>" by "<investor_user>"
  And notification should be sent "<kyc_form_sent>" to the investor for "<custom_notification_new>"
  And notification should be sent "false" to the user for "<custom_notification_update>"
  Given the kyc reminder is sent to the investor
  And notification should be sent "true" to the investor for "<custom_notification_reminder>"


  Examples:
    |kyc_form_sent| kyc                                     | investor_user | custom_notification_new|custom_notification_update|custom_notification_reminder|
    |true         | PAN=ABCD9870;send_kyc_form_to_user=true | false         |  subject=KYC New 1;email_method=notify_kyc_required | subject=KYC Updated 1;email_method=notify_kyc_updated | subject=KYC Reminder 1;email_method=kyc_required_reminder |
    |true         | PAN=ABCD9876;send_kyc_form_to_user=true| false          |  subject=KYC New 2;email_method=notify_kyc_required | subject=KYC Updated 2;email_method=notify_kyc_updated | subject=KYC Reminder 1;email_method=kyc_required_reminder |


@rack_test
Scenario Outline: KYC Notifications - investor_user
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "name=Investor 1" with "1" users
  Given there is a custom notification "<custom_notification_update>" in place for the KYC 
  Given there is a custom notification "<custom_notification_reminder>" in place for the KYC 
  Given a InvestorKyc is created with details "<kyc>" by "<investor_user>"
  And notification should be sent "false" to the investor for "<custom_notification_new>"
  And notification should be sent "true" to the user for "<custom_notification_update>"

  Examples:
    |kyc_form_sent| kyc                                     | investor_user | custom_notification_new|custom_notification_update|custom_notification_reminder|
    |true         | PAN=ABCD9870;send_kyc_form_to_user=true | true         | subject=KYC New 1;email_method=notify_kyc_required | subject=KYC Updated 1;email_method=notify_kyc_updated | subject=KYC Reminder 1;email_method=kyc_required_reminder |
    |true         | PAN=ABCD9876;send_kyc_form_to_user=true| true          | subject=KYC New 2;email_method=notify_kyc_required | subject=KYC Updated 2;email_method=notify_kyc_updated | subject=KYC Reminder 1;email_method=kyc_required_reminder |

@rack_test
Scenario Outline: KYC notification placeholder substitution
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "name=Investor 1" with "1" users
  Given there is a custom notification with placeholders for the KYC with subject "<subject>" and email_method "notify_kyc_required"
  Given a InvestorKyc is created with details "PAN=KYC1234;send_kyc_form_to_user=true" by "false"
  Then the KYC notification placeholders are resolved correctly for "notify_kyc_required"

  Examples:
    | subject |
    | KYC Placeholder Test |


@notification @rack_test
Scenario: Preview button on a custom notification shows the rendered email for the first available record
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is a fund "name=SAAS Fund" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  Given there is an adhoc custom notification for the fund with subject "Q4 Update"
  Given I visit the custom notification show page
  Then I see a Preview button on the custom notification page
  When I click the Preview button on the custom notification page
  Then I see the notification preview with subject "Q4 Update"


@notification
Scenario: Preview button is hidden when there is no record yet to preview against
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund" for the entity
  Given there is an adhoc custom notification for the fund with subject "No Commitments Yet"
  Given I visit the custom notification show page
  Then I do not see a Preview button on the custom notification page


@notification
Scenario: Preview button is hidden for a Send Document notification, which has no preview route wired up yet
  Given Im logged in as a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  Given there is a Custom Notification for the entity
  Given I visit the custom notification show page
  Then I do not see a Preview button on the custom notification page


@notification @rack_test
Scenario: Preview button resolves a KYC notification to the investor's own InvestorKyc record
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "name=Investor 1" with "1" users
  Given there is a custom notification "subject=KYC New 1;email_method=notify_kyc_required" in place for the KYC
  Given a InvestorKyc is created with details "PAN=ABCD9870;send_kyc_form_to_user=true" by "false"
  Given I visit the custom notification show page
  Then I see a Preview button on the custom notification page
  When I click the Preview button on the custom notification page
  Then I see the notification preview with subject "KYC New 1"


# Regression: InvestorKycMailer had no custom_notification_documents_owner override, so the
# preview (which builds no Noticed::Notification) resolved a nil owner and listed zero
# attachments even though the real send would attach the attachment_names match.
@notification @rack_test
Scenario: KYC notification preview lists the document that attachment_names would attach
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "name=Investor 1" with "1" users
  Given there is a custom notification "subject=KYC New 1;email_method=notify_kyc_required;attachment_names=PAN Card" in place for the KYC
  Given a InvestorKyc is created with details "PAN=ABCD9870;send_kyc_form_to_user=false" by "false"
  And the investor kyc has document "PAN Card" with file "sample_kyc1.pdf"
  Given I visit the custom notification show page
  When I click the Preview button on the custom notification page
  Then I see the notification preview with subject "KYC New 1"
  And I see "PAN Card" listed as an attachment in the preview
