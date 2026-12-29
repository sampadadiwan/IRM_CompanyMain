# Worked examples: openspec/changes/archive/2026-12-24-kyc-registry-status-filters/design.md#worked-examples
@kyc @registry-status
Feature: CKYC and KRA status and number on the KYC
  After every CKYC or KRA lookup the KYC carries the registry's status and number as four read-only fields
  (CKYC Status, CKYC Number, KRA Status, KRA Number) with Show in filter ticked, so the KYC list can be filtered by them.

  Background:
    Given an entity with a fund and an investor exists
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"

  # H1 — Happy path: KRA validated, held by NDML, with its application number (spec: Validated record; KRA lookup updates the KYC)
  Scenario: H1 A Validated KRA record shows its status and number
    When a KRA lookup "Success" is saved whose record says "Validated (held by NDML)" with application number "1234567890"
    Then the KYC shows "KRA Status" as "Validated (held by NDML)"
    And the KYC shows "KRA Number" as "1234567890"
    And the KYC shows "CKYC Status" as blank

  # H2 — Happy path: a Registered record the lookup recorded as Failed shows KRA's words (spec: Registered but not validated record)
  Scenario: H2 A Registered KRA record is not shown as Failed
    When a KRA lookup "Failed" is saved whose record says "Registered (held by NDML)" with application number "1636229294"
    Then the KYC shows "KRA Status" as "Registered (held by NDML)"
    And the KYC shows "KRA Number" as "1636229294"

  # H3 — Happy path: a downloaded CKYC record (spec: Record downloaded)
  Scenario: H3 A downloaded CKYC record shows Success and its number
    Given the KYC has a CKYC lookup "OTP Sent"
    When the CKYC record is downloaded with CKYC number "50012345678901"
    Then the KYC shows "CKYC Status" as "Success"
    And the KYC shows "CKYC Number" as "50012345678901"

  # H4 — Happy path: no record at CKYC (spec: No record at CKYC)
  Scenario: H4 CKYC has no record for the PAN
    When a CKYC lookup "Not Found" is saved
    Then the KYC shows "CKYC Status" as "Not Found"
    And the KYC shows "CKYC Number" as blank

  # H8 — Happy path: a fund with no KYC form type gets a default one with the four fields
  # (spec: Individual KYC, no form type; Fields appear after the first lookup)
  Scenario: H8 The first lookup creates the form type and the four fields
    Given the fund has no KYC form types
    When a KRA lookup "Success" is saved whose record says "Validated" with application number "1234567890"
    Then the fund has a "IndividualKyc" form type with the four registry fields
    And the KYC shows "KRA Status" as "Validated"

  # E1 — Edge case: a status never seen before is stored as given (spec: A status never seen before)
  Scenario: E1 A new registry status passes through
    When a KRA lookup "Success" is saved whose record says "Suspended (held by CAMS)" with application number "1234567890"
    Then the KYC shows "KRA Status" as "Suspended (held by CAMS)"

  # E2 — Edge case: no registry status, so the lookup's own status shows (spec: No record or an error)
  Scenario Outline: E2 Without a registry answer the lookup's status shows
    When a KRA lookup "<status>" is saved with no registry answer
    Then the KYC shows "KRA Status" as "<status>"
    And the KYC shows "KRA Number" as blank

    Examples:
      | status         |
      | Failed         |
      | Not Configured |
      | Unavailable    |

  # E3 — Edge case: OTP sent, then success (spec: A later lookup replaces the values; Waiting for the OTP)
  Scenario: E3 A later lookup replaces the values
    When a CKYC lookup "OTP Sent" is saved
    Then the KYC shows "CKYC Status" as "OTP Sent"
    And the KYC shows "CKYC Number" as blank
    When the CKYC record is downloaded with CKYC number "50012345678901"
    Then the KYC shows "CKYC Status" as "Success"

  # E4 — Edge case: a corrected date clears the answer, so the fields clear (spec: Lookup reset by a corrected PAN or date)
  Scenario: E4 A corrected lookup date clears that source's fields
    Given the KYC has a KRA lookup "Success" whose record says "Validated" with application number "1234567890"
    And the KYC has a CKYC lookup "Not Found"
    When the KRA lookup date is corrected to "17/08/1985"
    Then the KYC shows "KRA Status" as blank
    And the KYC shows "KRA Number" as blank
    And the KYC shows "CKYC Status" as "Not Found"

  # E5 — Edge case: the KYC's own PAN changes to one with no lookup (spec: KYC's PAN changed)
  Scenario: E5 A changed KYC PAN clears all four fields
    Given the KYC has a KRA lookup "Success" whose record says "Validated" with application number "1234567890"
    And the KYC has a CKYC lookup "Not Found"
    When the KYC's PAN is changed to "ABCDE1234G"
    Then the KYC shows all four registry fields as blank

  # E6 — Edge case: a verified KYC is updated and nothing else about it changes (spec: A verified KYC is still updated)
  Scenario: E6 A verified KYC still gets its values
    Given the KYC is marked verified
    When a KRA lookup "Success" is saved whose record says "Validated" with application number "1234567890"
    Then the KYC shows "KRA Status" as "Validated"
    And the KYC is still verified and was not saved again

  # E7 — Edge case: a field of that name already exists (spec: A field that already exists is left alone; Existing form type is kept)
  Scenario: E7 An existing field is not duplicated or changed
    Given the KYC has a form type with a field "kra_status" labelled "Our KRA word"
    When a KRA lookup "Success" is saved whose record says "Validated" with application number "1234567890"
    Then the KYC form type has exactly one "kra_status" field, labelled "Our KRA word"
    And the KYC form type has the other three registry fields
    And the KYC shows "KRA Status" as "Validated"

  # E10 — Edge case: a record with no application number (spec: Validated record, number blank)
  Scenario: E10 A record without an application number leaves KRA Number blank
    Given the KYC has a KRA record "Validated" without an application number
    Then the KYC shows "KRA Status" as "Validated"
    And the KYC shows "KRA Number" as blank

  # E11 — Edge case: an answer stored by the earlier KRA provider (spec: Record from the earlier KRA provider)
  Scenario: E11 An earlier-provider answer shows Validated and no number
    Given the KYC has a KRA answer from the earlier KRA provider saying "Validated"
    Then the KYC shows "KRA Status" as "Validated"
    And the KYC shows "KRA Number" as blank

  # E12 — Edge case: a deleted lookup clears its source (spec: Lookup deleted)
  Scenario: E12 A deleted lookup clears the fields
    Given the KYC has a KRA lookup "Success" whose record says "Validated" with application number "1234567890"
    When the KRA lookup is deleted
    Then the KYC shows "KRA Status" as blank
    And the KYC shows "KRA Number" as blank

  # E13 — Edge case: a company KYC gets the Non Individual form type (spec: Company KYC, no form type)
  Scenario: E13 A company KYC gets its own default form type
    Given the investor has an unverified company KYC with PAN "AAACK1234F" incorporated on "24/03/1987"
    And the fund has no KYC form types
    When a CKYC lookup "Not Found" is saved
    Then the fund has a "NonIndividualKyc" form type with the four registry fields
    And the KYC shows "CKYC Status" as "Not Found"

  # E14 — Edge case: two form types, the KYC's own gets the fields (spec: Existing form type is kept)
  Scenario: E14 The fields go on the KYC's own form type
    Given the fund has no KYC form types
    And the fund has KYC form types tagged "Default" and "Local", and the KYC uses "Local"
    When a KRA lookup "Success" is saved whose record says "Validated" with application number "1234567890"
    Then the "Local" form type has the four registry fields and the "Default" one has none

  # X1 — Error case: the registry was unavailable, written without callbacks (spec: No record or an error)
  Scenario: X1 An Unavailable status written without callbacks still reaches the KYC
    Given the KYC has a CKYC lookup "OTP Sent"
    When the CKYC status is written without callbacks as "Unavailable"
    Then the KYC shows "CKYC Status" as "Unavailable"

  # X2 — Error case: copying fails, the lookup still saves (spec: Update fails)
  Scenario: X2 A failed copy never fails the lookup
    When copying the registry fields to the KYC fails
    And a KRA lookup "Success" is saved anyway
    Then the lookup was saved and the KYC fields are untouched

  # Query budget (design Performance): a changed lookup costs a handful of queries however many other lookups the KYC has
  Scenario: Budget The copy does not slow down with many lookups
    Given the KYC has 20 lookups for other PANs
    And the KYC has a KRA lookup "Success" whose record says "Validated" with application number "1234567890"
    Then copying a changed lookup to the KYC runs at most 8 database queries

  # ---- The KYC list: the filter and the New KYC shortcuts ----

  # H5 — Happy path: filter KRA Status contains Validated (spec: Filter by contains)
  @rack_test
  Scenario: H5 KRA Status contains Validated
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC    | KRA                       |
      | Anil  | -       | Validated                 |
      | Bela  | -       | Validated (held by NDML)  |
      | Chitra| -       | Registered (held by NDML) |
    When I open the KYC list with a filter on "kra_status" "cont" "Validated"
    Then the KYC list shows only "Anil, Bela" of those KYCs

  # H6 — Happy path: filter CKYC Status is blank (spec: Not looked up)
  @rack_test
  Scenario: H6 CKYC Status is blank lists the KYCs never looked up
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC      | KRA |
      | Anil  | Success   | -   |
      | Bela  | Not Found | -   |
      | Chitra| -         | -   |
    When I open the KYC list with a filter on "ckyc_status" "blank" "1"
    Then the KYC list shows only "Chitra" of those KYCs

  # H7 — Happy path: a filter saved as a favorite reopens the same list (spec: Saved filter)
  @rack_test
  Scenario: H7 A saved KRA Status filter comes back
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA                       |
      | Anil  | -    | Validated                 |
      | Bela  | -    | Registered (held by NDML) |
    When I open the KYC list with a filter on "kra_status" "cont" "Validated"
    And I save the current KYC list address as a favorite "Validated at KRA"
    And I open the favorite "Validated at KRA"
    Then the KYC list shows only "Anil" of those KYCs

  # E8 — Edge case: equals needs the whole text (spec: Equals matches the whole text)
  @rack_test
  Scenario: E8 KRA Status equals Validated misses "Validated (held by NDML)"
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA                       |
      | Anil  | -    | Validated                 |
      | Bela  | -    | Validated (held by NDML)  |
    When I open the KYC list with a filter on "kra_status" "eq" "Validated"
    Then the KYC list shows only "Anil" of those KYCs

  # E9 — Edge case: with CKYC 2.0 on, ckyc_status_eq is the CKYC Status field (spec: CKYC 2.0 switched on)
  @rack_test @ckyc-v2
  Scenario: E9 CKYC 2.0 does not take over the CKYC Status filter
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC      | KRA |
      | Anil  | Success   | -   |
      | Bela  | Not Found | -   |
    When I open the KYC list with a filter on "ckyc_status" "eq" "Success"
    Then the KYC list shows only "Anil" of those KYCs

  # H10 — Happy path: New KYC > KRA > Success (spec: KRA done)
  @rack_test
  Scenario: H10 KRA done lists Validated KYCs only
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name   | CKYC | KRA                       |
      | Anil   | -    | Validated                 |
      | Bela   | -    | Validated (held by NDML)  |
      | Chitra | -    | Registered (held by NDML) |
      | Dev    | -    | -                         |
    When I open the KYC list with "kra_state" set to "done"
    Then the KYC list shows only "Anil, Bela" of those KYCs

  # H11 — Happy path: KRA not done includes never looked up (spec: Not done includes never looked up)
  @rack_test
  Scenario: H11 KRA not done includes KYCs never looked up
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name   | CKYC | KRA                       |
      | Anil   | -    | Validated                 |
      | Bela   | -    | Validated (held by NDML)  |
      | Chitra | -    | Registered (held by NDML) |
      | Dev    | -    | -                         |
      | Esha   | -    | Failed                    |
    When I open the KYC list with "kra_state" set to "not_done"
    Then the KYC list shows only "Chitra, Dev, Esha" of those KYCs

  # H12 — Happy path: KRA failed / error (spec: KRA failed or error)
  @rack_test
  Scenario: H12 KRA failed lists Failed, Not Configured and Unavailable
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name   | CKYC | KRA                       |
      | Anil   | -    | Failed                    |
      | Bela   | -    | Not Configured            |
      | Chitra | -    | Unavailable               |
      | Dev    | -    | Registered (held by NDML) |
      | Esha   | -    | -                         |
    When I open the KYC list with "kra_state" set to "failed"
    Then the KYC list shows only "Anil, Bela, Chitra" of those KYCs

  # H13 — Happy path: the three CKYC groups (spec: CKYC groups)
  @rack_test
  Scenario Outline: H13 The CKYC groups
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name   | CKYC           | KRA |
      | Anil   | Success        | -   |
      | Bela   | Not Found      | -   |
      | Chitra | OTP Sent       | -   |
      | Dev    | Send OTP Failed| -   |
      | Esha   | -              | -   |
    When I open the KYC list with "ckyc_state" set to "<group>"
    Then the KYC list shows only "<shown>" of those KYCs

    Examples:
      | group    | shown                         |
      | done     | Anil                          |
      | failed   | Dev                           |
      | not_done | Bela, Chitra, Dev, Esha       |

  # H14 — Happy path: a shortcut saved as a favorite reopens the same list (spec: Saved shortcut)
  @rack_test
  Scenario: H14 A saved shortcut comes back
    Given CKYC and KRA are both enabled for the entity
    And the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA                       |
      | Anil  | -    | Validated                 |
      | Bela  | -    | Registered (held by NDML) |
    When I open the KYC list
    And I save the "Not done" shortcut of the "KRA" submenu as a favorite "KRA not done"
    And I open the favorite "KRA not done"
    Then the KYC list shows only "Bela" of those KYCs

  # E16 — Edge case: Registered is not done (spec: KRA registered is not done)
  @rack_test
  Scenario: E16 A Registered KYC is in Not done and not in Done
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA                       |
      | Anil  | -    | Registered (held by NDML) |
    When I open the KYC list with "kra_state" set to "done"
    Then the KYC list shows none of those KYCs
    When I open the KYC list with "kra_state" set to "not_done"
    Then the KYC list shows only "Anil" of those KYCs

  # E17 — Edge case: a status in no group is only Not done (spec: A status never seen before)
  @rack_test
  Scenario Outline: E17 A new status is only in Not done
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA                          |
      | Anil  | -    | Suspended (held by CAMS)     |
    When I open the KYC list with "kra_state" set to "<group>"
    Then the KYC list shows <result> of those KYCs

    Examples:
      | group    | result         |
      | done     | none           |
      | failed   | none           |
      | not_done | only "Anil"    |

  # E18 — Edge case: the menu follows the fund's setup (spec: Menu follows the fund's setup)
  @rack_test
  Scenario: E18 A fund with only KRA sees only the KRA submenu
    Given only KRA is enabled for the entity
    When I open the KYC list
    Then the New KYC menu has a "KRA" submenu with "Success", "Not done" and "Failed"
    And the New KYC menu has no "CKYC" submenu

  # H10 menu — the order of the menu (spec: Shortcuts in the New KYC menu)
  @rack_test
  Scenario: H10 menu The submenus sit between Send Status and Onboarding Agent
    Given CKYC and KRA are both enabled for the entity
    When I open the KYC list
    Then the New KYC menu has a "CKYC" submenu with "Success", "Not done" and "Failed"
    And the New KYC menu has a "KRA" submenu with "Success", "Not done" and "Failed"
    And the New KYC menu lists the CKYC and KRA submenus between the Send Status and Onboarding Agent items

  # E19 — Edge case: an investor has no shortcuts (spec: Investors do not see the shortcuts)
  @rack_test
  Scenario: E19 The investor's New KYC menu has no registry submenus
    Given CKYC and KRA are both enabled for the entity
    When I open the KYC list as the investor
    Then the New KYC menu has no "CKYC" submenu
    And the New KYC menu has no "KRA" submenu

  # E20 — Edge case: an unknown group lists nothing (spec: Unknown shortcut value)
  @rack_test
  Scenario: E20 An unknown shortcut value lists nothing
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA       |
      | Anil  | -    | Validated |
    When I open the KYC list with "kra_state" set to "banana"
    Then the KYC list shows none of those KYCs

  # H9 — Happy path: the backfill fills earlier KYCs and a second run changes nothing (spec: Filling earlier KYCs; Running twice)
  Scenario: H9 The backfill fills an earlier KYC and is safe to run twice
    Given the KYC has a KRA lookup "Success" whose record says "Validated" with application number "1234567890"
    And the KYC has a CKYC lookup "Not Found"
    And the KYC was looked up before the release, so it has no registry fields
    When the backfill script is run as a dry run
    Then the backfill reports 1 KYC that would change
    And the KYC shows all four registry fields as blank
    When the backfill script is run for real
    Then the backfill reports 1 KYC changed
    And the KYC shows "KRA Status" as "Validated"
    And the KYC shows "KRA Number" as "1234567890"
    And the KYC shows "CKYC Status" as "Not Found"
    When the backfill script is run for real
    Then the backfill reports no KYC that would change

  # E15 — Edge case: a KYC with no lookups is skipped (spec: Filling earlier KYCs)
  Scenario: E15 The backfill skips a KYC with no lookups
    When the backfill script is run for real
    Then the backfill reports no KYC that would change
    And the KYC shows all four registry fields as blank

  # H15 — Happy path: a shortcut fills the filter panel with its row, so it can be seen, changed and counted (spec: Shortcuts in the New KYC menu)
  Scenario: H15 The KRA shortcut shows as a filter row
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA                       |
      | Anil  | -    | Validated (held by NDML)  |
      | Bina  | -    | Registered (held by NDML) |
    When I open the KYC list with "kra_state" set to "not_done"
    Then the filter panel shows a row on "kra_state" with the value "done"
    And the KYC list shows only "Bina" of those KYCs

  # H16 — Happy path: the four fields are offered as columns of the KYC list, from either KYC form type (spec: Fields are read-only)
  Scenario: H16 The columns panel offers the registry fields
    Given the KYC has a KRA lookup "Success" whose record says "Validated" with application number "1234567890"
    Then the columns offered for the KYC list include "Kra status, Kra app no, Ckyc status, Ckyc number" under "Custom fields"

  # H17 — Happy path: the four fields are choices in the filter panel's field list
  Scenario: H17 The filter panel lists the registry fields
    Given the KYC has a KRA lookup "Success" whose record says "Validated" with application number "1234567890"
    When I open the KYC list with a filter on "kra_status" "cont" "Valid"
    Then the filter panel's field list offers "Kra status, Kra app no, Ckyc status, Ckyc number"

  # B2 — Happy path: the known CKYC and KRA statuses are coloured badges, an unknown one stays plain text
  Scenario Outline: B2 A <registry> status "<status>" shows as <look>
    When a "<registry>" status "<status>" is shown as a badge
    Then it shows as <look>

    Examples:
      | registry | status                    | look                  |
      | CKYC     | Success                   | a "success" badge     |
      | CKYC     | Not Found                 | a "secondary" badge   |
      | CKYC     | OTP Sent                  | a "warning" badge     |
      | CKYC     | Multiple Found            | a "warning" badge     |
      | CKYC     | Face Check Failed         | a "danger" badge      |
      | CKYC     | Unavailable               | a "danger" badge      |
      | KRA      | Validated                 | a "success" badge     |
      | KRA      | Validated (held by NDML)  | a "success" badge     |
      | KRA      | Registered (held by CAMS) | an "info" badge       |
      | KRA      | Under Process             | a "warning" badge     |
      | KRA      | Rejected (held by CDSL)   | a "danger" badge      |
      | KRA      | Not Configured            | a "danger" badge      |
      | KRA      | Suspended (held by CAMS)  | plain text            |
      | CKYC     | Something New             | plain text            |

  # B3 — Happy path: the KYC page and the KYC list column show the badge
  Scenario: B3 The KYC page and a list column show the badge
    Given the KYC has a KRA lookup "Success" whose record says "Validated (held by NDML)" with application number "1234567890"
    When I open the registry KYC page
    Then the KYC page shows "Validated (held by NDML)" as a "success" badge
    And a list column on "custom_fields.kra_status" shows "Validated (held by NDML)" as a "success" badge

  # B4 — Happy path: a KYC card on the stakeholder page lists the CKYC / KRA status column the firm chose, as a badge
  Scenario: B4 The KYC card shows the chosen status columns
    Given the KYC has a KRA lookup "Success" whose record says "Validated (held by NDML)" with application number "1234567890"
    And the KYC has a CKYC lookup "Success"
    And my firm's "InvestorKyc" columns are "full_name, custom_fields.kra_status, custom_fields.ckyc_status"
    When I open the stakeholder's KYC tab
    Then the card of the KYC lists "Kra status" as a "success" badge "Validated (held by NDML)"
    And the card of the KYC lists "Ckyc status" as a "success" badge "Success"
