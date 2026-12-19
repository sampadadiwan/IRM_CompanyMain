# add-jarvis-wow (Phase 3) — IC deck: this sitting's answers (all, or the ones named; at most 12) copied as data into a deck the person can retitle,
# review and download. Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 3 (H409, E418–E422, X405, X406;
# H410 is in jarvis_deck_browser.feature, X407/X408 in features/security/jarvis_wow_isolation.feature).
# Gemini is never called: lookups are written to the result cache as the tools wrote them, and the builder behind `build_deck` is
# driven directly, and once through the real tool-call endpoint (H409 spoken), as Gemini's build_deck call arrives.
@jarvis @ai @rack_test
Feature: Jarvis IC deck

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And the clock reads "18/12/2026 10:00"
    And Meera has three answers in this sitting

  # H409 — Happy path: a late table, a chart and a comparison become a draft deck of three slides
  Scenario: Three slides
    When Jarvis builds a deck from "fc_1", "fc_2" and "fc_3"
    Then the deck is built with 3 slides
    And the deck is a draft titled "Demo Capital IC notes · 18/12/2026"
    And the deck ready line on the panel links to the deck
    When Meera opens her deck
    Then the deck page shows the status "Draft"
    And slide 1 reads "Bhavna Shah"
    And slide 1 reads "Late on Call 4"
    And slide 3 of the deck has the columns "Portfolio company, Change"
    And the deck's downloads are available

  # (same rule as the scenario above) — the same, as Jarvis's spoken build_deck call through the tool-call endpoint: the model hears counts, the panel gets the link
  Scenario: Three slides from the spoken tool call
    When Jarvis calls build_deck for "fc_1", "fc_2" and "fc_3"
    Then the answer for the model says "deck ready: 3 slides, a draft for review"
    And the deck is built with 3 slides
    And the tool call's screen links to the deck

  # E432 — Edge case: Jarvis sends the slides with no arguments ("these last few"; Gemini did this on the owner's dev firm, 2026-12-19):
  # each slide copies what that answer was drawn with, whether the slide names the lookup or the screen
  Scenario: Slides without their arguments
    Given Jarvis drew the three answers on the panel
    When Jarvis calls build_deck naming the lookups with no arguments
    Then the answer for the model says "deck ready: 3 slides, a draft for review"
    And the deck is built with 3 slides
    When Jarvis calls build_deck naming the screens with no arguments
    Then the deck is built with 3 slides

  # E433 — Edge case: "an IC deck" with no picks copies the whole sitting, in the order drawn (owner, Dec 19, 2026: the deck held only
  # the last chart because Gemini named only that one). A lookup never drawn is not a slide.
  Scenario: Deck of the whole sitting
    Given Jarvis drew the three answers on the panel
    When Jarvis calls build_deck with no slides
    Then the answer for the model says "deck ready: 3 slides, a draft for review"
    And the deck is built with 3 slides
    And the deck's slides are "table, chart, pivot", the first titled "Late on Call 4"

  # E418 — Edge case: more than twelve asked, twelve built, Jarvis told (was three, raised Dec 19, 2026)
  Scenario: Thirteen asked, twelve built
    When Jarvis builds a deck from 13 slides naming the answers
    Then the deck is built with 12 slides
    And the deck notes say "12 slides at most"

  # E419 — Edge case: a lookup that left the cache is left out and named
  Scenario: Lookup no longer held
    Given the lookup "fc_1" leaves the session's cache
    When Jarvis builds a deck from "fc_1" and "fc_2"
    Then the deck is built with 1 slides
    And the deck notes say "fc_1 is no longer held — left out"

  # E420 — Edge case: a title change after review returns the deck to Draft and locks the downloads
  Scenario: Edit after review
    Given Meera has an IC deck built from those answers
    And Meera's deck was reviewed
    When Meera opens her deck
    Then the deck page shows "Reviewed" reviewed by Meera
    And the deck's downloads are available
    When Meera saves slide 1's title as "Who is late on Call 4"
    Then the deck page shows the status "Draft"
    And the deck's downloads are available

  # E421 — Edge case: the figures are fixed when the deck is built
  Scenario: Figures fixed at build time
    Given Meera has an IC deck built from those answers
    When Bhavna Shah pays after the deck was built and the lookup is refreshed
    And Meera opens her deck
    Then slide 1 reads "₹85,00,000.00"
    And slide 1 does not read "₹0.00"

  # E422 — Edge case: the deck goes with the firm's retention (90 days)
  Scenario: Deck deleted with retention
    Given Meera has an IC deck built from those answers
    And Meera's deck was built 91 days ago
    When the Jarvis retention clean-up runs for decks
    Then Meera's deck is gone

  # X405 — Error case: no answers in the sitting, no deck
  Scenario: No answers yet
    Given the lookup "fc_1" leaves the session's cache
    And the lookup "fc_2" leaves the session's cache
    When Jarvis builds a deck from "fc_1" and "fc_2"
    Then no deck is built and Jarvis is told "ask me the questions first"
    When Jarvis builds a deck with no slides
    Then no deck is built and Jarvis is told "ask me the questions first"

  # X406 — Error case: a title of 81 characters, then a blank one: the old title stays and the person is told why
  Scenario: Long or blank title
    Given Meera has an IC deck built from those answers
    When Meera posts slide 2's title with 81 characters
    Then the deck page says "Slide titles can be at most 80 characters"
    When Meera saves slide 2's title as ""
    Then the deck page says "Slide titles can't be blank"
    And the deck still has the title "Called by capital call" on slide 2
