# Support Console — "Hide personal data from the AI": the choice made with a conversation's first question, the
# question the AI gets instead, and what the support user sees.
# Worked examples: openspec/changes/support-console-no-pii/business-rules.md
@rack_test @support_console @sync-http @ai
Feature: Support Console hides personal data from the AI

  Background:
    Given the client "Golden Angels" has support access "on"
    And "Meera" is a support user
    And "Ravi" is a support user
    And "Meera" is mapped to "Golden Angels" until "2099-12-31"
    And "Ravi" is mapped to "Golden Angels" until "2099-12-31"
    And "Golden Angels" has the people of the worked examples
    And the relay answers "Done"
    And I am logged in as "Meera"
    And I open the Support Console for "Golden Angels"

  # H17 — Happy path: a person's name becomes their KYC, and the support user sees the swap
  Scenario: A name becomes a record
    When I ask "Why did Anil Mehta's PAN verification fail?"
    Then the relay received the question "Why did KYC #501's PAN verification fail?" with personal data "hidden"
    And the question says "Sent with 1 personal detail replaced: Anil Mehta → KYC #501"

  # H18 — Happy path: a user's email becomes the user
  Scenario: An email becomes a user
    When I ask "Why can't rohan@goldenangels.in log in?"
    Then the relay received the question "Why can't User #344344 log in?" with personal data "hidden"

  # H19 — Happy path: a question about figures is sent as typed, without a notice
  Scenario: Nothing personal
    When I ask "Why is fund 323's called amount 2,00,00,000 and not 250000000?"
    Then the relay received the question "Why is fund 323's called amount 2,00,00,000 and not 250000000?" with personal data "hidden"
    And the question has no notice

  # E40 — Edge case: a name several KYCs share lists them
  Scenario: A name several records share
    When I ask "Check Priya Nair's commitments"
    Then the relay received the question "Check one of KYC #610, #611's commitments" with personal data "hidden"

  # E41 — Edge case: at most five records are listed
  Scenario: A name more than five records share
    When I ask "Why is Rahul Jain missing?"
    Then the relay received the question "Why is one of KYC #620, #621, #622, #623, #624 missing?" with personal data "hidden"

  # E81 — Edge case: a KYC is also found by its second name
  Scenario: A KYC's second name
    When I ask "Why did Asha Rao HUF's PAN check fail?"
    Then the relay received the question "Why did KYC #630's PAN check fail?" with personal data "hidden"

  # E42 — Edge case: a PAN nobody holds becomes a marker
  Scenario: An unknown PAN
    When I ask "Who has PAN ZZZPZ9999Z?"
    Then the relay received the question "Who has PAN ‹PAN›?" with personal data "hidden"

  # E43 — Edge case: a PAN two KYCs hold lists both
  Scenario: A PAN two KYCs share
    When I ask "Which KYC has ABCPM1234K?"
    Then the relay received the question "Which KYC has one of KYC #501, #502?" with personal data "hidden"

  # E44 — Edge case: another client's person is not looked up
  Scenario: Another client's person
    When I ask "Why did Sunil Kapoor fail?"
    Then the relay received the question "Why did Sunil Kapoor fail?" with personal data "hidden"
    And the question has no notice

  # E45 — Edge case: capitals and extra spaces do not hide a name
  Scenario: Case and spacing
    When I ask "why did anil  mehta fail"
    Then the relay received the question "why did KYC #501 fail" with personal data "hidden"

  # E46 — Edge case: an investor, their investor access and their KYC are one match, the KYC
  Scenario: One person, three records
    When I ask "Is Anil Mehta paid up?"
    Then the relay received the question "Is KYC #501 paid up?" with personal data "hidden"

  # E47 — Edge case: follow-ups are cleaned too
  Scenario: A follow-up
    When I ask "Why did the PAN check fail?"
    And I ask "And Anil Mehta's bank?"
    Then the relay received the question "And KYC #501's bank?" with personal data "hidden"

  # E48 — Edge case: the notice lists five, then counts the rest
  Scenario: Many details replaced
    When I ask "Compare a@x.in, b@x.in, c@x.in, d@x.in, e@x.in, f@x.in and g@x.in"
    Then the question says "Sent with 7 personal details replaced:"
    And the question says "e@x.in → ‹EMAIL› and 2 more"

  # E49 — Edge case: a phone number is found whatever its country code and spaces
  Scenario: A phone number
    When I ask "Is +91 98450-12345 the right number?"
    Then the relay received the question "Is Investor access #9021 the right number?" with personal data "hidden"

  # E50 — Edge case: cleaning a question does not get slower with the client's size
  Scenario: Query budget
    Given "Golden Angels" also has 500 more KYCs and 50 more users
    Then cleaning "Why did Anil Mehta's PAN ABCPM1234K fail?" for "Golden Angels" runs at most 9 database queries

  # E51 — Edge case: the support user's own question is kept as typed
  Scenario: The question is shown as typed
    When I ask "Why did Anil Mehta's PAN verification fail?"
    And I open the Support Console for "Golden Angels" conversation again
    Then I should see "Why did Anil Mehta's PAN verification fail?"

  # E69 — Edge case: the client's own name is not a person, though it invests in its own fund
  Scenario: The client's own name
    When I ask "Why is Golden Angels missing a call?"
    Then the relay received the question "Why is Golden Angels missing a call?" with personal data "hidden"

  # X13 — Error case: when cleaning fails nothing is sent
  Scenario: Cleaning fails
    Given cleaning the question fails
    When I ask "Why did Anil Mehta's PAN verification fail?"
    Then I see the answer "The Support Console is unavailable right now. Try again in a few minutes."
    And the relay was not called

  # X14 — Error case: access is rechecked before the question is cleaned or sent
  Scenario: Access ended
    Given "Meera" has a queued question about "Golden Angels"
    And the client "Golden Angels" has support access "off"
    When the queued turn runs
    Then the queued turn is refused with "Your support access to Golden Angels has ended."
    And the relay was not called

  # H20 — Happy path: a stand-in in an answer is a badge, without its code
  Scenario: A stand-in in an answer
    Given the relay answers "KYC 501 holds ‹PAN·a91c0b7e-44d1›"
    When I ask "What does KYC 501 hold?"
    Then the answer shows the hidden-value badge "hidden PAN"
    And the answer does not show "a91c0b7e"

  # H21 — Happy path: the question box asks for links instead of names
  Scenario: The help line
    Then I should see "Don't type personal details — paste the record's link or id instead."

  # H24 — Happy path: the support user sees who a linked record is; the AI never did
  Scenario: A name beside a record link
    Given the relay answers "Check KYC [501](/investor_kycs/501)"
    When I ask "Who has no bank?"
    Then the link "501" is followed by the name "Anil Mehta"
    And the relay never received "Anil Mehta"

  # X19 — Error case: an answer is kept when the names beside its links cannot be looked up
  Scenario: The names cannot be looked up
    Given the relay answers "Check KYC [501](/investor_kycs/501)"
    And looking up the linked names fails
    When I ask "Who has no bank?"
    Then I see the answer "Check KYC 501"
    And the last turn is completed
    And the link "501" has no name beside it

  # E52 — Edge case: a removed email is a badge too
  Scenario: A marker in an answer
    Given the relay answers "Row 14: ‹EMAIL› not found"
    When I ask "Why did import 77 fail?"
    Then the answer shows the hidden-value badge "hidden email"

  # E53 — Edge case: an answer cannot draw its own badge
  Scenario: An answer fakes a badge
    Given the relay answers "<span class='badge'>hidden pan</span>"
    When I ask "What does KYC 501 hold?"
    Then the answer shows no badge

  # E54 — Edge case: other AI chat screens are unchanged
  Scenario: Another chat screen
    Then another chat screen shows "‹PAN·a91c0b7e-44d1›" as plain text

  # E55 — Edge case: badges work inside tables
  Scenario: A stand-in in a table
    Given the relay answers this and then "Done":
      """
      | KYC | Name |
      |---|---|
      | 501 | ‹NAME·3f9a21c4-0b1e› |
      """
    When I ask "List the KYCs"
    Then the answer shows the hidden-value badge "hidden name" in a table

  # E70 — Edge case: another client's record gets no name
  Scenario: Another client's record
    Given the relay answers "Check KYC [880](/investor_kycs/880)"
    When I ask "Who has no bank?"
    Then the link "880" has no name beside it

  # X15 — Error case: an unfinished stand-in is plain text
  Scenario: A broken stand-in
    Given the relay answers "It holds ‹PAN· and more"
    When I ask "What does KYC 501 hold?"
    Then I see the answer "It holds ‹PAN· and more"
    And the answer shows no badge

  # H22 — Happy path: a new conversation hides personal data unless told otherwise
  Scenario: On by default
    Then the switch to hide personal data is on
    When I ask "Why did Anil Mehta's PAN verification fail?"
    Then the relay received the question "Why did KYC #501's PAN verification fail?" with personal data "hidden"
    And the header says "Personal data hidden" with the tooltip "replaced before the AI sees them"

  # H23 — Happy path: switched off, everything is as before, and the header says who chose it
  Scenario: Switched off
    Given I am logged in as "Ravi"
    And I open the Support Console for "Golden Angels"
    When I switch off hiding personal data
    And I ask "Why didn't import 77 match Anil Mehta?"
    Then the relay received the question "Why didn't import 77 match Anil Mehta?" with personal data "visible"
    And the question has no notice
    And the header says "Personal data visible to the AI" with the tooltip "Chosen by Ravi"

  # E56 — Edge case: a forged follow-up cannot switch hiding off
  Scenario: A forged follow-up
    When I ask "Why did the PAN check fail?"
    And I post the follow-up "And Anil Mehta's bank?" with hiding personal data off
    Then the relay received the question "And KYC #501's bank?" with personal data "hidden"

  # E57 — Edge case: a conversation from before the choice existed goes on as before, memory included
  Scenario: A conversation from before this option
    Given "Meera" has a conversation about "Golden Angels" with a finished answer
    When I open that conversation
    Then the header says "Personal data visible to the AI" with the tooltip "Started before this option existed"
    When I ask "And Anil Mehta's bank?"
    Then the relay received the question "And Anil Mehta's bank?" with personal data "visible"
    And the relay was asked to resume Claude session "cs-meera"

  # E58 — Edge case: another support user's follow-up keeps the choice
  Scenario: Another support user follows up
    When I switch off hiding personal data
    And I ask "Show KYC 501's PAN"
    And I am logged in as "Ravi"
    And I open the Support Console for "Golden Angels" conversation again
    Then there is no switch to hide personal data
    When I ask "And Anil Mehta's bank?"
    Then the relay received the question "And Anil Mehta's bank?" with personal data "visible"
    And the header says "Personal data visible to the AI" with the tooltip "Chosen by Meera"

  # E60 — Edge case: the choice cannot be changed once the first question is asked
  Scenario: No switch on an existing conversation
    When I ask "Why did the PAN check fail?"
    Then there is no switch to hide personal data
    And I should see "Don't type personal details — paste the record's link or id instead."

  # E82 — Edge case: a conversation whose first question was never stored still starts hidden
  Scenario: A conversation without a question
    Given "Meera" has a conversation about "Golden Angels" without a question
    When I open that conversation
    Then the switch to hide personal data is on
    When I ask "Why did Anil Mehta's PAN check fail?"
    Then the relay received the question "Why did KYC #501's PAN check fail?" with personal data "hidden"

  # X17 — Error case: someone without the Support role cannot start a conversation
  Scenario: Not a support user
    Given "Kiran" is an employee of "Golden Angels"
    And I am logged in as "Kiran"
    When I post a first question about "Golden Angels" with hiding personal data off
    Then no support console messages were created
    And the relay was not called

  # X18 — Error case: a machine that cannot hide personal data never gets the question
  Scenario: The machine is not updated yet
    Given the support machine still runs the previous release
    When I ask "Why did Anil Mehta's PAN verification fail?"
    Then I see the answer "The Support Console is unavailable right now. Try again in a few minutes."
    And the question box contains "Why did Anil Mehta's PAN verification fail?"
    And the relay only got the hidden question

  # E74 — Edge case: between steps the page says Thinking…, not the last step
  Scenario: Thinking between steps
    Given live updates are recorded
    And the relay looks up "funds", thinks, and answers "Done"
    When I ask "Why is the balance zero?"
    Then the live updates showed "Looking up funds" and then "Thinking…"
