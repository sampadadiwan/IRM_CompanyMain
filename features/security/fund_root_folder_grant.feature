@documents @security
Feature: Sharing a fund's own folder with one LP does not share another LP's commitment documents (coverage review 2026-12-08, access.md gap 2)
  Commitment documents live in /Funds/<fund>/Commitments/<LP> (CommitmentDocuments#folder_path), below
  the fund's own folder. A folder grant always cascades (AccessRightsController#create) and
  FolderAccessJob copies it onto every document in every descendant folder, Meera's included.
  DocumentPolicy#show_investor? then only asks Document.for_investor, which matches the copied
  right, and never checks that the document's owner (Meera's commitment) belongs to the viewer.

  Background:
    Given the fund "Sahyadri Fund I" of "Sahyadri Capital" has LPs Kiran and Meera, each with a commitment
    And Meera's commitment has the uploaded document "Meera Side Letter"
    And the fund manager shares the fund's own folder with Kiran

  # DOCUMENTS-COV-1 — Error case: Kiran cannot open Meera's commitment document by its link
  Scenario: The LP cannot open another LP's commitment document after a fund-folder grant
    Given I log in as the LP user of "Kiran"
    When I open the document "Meera Side Letter" by its link
    Then I am refused with Access Denied

  # DOCUMENTS-COV-2 — Error case: the fund page's documents panel does not list Meera's commitment document for Kiran
  Scenario: The LP's fund documents panel does not list another LP's commitment document
    Given I log in as the LP user of "Kiran"
    When I open the Documents section of the fund page as the investor
    Then the fund documents panel does not list "Meera Side Letter"
