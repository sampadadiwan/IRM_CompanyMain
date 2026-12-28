# add-jarvis-slow-brain phase 2 — the server sorts every question into A (a lookup), B (how do I) or C (why / explain), and offers a deep dive
# for C. Worked examples: openspec/changes/add-jarvis-slow-brain/business-rules.md § 2 (H304–H306, E311–E325, X304, X307; X305 and X306 are in
# features/security/jarvis_slow_brain_isolation.feature). Owner decision 2026-12-18: a C question OFFERS a deep dive; nothing starts until the
# user clicks Dig deeper or says yes. No model is called except the stubbed classifier.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis routing

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis

  # H304 — Happy path: a lookup stays on the fast path, no offer, no run
  Scenario: Lookup stays fast
    When Meera routes "Who is late on Call 4?"
    Then the route is type "A" from "rules"
    And no deep run exists
    And no deep dive offer exists

  # H305 — Happy path: a why question on Kotak's commitment page is type C with a checklist, and the deep dive is offered (not started)
  Scenario: Why question offers a deep dive
    When Meera routes "Why is Kotak's Q3 management fee different from the others?" on Kotak's commitment page
    Then the route is type "C" from "rules"
    And the route names the checklist "fee_looks_wrong"
    And the offer card shows the question, "Dig deeper" and the buttons "Dig deeper" and "Not now"
    And the route message says "Shall I dig deeper? It takes about a minute."
    And there is one deep dive offer and no run
    And the offer is open for the question "Why is Kotak's Q3 management fee different from the others?"
    And the route was kept for the session until it ends

  # H306 — Happy path: a how-to is type B, no offer
  Scenario: How-to question
    When Meera routes "How do I reissue a call notice?"
    Then the route is type "B" from "rules"
    And no deep run exists
    And no deep dive offer exists

  # E311 — Edge case: "how is X worked out" asks for an explanation, so it is C; no record, no checklist
  Scenario: Explanation question is type C
    When Meera routes "How is the management fee worked out for Fund II?"
    Then the route is type "C" from "rules"
    And the route names no checklist

  # E312 — Edge case: C beats B
  Scenario: C beats B
    When Meera routes "How do I fix this — why is the fee wrong?"
    Then the route is type "C" from "rules"

  # E313 — Edge case: "looks wrong" without "why"; a checklist only when Arora's remittance is the page
  Scenario: Looks wrong without why
    When Meera routes "Arora's Call 4 amount looks wrong"
    Then the route is type "C" from "rules"
    And the route names no checklist
    When Meera routes "Arora's Call 4 amount looks wrong" on Arora's remittance page
    Then the route names the checklist "remittance_status_or_amount"

  # E314 — Edge case: a Hindi cue
  Scenario: Hindi cue
    When Meera routes "Kotak का fee अलग क्यों है?"
    Then the route is type "C" from "rules"

  # E315 — Edge case: a long question with no cue goes to the classifier, which says C
  Scenario: Classifier decides an unsure question
    Given the classifier would answer "C"
    When Meera routes "Arora Holdings says their statement shows a different called amount from the call notice and wants to know which one is right"
    Then the route is type "C" from "classifier"
    And the classifier was asked once

  # E316 — Edge case: a short question with no cue is A with no classifier call
  Scenario: Short unsure question
    Given the classifier would answer "C"
    When Meera routes "Kotak fee"
    Then the route is type "A" from "rules"
    And the classifier was not asked

  # E317 — Edge case: exactly 12 words and no cue is still A (the threshold is more than 12)
  Scenario: Exactly twelve words
    Given the classifier would answer "C"
    When Meera routes a question of 12 words with no cue
    Then the route is type "A" from "rules"
    And the classifier was not asked

  # E318 — Edge case: a slow classifier falls back to A within two seconds
  Scenario: Classifier slow
    Given the classifier takes 3 seconds
    When Meera routes a question of 15 words with no cue and I time it
    Then the route is type "A" from "fallback"
    And the route came back within 3 seconds

  # E319 — Edge case: a classifier that returns junk falls back to A
  Scenario: Classifier returns junk
    Given the classifier answers "maybe"
    When Meera routes a question of 15 words with no cue
    Then the route is type "A" from "fallback"

  # E320 — Edge case: "dig into this" by voice offers the dive (the user must still agree); not counted as a lookup
  Scenario: User asks to dig deeper by voice
    When Meera asks Jarvis to dig into "who is late on Call 4 and why"
    Then the model is told "Shall I dig deeper? It takes about a minute."
    And the offer is open for the question "who is late on Call 4 and why"
    And no deep run exists
    And no lookup rows exist

  # E321 — Edge case: the Dig deeper button on an answer is the approval: type C from the user, the run is created now
  Scenario: Dig deeper button
    When Meera clicks Dig deeper on "Who is late on Call 4?"
    Then the route is type "C" from "user"
    And the run is for the question "Who is late on Call 4?" as type "C" from "user"
    And there is one deep dive offer and one run

  # E322 — Edge case: the same turn posted twice is routed once
  Scenario: Same turn posted twice
    When Meera routes "Why is Kotak's fee different?" as turn 5
    And Meera routes "Why is Kotak's fee different?" as turn 5
    Then the route is type "C" from "rules"
    And there is one deep dive offer and no run

  # E323 — Edge case: the session instruction carries the facts-only rule, and leaves offering a deep dive to the card on screen
  Scenario: Facts only before the deep answer
    Then the started session instruction contains "say only what the lookups show: facts, never a cause or a guess"
    And the started session instruction contains "never offer to dig deeper yourself"

  # E325 — Edge case: the turn's type is the server's own, whatever the browser's report says
  Scenario: Route recorded on the turn
    When Meera routes "Why is Kotak's fee different?" as turn 3
    And Meera's browser reports turn 3 heard "why is the fee different" spoken "I am checking" claiming the type "A"
    Then Jarvis answers 201
    And Meera's turn 3 is stored as type "C" from "rules"

  # X304 — Error case: a question over 2,000 characters is refused and nothing is recorded
  Scenario: Too long
    When Meera routes a question of 2001 characters
    Then the answer is refused with 422 "Question is too long (2,000 characters at most)"
    And no deep dive offer exists

  # X307 — Error case: a blank question is refused
  Scenario: Blank text
    When Meera routes ""
    Then the answer is refused with 422 "Question is blank"

  # E324 — Edge case: a firm still on the Support Assistant front door gets the type recorded and no offer
  Scenario: Old firm without routing
    Given "Olly Old" is a GP user at "Old Capital" whose front door is the Support Assistant
    And Olly has started Jarvis
    When Olly routes "Why is the fee different?" in his session
    Then the route is type "C" from "rules"
    And no card is shown
    And no deep dive offer exists
