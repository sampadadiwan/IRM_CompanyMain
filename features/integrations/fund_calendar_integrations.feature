@integrations
Feature: Fund calendar integrations
  Event invitations and reminders, fund deadlines from compliance, the weekly digest's fund
  calendar section and the AI tools. These drive the services directly (no browser); the calendar
  screens themselves are covered in events.feature. Guide: docs/user_guides/events_calendar_user_guide.md

  # ── Invitations and reminders ─────────────────────────────────────────────────────────────

  Scenario: An invited user gets an invitation; everyone gets the reminder once, and again after a reschedule
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And there is another user "Priya" in my company
    When I add the fund event "IC review" in 3 days with "Priya" invited and a 15 minute reminder
    Then "Priya" should get 1 email "Invitation: IC review" with an .ics attachment
    And I should get 0 emails "Invitation: IC review"
    And "Priya" should get 1 email "Reminder: IC review" with an .ics attachment
    And I should get 1 email "Reminder: IC review"
    When the reminder job runs again for "IC review"
    Then "Priya" should get 1 email "Reminder: IC review"
    When the event "IC review" is renamed to "IC review - agenda"
    Then "Priya" should get 0 emails "Reminder: IC review - agenda"
    When the event "IC review - agenda" is moved to 5 days from now at 10:00
    Then "Priya" should get 1 email "Reminder: IC review - agenda"
    And I should get 1 email "Reminder: IC review - agenda"
    When the stale reminder for "IC review - agenda" from before the move runs
    Then "Priya" should get 1 email "Reminder: IC review - agenda"

  Scenario: Adding an attendee to an existing event invites only the new attendee
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And there is another user "Priya" in my company
    And there is another user "Rohan" in my company
    When I add the fund event "LP call" in 3 days with "Priya" invited and no reminder
    And "Rohan" is added to the event "LP call"
    Then "Rohan" should get 1 email "Invitation: LP call" with an .ics attachment
    And "Priya" should get 1 email "Invitation: LP call" with an .ics attachment

  # ── Compliance duties and register items as fund deadlines ───────────────────────────────

  Scenario: A compliance duty is a fund deadline until it is done, and overdue after its date
    Given the Horizon compliance setup
    And a duty of "Horizon Growth Fund I" is due on "2026-11-20"
    Then on "2026-11-10" "Meera" sees the duty as a "open" fund deadline of "Horizon Growth Fund I" on "2026-11-20"
    And on "2026-11-25" "Meera" sees the duty as a "overdue" fund deadline of "Horizon Growth Fund I" on "2026-11-20"
    When "Meera" marks that duty done with evidence on "2026-11-21"
    Then on "2026-11-25" "Meera" does not see the duty as a fund deadline

  Scenario: Open register items are fund deadlines on their fix-by date
    Given the Horizon compliance setup
    When the nightly compliance run happens on "2026-11-05"
    Then on "2026-11-06" "Meera" sees every open register item of "Horizon Growth Fund I" as a fund deadline on its fix-by date

  Scenario: "Only mine" keeps the compliance work assigned to me; users without compliance access see none
    Given the Horizon compliance setup
    And a duty of "Horizon Growth Fund I" is due on "2026-11-20"
    When the nightly compliance run happens on "2026-11-05"
    And "Meera" assigns the "Single-investee concentration" item to "Arjun"
    Then on "2026-11-10" with only mine "Meera" sees the duty but not the "Single-investee concentration" item
    And on "2026-11-10" with only mine "Arjun" sees the "Single-investee concentration" item but not the duty
    Given "Kiran" is a Horizon user without compliance access
    Then on "2026-11-10" "Kiran" sees no compliance fund deadlines

  # ── Weekly digest ─────────────────────────────────────────────────────────────────────────

  Scenario: The weekly digest lists next week's fund events and deadlines, but not obligations
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And a fund with a capital commitment exists
    And there is a side letter obligation support agent
    And I have a task due next week
    And the fund has a capital call "Call 7" due next week
    And the fund has the event "Board meeting" next week
    And the fund has an approved one-off obligation "Annual audit letter" due next week
    When my weekly task digest is sent
    Then the digest should have a "Fund calendar next week" section listing "Board meeting" and "Capital call due: Call 7"
    And the digest's "Fund calendar next week" section should not list "Annual audit letter"

  # ── AI tools: list_fund_events / list_fund_deadlines (MCP and Fund Assistant) ────────────

  Scenario: list_fund_deadlines answers what is due, and rejects attributes it does not have
    Given the Horizon compliance setup
    And a duty of "Horizon Growth Fund I" is due on "2026-11-20"
    When on "2026-11-10" "Meera" calls list_fund_deadlines for "Horizon Growth Fund I" with query '{"kind_eq": "compliance_duty"}'
    Then the tool answer should list a "compliance_duty" deadline on "2026-11-20" in state "open" linking to the duties list
    When on "2026-11-10" "Meera" calls list_fund_deadlines for "Horizon Growth Fund I" with query '{"due_on_eq": "2026-11-20"}'
    Then the tool answer should be an error mentioning "date, kind, state"
    When on "2026-11-10" the Fund Assistant of "Meera" lists deadlines with query '{"kind_eq": "compliance_duty"}'
    Then the tool answer should list a "compliance_duty" deadline on "2026-11-20" in state "open" linking to the duties list

  Scenario: list_fund_events lists a fund's events and rejects attributes it does not have
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund has the event "IC review" in 3 days
    When I call list_fund_events for my fund with query '{}'
    Then the tool answer should list the event "IC review" with its fund and a link
    When I call list_fund_events for my fund with query '{"date_eq": "2026-11-20"}'
    Then the tool answer should be an error mentioning "start_time"
