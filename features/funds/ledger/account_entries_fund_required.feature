@account_entries_index_query @account_entries_fund_required @funds
Feature: The Account Entries list always names a fund
  Choosing "All Funds" made MySQL de-duplicate the whole ledger in an on-disk temp table, which
  filled the database disk (prod IN, 2026-12-10). A blank fund is now refused before any
  account_entries query runs, the list's queries carry a time limit, and a query stopped at that
  limit becomes a message rather than a 500. A request without a fund_id at all, or narrowed to a
  commitment, import or folio, is unchanged (account_entries_default_fund.feature).

  Background:
    Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And I am signed in as the current user
    And the entity has funds "Alpha Fund,Beta Fund"
    And fund "Alpha Fund" has an entry "Alpha Fee" for folio "101" of investor "Acme Capital"
    And fund "Beta Fund" has an entry "Beta Fee" for folio "201" of investor "Beta Partners"

  # AEF-X1 — Edge case: the fund filter offers no "All Funds", so the screen can no longer send a blank fund
  Scenario: The fund filter has no All Funds option
    When I open the account entries filter
    Then the account entries fund filter should offer only "Alpha Fund,Beta Fund"

  # AEF-X2 — Edge case: the incident's bookmarked URL (blank fund, reporting date after 2010-01-01)
  Scenario: A bookmarked All Funds list opens on the first fund, keeping its filters
    When I open the bookmarked All Funds account entries list with reporting date after "2010-01-01"
    Then I should see a "danger" page alert "Choose a fund to list account entries."
    And the page should say it shows fund "Alpha Fund"
    And the account entries page should list "Alpha Fee" but not "Beta Fee"
    And the account entries filter should still hold the date "2010-01-01"

  # AEF-X3 — Edge case: the pivot view of All Funds is just as unbounded, so it is refused too
  Scenario: A bookmarked All Funds pivot is refused
    When I open the bookmarked All Funds account entries pivot
    Then I should see a "danger" page alert "Choose a fund to list account entries."
    And the page should say it shows fund "Alpha Fund"

  # AEF-X4 — Edge case: the JSON feed (ag grid) gets an error it can read, not a redirect to an HTML page
  Scenario: The JSON feed refuses a blank fund
    When my browser requests the account entries JSON feed with a blank fund
    Then the browser should get status 422 with the error "Choose a fund to list account entries."

  # AEF-D1/D2 — Edge case: an Excel export of All Funds is refused at once and no export job is queued
  Scenario Outline: An All Funds Excel export is refused before it is queued
    When my browser requests the <export> account entries Excel export with a blank fund
    Then I should get the "warning" alert "Choose a fund to list account entries."
    And no account entries export job should be queued

    Examples:
      | export |
      | list   |
      | pivot  |

  # AEF-D3 — Edge case: an All Funds export queued before this change still fails cleanly, with the reason
  Scenario: A stale All Funds export job tells the user why it failed
    Given an account entries Excel export with a blank fund is already queued
    When the queued account entries export runs
    Then I should get the "danger" alert "Error generating download: Choose a fund to list account entries."
    And no export file should have been generated

  # AEF-T1 — Edge case: MySQL stops the page query at the time limit; the user lands on the fund page with a message
  Scenario: A list query stopped at the time limit becomes a message
    Given the database stops every account entries list query at its time limit
    When I open the account entries list for fund "Beta Fund"
    Then I should see a "danger" page alert "That list was too large and the query was stopped."
    And I should be on the page of fund "Beta Fund"

  # AEF-T2 — Edge case: the same timeout on the JSON feed is a 503 with the message, not a 500
  Scenario: A feed query stopped at the time limit is a 503 with the message
    Given the database stops every account entries list query at its time limit
    When my browser requests the account entries JSON feed of fund "Beta Fund"
    Then the browser should get status 503 with the error "That list was too large and the query was stopped. Please narrow the dates, or filter to specific folios or entry names, and try again."

  # AEF-N1/N2/N3 — Edge case: with no fund_id in the URL, only a filter that pins the request to given
  #   folios/commitments/investors/funds skips the default fund. These used to skip it and list every fund.
  Scenario Outline: A filter that does not really narrow still opens on the first fund
    When I open the account entries list with no fund and the filter '<q>'
    Then the page should say it shows fund "Alpha Fund"
    And the account entries page should list "Alpha Fee" but not "Beta Fee"

    Examples:
      | case | q                                                      |
      | N1   | {"folio_id_not_eq": "999"}                             |
      | N1   | {"investor_id_present": "1"}                           |
      | N2   | {"folio_id_or_name_eq": "Alpha Fee"}                   |
      | N3   | {"m": "or", "folio_id_eq": "201", "name_cont": "Fee"}  |

  # AEF-F1 — Edge case: the JSON feed no longer reads `explanation` (~1 KB a row), and still carries
  #   everything it renders, the wide notes and custom fields included
  Scenario: The JSON feed still carries notes and custom fields
    Given entry "Alpha Fee" has notes "Quarterly fee", custom field "region" "APAC" and a formula explanation
    When my browser requests the account entries JSON feed of fund "Alpha Fund"
    Then the account entries feed row "Alpha Fee" should have notes "Quarterly fee" and custom field "region" "APAC"

  # AEF-G1 — Edge case: the grouped view reads only the grouping columns now; its groups and totals are unchanged
  Scenario Outline: The grouped view still totals by each field the screen offers
    Given fund "Alpha Fund" has an entry "Alpha Carry" for folio "102" of investor "Bolt Capital"
    When I open the account entries of fund "Alpha Fund" grouped by "<field>"
    Then the grouped account entries should show <groups>

    Examples:
      | field              | groups                                       |
      | entry_type         | "Fee" totalling 200.0                        |
      | fund_name          | "Alpha Fund" totalling 200.0                 |
      | account_entry_name | "Alpha Fee" totalling 100.0, "Alpha Carry" totalling 100.0 |
