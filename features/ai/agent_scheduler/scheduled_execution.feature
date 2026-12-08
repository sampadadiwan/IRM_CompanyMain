@ai
Feature: Scheduled Agent Execution
    As a system Administrator
    I want support agents to run automatically at their scheduled times
    So that tasks are performed without manual intervention


    Background:
        # This runs before EACH scenario
        # Sets up the basic entities we need
        Given an entity "Test Company" exists
        And a support agent "Test Agent" of type "PortfolioCompanyAgent" exists


    Scenario: Agent runs when schedule is due and enabled
        Given the agent has a schedule with:
            | frequency   | daily |
            | enabled     | true  |
            | run_at_time | 09:00 |
            | timezone    | UTC   |
        And the schedule's next_run_at is in the past
        When the scheduler polling job runs
        Then an execution log should be created
        And the execution log should have:
            | status       | queued    |
            | trigger_type | scheduled |
        And the schedule's next_run_at should be in the future

    Scenario: Agent does not run when schedule is due but disabled
        Given the agent has a schedule with:
            | frequency   | daily |
            | enabled     | false |
            | run_at_time | 09:00 |
            | timezone    | UTC   |
        And the schedule's next_run_at is in the past
        When the scheduler polling job runs
        Then no execution log should be created

    # ── A run whose worker died (deploy, crash) must not block its schedule for good ──

    # E — Edge case: a run still "queued" a day later lost its worker. The schedule never runs while a
    # run is open, so the poll closes it as failed and tells the configured people, as a failed run would.
    Scenario: A run left open for over a day is closed as failed and the failure is notified
        Given the agent has a schedule with:
            | frequency         | daily |
            | enabled           | true  |
            | run_at_time       | 09:00 |
            | timezone          | UTC   |
            | notify_on_failure | true  |
        And an execution log of the schedule has been "queued" since 25 hours ago
        And failure notifications are recorded
        When the scheduler polling job runs
        Then that execution log status should be "failed"
        And that execution log error should mention "did not finish"
        And a failure was notified for that execution log

    # E — Edge case: a run left open for weeks (found on first deploy) is closed without an email
    Scenario: A run left open for weeks is closed without a failure email
        Given the agent has a schedule with:
            | frequency         | daily |
            | enabled           | true  |
            | run_at_time       | 09:00 |
            | timezone          | UTC   |
            | notify_on_failure | true  |
        And an execution log of the schedule has been "running" since 20 days ago
        And failure notifications are recorded
        When the scheduler polling job runs
        Then that execution log status should be "failed"
        And no failure was notified

    # H — Happy path: a run that is merely in progress is left alone
    Scenario: A run started an hour ago is left running
        Given the agent has a schedule with:
            | frequency | daily |
            | enabled   | true  |
            | run_at_time | 09:00 |
            | timezone  | UTC   |
        And an execution log of the schedule has been "running" since 1 hours ago
        And failure notifications are recorded
        When the scheduler polling job runs
        Then that execution log status should be "running"
        And no failure was notified

