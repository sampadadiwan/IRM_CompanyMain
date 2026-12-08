@funds
Feature: Allocation runs auto-lock 24 hours after they are run
  DailyMorningJob (nightly: 01:00 IST in India, 05:30 UTC in the US) sets `locked` on every unlocked
  allocation run created more than 24 hours earlier (was a week). Run once a night, so a run is locked on
  the first night it is over 24 hours old - between 24 and 48 hours after it was run.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is a fund "name=Alpha Fund I" for the entity

  # AL1 — Happy path: over 24 hours old and unlocked → locked
  # AL2 — Edge case: under 24 hours old → stays unlocked until the next night it is over 24 hours old
  # AL3 — Edge case: an already-locked run is left as it is
  Scenario: The nightly job locks runs over 24 hours old and leaves newer ones unlocked
    Given an unlocked allocation run created "25" hours ago
    And an unlocked allocation run created "23" hours ago
    And a locked allocation run created "3" days ago
    When the nightly DailyMorningJob runs
    Then the allocation run created "25" hours ago should be locked
    And the allocation run created "23" hours ago should be unlocked
    And the allocation run created "3" days ago should be locked
