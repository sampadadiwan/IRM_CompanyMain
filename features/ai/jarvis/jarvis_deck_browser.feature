# add-jarvis-wow (Phase 3) — H410: retitle a slide, confirm Mark reviewed in the Immediate Actions modal, download the PowerPoint
# the app's existing browser export builds. Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 3 (H410).
# Own file because the other deck scenarios run without a browser (@rack_test) and this one needs the real page.
@jarvis @ai @javascript
Feature: Jarvis IC deck in the browser

  Background:
    # No "the clock reads" here: a real browser keeps the session cookie by the real clock, so moving the server's clock back made the
    # first save land on the sign-in page (and moving it before sign-in made the cookie expire at once). The file name is checked
    # against the deck's own title instead of a fixed date.
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera has an IC deck built from those answers

  # H410 — Happy path
  Scenario: Review unlocks the download
    When Meera opens her deck
    Then the deck's downloads are locked
    When Meera retitles slide 2 to "Fund II drawdowns" in the browser
    And Meera clicks Mark reviewed and confirms
    Then the deck page shows "Reviewed" reviewed by Meera
    And the deck's downloads are unlocked
    When Meera downloads the PowerPoint
    Then the downloaded file is named after the deck's title and holds 3 slides
