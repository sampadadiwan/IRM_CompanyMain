@notification @core @import
Feature: CustomNotifications — the body editor and placeholders
  Test behavior of the Custom Notifications


@rack_test
Scenario Outline: Approval Notifications
  Given there is a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given there is an existing investor "" with "2" users
  Given there is an existing investor "" with "2" users
  Given there is an approval "<approval>" for the entity
  Given the investors are added to the approval  
  Then the approval responses are generated with status "Pending"  
  Given there is a custom notification in place for the approval with subject "<subject>" with email_method "notify_new_approval"
  When the approval is approved internally    
  Then the investor gets the approval custom notification
  Given there is a custom notification in place for the approval with subject "<reminder>" with email_method "approval_reminder"
  When the approval reminder is sent internally
  Then the investor gets the approval custom notification

  Examples:
  	|user	    |entity               |approval                 |msg	|   subject | reminder |
  	|  	        |entity_type=Company  |title=Test approval;enable_approval_show_kycs=true;response_enabled_email=true      |Approval was successfully created| Please respond to approval| Reminder 1 |
    |  	        |entity_type=Company  |title=Merger Approval;enable_approval_show_kycs=false;response_enabled_email=false    |Approval was successfully created| Approval from XYZ| Reminder 2 |


@rack_test
Scenario: Custom notification body placeholders are substituted safely, without ERB
  Given there is a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given there is an existing investor "" with "1" users
  Given there is an approval "title=Placeholder Approval;enable_approval_show_kycs=false;response_enabled_email=false" for the entity
  Given the investors are added to the approval
  Then the approval responses are generated with status "Pending"
  Given there is a custom notification with placeholders in place for the approval with subject "Please respond" with email_method "notify_new_approval"
  When the approval is approved internally
  Then the investor gets the approval custom notification with placeholders substituted


@rack_test
Scenario: Pasted images are sent without their file name and size underneath
  Given there is a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given there is an existing investor "" with "1" users
  Given there is an approval "title=Image Approval;enable_approval_show_kycs=false;response_enabled_email=false" for the entity
  Given the investors are added to the approval
  Then the approval responses are generated with status "Pending"
  Given there is a custom notification with pasted images in place for the approval with subject "Please respond" with email_method "notify_new_approval"
  When the approval is approved internally
  Then the investor gets the approval custom notification without the image file names


@rack_test
Scenario: An image aligned in the editor is sent aligned, at the size it was set to
  Given there is a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given there is an existing investor "" with "1" users
  Given there is an approval "title=Image Approval;enable_approval_show_kycs=false;response_enabled_email=false" for the entity
  Given the investors are added to the approval
  Then the approval responses are generated with status "Pending"
  Given there is a custom notification with an aligned image in place for the approval with subject "Please respond" with email_method "notify_new_approval"
  When the approval is approved internally
  Then the investor gets the approval custom notification with the image centred


Scenario: A pasted image can be resized and aligned in the body editor
  Given Im logged in as a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given there is an approval "title=Image Approval;enable_approval_show_kycs=false;response_enabled_email=false" for the entity
  Given there is a custom notification in place for the approval with subject "Please respond" with email_method "notify_new_approval"
  When I add an image to the body of the custom notification
  And I select the image and drag its resize handle to make it 300px wide
  And I select the image and choose "Centre" in its toolbar
  Then the body to be saved has the image 300px wide and aligned "center"
  And the image is shown centred in the editor

Scenario: A pasted image can't be dragged wider than the email
  Given Im logged in as a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given there is an approval "title=Image Approval;enable_approval_show_kycs=false;response_enabled_email=false" for the entity
  Given there is a custom notification in place for the approval with subject "Please respond" with email_method "notify_new_approval"
  When I add an image to the body of the custom notification
  And I select the image and drag its resize handle to make it 200px wide
  Then the body to be saved has the image 200px wide and aligned "none"
  When I select the image and drag its resize handle to make it 900px wide
  Then the body to be saved has the image 580px wide and aligned "none"

@rack_test
Scenario Outline: Custom Notifications - update latest
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "name=Investor 1" with "1" users
  Given there is a custom notification "<custom_notification_update>" in place for the KYC 
  Then the first notification has latest "true" and enable "true"
  Given there is a custom notification "<custom_notification_update>" in place for the KYC 
  Then the first notification has latest "false" and enable "true"
  Then the second notification has latest "true" and enable "true"
Examples:
    |kyc_form_sent| kyc                                     | custom_notification_update|
    |true         | PAN=ABCD9870;send_kyc_form_to_user=true | subject=KYC Updated 1;email_method=notify_kyc_updated |
    |true         | PAN=ABCD9876;send_kyc_form_to_user=true | subject=KYC Updated 2;email_method=notify_kyc_updated | 


@rack_test
Scenario Outline: Incoming Email for a capital commitment
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund" 
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  When we receive an incoming email "<email>" for the commitments from sendgrid
  Then an incoming email is created for the commitments
  And the documents are attached to the incoming email

  Examples:
    | entity               | fund               | email |
    | entity_type=Company  | name=SAAS Fund     | subject=Incoming Email 1;body=Incoming Email 1;attachment=capital_commitments.xlsx |
    | entity_type=Company  | name=SAAS Fund     | subject=Incoming Email 2;body=Incoming Email 2;attachment=capital_commitments.xlsx |
