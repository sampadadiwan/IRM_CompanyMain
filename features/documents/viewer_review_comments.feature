@documents @notification
Feature: Review comments in the document viewer
  Staff of the firm that owns a document highlight it, add notes and reply to each other in the viewer.
  Each comment is saved the moment it changes, only its author can change or delete it, and the
  uploader and earlier commenters get an in-app alert. Nobody outside the firm ever sees a comment.
  openspec/changes/pdf-viewer-enhancements/business-rules.md § 3

  Background:
    Given Golden Capital has the 12-page LPA uploaded by Meera, with Arjun and Ravi on staff

  # H14 — Happy path: a note is saved as its author, on its page, with no Save step
  Scenario: Arjun adds a note on page 4
    When Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    Then the request is answered with status 201
    And annotation "a1" is stored on page 4 as written by Arjun
    And annotation "a1" says "Should be 2%"

  # H15 — Happy path: a colleague loads it with the author's name
  Scenario: Meera sees Arjun's saved note
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When Meera loads the LPA's comments
    Then the request is answered with status 200
    And the comments answer has annotation "a1" by "Arjun Mehta"

  # H16 — Happy path: a reply threads under the note
  Scenario: Meera replies to Arjun's note
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When Meera replies "Fixed in v2" to annotation "a1" as annotation "r1"
    Then the request is answered with status 201
    And annotation "r1" is a reply to "a1"
    And annotation "r1" is stored on page 4 as written by Meera

  # H17 — Happy path: the author edits his own note
  Scenario: Arjun edits his note
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When Arjun changes annotation "a1" to "Should be 2.0%"
    Then the request is answered with status 200
    And annotation "a1" says "Should be 2.0%"

  # H18, E41 — Happy path: deleting a note deletes its thread, other people's replies included
  Scenario: Arjun deletes his note and its replies go with it
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    And Meera replies "Fixed in v2" to annotation "a1" as annotation "r1"
    And Ravi replies "Agreed" to annotation "a1" as annotation "r2"
    When Arjun deletes annotation "a1"
    Then the request is answered with status 204
    And the LPA has 0 comments

  # E30, X12 — Edge case: someone else's note cannot be changed or deleted
  Scenario: Meera cannot change or delete Arjun's note
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When Meera changes annotation "a1" to "Meera was here"
    Then the request is answered with status 403
    When Meera deletes annotation "a1"
    Then the request is answered with status 403
    And annotation "a1" says "Should be 2%"

  # H19 — Happy path: the uploader is alerted in-app, never by email
  Scenario: Meera is alerted when Arjun comments
    Given the email queue is cleared
    And Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When the comment alerts are sent
    Then Meera has 1 comment alert
    And Meera's comment alert says "Arjun Mehta commented on LPA – Ledger Showcase Fund (page 4)"
    And Arjun has 0 comment alerts
    And no comment alert email is sent

  # H20, E38 — Happy path: the author of a reply is never alerted about it
  Scenario: Meera's reply alerts Arjun and not Meera
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    And Meera replies "Fixed in v2" to annotation "a1" as annotation "r1"
    When the comment alerts are sent
    Then Arjun has 1 comment alert
    And Meera has 1 comment alert

  # E37 — Edge case: each person is alerted once per comment, however often they commented before
  Scenario: Ravi's note alerts Meera and Arjun once each
    Given Arjun saves the note "One" on page 1 as annotation "a1"
    And Arjun saves the note "Two" on page 2 as annotation "a2"
    And Ravi saves the note "Three" on page 3 as annotation "a3"
    When the comment alerts are sent
    And the comment alerts are sent
    Then Meera has 3 comment alerts
    And Arjun has 1 comment alert
    And Ravi has 0 comment alerts

  # E39 — Edge case: an earlier commenter who left the firm is not alerted
  Scenario: Ravi, now at Banyan Capital, is not alerted
    Given Banyan Capital has an employee Kavya
    And Ravi saves the note "Check fees" on page 2 as annotation "a1"
    And the comment alerts are sent
    And Ravi has moved to Banyan Capital
    When Arjun saves the note "Should be 2%" on page 4 as annotation "a2"
    And the comment alerts are sent
    Then Ravi has 0 comment alerts
    And Meera has 2 comment alerts

  # E46 — Edge case: a comment deleted before its alert goes out alerts no one
  Scenario: A note deleted before its alert is sent
    Given Arjun saves the note "Oops" on page 4 as annotation "a1"
    When annotation "a1" is deleted before its alert is sent
    Then Meera has 0 comment alerts

  # E35 — Edge case: 5,000 characters is the most a comment may hold
  Scenario: A 5,000-character note is saved and a 5,001-character note is refused
    When Arjun saves a note of 5000 characters as annotation "a1"
    Then the request is answered with status 201
    When Arjun saves a note of 5001 characters as annotation "a2"
    Then the request is answered with status 422
    And the viewer's answer says "Comments can be at most 5,000 characters."
    And the LPA has 1 comment

  # E36 — Edge case: 1,000 comments per document
  Scenario: The 1,000th comment is saved and the 1,001st is refused
    Given the LPA already has 999 comments
    When Arjun saves the note "Last one" on page 1 as annotation "a1000"
    Then the request is answered with status 201
    When Arjun saves the note "One too many" on page 1 as annotation "a1001"
    Then the request is answered with status 422
    And the viewer's answer says "This document already has 1,000 comments."

  # E40 — Edge case: a retried save makes one comment, not two
  Scenario: The same note sent twice is stored once
    When Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    And Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    Then the request is answered with status 200
    And the LPA has 1 comment

  # E43 — Edge case: markup in a note is stored as text, and rich text is dropped
  Scenario: A note containing HTML is kept as plain text
    When Arjun sends annotation "a1" as the XFDF:
      """
      <?xml version="1.0" encoding="UTF-8" ?><xfdf xmlns="http://ns.adobe.com/xfdf/"><annots><text page="0" name="a1" title="u0"><contents>&lt;img src=x onerror=alert(1)&gt;</contents><contents-richtext><body><p>bold</p></body></contents-richtext></text></annots></xfdf>
      """
    Then the request is answered with status 201
    And the stored annotation "a1" has no rich text

  # X14 — Error case: only highlights and notes are stored
  Scenario Outline: An annotation kind the viewer does not offer is refused
    When Arjun sends annotation "a1" as a <element> element
    Then the request is answered with status 422
    And the viewer's answer says "This kind of comment is not supported."
    And the LPA has 0 comments

    Examples:
      | element |
      | stamp   |
      | link    |
      | ink     |

  # X15 — Error case: one annotation, named as the request names it
  Scenario: A snippet whose name does not match the request is refused
    When Arjun sends annotation "a1" as the XFDF:
      """
      <?xml version="1.0" encoding="UTF-8" ?><xfdf xmlns="http://ns.adobe.com/xfdf/"><annots><text page="0" name="zzz" title="u0"><contents>x</contents></text><text page="1" name="a1" title="u0"><contents>y</contents></text></annots></xfdf>
      """
    Then the request is answered with status 422
    And the viewer's answer says "This comment could not be read."

  # X16 — Error case: the author is always the signed-in user
  Scenario: A note claiming another author is stored under the real one
    When Arjun sends annotation "a1" claiming to be written by Meera
    Then the request is answered with status 201
    And annotation "a1" is stored on page 4 as written by Arjun

  # X17 — Error case: a snippet over 20 KB is refused
  Scenario: An oversized comment is refused
    When Arjun sends annotation "a1" of 21 KB
    Then the request is answered with status 422
    And the viewer's answer says "This comment is too large."

  # X18 — Error case: no DOCTYPE, so no XML entity tricks
  Scenario: A comment with an XML entity is refused
    When Arjun sends annotation "a1" as the XFDF:
      """
      <?xml version="1.0"?><!DOCTYPE x [<!ENTITY e SYSTEM "file:///etc/passwd">]><xfdf xmlns="http://ns.adobe.com/xfdf/"><annots><text page="0" name="a1"><contents>&e;</contents></text></annots></xfdf>
      """
    Then the request is answered with status 422
    And the LPA has 0 comments

  # H13 (comments half) — Happy path: comments go with the document
  Scenario: Deleting the document deletes its comments
    Given Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When the LPA is deleted
    Then the deleted LPA has no reading records or comments

  # E31 — Edge case: an LP's viewer is not set up for comments at all
  @rack_test
  Scenario: An LP opening a commented document gets no comment tools
    Given Sunrise Family Office has an investor user Priya
    And the LPA is public
    And Arjun saves the note "Should be 2%" on page 4 as annotation "a1"
    When Priya opens the LPA page
    Then the viewer is set up as an outside reader

  # E32 — Edge case: a link reader's viewer is not set up for comments
  @rack_test
  Scenario: A link reader gets no comment tools
    Given the LPA was emailed to "legal@abc-law.com" as a view-only link
    When the link reader opens the LPA
    Then the viewer is set up as an outside reader

  # E33 — Edge case: another firm's staff are outside readers
  @rack_test
  Scenario: Another firm's employee gets no comment tools on a public document
    Given Banyan Capital has an employee Kavya
    And the LPA is public
    When Kavya opens the LPA page
    Then the viewer is set up as an outside reader

  # H14 (page half) — Happy path: a staff member's viewer is set up for comments
  @rack_test
  Scenario: Arjun's viewer is set up for comments
    When Arjun opens the LPA page
    Then the viewer is set up as fund-side for Arjun
