@rack_test @funds @notification
Feature: Portfolio Investment Report Email Isolation
  PortfolioInvestmentsXlReportJob sends the generated report via its own
  "send_portfolio_investment_report" email_method (DocumentMailer), distinct from the generic
  "send_document" email_method used whenever any other document is shared with a user.
  entity.custom_notification(email_method) matches purely on email_method with no awareness of
  what kind of document is being sent, so without this isolation an unrelated CustomNotification
  configured for "send_document" (e.g. for Statement of Account emails) would hijack the report's
  subject/body - or, if its attachment_password chain didn't apply to the report's owner type,
  crash the send outright.

Scenario: An unrelated Send Document notification does not hijack the report email
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund;currency=INR" for the entity
  Given there is a Custom Notification for the entity with subject "Statement of Accounts" for email_method "send_document"
  When I run the portfolio investment report job for the fund
  Then the portfolio investment report email subject should not be "Statement of Accounts"
  And the portfolio investment report email should have an attachment

Scenario: An entity can configure its own notification scoped to the report's email_method
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Test fund;currency=INR" for the entity
  Given there is a Custom Notification for the entity with subject "Custom Portfolio Report Subject" for email_method "send_portfolio_investment_report"
  When I run the portfolio investment report job for the fund
  Then the portfolio investment report email subject should be "Custom Portfolio Report Subject"

# Edge case: a portfolio company held by funds in different currencies. The Portfolio Company tab
# sums every API into the report currency through the entity's rates; it used to add INR and USD
# Money directly and die with Money::Bank::UnknownRate ('USD' -> 'INR'), and labelled the row with
# the last fund's currency. Expected: 100,000 INR + 1,000 USD x 80 = 180,000 INR FIFO cost, etc.
Scenario: A portfolio company held by an INR fund and a USD fund is reported in INR
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given the entity reports in INR with a USD to INR rate of "80" as of today
  Given a portfolio company is held by an INR fund and a USD fund
  When I run the portfolio investment report job for the portfolio company
  Then the portfolio company row of the saved report should be in INR converted at "80"

# Edge case: the "all companies" report (no fund, no portfolio company) used to raise NameError
# on an undefined `folder` after generating the file, so it was never saved or emailed.
Scenario: The all-companies report is saved in the entity's Reports folder
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given the entity reports in INR with a USD to INR rate of "80" as of today
  Given a portfolio company is held by an INR fund and a USD fund
  When I run the portfolio investment report job for all portfolio companies
  Then the all-companies portfolio investment report should be saved in the entity Reports folder
  And the portfolio investment report email should have an attachment
