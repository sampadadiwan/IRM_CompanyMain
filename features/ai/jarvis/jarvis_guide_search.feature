# add-jarvis-slow-brain phase 2 — "how do I..." answered from the user guides on the fast path (search_user_guides, the Support Assistant's own
# search). Worked examples: openspec/changes/add-jarvis-slow-brain/business-rules.md § 2 (H307, E326–E328, X308). No model is called.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis guide search

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis

  # H307 — Happy path: at most three passages for the model; the screen gets the top one with "Open the guide ›"
  Scenario: Guide found
    When the model calls "search_user_guides" with keywords "reissue call notice"
    Then Jarvis answers 200
    And the model gets at most 3 passages
    And the guide card shows "Open the guide ›"
    And the guide card has a step
    And the model is told what the guide card shows

  # E326 — Edge case: nothing found says so, and offers CapHive support
  Scenario: No guide found
    When the model calls "search_user_guides" with keywords "zqxv blorptastic"
    Then the model hears "nothing found in the user guides"
    And the guide card shows "I couldn't find that in the user guides."
    And the guide card shows "Pass to CapHive support"

  # E327 — Edge case: the link is an app path, never an outside host
  Scenario: Guide link is an app path
    When the model calls "search_user_guides" with keywords "reissue call notice"
    Then the guide card links to an app path starting "/user_guides/"

  # E328 — Edge case: a synonym finds the section
  Scenario: Synonym
    When the model calls "search_user_guides" with keywords "investor contact add"
    Then the passage links include "/user_guides/"

  # X308 — Error case: blank keywords are refused and cost the session nothing
  Scenario: Guide search with blank keywords
    When the model calls "search_user_guides" with keywords ""
    Then the model hears "keywords are required"
    And the lookup is recorded as an error and the session counts no lookup
