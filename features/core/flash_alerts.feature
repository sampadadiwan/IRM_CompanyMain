@core
Feature: Page alerts
  Flash messages render as icon cards (layouts/_alerts.html.erb, FlashAlertsHelper):
  a completed save is green and names the record, a soft delete offers Undo, and a
  background job's start gets the hourglass and, where useful, a link to the result.

Background:
  Given Im logged in as a user "first_name=Admin" for an entity "entity_type=Investment Fund;enable_funds=true"
  And the user has role "company_admin"
  And there is a fund "name=Alert Fund" for the entity
  And there is an existing investor "investor_name=Pepkit Media"

Scenario: A completed save shows as a success and names the record
  When I edit the investor and save it
  Then I should see a "success" page alert "Stakeholder was successfully updated."
  And the page alert has the "ti-circle-check" icon
  And the page alert names the investor without a link, as the page is the investor's own

Scenario: Deleting a record offers Undo, which restores it
  When I open the investor page
  And I click delete on the investor page
  And I confirm the popup
  Then I should see a "success" page alert "Stakeholder was successfully deleted."
  And the page alert names the investor without a link, as the page is the investor's own
  And the page alert has a "Undo" button
  And the investor is soft deleted
  When I click "Undo" on the page alert
  Then I should see the "Investor was successfully restored."
  And the investor still exists

Scenario: A background job's start shows the hourglass and a link to where the result lands
  Given background jobs are captured instead of run
  When I request a "SEBIReport" fund report from the fund page
  Then I should see a "info" page alert "Fund report generation has started in the background. This can take a few minutes."
  And the page alert has the "ti-hourglass" icon
  And the page alert is marked as a job start
  And the page alert has a "View fund reports" link to the fund's reports
  And a "FundReportJob" job is enqueued
