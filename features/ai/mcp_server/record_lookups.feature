# Notes, tasks and documents on any record and what is under it: list_notes, list_tasks, find_documents, about_record (RecordFamily).
# Called over /mcp as an external AI client calls them; Jarvis and the Support Assistant use the same lookups in-process.
@api @ai
Feature: What is written, to be done and filed on a record

  Background:
    Given there is a user "first_name=Meera;last_name=Iyer" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And the user's entity has MCP enabled
    And the user has an MCP access token
    And Blue Peak, another firm, has the investor "Zoya Khan" and the formula "Blue Fee"
    And "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And the deal "Nova Robotics Series B" has the steps "Term sheet sent, Due diligence"
    And "Ravi Menon" is at "Term sheet sent" on the deal "Nova Robotics Series B", last contacted 3 days ago
    And these are written on records:
      | kind | on           | name       | text                                             |
      | note | DealInvestor | Ravi Menon | Asked for the SkillSprout papers. Not agreed yet |
      | note | Investor     | Ravi Menon | Annual review went well                          |
      | task | DealInvestor | Ravi Menon | Send the term sheet                              |

  # The deal's notes and tasks are on its investors' rows: each comes with the investor and the deal, and the record alone has none
  Scenario: A deal's notes and tasks are on its investors
    When the MCP client looks up "list_notes" on the Deal "Nova Robotics Series B" with '{}'
    Then the tool result names '"investor":"Ravi Menon","deal":"Nova Robotics Series B"'
    And the tool result lists 1 rows
    When the MCP client looks up "list_tasks" on the Deal "Nova Robotics Series B" with '{"state": "open", "assigned_to": "me"}'
    Then the tool result names "Send the term sheet"
    And the tool result names '"created_by":"Meera Iyer"'
    When the MCP client looks up "list_tasks" on the Deal "Nova Robotics Series B" with '{"include_related": false}'
    Then the tool result names "not the same as nothing to do"

  # The words of a note are rich text: the old details_cont filter found nothing, whatever was asked
  Scenario: Notes are found by their words
    When the MCP client calls "list_notes" with '{"words": ["skillsprout"]}'
    Then the tool result lists 1 rows
    And the tool result names "Asked for the SkillSprout papers"
    When the MCP client calls "list_notes" with '{"query": {"details_cont": "SkillSprout"}}'
    Then the tool result is an error naming "words"
    When the MCP client calls "list_notes" with '{"record_id": 1}'
    Then the tool result is an error naming "go together"

  # A paper filed under the investor is found from the investor. One name on two records is said, and an assistant's own files are never listed
  Scenario: Documents under a record, by name and link only
    Given these documents are filed:
      | name           | on           | record     | signed |
      | Term Sheet     | DealInvestor | Ravi Menon | no     |
      | Side Letter    | Investor     | Ravi Menon | yes    |
      | Side Letter    | DealInvestor | Ravi Menon | no     |
      | Assistant plan | SupportAgent |            | no     |
    When the MCP client looks up "find_documents" on the Investor "Ravi Menon" with '{}'
    Then the tool result lists 3 rows
    And the tool result names "Several documents have the same name (Side Letter)"
    # A document with no tag is not signed too
    When the MCP client looks up "find_documents" on the Investor "Ravi Menon" with '{"signing": "not_signed"}'
    Then the tool result lists 2 rows
    When the MCP client calls "find_documents" with '{"view": "count"}'
    Then the tool result names '"counted_by":"All together","documents":3'
    And the tool result does not name "Assistant"
    When the MCP client calls "find_documents" with '{"name": "Assistant plan"}'
    Then the tool result names "No document that matches"
    When the MCP client calls "get_document" with '{"name": "Side Letter"}'
    Then the tool result names "2 documents fit the name"

  # The task about Ravi is filed on the fund: it is found by his name. What there is none of says so
  Scenario: One record at a glance
    Given these are written on records:
      | kind | on   | name                 | text                             |
      | task | Fund | Golden Angels Fund I | Chase Ravi Menon for the payment |
    When the MCP client looks up "about_record" on the Investor "Ravi Menon" with '{}'
    Then the tool result names '"notes":{"total":2'
    And the tool result names '"filed_elsewhere_but_name_it":[{"details":"Chase Ravi Menon for the payment"'
    And the tool result names '"meetings":{"coming":"none recorded"'
    When the MCP client looks up "about_record" on the Investor "Ravi Menon" with '{"sections": ["money"]}'
    Then the tool result names "not one of"

  # Another firm's record reads as a missing one
  Scenario: Another firm's record
    Given these documents are filed:
      | name           | on       | record    | signed |
      | Zoya Agreement | Investor | Zoya Khan | no     |
    When the MCP client looks up "find_documents" on the Investor "Zoya Khan" with '{}'
    Then the tool result is an error naming "not found or no access"
    When the MCP client looks up "about_record" on the Investor "Zoya Khan" with '{}'
    Then the tool result is an error naming "not found or no access"
    When the MCP client calls "find_documents" with '{"name": "Zoya"}'
    Then the tool result does not name "Zoya Agreement"

  # An allocation run leaves rows pointing at its own SQLite copies, which have no connection: reading one broke the whole list
  Scenario: A note on a record that cannot be read
    Given these are written on records:
      | kind | on       | name       | text           |
      | note | Investor | Ravi Menon | Kept elsewhere |
    And the note "Kept elsewhere" is on the engine's copy "CapitalCommitmentSqlite" 12
    When the MCP client calls "list_notes" with '{}'
    Then the tool result lists 3 rows
    And the tool result names '"about":"CapitalCommitmentSqlite 12"'

  # Fifty are put to the document rules for staff: a count of them must not read as all
  Scenario: Staff are told when only the newest documents were counted
    Given "Kabir Shah" is a Golden Angels employee
    And "Kabir" has filed 51 public documents
    And "Kabir" uses the MCP client
    When the MCP client calls "find_documents" with '{"view": "count"}'
    Then the tool result names '"counted_by":"All together","documents":50'
    And the tool result names "Only the 50 newest were looked at"
    When the MCP client calls "find_documents" with '{"limit": 5}'
    Then the tool result names "Only the 50 newest were looked at"

  # Staff who are not company admins never learn how much they were not shown; an investor is not offered these lookups
  Scenario: Staff and investors
    Given these documents are filed:
      | name       | on           | record     | signed |
      | Term Sheet | DealInvestor | Ravi Menon | no     |
    And "Kabir Shah" is a Golden Angels employee
    And "Kabir" uses the MCP client
    When the MCP client calls "find_documents" with '{}'
    Then the tool result names "Only documents this user filed themselves"
    And the tool result does not name "Term Sheet"
    And an investor is refused "find_documents, about_record"
