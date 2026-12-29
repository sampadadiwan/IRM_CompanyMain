@core
Feature: Notifications list answers every kind of request
  The Notifications page shows six delivery cards (Total, Unread, Email sent, Bounced, Skipped,
  WhatsApp) above its grid. A browser, a bare fetch() with Accept */*, and the mobile app's
  .json request must each get an answer, never a 500.

@rack_test
Scenario: H1 A browser request shows the cards
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has 3 received notifications, 1 unread and 1 with an email sent
  When I fetch the notifications page "/notifications?all=true" accepting "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
  Then the notifications page should answer 200
  And the notification cards should read "Total 3, Unread 1, Email sent 1, Bounced 0, Skipped 0, WhatsApp 0"
  And I should see 3 notification rows

@rack_test
Scenario: H2 A wildcard Accept shows the same cards
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has 3 received notifications, 1 unread and 1 with an email sent
  When I fetch the notifications page "/notifications?all=true" accepting "*/*"
  Then the notifications page should answer 200
  And the notification cards should read "Total 3, Unread 1, Email sent 1, Bounced 0, Skipped 0, WhatsApp 0"
  And I should see 3 notification rows

@rack_test
Scenario: H3 The JSON list stays rows only
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has 3 received notifications, 1 unread and 1 with an email sent
  When I fetch the notifications page "/notifications.json?all=1" accepting "application/json"
  Then the notifications page should answer 200
  And the notifications response should be a JSON list of 3 notifications

@rack_test
Scenario: E1 A record filter with a wildcard Accept
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given there is an existing investor "" with "1" users
  Given the user has 2 received notifications about an investor KYC
  Given the user has 1 received notification about another record
  When I fetch the notifications page "/notifications?all=true&q[event_record_type_eq]=InvestorKyc&q[event_record_id_eq]=<kyc_id>" accepting "*/*"
  Then the notifications page should answer 200
  And the notification cards should read "Total 2"
  And I should see 2 notification rows

@rack_test
Scenario: E2 The unread-only default with a wildcard Accept
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has 3 received notifications, 1 unread and 1 with an email sent
  When I fetch the notifications page "/notifications" accepting "*/*"
  Then the notifications page should answer 200
  And the notification cards should read "Total 1, Unread 1"
  And I should see 1 notification rows

@rack_test
Scenario: E3 An empty list with a wildcard Accept
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  When I fetch the notifications page "/notifications?all=true" accepting "*/*"
  Then the notifications page should answer 200
  And the notification cards should read "Total 0, Unread 0, Email sent 0, Bounced 0, Skipped 0, WhatsApp 0"
  And I should see 0 notification rows

@rack_test
Scenario: X1 The totals never count another user's notifications
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has 2 received notifications, 0 unread and 0 with an email sent
  Given another user of the firm has 5 received notifications
  When I fetch the notifications page "/notifications?all=true" accepting "*/*"
  Then the notifications page should answer 200
  And the notification cards should read "Total 2"
  And I should see 2 notification rows

@rack_test
Scenario: X2 A signed-out wildcard request is sent to sign in, not a 500
  When I fetch the notifications page "/notifications" accepting "*/*"
  Then the notifications page should not answer 500
  And I should not see the notification cards
