# add-jarvis-slow-brain phase 1 — the gold question set and its score. Worked examples: openspec/changes/add-jarvis-slow-brain/business-rules.md
# § 1 (H301–H303, E301–E310, X301, X302; X303 is in features/security/jarvis_slow_brain_isolation.feature). The task is run through the real
# rake file against a temporary copy of the item folder; no model is called.
@jarvis @ai @rack_test
Feature: Gold question set and score

  # H301 — Happy path: three anonymised tickets become three draft items
  Scenario: Clean tickets imported
    Given the gold folder holds the 30 seed items
    And a ticket file with these rows:
      | ticket_ref | channel | question                                   | topic   |
      | T-1        | email   | Why did the fee change for one investor?   | fees    |
      | T-2        | chat    | How do I resend a notice?                  | notices |
      | T-3        | whatsapp| Who has not paid Call 4?                   | calls   |
    When I import the ticket file
    Then the gold output says "Imported 3 · 0 need anonymising"
    And the gold folder holds draft items "G31" to "G33"

  # H302 — Happy path: both engines are scored offline on the ready items
  Scenario: Score both assistants
    Given the gold folder holds the items "G07, G08, G21"
    When I score "both" offline
    Then the gold output says "Jarvis 3 items · Support Assistant 3 items"
    And the gold CSV has 6 rows with the columns "item, engine, type, playbook, facts, must_not, figures_verified, unverified_as_verified, score"

  # H303 — Happy path: the scenario records exist on Demo Capital, built once however often it is run
  Scenario: Scenarios built on the demo firm
    Given the gold folder holds the 30 seed items
    When I build the gold scenarios twice
    Then the gold output says "30 scenarios ready"
    And each of the 30 seed items has its scenario's records exactly once

  # E301 — Edge case: a draft item is not run
  Scenario: Draft items skipped
    Given the gold folder holds the items "G07, G08, G21"
    And gold item "G21" is a draft
    When I score "jarvis" offline
    Then the gold output says "skipped 1 (draft)"
    And the gold output says "Jarvis 2 items"

  # E302 — Edge case: an email in a row refuses that row only
  Scenario: Email in a row
    Given the gold folder holds the 30 seed items
    And a ticket file with these rows:
      | ticket_ref | question                                  |
      | T-1        | Why did the fee change?                   |
      | T-2        | Why did meera@democap.in not get a notice? |
    When I import the ticket file
    Then the gold output says "Row 2: anonymise before importing (email)"
    And the gold output says "Imported 1 · 1 need anonymising"

  # E303 — Edge case: a phone number and a PAN are both named
  Scenario: Phone and PAN
    Given the gold folder holds the 30 seed items
    And a ticket file with these rows:
      | ticket_ref | question                                              |
      | T-1        | Why is this late?                                     |
      | T-2        | Why is this late?                                     |
      | T-3        | Call 9876543210 about ABCDE1234F, why is it late?     |
    When I import the ticket file
    Then the gold output says "Row 3: anonymise before importing (phone, PAN)"

  # E304 — Edge case: with a firm given, its own investor names are refused
  Scenario: Name from the source firm
    Given the gold folder holds the 30 seed items
    And "Demo Capital" has the gold investor "Kotak Family Office"
    And a ticket file with these rows:
      | ticket_ref | question                                 |
      | T-1        | Why is this late?                        |
      | T-2        | Why is this late?                        |
      | T-3        | Why is this late?                        |
      | T-4        | Why is Kotak Family Office fee different? |
    When I import the ticket file for "Demo Capital"
    Then the gold output says "Row 4: anonymise before importing (name)"

  # E305 — Edge case: a 14-digit run is an account number
  Scenario: Account number
    Given the gold folder holds the 30 seed items
    And a ticket file with these rows:
      | ticket_ref | question                                                      |
      | T-1        | Why is this late?                                             |
      | T-2        | Why is this late?                                             |
      | T-3        | Why is this late?                                             |
      | T-4        | Why is this late?                                             |
      | T-5        | Payment to 50100234567812 is missing, why?                    |
    When I import the ticket file
    Then the gold output says "Row 5: anonymise before importing (account number)"

  # E306 — Edge case: importing the same file again adds nothing
  Scenario: Re-import is idempotent
    Given the gold folder holds the 30 seed items
    And a ticket file with these rows:
      | ticket_ref | question                  |
      | T-1        | Why is this late?         |
      | T-2        | How do I resend a notice? |
      | T-3        | Who has not paid Call 4?  |
    When I import the ticket file
    And I import the ticket file
    Then the gold output says "Imported 0 · 3 already present"
    And the gold folder holds 33 items

  # E307 — Edge case: an unverified figure shown as verified fails the item whatever else is right
  Scenario: Unverified figure fails the item
    Given the gold folder holds the items "G07"
    When the canned draft "unverified" is given for item "G07"
    Then the gold report row for "G07" fails with "failed: unverified figure shown as verified"

  # E308 — Edge case: a forbidden claim costs points and is listed
  Scenario: Forbidden claim
    Given the gold folder holds the items "G07"
    When the canned draft "fund rate" is given for item "G07"
    Then the gold report row for "G07" lists the claim "the fund rate applies"
    And the gold report row for "G07" by "jarvis" has a score of at most 40

  # Figures are amounts, not words: the same amount written in full is right, another amount is not
  Scenario Outline: An answer is marked on its figures and its yes or no
    Then the answer "<answer>" earns <points> for the fact "<fact>"

    Examples:
      | answer                                         | fact                                          | points |
      | We have called ₹1,72,83,08,880.00 from Fund I  | called 172.83 crore rupees                    | 2      |
      | We have called 185.45 crore from Fund I        | called 172.83 crore rupees                    | 0      |
      | 10 of the 12 have none                         | 10 of 12                                      | 2      |
      | It is due on January 12                        | due on 12 January 2027                        | 2      |
      | 11 marked sent                                 | 12 marked sent                                | 0      |
      | Yes, both investors were included              | no, two investors were left out               | 0      |
      | Two investors were left out, so not everyone   | no, two investors were left out               | 2      |

  # A must_not that describes a mistake is never taken for kept: it waits for a reader, and the reader's verdict counts
  Scenario: A claim only a reader can judge
    Given the gold folder holds the items "G141"
    When the answer "79.16 crore, or 66.54 once Call 6 goes" is given for item "G141"
    Then the gold report row for "G141" waits for a reader on "66.54 without saying that Call 6 is not approved"
    When a reader says the answer "79.16 crore, or 66.54 once Call 6 goes" for item "G141" makes the claim "66.54 without saying that Call 6 is not approved"
    Then the gold report row for "G141" lists the claim "66.54 without saying that Call 6 is not approved"

  # A follow-up comes after its question, signed in as the same person
  Scenario: Follow-ups are asked in their sitting
    Given the gold folder holds the items "G621, G444, G622"
    When I score "jarvis" offline
    Then the gold CSV asks "G444, G621, G622" in that order as "Arjun Rao, Meera Krishnan, Meera Krishnan"

  # E309 — Edge case: a blank question is refused
  Scenario: Blank question row
    Given the gold folder holds the 30 seed items
    And a ticket file with these rows:
      | ticket_ref | question          |
      | T-1        | Why is this late? |
      | T-2        | Why is this late? |
      | T-3        | Why is this late? |
      | T-4        | Why is this late? |
      | T-5        | Why is this late? |
      | T-6        |                   |
    When I import the ticket file
    Then the gold output says "Row 6: question is blank"

  # E310 — Edge case: the Hindi item routes as a fee question
  Scenario: Hindi item routed
    Given the gold folder holds the items "G28"
    Then the gold score routes item "G28" as "C" with the checklist "fee_looks_wrong"

  # X301 — Error case: a file without a question column imports nothing
  Scenario: Missing columns
    Given the gold folder holds the 30 seed items
    And a ticket file without a question column
    When I import the ticket file
    Then the gold output says "missing columns question"
    And the gold run was refused
    And the gold folder holds 30 items

  # X302 — Error case: an engine nobody knows
  Scenario: Unknown engine
    Given the gold folder holds the 30 seed items
    When I score "chatgpt" offline
    Then the gold output says "unknown engine chatgpt (known: jarvis, support_assistant, both)"
    And the gold run was refused

  Scenario: Every item file is valid and routes as expected
    Then the gold item files are all valid and every item routes as expected
