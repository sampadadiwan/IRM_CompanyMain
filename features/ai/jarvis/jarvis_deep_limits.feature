# add-jarvis-slow-brain phase 3 — what a firm's users may spend on deep answers: runs a day, one at a time, the Support Assistant's shared
# question count, lookups per run. Worked examples: openspec/changes/add-jarvis-slow-brain/business-rules.md § 3 (E333–E340, E345).
# The limit is checked when the offer is made (so the card says why at once) and again, under the user's lock, when the run starts.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis deep limits

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis

  # E333 — Edge case: 20 runs today is the daily limit; the card says so and no offer is made
  Scenario: Daily deep-answer limit
    Given Meera has 20 deep runs today
    When Meera routes "Why is Kotak's fee different?"
    Then the card shows "You've reached today's limit of 20 deep answers. Ask again tomorrow."
    And no deep dive offer exists

  # E334 — Edge case: the 20th run is allowed
  Scenario: Twentieth allowed
    Given Meera has 19 deep runs today
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run is "done"
    And Meera has 20 deep runs in all

  # E335 — Edge case: a firm override of 40 lets the 21st run start
  Scenario: Firm override
    Given Demo Capital allows 40 deep answers a day
    And Meera has 20 deep runs today
    When Meera routes "Why is Kotak's fee different?"
    Then the offer is open for the question "Why is Kotak's fee different?"

  # E336 — Edge case: 50 Support Assistant questions today (window and WhatsApp) leave no room for a deep answer
  Scenario: Shared question count
    Given Meera has 50 Support Assistant questions today
    When Meera routes "Why is Kotak's fee different?"
    Then the card shows "You've reached today's limit of 50 questions. Please try again tomorrow or contact support."
    And no deep dive offer exists

  # E337 — Edge case: a deep run counts as one of the day's questions, so the 50th closes the window too
  Scenario: Deep run counts as a question
    Given Meera has 49 Support Assistant questions today
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then Meera's question count today is 50
    And the Support Assistant's daily limit is reached for Meera

  # E338 — Edge case: one deep run at a time
  Scenario: One at a time
    Given Meera's deep run is already running
    When Meera routes "Why is Kotak's fee different?"
    Then the card shows "I'm still working on your last 'why' question — I'll tell you when it's ready."
    And no deep dive offer exists

  # E339 — Edge case: yesterday's runs do not count today
  Scenario: Day boundary
    Given Meera had 20 deep runs on the day before
    When Meera routes "Why is Kotak's fee different?"
    Then the offer is open for the question "Why is Kotak's fee different?"

  # E340 — Edge case: after the firm's lookups per deep answer, the model is asked for its answer with no tools
  Scenario: Lookups per deep answer
    Given Demo Capital allows 10 lookups per deep answer
    And the model will look up "list_funds" 12 times
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run is "done"
    And the deep run's lookups passed the firm's 10 and the model was asked for its answer

  # E345 — Edge case: routing a why question with 19 earlier runs and 5 lookups today runs at most 16 SELECTs (6 of them the sign-in, the session and the firm's own
  # settings that every request runs; the row said 10 before the build, see design.md > Changed during the build)
  Scenario: Query budget for a route with an offer
    Given Meera has 19 deep runs today
    And Meera's session has made 5 lookups
    Then the database ran at most 16 queries for that route
