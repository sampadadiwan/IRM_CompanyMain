@form_custom_fields @core
Feature: Custom Field Filter Search
  Entity admins can mark FormCustomFields as "Show in Filter" so users can
  search records by their custom field values directly in the filter panel.

@rack_test
Scenario: Admin enables a text custom field for filtering and user sees the row
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable text field "source_of_funds" labelled "Source of Funds"
  Given there is an existing fund "name=FilterFund"
  Given there is an existing investor "investor_name=Investor A"
  Given there is an existing capital commitment "committed_amount=100000;json_fields=source_of_funds:Savings" for "FilterFund" and "Investor A"
  Given there is an existing capital commitment "committed_amount=200000;json_fields=source_of_funds:Inheritance" for "FilterFund" and "Investor A"
  When I visit the capital commitments index with filter open
  Then I should see a filter row labelled "Source of Funds"

@rack_test
Scenario: User filters capital commitments by a text custom field
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable text field "source_of_funds" labelled "Source of Funds"
  Given there is an existing fund "name=FilterFund"
  Given there is an existing investor "investor_name=Investor A"
  Given there is an existing capital commitment "committed_amount=100000;json_fields=source_of_funds:Savings" for "FilterFund" and "Investor A"
  Given there is an existing capital commitment "committed_amount=200000;json_fields=source_of_funds:Inheritance" for "FilterFund" and "Investor A"
  When I filter capital commitments by "source_of_funds" contains "Savings"
  Then I should see "1" capital commitment in the results
  And the result should contain committed amount "100,000"
  And the result should not contain committed amount "200,000"

@rack_test
Scenario: User filters capital commitments by a select custom field
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable select field "investment_stage" labelled "Investment Stage" with options "Seed,Series A,Series B"
  Given there is an existing fund "name=FilterFund"
  Given there is an existing investor "investor_name=Investor A"
  Given there is an existing capital commitment "committed_amount=100000;json_fields=investment_stage:Seed" for "FilterFund" and "Investor A"
  Given there is an existing capital commitment "committed_amount=200000;json_fields=investment_stage:Series A" for "FilterFund" and "Investor A"
  When I filter capital commitments by "investment_stage" equals "Seed"
  Then I should see "1" capital commitment in the results
  And the result should contain committed amount "100,000"

@rack_test
Scenario: Filterable fields from multiple form types appear together
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable text field "source_of_funds" labelled "Source of Funds"
  Given there is a second FormType "name=CapitalCommitment;tag=Alt"
  Given the second form type has a filterable text field "risk_profile" labelled "Risk Profile"
  When I visit the capital commitments index with filter open
  Then I should see a filter row labelled "Source of Funds"
  And I should see a filter row labelled "Risk Profile"

@rack_test
Scenario: Duplicate field name across form types shows only one filter row
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable text field "source_of_funds" labelled "Source of Funds"
  Given there is a second FormType "name=CapitalCommitment;tag=Alt"
  Given the second form type has a filterable text field "source_of_funds" labelled "Source of Funds"
  When I visit the capital commitments index with filter open
  Then I should see exactly "1" filter row labelled "Source of Funds"

Scenario: File and Calculation fields do not appear in filter even if filter_in_search is set
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a non-filterable "File" field "attachment" labelled "Attachment"
  Given the form type has a non-filterable "Calculation" field "calc_result" labelled "Calc Result"
  When I visit the capital commitments index with filter open
  Then I should not see a filter row labelled "Attachment"
  And I should not see a filter row labelled "Calc Result"

@rack_test
Scenario: Partial date range fill applies only the provided bound
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable date field "kyc_date" labelled "KYC Date"
  Given there is an existing fund "name=FilterFund"
  Given there is an existing investor "investor_name=Investor A"
  Given there is an existing capital commitment "committed_amount=100000;json_fields=kyc_date:2025-03-01" for "FilterFund" and "Investor A"
  Given there is an existing capital commitment "committed_amount=200000;json_fields=kyc_date:2024-01-01" for "FilterFund" and "Investor A"
  When I filter capital commitments by "kyc_date" from "2025-01-01" to ""
  Then I should see "1" capital commitment in the results
  And the result should contain committed amount "100,000"

# fix-custom-field-filter-scoping — worked examples in openspec/changes/fix-custom-field-filter-scoping/report.md

# H1 — a number custom field filters as a number, not as text ("9" > "10")
@rack_test
Scenario: A number custom field filters numerically
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable number field "ticket_size" labelled "Ticket Size"
  Given there is an existing fund "name=FilterFund"
  Given there is an existing investor "investor_name=Investor A"
  Given there is an existing capital commitment "committed_amount=111111;json_fields=ticket_size:9" for "FilterFund" and "Investor A"
  Given there is an existing capital commitment "committed_amount=222222;json_fields=ticket_size:25" for "FilterFund" and "Investor A"
  Given there is an existing capital commitment "committed_amount=333333;json_fields=ticket_size:100" for "FilterFund" and "Investor A"
  When I filter capital commitments by "ticket_size" greater than "10"
  Then I should see "2" capital commitment in the results
  And the result should contain committed amount "222,222"
  And the result should contain committed amount "333,333"
  And the result should not contain committed amount "111,111"

# E1 — another company's filterable fields never appear in my filter dropdown
@rack_test
Scenario: Another company's custom fields are not offered in my filter
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable text field "source_of_funds" labelled "Source of Funds"
  Given another company has a filterable "TextField" field "a_only_field" labelled "A Only Field" and its user has opened the commitments filter
  When I visit the capital commitments index with filter open
  Then I should see a filter row labelled "Source of Funds"
  And I should not see a filter row labelled "A Only Field"

# E2 — the same field name is text for another company and a number for mine: mine still compares numbers
@rack_test
Scenario: A field name another company uses as text still filters numerically for me
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given another company has a filterable "TextField" field "ticket_size" labelled "Ticket Size" and its user has opened the commitments filter
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable number field "ticket_size" labelled "Ticket Size"
  Given there is an existing fund "name=FilterFund"
  Given there is an existing investor "investor_name=Investor A"
  Given there is an existing capital commitment "committed_amount=111111;json_fields=ticket_size:9" for "FilterFund" and "Investor A"
  Given there is an existing capital commitment "committed_amount=333333;json_fields=ticket_size:100" for "FilterFund" and "Investor A"
  When I filter capital commitments by "ticket_size" greater than "10"
  Then I should see "1" capital commitment in the results
  And the result should contain committed amount "333,333"

# E3 — un-ticking Show in Filter takes the field out of the filter without a restart
@rack_test
Scenario: A field no longer shown in filters disappears from the filter
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable text field "source_of_funds" labelled "Source of Funds"
  When I visit the capital commitments index with filter open
  Then I should see a filter row labelled "Source of Funds"
  When the field "source_of_funds" is no longer shown in filters
  And I visit the capital commitments index with filter open
  Then I should not see a filter row labelled "Source of Funds"

# X1 — with no signed-in user (jobs, MCP, console) no custom-field filter names apply, and nothing raises
Scenario: Search without a signed-in user offers no custom-field filters
  Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a FormType "name=CapitalCommitment;tag=Default"
  Given the form type has a filterable text field "source_of_funds" labelled "Source of Funds"
  When I visit the capital commitments index with filter open
  Then without a signed-in user the commitment search fields should not include "source_of_funds"

# fix-custom-field-date-money-filters — worked examples in openspec/changes/fix-custom-field-date-money-filters/design.md#worked-examples
@rack_test
Rule: Empty custom-field values never match a comparison, and dates compare by calendar date

  Background:
    Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
    Given the user has role "company_admin"
    Given there is a FormType "name=CapitalCommitment;tag=Default"
    Given the form type has a filterable date field "kyc_date" labelled "KYC Date"
    Given the form type has a filterable money field "placement_fee" labelled "Placement Fee"
    Given the form type has a filterable text field "region" labelled "Region"
    Given there is an existing fund "name=FilterFund"
    Given there is an existing investor "investor_name=Investor A"
    Given there are capital commitments in "FilterFund" with raw custom values:
      | commitment | amount | json_fields                                                                   |
      | A          | 111111 | {"kyc_date":"2025-03-01","placement_fee":"50000","region":"West"}             |
      | B          | 222222 | {"kyc_date":"2024-06-15","placement_fee":"200000","region":"East"}            |
      | C          | 444444 | {"kyc_date":null,"placement_fee":"","region":null}                            |
      | D          | 888888 | {"kyc_date":"2025-01-01T00:00:00+05:30","region":"West"}                      |

  # H3 — a date filter with "greater than" leaves out a commitment with no date
  Scenario: Empty date excluded from greater than
    When I filter capital commitments by "kyc_date" with "gt" "2025-01-01"
    Then the listed commitments should be "A"

  # H4 — a money filter with "less than" leaves out an empty fee and a missing fee
  Scenario: Empty money excluded from less than
    When I filter capital commitments by "placement_fee" with "lt" "100000"
    Then the listed commitments should be "A"

  # E4 — a date stored with a time part on the same day is not "after" that day
  Scenario: Stored time part ignored for greater than
    When I filter capital commitments by "kyc_date" with "gt" "2025-01-01"
    Then the listed commitments should be "A"

  # E5 — a date stored with a time part counts as that day for "greater than or equal"
  Scenario: Stored time part ignored for greater than or equal
    When I filter capital commitments by "kyc_date" with "gteq" "2025-01-01"
    Then the listed commitments should be "A, D"

  # E6 — an empty fee is not "greater than -1"
  Scenario: Empty money excluded from greater than a negative number
    When I filter capital commitments by "placement_fee" with "gt" "-1"
    Then the listed commitments should be "A, B"

  # E8 — "is null" finds the commitment with no date
  Scenario: Is null finds empty values
    When I filter capital commitments by "kyc_date" with "null" "true"
    Then the listed commitments should be "C"

  # E9 — "is not null" leaves out an empty fee and a missing fee
  Scenario: Is not null excludes empty values
    When I filter capital commitments by "placement_fee" with "not_null" "true"
    Then the listed commitments should be "A, B"

  # E10 — a text filter with "not equals" leaves out a commitment with no value
  Scenario: Empty text excluded from not equals
    When I filter capital commitments by "region" with "not_eq" "West"
    Then the listed commitments should be "B"

@javascript
Rule: A custom field's filter value input matches its type

  Background:
    Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
    Given the user has role "company_admin"
    Given there is a FormType "name=CapitalCommitment;tag=Default"
    Given the form type has a filterable date field "kyc_date" labelled "KYC Date"
    Given the form type has a filterable money field "placement_fee" labelled "Placement Fee"
    Given the form type has a filterable text field "region" labelled "Region"
    Given there is an existing fund "name=FilterFund"
    Given there is an existing investor "investor_name=Investor A"
    Given there are capital commitments in "FilterFund" with raw custom values:
      | commitment | amount | json_fields                                                                   |
      | A          | 111111 | {"kyc_date":"2025-03-01","placement_fee":"50000","region":"West"}             |
      | B          | 222222 | {"kyc_date":"2024-06-15","placement_fee":"200000","region":"East"}            |
      | C          | 444444 | {"kyc_date":null,"placement_fee":"","region":null}                            |
      | D          | 888888 | {"kyc_date":"2025-01-01T00:00:00+05:30","region":"West"}                      |

  # H1 — picking a Date custom field shows the date box standard date columns use
  Scenario: Date custom field shows the date input
    When I visit the capital commitments index with filter open
    And I pick "kyc_date" in the first filter row
    Then the first filter row value input is a date input

  # H2 — a date typed in the day-first locale format filters on that date
  Scenario: Date entered in the locale format filters on that date
    When I visit the capital commitments index with filter open
    And I pick "kyc_date" in the first filter row
    And I choose the "gt" comparison in the first filter row
    And I type the date "01/01/2025" in the first filter row
    And I submit the filter
    Then the listed commitments should be "A"

  # E1 — after the search, the submitted row still shows the date box with the typed date
  Scenario: Reload keeps the date input
    When I visit the capital commitments index with filter open
    And I pick "kyc_date" in the first filter row
    And I choose the "gt" comparison in the first filter row
    And I type the date "01/01/2025" in the first filter row
    And I submit the filter
    Then the listed commitments should be "A"
    And the first filter row value input is a date input
    And the first filter row date input shows "01/01/2025"

  # H5 — picking a Money custom field shows a number box
  Scenario: Money custom field shows a number input
    When I visit the capital commitments index with filter open
    And I pick "placement_fee" in the first filter row
    Then the first filter row value input is a number input

  # E2 — an Investor Date custom field offered on the Commitments filter also gets the date box
  Scenario: Associated record's Date custom field
    Given the investor form type has a filterable date field "onboarded_on" labelled "Onboarded On"
    When I visit the capital commitments index with filter open
    And I pick "investor_onboarded_on" in the first filter row
    Then the first filter row value input is a date input

  # E3 — switching from a date field to a text field gives back an empty text box
  Scenario: Switching field resets the value input
    When I visit the capital commitments index with filter open
    And I pick "kyc_date" in the first filter row
    And I type the date "01/01/2025" in the first filter row
    And I pick "region" in the first filter row
    Then the first filter row value input is an empty text input

  # E16 — "is null" offers true / false (true by default): the search applies it and the row is
  # still there afterwards
  Scenario: Is null on a text custom field filters and keeps the row
    When I visit the capital commitments index with filter open
    And I pick "region" in the first filter row
    And I choose the "null" comparison in the first filter row
    Then the first filter row value input is a true or false choice set to "true"
    When I submit the filter
    Then the listed commitments should be "C"
    And the first filter row keeps "region" with the "null" comparison
    And the first filter row value input is a true or false choice set to "true"

  # E20 — "is blank" set to false lists the commitments that have a value, and keeps "false"
  Scenario: Is blank false lists records with a value
    When I visit the capital commitments index with filter open
    And I pick "region" in the first filter row
    And I choose the "blank" comparison in the first filter row
    And I choose "false" in the first filter row true or false choice
    And I submit the filter
    Then the listed commitments should be "A, B, D"
    And the first filter row keeps "region" with the "blank" comparison
    And the first filter row value input is a true or false choice set to "false"

  # E17 — "is blank" on a Date custom field (date box hidden) also filters and keeps the row
  Scenario: Is blank on a date custom field filters and keeps the row
    When I visit the capital commitments index with filter open
    And I pick "kyc_date" in the first filter row
    And I choose the "blank" comparison in the first filter row
    And I submit the filter
    Then the listed commitments should be "C"
    And the first filter row keeps "kyc_date" with the "blank" comparison

  # E18 — the same holds for a standard date column
  Scenario: Is not null on a standard date column keeps the row
    When I visit the capital commitments index with filter open
    And I pick "commitment_date" in the first filter row
    And I choose the "not_null" comparison in the first filter row
    And I submit the filter
    Then the first filter row keeps "commitment_date" with the "not_null" comparison

  # E19 — going back from "is null" to "equals" gives an empty value box again
  Scenario: Leaving is null restores an empty value input
    When I visit the capital commitments index with filter open
    And I pick "region" in the first filter row
    And I choose the "null" comparison in the first filter row
    And I choose the "eq" comparison in the first filter row
    Then the first filter row value input is an empty text input
