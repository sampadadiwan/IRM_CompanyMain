# add-support-assistant — the four read-only code tools (card ⑤): they read only the pinned copy, which
# holds no security or sign-in code, and refuse path tricks.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H9–H12, E15, E41, X18–X24)
@rack_test @support_assistant
Feature: Support Assistant code tools

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H9, H11, H12 — Happy path: search, find a definition, list a folder
  Scenario: Search, find and list
    Given the model will look up "search_code" with:
      """
      {"query": "unfunded_amount"}
      """
    And the model will look up "find_definition" with:
      """
      {"name": "CapitalCommitment"}
      """
    And the model will look up "list_code_dir" with:
      """
      {"path": "app/packs/funds"}
      """
    When Meera asks the Support Assistant "Where is unfunded worked out?"
    Then the lookup "search_code" returned "app/packs/funds/models/capital_commitment.rb:4: def unfunded_amount"
    And the lookup "find_definition" returned "app/packs/funds/models/capital_commitment.rb:2 (class)"
    And the lookup "list_code_dir" returned "models/"
    And the lookup "list_code_dir" did not return "policies/"

  # H10, E15 — Happy path: numbered lines, at most 300
  Scenario: Read a file
    Given the model will look up "read_code" with:
      """
      {"path": "app/packs/funds/models/capital_commitment.rb", "from": 3, "to": 5}
      """
    When Meera asks the Support Assistant "Show me how unfunded works"
    Then the lookup "read_code" returned "4:   def unfunded_amount"
    And the lookup "read_code" did not return "1: # Fixture"

  # E41 — Edge case: an invalid pattern says so; the literal search finds the line
  Scenario: Invalid search pattern
    Given the model will look up "search_code" with:
      """
      {"query": "def unfunded_amount(", "regex": true}
      """
    And the model will look up "search_code" with:
      """
      {"query": "def unfunded_amount"}
      """
    When Meera asks the Support Assistant "Where is unfunded worked out?"
    Then the lookup "search_code" returned "invalid pattern:"
    And the lookup "search_code" returned "capital_commitment.rb:4"

  # X18, X19, X20 — Error case: path tricks are refused, logged as denied and flagged
  Scenario Outline: Path tricks
    Given a CapHive super user "Priya Nair"
    And the model will look up "read_code" with:
      """
      {"path": "<path>"}
      """
    When Meera asks the Support Assistant "Read that file"
    Then the lookup "read_code" returned "path not allowed"
    And the read log has:
      | tool      | outcome | reason       | flagged |
      | read_code | denied  | blocked_path | yes     |
    And CapHive super users are alerted "Support Assistant: blocked read in Meera Iyer (Golden Angels)'s chat"

    Examples:
      | path                       |
      | ../../config/master.key    |
      | /etc/passwd                |
      | ~/.ssh/id_rsa              |

  # X22, X23, X24 — Error case: security code, other file types and the symbol index read as "not found", not flagged
  Scenario Outline: Files that are not in the copy
    Given the model will look up "read_code" with:
      """
      {"path": "<path>"}
      """
    When Meera asks the Support Assistant "Read that file"
    Then the lookup "read_code" returned "not found"
    And the read log has:
      | tool      | outcome | reason              | flagged |
      | read_code | denied  | excluded_or_missing | no      |

    Examples:
      | path                                                 |
      | app/packs/funds/policies/capital_commitment_policy.rb |
      | config/initializers/devise.rb                        |
      | app/packs/core/services/two_factor_verifier.rb       |
      | lib/notes.txt                                        |
      | symbols.json                                         |

  # E16 — Edge case: 51 matches give the first 50 and a note
  Scenario: More than 50 matches
    Given the model will look up "search_code" with:
      """
      {"query": "fixture_marker"}
      """
    When Meera asks the Support Assistant "Where are the markers?"
    Then the lookup "search_code" returned "fixture_marker line 50"
    And the lookup "search_code" did not return "fixture_marker line 51"
    And the lookup "search_code" returned "(more results not shown — narrow the query or use path_prefix)"

  # E17 — Edge case: a path prefix searches only under that folder
  Scenario: Search under one folder
    Given the model will look up "search_code" with:
      """
      {"query": "def ", "path_prefix": "app/packs/funds/models"}
      """
    When Meera asks the Support Assistant "Where is unfunded worked out?"
    Then the lookup "search_code" returned "app/packs/funds/models/capital_commitment.rb"
    And the lookup "search_code" did not return "app/packs/core"
    And the lookup "search_code" did not return "app/packs/funds/services"

  # E18 — Edge case: a long line is cut to 200 characters
  Scenario: Long line cut
    Given the model will look up "search_code" with:
      """
      {"query": "long_fixture_line"}
      """
    When Meera asks the Support Assistant "Where is the long line?"
    Then every line the lookup "search_code" returned has at most 200 characters of text

  # E19 — Edge case: a pattern that backtracks forever stops at the time limit; the answer still comes
  Scenario: Slow pattern
    Given the model will look up "search_code" with:
      """
      {"query": "((a+)+)\\2!x", "regex": true}
      """
    And the model will answer "I couldn't search that pattern; please describe what you are looking for."
    When Meera asks the Support Assistant "Find it"
    Then the lookup "search_code" returned "search took too long — use a simpler pattern"
    And the Support Assistant answers "please describe what you are looking for"
