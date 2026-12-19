# add-jarvis-slow-brain phase 3 — the deep dive: offered, approved (by click or by voice), run in the background through the Support Assistant's
# engine, followed step by step on the card, cancellable. Worked examples: openspec/changes/add-jarvis-slow-brain/business-rules.md § 3 (H308–H311,
# E329–E332, E341–E344, X309–X316) and the rows the owner's 2026-12-18 decision added (H324–H327, E382–E391).
# The model is the Support Assistant's script (ScriptedLlm): no generation call is made. Jobs run inline; scenarios that need a run to wait switch
# the queue to :test and perform the job by hand.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis deep run

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis

  # H308 — Happy path: the firm's Gemini key runs the deep answer on Gemini Flash (owner decisions 2026-12-18: Gemini first;
  # 2026-12-19: Flash for deep dives too, the firm may pick a stronger model)
  Scenario: Gemini Flash by default
    Given Demo Capital also has an Anthropic key
    When Meera routes "Why is Kotak's Q3 management fee different from the others?"
    And Meera clicks Dig deeper on the offer
    Then the deep run is "done"
    And the deep run used the model "gemini-3.8-flash"
    And the engine was asked for the model "gemini-3.8-flash"

  # H330 — Happy path (task 3.2): a firm that pins Claude gets adaptive thinking and high effort in the request body, and no temperature;
  # the request is caught by WebMock and goes out with Demo Capital's own Anthropic key
  Scenario: Claude pin request body
    Given Demo Capital also has an Anthropic key
    And Demo Capital pins the deep model "claude-opus-5-5"
    When a deep run on "claude-opus-5-5" asks the model its question
    Then the request went to Anthropic with the key of Demo Capital
    And the request asked for high effort and thinking
    And the request carried no temperature

  # H309 — Happy path: the question and the answer are saved in Meera's Support Assistant conversation, marked as from Jarvis
  Scenario: Run in the Support Assistant conversation
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then Meera's Support Assistant conversation holds the question and the answer from Jarvis

  # H310 — Happy path: every read is logged with a call reference c1, c2, c3 and linked to the answer
  Scenario: Reads logged with call refs
    Given the model will look up "list_funds" 3 times
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run is "done"
    And the deep run's reads carry the references "c1, c2, c3"

  # H311 — Happy path: the card's steps are the run's own tool calls, in plain words and in order
  Scenario: Progress in plain words
    Given the model will load the guide "allocation_runs"
    And the model will look up "search_code" with:
      """
      {"query": "unfunded"}
      """
    And the model will look up "list_funds"
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the card steps read "Reading the troubleshooting guide › Reading how the app works this out › Looking up funds"
    And the card for the run shows the steps "Reading the troubleshooting guide › Reading how the app works this out › Looking up funds"

  # H324 — Happy path: the offer is shown first; nothing runs until Meera clicks Dig deeper, and the card then follows the run to its end
  Scenario: Approved by click
    Given the broadcasts are recorded
    When Meera routes "Why is Kotak's fee different?"
    Then there is one deep dive offer and no run
    When Meera clicks Dig deeper on the offer
    Then the offer is "approved"
    And there is one deep dive offer and one run
    And the deep run is "done"
    And the card shows "Finished in"
    And the recorded broadcasts include a card saying "Finished in"

  # H325 — Happy path: Meera says yes; Gemini relays approve_deep_dive with the offer's id and the run starts
  Scenario: Approved by voice
    When Meera routes "Why is Kotak's fee different?"
    And Meera says yes and the model relays approve_deep_dive for the open offer
    Then the model is told "I'm digging deeper now"
    And the offer is "approved"
    And there is one deep dive offer and one run
    And the deep run is "done"

  # E382 — Edge case: a stray "yes" with no open offer does nothing
  Scenario: Stray yes with no offer
    When Meera says yes and the model relays approve_deep_dive with no offer open
    Then the model is told "There is nothing to approve right now."
    And no deep run exists

  # E383 — Edge case: a yes that names another offer than the open one does nothing
  Scenario: Yes for the wrong offer
    When Meera routes "Why is Kotak's fee different?"
    And Meera says yes and the model relays approve_deep_dive for offer 999999
    Then the model is told "There is nothing to approve right now."
    And the offer is "offered"
    And no deep run exists

  # E384 — Edge case: an offer lapses after 2 minutes; yes after that does nothing, and the card says so
  Scenario: Offer expired
    When Meera routes "Why is Kotak's fee different?"
    And the offer lapses after 2 minutes
    And Meera says yes and the model relays approve_deep_dive for the open offer
    Then the model is told "There is nothing to approve right now."
    And no deep run exists
    And the card for the offer says "That offer has lapsed"

  # E385 — Edge case: the click on an offer that has lapsed is refused with the lapsed words, no run
  Scenario: Click after the offer lapsed
    When Meera routes "Why is Kotak's fee different?"
    And the offer lapses after 3 minutes
    And Meera clicks Dig deeper on the offer
    Then the card shows "That offer has lapsed"
    And the offer is "expired"
    And no deep run exists

  # E386 — Edge case: Not now closes the offer, nothing runs
  Scenario: Not now
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Not now on the offer
    Then the offer is "declined"
    And no deep run exists
    And the card for the offer says "Not now"

  # E387 — Edge case: clicking Dig deeper twice makes one run
  Scenario: Dig deeper clicked twice
    Given deep runs wait in the queue until a step performs them
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    And Meera clicks Dig deeper on the offer
    Then there is one deep dive offer and one run
    And Meera's question count today is 1

  # E388 — Edge case: a new offer withdraws the older open one
  Scenario: One open offer at a time
    When Meera routes "Why is Kotak's fee different?"
    And Meera routes "Why is Arora's call amount different?"
    Then the offer is open for the question "Why is Arora's call amount different?"
    And there is a withdrawn offer for "Why is Kotak's fee different?"

  # H326 — Happy path: while the run is going the card shows a progress bar, the steps, the elapsed time and a Cancel button for that run
  Scenario: Card while running
    Given deep runs wait in the queue until a step performs them
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the card for the run has a progress bar and a Cancel button
    And the Cancel button posts to the run's own address

  # H327 — Happy path: Cancel by click before any model call; nothing was spent, so it does not count against the limits
  Scenario: Cancel by click before the first model call
    Given deep runs wait in the queue until a step performs them
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    And Meera clicks Cancel on the run
    Then the deep run is "cancelled"
    And the card for the run says "Cancelled — nothing was saved"
    And the run does not count against today's limit
    And Meera's question count today is 0

  # E389 — Edge case: "stop" by voice before any model call is the same
  Scenario: Cancel by voice before the first model call
    Given deep runs wait in the queue until a step performs them
    When Meera routes "Why is Kotak's fee different?"
    And Meera says yes and the model relays approve_deep_dive for the open offer
    And Meera says stop and the model relays cancel_deep_dive
    Then the model is told "Cancelled. Nothing was saved."
    And the deep run is "cancelled"
    And the run does not count against today's limit
    And Meera's question count today is 0

  # E390 — Edge case: a queued job that wakes after the cancel does nothing and calls no model
  Scenario: Cancelled run is not performed
    Given deep runs wait in the queue until a step performs them
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    And Meera clicks Cancel on the run
    And the deep run performs
    Then the deep run is "cancelled"
    And no model call was made for the deep run

  # E391 — Edge case: Cancel after the model call began stops the run between steps, saves nothing, and still counts (it cost money)
  Scenario: Cancel after the first model call
    Given deep runs wait in the queue until a step performs them
    And the model will cancel Meera's deep run while looking up "list_funds"
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    And the deep run performs
    Then the deep run is "cancelled"
    And the run counts against today's limit
    And Meera's question count today is 1
    And the conversation has no message from the cancelled run
    And the card for the run says "Cancelled — nothing was saved"

  # E392 — Edge case: "stop" with nothing running says so
  Scenario: Stop with nothing running
    When Meera says stop and the model relays cancel_deep_dive
    Then the model is told "There is nothing running to cancel."

  # E329 — Edge case: a pinned model with its key present is the one used
  Scenario: Pinned model
    Given Demo Capital also has an OpenAI key
    And Demo Capital pins the deep model "gpt-5.5"
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run used the model "gpt-5.5"

  # E330 — Edge case: a firm with only a Gemini key runs on Gemini
  Scenario: Gemini-only firm
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run used the model "gemini-3.8-flash"

  # E331 — Edge case: a pin whose key was removed falls back to the ranking
  Scenario: Pin whose key was removed
    Given Demo Capital also has an OpenAI key
    And Demo Capital pins the deep model "gpt-5.5"
    And Demo Capital's OpenAI key is removed
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run used the model "gemini-3.8-flash"

  # E332 — Edge case: a model that declines is replaced once by the next model the firm has a key for
  Scenario: Model declines, next model
    Given Demo Capital also has an Anthropic key
    And Demo Capital pins the deep model "claude-opus-5-5"
    And the first model will decline and the next will answer
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run is "done"
    And the deep run used the model "gemini-3.8-flash"
    And the conversation holds one question from the run

  # E341 — Edge case: a run that finishes within 30 seconds is quick and its card is broadcast
  Scenario: Finished within 30 seconds
    Given the broadcasts are recorded
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run is quick
    And the recorded broadcasts include a card saying "Finished in"

  # E342 — Edge case: still running at 30 seconds, the card says it needs longer and the run continues
  Scenario: Past 30 seconds
    Given the broadcasts are recorded
    And Meera's deep run is already running
    When the 30 second timer fires
    Then the timer broadcast the long-run line
    And the recorded broadcasts include a card saying "This needs longer. I will keep working and put the answer under Ready answers."
    And the deep run is "running"

  # E343 — Edge case: the timer after a finished run says nothing
  Scenario: Timer after finish
    Given the broadcasts are recorded
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    And the 30 second timer fires
    Then the timer broadcast nothing
    And no recorded broadcast says "This needs longer"

  # E344 — Edge case: a duplicate delivery of a running run makes no model call
  Scenario: Duplicate job delivery
    Given Meera's deep run is already running
    When the deep run performs
    Then no model call was made for the deep run
    And the deep run is "running"

  # X309 — Error case: a firm with only an OpenRouter key cannot run a deep answer; the card says what to add
  Scenario: No key for a text model
    Given Demo Capital has only an OpenRouter key and no Gemini key
    When Meera routes "Why is Kotak's fee different?"
    Then the card shows "Deep answers need an AI key for Anthropic, OpenAI or Google in Entity Settings."
    And no deep dive offer exists
    And no deep run exists

  # X310 — Error case: a firm with no key of its own never borrows CapHive's: no model is asked for at all
  Scenario: Never CapHive's key
    Given Demo Capital has no AI key of its own
    When Meera routes "Why is Kotak's fee different?"
    Then the card shows "Deep answers need an AI key"
    And the engine was never asked for a model
    And no deep run exists

  # X311 — Error case: every model declines, so the run fails with the "refused" key and the failure card
  Scenario: Declined by every model
    Given Demo Capital also has an Anthropic key
    And every model will decline
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run failed with "refused"
    And the card for the run says "I couldn't finish looking into this. Please try again, or pass it to CapHive support."

  # X312 — Error case: the Support Assistant is switched off after the run was queued; the job fails it with no model call
  Scenario: Switch turned off before the job
    Given deep runs wait in the queue until a step performs them
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    And the Support Assistant is switched off for Demo Capital
    And the deep run performs
    Then the deep run failed with "not_available"
    And no model call was made for the deep run

  # X313 — Error case: a run that takes past its limit fails with "timed_out"
  Scenario: Time-out
    Given the deep run will time out
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run failed with "timed_out"
    And the card for the run says "I couldn't finish looking into this"

  # X314 — Error case: the model service fails; the run fails with "model_error" and the question stays in the conversation
  Scenario: Model error
    Given the deep run's model will fail with a server error
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the deep run failed with "model_error"
    And the card for the run says "I couldn't finish looking into this"

  # X315 — Error case: a run left running by a dead worker is failed by the sweep
  Scenario: Lost run swept
    Given Meera's deep run is already running
    And the deep run has been going for 420 seconds
    When the lost-run sweep runs
    Then the deep run failed with "lost"

  # X316 — Error case: a crash after the claim fails the run, tells the developers and raises again
  Scenario: Crash after claim
    Given deep runs wait in the queue until a step performs them
    And saving the finished answer will crash
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    And the deep run performs and crashes
    Then the deep run failed with "crashed"
    And the developers were told about the crash

  # E379 — Edge: retention deletes an old run, and the scrubbed copy has no question, spoken text, points or figures
  Scenario: Retention and scrubbing
    Given Meera has an old deep run of 91 days ago holding a question, a spoken script, points and figures
    And Meera has a deep run from today holding a question, a spoken script, points and figures
    When the Jarvis retention job runs
    Then Meera has 1 deep run
    When the development scrubber runs on the deep run tables
    Then Meera's remaining deep run holds no question, spoken script, points or figures

  # H331 — Happy path: opened in a browser, /jarvis_deep_runs is a page of the user's own deep answers (it showed the panel's raw JSON;
  # owner, 2026-12-19); a finished answer opens its card on its own page
  Scenario: Deep answers page
    Given Meera has a finished deep answer "Why is Showcase Call 13 not collected?" on "gemini-3.8-flash"
    And Meera has a deep answer "Why is the fee higher?" still running
    When Meera opens the deep answers page
    Then the deep answers page lists "Why is Showcase Call 13 not collected?" as "Done" on "gemini-3.8-flash"
    And the deep answers page lists "Why is the fee higher?" as "Running" on "gemini-3.8-flash"
    When Meera opens the deep answer "Why is Showcase Call 13 not collected?" from the page
    Then the page shows the deep answer's card
    And the deep answer's card is drawn as HTML
    And the panel still asks for the ready answers as JSON

  # X335 — Error case: another person's deep answer is neither listed nor opened, even in the same firm
  Scenario: Someone else's deep answer
    Given "Arjun Mehta" of Demo Capital has a finished deep answer "Why did Arjun's call slip?"
    When Meera opens the deep answers page
    Then the deep answers page does not list "Why did Arjun's call slip?"
    And Meera cannot open Arjun's deep answer page
