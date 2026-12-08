# Support Console — hiding personal data from the AI: the personal-fields list each release publishes, the
# published code, the lookup record and the alert.
# Worked examples: openspec/changes/support-console-no-pii/business-rules.md
@rack_test @support_console @sync-http @ai
Feature: Support Console personal-fields list, lookup record and alert

  Background:
    Given the client "Golden Angels" has support access "on"
    And "Meera" is a support user
    And "Arjun" is a super user without the support role
    And "Meera" is mapped to "Golden Angels" until "2099-12-31"
    And I am logged in as "Meera"

  # H1 — Happy path: the list says how each column reaches the AI
  Scenario: The list is built from the schema
    When the personal-fields list is built from the app's schema
    Then "investor_kycs.pan" is shown as "personal:pan"
    And "import_uploads.error_text" is shown as "text:cleaned"

  # H2 — Happy path: the support machine's check reports the published list
  Scenario: The machine check reports the list
    When the code archive is built from HEAD
    Then the machine check of that archive says "✓ Personal-fields list: \d+ columns"
    And the machine check of that archive says "✓ No unlisted personal-looking columns"

  # E1 — Edge case: a new column whose name looks personal is hidden, and reported
  Scenario: A personal-looking column nobody listed
    When a release adds the string column "nominee_name" to "investors"
    Then "investors.nominee_name" is shown as "personal:id_number"
    And "investors.nominee_name" is reported as unlisted

  # E2 — Edge case: a flag whose name mentions PAN is shown as stored
  Scenario: A flag that only sounds personal
    When the personal-fields list is built from the app's schema
    Then "investor_kycs.pan_verified" is shown as "stored"
    And no column is reported as unlisted

  # E3 — Edge case: a text column in no group is never shown
  Scenario: A text column nobody grouped
    When a release adds the text column "remarks_internal" to "investors"
    Then "investors.remarks_internal" is shown as "text:never"

  # E4 — Edge case: a json column in no group is never shown
  Scenario: A json column nobody grouped
    When a release adds the json column "extra" to "deals"
    Then "deals.extra" is shown as "text:never"

  # E5 — Edge case: whatever is scrubbed from development copies is hidden from the AI
  Scenario: In step with the development-copy scrubber
    When the personal-fields list is built from the app's schema
    Then every column scrubbed from development copies is hidden

  # E6 — Edge case: an entry for a column that no longer exists is ignored
  Scenario: An entry for a dropped column
    When the list is built with the extra entry "offers.old_pan"
    Then "offers.old_pan" is shown as "stored"

  # E71 — Edge case: personal details written into the code are placeholders in the published copy
  Scenario: Personal details in the published code
    Given a published file says "Ask ravi@gmail.com or support@caphive.com about ABCPM1234K"
    When personal details are removed from the published code
    Then the published file says "Ask person@example.com or support@caphive.com about AAAAA0000A"

  # X1 — Error case: without the list on the machine every hidden lookup is refused
  Scenario: The list is missing on the machine
    When the support machine tests matching "no-pii X1 —" run
    Then they pass

  # X2 — Error case: a malformed list raises before anything is published
  Scenario: A malformed list
    Then a malformed list stops the archive

  # X3 — Error case: a scrubbed column the list would show is reported by name
  Scenario: Out of step with the development-copy scrubber
    When the personal-fields list is built from the app's schema
    Then scrubbing "fees.advisor_code" as well would be reported

  # H15 — Happy path: the record says how many values a lookup hid
  Scenario: Hidden values are counted
    Given the relay answers "Two share a PAN" after a lookup that hid 24 values
    When I open the Support Console for "Golden Angels"
    And I ask "Do any KYCs share a PAN?"
    Then the lookup is recorded as "hidden" with 24 hidden values

  # H16 — Happy path: personal data caught outside the list alerts super users, naming the field
  Scenario: Super users are told what was caught
    Given the relay answers "Two payments" after personal data was caught in "reference_no"
    When I open the Support Console for "Golden Angels"
    And I ask "List the payment references"
    Then the super user "Arjun" is told "Support Console lookup flagged: personal data caught in reference_no for Golden Angels"

  # E36 — Edge case: the same event read twice is one record and one alert
  Scenario: The same event read twice
    Given the relay answers "Two payments" after personal data was caught in "reference_no"
    When I open the Support Console for "Golden Angels"
    And I ask "List the payment references"
    And the same lookup event is recorded again
    Then nothing new is recorded
    And the super user "Arjun" has 1 flagged-lookup alert

  # E37 — Edge case: an event from a machine that could not hide anything is recorded as visible
  Scenario: An event from an older machine
    Given the relay answers "3 entries" after these lookups:
      | sql      | outcome | row_count |
      | SELECT 1 | ran     | 3         |
    When I open the Support Console for "Golden Angels"
    And I ask "How many entries?"
    Then the lookup is recorded as "visible" with 0 hidden values

  # E38 — Edge case: the admin list shows how many values were hidden
  Scenario: Hidden values on the admin list
    Given the relay answers "Two share a PAN" after a lookup that hid 24 values
    When I open the Support Console for "Golden Angels"
    And I ask "Do any KYCs share a PAN?"
    And I am logged in as "Arjun"
    And I open the Support Console query list
    Then I should see "24"

  # E39 — Edge case: the alert about another client's rows reads as before
  Scenario: Another client's rows are reported as before
    Given the relay answers "One lookup was blocked" after these lookups:
      | sql      | outcome | reason                   | flagged |
      | SELECT 1 | blocked | rows from another client | yes     |
    When I open the Support Console for "Golden Angels"
    And I ask "Who is in the fund?"
    Then the super user "Arjun" has 1 flagged-lookup alert

  # X12 — Error case: a support user is not told what was caught
  Scenario: Only super users are alerted
    Given the relay answers "Two payments" after personal data was caught in "reference_no"
    When I open the Support Console for "Golden Angels"
    And I ask "List the payment references"
    Then the support user "Meera" has no flagged-lookup alerts
