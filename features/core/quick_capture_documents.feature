@core
Feature: Quick add - put a document on the record on screen with Alt+D
  Press Alt+D (or use the "+" menu, Ctrl+K, or + Add in Quick view) on a record's page: choose a file,
  Ctrl+Enter, and the document is on that record without leaving the page. A document always goes on
  a record, so there is no "Just for me".

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund is called "Alpha AIF I"

  # DOC-H1 — Happy path: D on a fund page; the name comes from the file; Quick view lists it
  Scenario: DOC-H1 Add a document to a fund with Alt+D
    When I visit the fund page
    And I press the key "Alt+d"
    Then the quick capture popup should open with the chip "Alpha AIF I"
    And the "Document" tab should be open
    When I choose the quick document file "CashFlow.xlsx"
    Then the quick document name should read "CashFlow"
    When I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Document added to Alpha AIF I"
    And I should still be on that fund page
    And the document "CashFlow" should be saved on "the fund" in its main folder
    When I open Quick view
    Then the Quick view "Documents" section should list, in order, "CashFlow"

  # DOC-H2 — Happy path: a subfolder of the fund is picked; a folder shared with stakeholders says so
  Scenario: DOC-H2 Pick a subfolder, and be told when it is shared
    Given the fund has the documents subfolder "LPAC"
    And the fund has the documents subfolder "Shared Reports" shared with stakeholders
    When I visit the fund page
    And I press the key "Alt+d"
    Then the quick document folders should offer "Alpha AIF I, Data Room, LPAC, Private Documents, Reports, Shared Reports"
    When I pick the quick document folder "Shared Reports"
    Then the popup should stay open showing "This folder is shared with stakeholders"
    When I pick the quick document folder "LPAC"
    Then the popup should not name "This folder is shared with stakeholders"
    When I choose the quick document file "CashFlow.xlsx"
    And I click "Add document" in the popup
    Then the popup should close and the page should say "Document added to Alpha AIF I"
    And the document "CashFlow" should be saved in the folder "LPAC"

  # DOC-H3 — Happy path: on a call, change the record to its fund; the folder list follows
  Scenario: DOC-H3 The folder list follows the linked record
    Given the fund has the capital call "Q3 2026 Drawdown"
    And the fund has the documents subfolder "LPAC"
    When I open the capital call's own page
    And I press the key "Alt+d"
    Then the quick capture popup should open with the chip "Q3 2026 Drawdown"
    And the quick document tab should have no folder picker
    When I change the linked record to "Alpha AIF I"
    Then the quick document folders should offer "Alpha AIF I, Data Room, LPAC, Private Documents, Reports"
    When I choose the quick document file "CashFlow.xlsx"
    And I click "Add document" in the popup
    Then the popup should close and the page should say "Document added to Alpha AIF I"
    And the document "CashFlow" should be saved on "the fund" in its main folder

  # DOC-H4 — Happy path: More options keeps the name and folder on the full document form
  Scenario: DOC-H4 More options carries the name and folder
    Given the fund has the documents subfolder "LPAC"
    When I visit the fund page
    And I press the key "Alt+d"
    And I pick the quick document folder "LPAC"
    And I name the quick document "LPAC minutes"
    And I click "More options" in the popup
    Then the full document form should open with the name "LPAC minutes" for the folder "LPAC"
    When I choose the file "CashFlow.xlsx" on the full document form and save
    Then the document "LPAC minutes" should be saved in the folder "LPAC"

  # DOC-H5 — Happy path: + Add in an open Quick view; the list there refreshes
  Scenario: DOC-H5 Quick view refreshes after a document is added
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Documents" section should say "No documents yet. Press Alt+D to add one."
    When I click "Add" in the Quick view "Documents" section
    And I choose the quick document file "CashFlow.xlsx"
    And I click "Add document" in the popup
    Then the Quick view "Documents" section should list, in order, "CashFlow"

  # DOC-H6 — Happy path: the pages that had no Documents tab have one, and it refreshes after an add
  Scenario: DOC-H6 The capital call's Documents tab shows the new document
    Given the fund has the capital call "Q3 2026 Drawdown"
    When I open the Documents tab of the capital call
    And I press the key "Alt+d"
    And I choose the quick document file "CashFlow.xlsx"
    And I click "Add document" in the popup
    Then the popup should close and the page should say "Document added to Q3 2026 Drawdown"
    And the Documents tab should show "CashFlow" without the page reloading

  Scenario: DOC-H7 The stakeholder's Documents tab sits in Activity and See all opens it
    Given my firm has the investor "Kotak LP" with a note "Met at the AGM"
    And the investor has the document "Side letter draft"
    When I open the investor's own page
    And I open Quick view
    And I click "See all (1)" in the Quick view "Documents" section
    Then the Documents tab should be open under "Activity" listing "Side letter draft"

  Scenario: DOC-H8 The capital distribution has a Documents tab
    Given the fund has the capital distribution "Interim payout"
    When I open the Documents tab of the capital distribution
    Then the Documents tab should be open

  # DOC-H9 — Happy path: a list drawn straight into the page (KYC) refreshes too, and the KYC's investor is named
  Scenario: DOC-H9 A document added to a KYC shows in its list
    Given my firm has the investor "Kotak LP" with a note "Met at the AGM"
    And the investor has an individual KYC "Rahul Mehta"
    When I open the individual KYC's page
    And I mark the page
    And I press the key "Alt+d"
    Then the popup should stay open showing "Kotak LP will be able to see this document."
    When I choose the quick document file "CashFlow.xlsx"
    And I click "Add document" in the popup
    Then the Documents tab should show "CashFlow" without the page reloading

  # DOC-E1 — Edge case: no record on the page, so nowhere to put a document
  Scenario: DOC-E1 D does nothing on a list page and the tab is not offered
    When I open the funds list
    And I press the key "Alt+d"
    Then the quick capture popup should not open
    When I press the key "Alt+t"
    Then the quick capture popup should open with the chip "Just for me"
    And the "Document" tab should not be offered

  # DOC-E2 — Edge case: g then d still goes to the Documents page
  Scenario: DOC-E2 g then d still goes to Documents
    When I visit the fund page
    And I press "g" then "d"
    Then I should be on the documents page

  # DOC-E3 — Edge case: a template is not one of the record's documents in Quick view
  Scenario: DOC-E3 Quick view leaves templates out
    Given the fund has the document "Board minutes"
    And the fund has the template "Call notice"
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Documents" section should list, in order, "Board minutes"
    And the Quick view "Documents" section should say "1 document"

  # DOC-E4 — Edge case: a user without documents gets neither the key nor the section
  Scenario: DOC-E4 No Document tab or section without access to documents
    Given I have no access to documents
    When I visit the fund page
    And I press the key "Alt+d"
    Then the quick capture popup should not open
    When I open Quick view
    Then Quick view should have no Documents section

  # DOC-X1 — Error case: no file; what was typed stays
  Scenario: DOC-X1 A document without a file is refused
    When I visit the fund page
    And I press the key "Alt+d"
    And I name the quick document "LPAC minutes"
    And I click "Add document" in the popup
    Then the popup should stay open showing "Please choose a file."
    And the quick document name should read "LPAC minutes"

  # DOC-X2 — Error case: no name; the file already uploaded is kept, so naming it is enough
  Scenario: DOC-X2 A document without a name is refused and keeps its file
    When I visit the fund page
    And I press the key "Alt+d"
    And I choose the quick document file "CashFlow.xlsx"
    And I name the quick document ""
    And I click "Add document" in the popup
    Then the popup should stay open showing "Please give the document a name."
    When I name the quick document "Cash flow Q3"
    And I click "Add document" in the popup
    Then the popup should close and the page should say "Document added to Alpha AIF I"
    And the document "Cash flow Q3" should be saved on "the fund" in its main folder

  # DOC-X3 — Error case: the record is cleared; a document can't be "just for me"
  Scenario: DOC-X3 A document needs a record
    When I visit the fund page
    And I press the key "Alt+d"
    And I choose the quick document file "CashFlow.xlsx"
    And I clear the linked record
    And I click "Add document" in the popup
    Then the popup should stay open showing "A document needs a record. Pick one in the Linked to menu."
    And no document "CashFlow" should be saved

  # DOC-X4 — Error case: a view-only fund refuses the document
  Scenario: DOC-X4 A view-only fund refuses the document
    Given I am signed in as an employee who can only view the fund
    When I visit the fund page
    And I press the key "Alt+d"
    And I choose the quick document file "CashFlow.xlsx"
    And I click "Add document" in the popup
    Then the popup should stay open showing "You can view Alpha AIF I but can't add documents to it."
    And no document "CashFlow" should be saved

  # DOC-H10 — Happy path: More options, then Save & Upload More: the second document stays in the folder too
  Scenario: DOC-H10 Save and Upload More keeps the folder picked in Quick add
    Given the fund has the documents subfolder "LPAC"
    When I visit the fund page
    And I press the key "Alt+d"
    And I pick the quick document folder "LPAC"
    And I name the quick document "LPAC minutes"
    And I click "More options" in the popup
    Then the full document form should open with the name "LPAC minutes" for the folder "LPAC"
    When I choose the file "CashFlow.xlsx" on the full document form and save to upload more
    Then the full document form should open for the folder "LPAC" again

  # DOC-H11 — Happy path: the picker takes one file, and choosing again replaces it
  Scenario: DOC-H11 A second file replaces the first
    When I visit the fund page
    And I press the key "Alt+d"
    Then the quick document picker should take one file
    When I choose the quick document file "CashFlow.xlsx"
    And I choose the quick document file "pan_card.pdf"
    Then the quick document name should read "pan_card"
    When I click "Add document" in the popup
    Then the popup should close and the page should say "Document added to Alpha AIF I"
    And the document "pan_card" should hold the file "pan_card.pdf"

  # DOC-E5 — Edge case: a deal's full form lists only its data room; the folder picked in Quick add stays selected
  Scenario: DOC-E5 More options on a deal keeps a folder outside the data room
    Given my firm has the deal "Series B"
    When I open the deal's own page
    And I press the key "Alt+d"
    And I click "More options" in the popup once its folders are in
    Then the full document form should have the deal's main folder selected

  # DOC-E6 — Edge case: More options with no record linked opens the full form, with its own folder list
  Scenario: DOC-E6 More options without a record
    When I visit the fund page
    And I press the key "Alt+d"
    And I clear the linked record
    And I click "More options" in the popup
    Then the full document form should open with no record

  # DOC-E7 — Edge case: the record has no folder yet; the one the save makes takes its parent's sharing
  Scenario: DOC-E7 The sharing note for a record without a folder of its own
    Given the fund has the capital call "Q3 2026 Drawdown"
    And the fund's own folder is shared with stakeholders and the capital call has no folder
    When I open the document tab's record part for the capital call
    Then it should say "This folder is shared with stakeholders"
