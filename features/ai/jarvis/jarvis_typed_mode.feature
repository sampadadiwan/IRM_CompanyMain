# add-jarvis-slow-brain phase 6 (tasks 6.3, 6.5) — typed mode with the voice switched off by CapHive: no Gemini key, no microphone. A typed lookup
# or how-to is answered by a quick-profile run (the firm's fast model, no code tools, 10 lookups, 60 seconds); a why question is offered the
# deep dive as ever. Worked examples: openspec/changes/add-jarvis-slow-brain/business-rules.md § 6 (H321, H322, E373–E377, design D48).
# The model is the Support Assistant's script (ScriptedLlm): no generation call is made.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis typed mode

  Background:
    Given "Quinn Lee" is a GP user at "Quiet Capital" with voice off, the front door Jarvis and only an Anthropic key
    And Quinn has started a typed session

  # H321 — Happy path: no Gemini key needed; the session has no token; a typed lookup is type A and runs quick on the firm's fast Claude model
  Scenario: Voice off without a Gemini key
    Then the session started without a token
    When Quinn types "Who is late on Call 4?"
    Then the route is type "A" from "rules"
    And the typed question started a quick run on "claude-haiku-5-5"
    And the deep run is "done"
    And the page has no talk button and no Speak toggle

  # H322 — Happy path: a typed why question is type C; the deep dive is offered and, on Dig deeper, runs in full on the firm's strongest model
  Scenario: Typed why
    When Quinn types "Why is Kotak's fee different?"
    Then the route is type "C" from "rules"
    And no deep run exists
    When Meera clicks Dig deeper on the offer
    Then the run is a full run on "claude-opus-5-5"

  # E373 — Edge case: 2,000 characters are accepted (one limit for every text box)
  Scenario: 2,000 characters
    When Quinn types a question of 2000 characters
    Then the typed question was accepted

  # E374 — Edge case: the quick profile reads data and guides only; the model is offered none of the four code tools
  Scenario: Quick profile has no code tools
    Given the model will look up "search_code" with:
      """
      {"query": "unfunded"}
      """
    When Quinn types "Who is late on Call 4?"
    Then the deep run is "done"
    And the quick run was offered no code tools
    And the quick run is held to 60 seconds

  # E375 — Edge case: 12 lookups scripted; after 10 the model is asked for its answer from what it has
  Scenario: Quick profile lookups
    Given the model will look up "list_funds" 12 times
    When Quinn types "Who is late on Call 4?"
    Then the deep run is "done"
    And the deep run's lookups passed the firm's 10 and the model was asked for its answer

  # E376 — Edge case: a how-to typed is type B; the quick run reads the user guide
  Scenario: Guide in typed mode
    Given the model will load the guide "allocation_runs"
    When Quinn types "How do I add a contact?"
    Then the route is type "B" from "rules"
    And the typed question started a quick run on "claude-haiku-5-5"
    And the card steps read "Reading the troubleshooting guide"
