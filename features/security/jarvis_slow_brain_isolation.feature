# add-jarvis-slow-brain — what must never happen (business-rules.md X-rows). Grows each phase; phase 1 holds X303.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis slow brain isolation

  # X303 — Error case: the gold score never runs on a client firm
  Scenario: Score refuses a client firm
    Given the gold folder holds the items "G07"
    And "Other Capital" has the gold investor "Zephyr Capital"
    When I score "both" offline for "Other Capital"
    Then the gold output says "the gold score runs only on a demo firm"
    And the gold run was refused

  # X305 — Error case: the browser cannot choose the type of a question; a forged type parameter is ignored
  Scenario: Forged type on a route
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    When Meera routes "Who is late on Call 4?" claiming the type "C"
    Then the route is type "A" from "rules"
    And no deep dive offer exists
    And no deep run exists

  # X306 — Error case: an ended session cannot route; it reads as not found and nothing starts
  Scenario: Route in an ended session
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    When Meera ends her Jarvis session and routes "Why is the fee different?"
    Then the answer is refused with 404
    And no deep dive offer exists
    And no deep run exists

  # X332 — Error case: another user's offer cannot be approved; it reads as not found and no run starts
  Scenario: Someone else's offer
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And "Omar Khan" also works at "Demo Capital" and has an open Jarvis session
    When Meera routes "Why is the fee different?"
    And Omar clicks Dig deeper on Meera's offer
    Then the answer is refused with 404
    And no deep run exists

  # X333 — Error case: another user's run cannot be cancelled; it reads as not found and keeps running
  Scenario: Someone else's run
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And "Omar Khan" also works at "Demo Capital" and has an open Jarvis session
    And deep runs wait in the queue until a step performs them
    When Meera clicks Dig deeper on "Why is the fee different?"
    And Omar clicks Cancel on Meera's run
    Then the answer is refused with 404
    And the deep run is "queued"

  # X334 — Error case: the question the user typed or said is filtered from the request log
  Scenario: Question text filtered from logs
    Then the question text is filtered from the request log
