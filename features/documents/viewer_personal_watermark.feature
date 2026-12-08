@documents
Feature: Personal watermark in the document viewer
  The watermark names the person reading - "name · email", or the link's email for an emailed-link
  reader - and the viewer adds the date-time when the page opens, downloads or prints. The stamping
  into downloads runs in the browser (custom/pdf_viewer/stamped_copy.js); these scenarios check what
  the server hands the viewer. openspec/changes/pdf-viewer-enhancements/business-rules.md § 1

  Background:
    Given Golden Capital has the 12-page LPA uploaded by Meera, with Arjun and Ravi on staff
    And Sunrise Family Office has an investor user Priya
    And the LPA is public

  # H1 — Happy path: a signed-in reader is named by name and email
  @rack_test
  Scenario: Priya's watermark names her
    When Priya opens the LPA page
    Then the watermark names "Priya Shah · priya@sunrise.in"

  # E1 — Edge case: fund staff are named too
  @rack_test
  Scenario: Meera's watermark names her
    When Meera opens the LPA page
    Then the watermark names "Meera Iyer · meera@goldencap.in"

  # H2 — Happy path: a link reader is named by the link's email
  @rack_test
  Scenario: The link reader's watermark is the link email
    Given the LPA was emailed to "legal@abc-law.com" as a view-only link
    When the link reader opens the LPA
    Then the watermark names "legal@abc-law.com"

  # E2 — Edge case: a signed-in user on a share link is the link reader
  @rack_test
  Scenario: Arjun opening the link is watermarked with the link email
    Given the LPA was emailed to "legal@abc-law.com" as a view-only link
    When Arjun opens the LPA through the link
    Then the watermark names "legal@abc-law.com"
