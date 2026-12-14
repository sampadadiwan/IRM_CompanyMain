@ai @notification
Feature: Agent Execution via Scheduler
    As a system administrator
    I want support agents to execute correctly when triggered by the scheduler
    So that I can verify the full run lifecycle including failures,successes

    Background:
        Given an entity "Test Company" exists
        And a support agent "Portfolio Company Agent" of type "PortfolioCompanyAgent" exists

    Scenario: Success notification is sent when agent completes
        Given the agent has a schedule with:
            | frequency   | daily |
            | enabled     | true  |
            | run_at_time | 09:00 |
            | timezone    | UTC   |
        And a notification recipient user exists
        And the schedule has notification settings:
            | notify_on_success | true |
        And the schedule's run_at_time is in the future
        When the daily morning job runs
        And the agent runner job executes
        Then the execution log status should be "completed"
        And a success notification should be sent to the configured users



    Scenario: Internal error notification is sent on failure
        Given an entity "Test Company" exists
        And a support agent "Portfolio Agent" of type "PortfolioCompanyAgent" exists
        And a portfolio company "Test Portfolio Co" exists for the entity
        And the agent has a schedule with:
            | frequency         | daily    |
            | enabled           | true     |
            | run_at_time       | 09:00 |
            | notify_on_failure | true     |
        And a notification recipient user exists                          
        And the schedule's run_at_time is in the future
        And the test agent will raise on step two
        When the daily morning job runs
        And the agent runner job executes
        Then the execution log status should be "failed"
        And an internal error notification should be sent


    # E — Edge case: the scheduled run finished, but the agent found a problem (no KPI report for the
    # period, so the company's report is "blocked"). It still counts as processed — no retry, no
    # failure email — but the log and the success email say it needs attention.
    Scenario: A scheduled run that leaves a company blocked is counted as needing attention
        Given a portfolio company "Blocked Robotics" exists for the entity
        And the LLM is stubbed for the agent run
        And the agent has a schedule with:
            | frequency   | daily |
            | enabled     | true  |
            | run_at_time | 09:00 |
            | timezone    | UTC   |
        And a notification recipient user exists
        And the schedule has notification settings:
            | notify_on_success | true |
        And the schedule's run_at_time is in the future
        When the daily morning job runs
        And the agent runner job executes
        Then the execution log status should be "completed"
        And the execution log summary should count 1 processed, 1 needing attention and 0 failed
        And the run's success email should say "1 processed (1 needs attention)"

    # E — Edge case: with several companies the scheduled run goes through the batch entry point,
    # which reports successes but no per-company outcome; the blocked companies are still counted
    Scenario: A scheduled batch run counts each blocked company as needing attention
        Given a portfolio company "Blocked Robotics" exists for the entity
        And a portfolio company "Blocked Foods" exists for the entity
        And the agent's active window covers today
        And the LLM is stubbed for the agent run
        And the agent has a schedule with:
            | frequency   | daily |
            | enabled     | true  |
            | run_at_time | 09:00 |
            | timezone    | UTC   |
        And the schedule's run_at_time is in the future
        When the daily morning job runs
        And the agent runner job executes
        Then the execution log status should be "completed"
        And the execution log summary should count 2 processed, 2 needing attention and 0 failed

    # E — Edge case: outside its active window the agent skips a scheduled batch on purpose. The skip
    # used to crash the runner (nil result), so the run was marked failed and a failure email went out
    # every day outside the window. It is now a finished run with nothing processed.
    Scenario: A scheduled batch outside the agent's active window completes without processing anyone
        Given a portfolio company "Robotics One" exists for the entity
        And a portfolio company "Robotics Two" exists for the entity
        And today is outside the agent's active window
        And the LLM is stubbed for the agent run
        And the agent has a schedule with:
            | frequency   | daily |
            | enabled     | true  |
            | run_at_time | 09:00 |
            | timezone    | UTC   |
        And the schedule's run_at_time is in the future
        When the daily morning job runs
        And the agent runner job executes
        Then the execution log status should be "completed"
        And the execution log summary should count 0 processed, 0 needing attention and 0 failed

