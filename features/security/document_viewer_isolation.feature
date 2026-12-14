@documents @security
Feature: Document viewer - comments and reading stats stay with the owning firm
  Every new viewer endpoint refuses a direct request that bypasses the UI: another firm's staff, an LP
  and an anonymous caller are refused, and the owning firm's staff are allowed.
  openspec/changes/pdf-viewer-enhancements/business-rules.md (refusal rows)

  Background:
    Given Golden Capital has the 12-page LPA uploaded by Meera, with Arjun and Ravi on staff
    And Banyan Capital has an employee Kavya
    And Sunrise Family Office has an investor user Priya

  # X10 — Error case: an LP who can open the document still gets no comments
  Scenario: Priya's direct request for the LPA's comments is refused
    Given the LPA is public
    And Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When Priya loads the LPA's comments
    Then the request is answered with status 403
    And the viewer's answer says "You are not allowed to view comments on this document."
    When Meera loads the LPA's comments
    Then the request is answered with status 200

  # X11 — Error case: another firm's employee cannot post a comment
  Scenario: Kavya cannot comment on Golden Capital's LPA
    When Kavya saves the note "Hello" on page 1 as annotation "k1"
    Then the request is answered with status 403
    And the LPA has 0 comments

  # X12 — Error case: a colleague's direct change or delete is refused
  Scenario: Meera cannot change Arjun's note with a direct request
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When Meera deletes annotation "a1"
    Then the request is answered with status 403
    And the LPA has 1 comment

  # X13 — Error case: nobody signed in gets nothing
  Scenario: An anonymous request for comments is refused
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When someone not signed in loads the LPA's comments
    Then the request is answered with status 401

  # X3 — Error case: no reading time for a document the reader cannot open
  Scenario: Kavya cannot record reading time on the LPA
    When Kavya reads for "1=30"
    Then the LPA has no reading records

  # X5 — Error case: a link's reading token only ever writes to its own document
  Scenario: A link token cannot be pointed at another document
    Given the LPA was emailed to "legal@abc-law.com" as a view-only link
    When Kavya sends a reading update with a link token for the LPA and the document id of "Fund Factsheet"
    Then the request is answered with status 204
    And the Fund Factsheet has no reading records
    And the link reader's reading of page 1 totals 30 seconds

  # X8 — Error case: an LP cannot see reading activity
  Scenario: Priya's direct request for reading activity is refused
    Given the LPA is public
    And Priya has read the LPA for "1=40"
    When Priya opens the LPA's reading activity
    Then the request is answered with status 302
    When Meera opens the LPA's reading activity
    Then the request is answered with status 200

  # X9 — Error case: another firm cannot read one reader's pages
  Scenario: Kavya's direct request for Priya's pages is refused
    Given Priya has read the LPA for "1=40"
    When Kavya opens Priya's pages
    Then the request is answered with status 302
