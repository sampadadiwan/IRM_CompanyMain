# Deleted documents and who deleted them (Jarvis + MCP): docs/modules/ai/jarvis/deleted_documents_lookup.md
# The tool is read-only; the screen it links (show_deleted) has Restore.
@jarvis @ai @rack_test
Feature: Deleted documents lookup

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has deleted documents:
      | name                  | folder                   | owner      | deleted by | on         |
      | Call Notice Anil.pdf  | Fund 1 Data Room         | remittance | Arjun      | 2026-11-10 |
      | NDA Template.pdf      | Fund 1 Data Room/Investors | fund     | Priya      | 2026-12-02 |
      | Board Pack.pdf        | Legal Private            | fund       | Priya      | 2026-12-03 |
    And Meera has started Jarvis

  Scenario: A deleted remittance notice shows name, owner, who, when and where from
    When I ask for deleted documents with '{"name_contains": "Call Notice"}'
    Then the deleted answer has 1 row
    And the deleted row 1 says name "Call Notice Anil.pdf" and deleted_by "Arjun Rao" and ip_address "10.1.2.3"
    And the deleted row 1 is owned by the remittance of "Anil Kulkarni"
    And the deleted row 1 is in folder "/Fund 1 Data Room"
    And the deleted row 1 has deleted_at on "2026-11-10"

  Scenario: A data room folder includes its subfolders
    When I ask for deleted documents in the folder "Fund 1 Data Room"
    Then the deleted answer names "Call Notice Anil.pdf, NDA Template.pdf"
    And the deleted answer does not name "Board Pack.pdf"

  Scenario: The folder can be found by its exact name
    When I ask for deleted documents with '{"folder_name": "Investors"}'
    Then the deleted answer names "NDA Template.pdf"

  Scenario: Another firm's deleted documents never appear
    Given "Other Capital" has a deleted document "Secret Memo.pdf" deleted by "Zed Other"
    When I ask for deleted documents with '{}'
    Then the deleted answer does not name "Secret Memo.pdf"
    And the deleted answer names "Call Notice Anil.pdf, NDA Template.pdf, Board Pack.pdf"

  Scenario: A user without access to a private folder does not see what was deleted from it
    Given "Rahul Menon" can open the fund's documents but is not a company admin
    When Rahul asks for deleted documents with '{}'
    Then the deleted answer names "NDA Template.pdf"
    And the deleted answer does not name "Board Pack.pdf"

  Scenario: Filter by who deleted
    When I ask for deleted documents with '{"deleted_by": "priya"}'
    Then the deleted answer names "NDA Template.pdf, Board Pack.pdf"
    And the deleted answer does not name "Call Notice Anil.pdf"

  Scenario: Filter by date range, inclusive
    When I ask for deleted documents with '{"deleted_from": "2026-12-01", "deleted_to": "2026-12-02"}'
    Then the deleted answer names "NDA Template.pdf"
    And the deleted answer does not name "Board Pack.pdf, Call Notice Anil.pdf"

  Scenario: An unreadable date is refused, not ignored
    When I ask for deleted documents with '{"deleted_from": "last month"}'
    Then the deleted answer is an error mentioning "deleted_from"

  Scenario: Filter by the call, the fund or the owner
    When I ask for deleted documents with '{"capital_call_id": "{call}"}'
    Then the deleted answer names "Call Notice Anil.pdf"
    And the deleted answer does not name "NDA Template.pdf"

  Scenario: Deleted folders are listed with who deleted them
    Given the folder "Old Drafts" in Demo Capital was deleted by "Priya"
    When I ask for deleted documents with '{"kind": "folders"}'
    Then the deleted answer names "Old Drafts"
    And the deleted row 1 says name "Old Drafts" and deleted_by "Priya Nair" and ip_address "10.1.2.3"
    And the deleted list link opens the folders screen

  Scenario: A deletion with no signed-in user reads System
    Given the document "Import Leftover.pdf" in Demo Capital was deleted by a background job
    When I ask for deleted documents with '{"name_contains": "Leftover"}'
    Then the deleted row 1 says name "Import Leftover.pdf" and deleted_by "System" and ip_address ""

  Scenario: Nothing deleted still gives the link
    When I ask for deleted documents with '{"name_contains": "no such file"}'
    Then the deleted answer says none match
    And the deleted list link opens the documents screen

  Scenario: A capped deleted-by search says so, and a date range reaches older deletions
    Given Arjun deleted 5 more documents one a day from "2026-10-01"
    And the deleted-by search looks at only the latest 3 deletions
    When I ask for deleted documents with '{"deleted_by": "arjun"}'
    Then the deleted answer says it searched only the latest 3 and suggests a date range
    When I ask for deleted documents with '{"deleted_by": "arjun", "deleted_from": "2026-10-01", "deleted_to": "2026-10-03"}'
    Then the deleted answer names "Old 1.pdf, Old 2.pdf, Old 3.pdf"
    And the deleted answer has no cap note

  Scenario: A capped access check says so for a non-admin
    Given "Rahul Menon" can open the fund's documents but is not a company admin
    And the access check looks at only the latest 2 deleted documents
    When Rahul asks for deleted documents with '{}'
    Then the deleted answer says access was checked for the latest 2 and suggests narrowing

  Scenario: Every answer links the show_deleted screen with the same filters
    When I ask for deleted documents with '{"name_contains": "Call", "deleted_by": "arjun", "deleted_from": "2026-11-01", "folder_name": "Fund 1 Data Room"}'
    Then the deleted list link opens the documents screen
    And the deleted list link carries "q[name_cont]=Call" and "deleted_by=arjun" and "deleted_from=2026-11-01"
    When I open the deleted list link
    Then the deleted screen lists "Call Notice Anil.pdf"
    And the deleted screen shows "Arjun Rao" as who deleted it
    And the deleted screen does not list "NDA Template.pdf"

  Scenario: The screen's Deleted By still works for a plain page
    When I open the deleted documents screen
    Then the deleted screen lists "Board Pack.pdf"
    And the deleted screen shows "Priya Nair" as who deleted it

  Scenario: Jarvis shows the link in the table card and the model is told not to read it
    When Meera forwards tool call "list_deleted_documents" as "dd_1" for turn 1 with:
      """
      {"folder_name": "Fund 1 Data Room"}
      """
    Then Jarvis answers 200
    When Meera forwards tool call "show_table" as "dd_2" for turn 1 with:
      """
      {"call_ref": "dd_1", "columns": ["name", "deleted_by", "deleted_at", "deleted_list_link"]}
      """
    Then the screen shows "Call Notice Anil.pdf"
    And the screen shows "Arjun Rao"
    And the screen has a Restore link to the documents screen
    And the screen has no heading "Deleted list link"

  Scenario: The tool is on Jarvis's read list and there is no restore tool
    Then Jarvis may call "list_deleted_documents"
    And no MCP tool or Jarvis tool restores a deleted document

  # add-jarvis-slow-brain wave 2 — "This page" no longer refuses this tool: on a record's page the lookup is narrowed to that record (the fund's,
  # the call's or the investor's own filter, else owner_type + owner_id), and the model's own narrower choices still work
  @rack_test
  Scenario: On a fund's page only that fund's deletions
    Given Demo Capital has a deleted document "Fund Two Memo.pdf" filed on the fund "Fund 2"
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera asks the deleted documents tool for everything
    Then Jarvis answers 200
    And the deleted answer for the model names "Call Notice Anil.pdf, NDA Template.pdf, Board Pack.pdf"
    And the deleted answer for the model does not name "Fund Two Memo.pdf"

  @rack_test
  Scenario: On a remittance's page only what was filed on it
    When Meera starts Jarvis from the remittance page of "Anil Kulkarni"
    And Meera asks the deleted documents tool for everything
    Then Jarvis answers 200
    And the deleted answer for the model names "Call Notice Anil.pdf"
    And the deleted answer for the model does not name "NDA Template.pdf"

  @rack_test
  Scenario: On a capital call's page only its remittances' documents
    When Meera starts Jarvis from the page of the capital call "Call 4"
    And Meera asks the deleted documents tool for everything
    Then Jarvis answers 200
    And the deleted answer for the model names "Call Notice Anil.pdf"
    And the deleted answer for the model does not name "Board Pack.pdf"

  @rack_test
  Scenario: Asking about another fund on a fund's page is refused, not swapped
    Given Demo Capital has a deleted document "Fund Two Memo.pdf" filed on the fund "Fund 2"
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera asks the deleted documents tool about the fund "Fund 2"
    Then the model hears "a record other than Fund 1"

