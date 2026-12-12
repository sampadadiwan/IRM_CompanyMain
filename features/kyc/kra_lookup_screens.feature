@kyc
Feature: KRA lookup screens - field review, fix and retry, navigation

  Worked examples: openspec/changes/kra-lookup-phase-1/design.md#worked-examples
  KRA is faked below KycVerify#get_kra_pan_response (see features/step_definitions/kyc/kra_lookup_steps.rb).

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And KRA returns the found record

  # H4 — Happy path: with defaults, the typed name is kept and the empty addresses are taken from KRA
  @kra
  Scenario: Keep name, take addresses
    Given the KYC has name "Rahul Mehta", permanent address "" and correspondence address ""
    When I open the KRA step for the KYC
    Then I see the field review with columns "Current KYC, KRA"
    When I click the "Use selected" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC name is still "Rahul Mehta"
    And the KYC's addresses are KRA's

  # H5 — Happy path: with CKYC off the lookup and KRA screens never mention CKYC
  @kra
  Scenario: No CKYC wording when CKYC is off
    When I navigate to the new individual KYC page
    Then the lookup steps read "Details > KRA > Review > Complete KYC"
    And I should see the message "Continue without KRA"
    And the page does not mention CKYC
    When I fill in kyc "PAN" with "ABCDE1234Q"
    And I fill in kyc "birth_date" with "16/08/1985"
    And I click the "Next" button
    Then I should see the message "KRA record found"
    And the page does not mention CKYC

  # H6 — Happy path: a fund user may take one KRA field on a KYC whose details are already filled
  @kra
  Scenario: Fund user takes one KRA field on a filled-in KYC
    Given the KYC has name "Old Name", permanent address "1 Old Road" and correspondence address "2 Old Lane"
    When I open the KRA step for the KYC
    And I pick KRA for the "Correspondence address" field
    And I click the "Use selected" button
    Then I should see the message "Investor kyc was successfully updated"
    And only the KYC's correspondence address is KRA's

  # E8 — Edge case: the date of birth is corrected on the failure screen and KRA is asked with the new date
  @kra
  Scenario: Correct the date of birth where the failure is shown
    Given the KYC has name "", permanent address "" and correspondence address ""
    And KRA returns the found record only for date of birth "16/08/1985"
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    When I open the KRA step for the KYC
    Then I should see the message "but the date of birth doesn't match"
    And the "Try again" button is disabled
    When I change the date of birth on the KRA step to "16/08/1985"
    Then the "Try again" button is enabled
    When I click the "Try again" button
    Then I should see the message "KRA record found"
    And the KYC's date of birth is "16/08/1985"
    And the KRA request date of birth is "16/08/1985"

  # E11 — Edge case: an older KYC without a date of birth gets an empty field and no KRA call
  @kra
  Scenario: Older KYC without a date of birth
    Given the KYC's date of birth is blank
    When I open the KRA step for the KYC
    Then the KRA step shows an empty date of birth to fill in
    And the KRA registry was not called

  # E12 — Edge case: with CKYC on, a found KRA record still leads to Continue to CKYC as before
  @kra @ckyc
  Scenario: CKYC on is unchanged
    Given CKYC and KRA are enabled for the entity with a valid FI code
    When I open the KRA step for the KYC with mobile "9820012345"
    Then I should see the message "Next, fetch the CKYC record too"
    And I should see the message "Continue to CKYC"
    And I should see the message "Continue to Edit"

  # E14 — Edge case: Back on the KRA step opens the lookup form for the same KYC
  @kra
  Scenario: Back from the KRA step
    When I open the KRA step for the KYC
    And I click the "Back" button
    Then I am on the lookup form for the same KYC

  # E15 — Edge case: with CKYC off, the KYC page menu offers Select CKYC/KRA Data once a KRA answer exists
  @kra
  Scenario: Select KRA data from the KYC page
    Given the KYC has a KRA answer
    When I open the KYC's page
    And I select "Select CKYC/KRA Data" from the KYC actions menu
    Then I see the field review with columns "Current KYC, KRA"

  # E16 — Edge case: the KRA data form says it fetches, and Cancel goes back to the KYC
  @kra
  Scenario: KRA data form wording
    When I open the KYC's page
    And I select "Fetch KRA Data" from the KYC actions menu
    Then I should see the message "Fetch KRA data"
    And there is a "Cancel" link back to the KYC

  # E18 — Edge case: Force re-fetch is hidden from support unless the page is opened with debug=true
  @kra
  Scenario: Force re-fetch only in debug mode
    Given the logged-in user has the support role
    And the KYC has a KRA answer
    When I open the KRA data page
    Then there is no "Force re-fetch" button
    When I open the KRA data page in debug mode
    Then I should see the message "Force re-fetch"

  # X7 — Error case: an investor can't replace their filled-in details, on screen or by a direct request
  @kra @investor
  Scenario: Investor can't overwrite a filled-in KYC with KRA data
    Given the investor has a verified user with KYC permissions
    And the KYC has name "Old Name", permanent address "1 Old Road" and correspondence address "2 Old Lane"
    And the KYC has a KRA answer
    And I log out
    When I log in as the investor user
    And I open the KRA step for the KYC
    Then the "Use selected" button is disabled
    When the investor sends Use selected for KRA directly
    Then I should see the message "already filled in"
    And the KYC's name and addresses are unchanged

  # X7 — Edge case: a KYC carrying only the investor's own name (what it starts with) is not filled in yet
  @kra @investor
  Scenario: Investor can take KRA data when the KYC only has their investor name
    Given the investor has a verified user with KYC permissions
    And the KYC's name is the investor's name and it has no addresses
    And I log out
    When I log in as the investor user
    And I open the KRA step for the KYC
    Then the "Use selected" button is enabled

  # Error case: an investor fills their own KYC - no investor picker, and a direct request can't move the KYC
  @kra @investor
  Scenario: Investor's lookup form has no investor picker
    Given the investor has a verified user with KYC permissions
    And the fund has another investor "Other Fund LP"
    And I log out
    When I log in as the investor user
    And I open the lookup form for the KYC
    Then the lookup form has no investor picker
    When the investor sends the lookup form directly with the other investor
    Then the KYC still belongs to the investor

  # E4 — Edge case: browser Back to the new-KYC lookup form and Next again updates the KYC already created
  @kra
  Scenario: Back then Next does not create a second KYC
    When I navigate to the new individual KYC page
    And I submit the KYC lookup with PAN "ABCDE1234R" and date of birth "16/08/1985"
    Then I should see the message "KRA record found"
    When I go back in the browser
    Then the lookup form says it continues the KYC started for this investor
    When I submit the KYC lookup with PAN "ABCDE1234R" and date of birth "16/08/1985"
    Then I should see the message "KRA record found"
    And the investor has 1 KYC with PAN "ABCDE1234R"
    When I go back in the browser
    Then the "Next" button can be clicked again

  # E9 — Edge case: a double-click on Next saves one KYC and asks KRA once
  @kra
  Scenario: Double-click on Next sends one request
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234S"
    And I fill in kyc "birth_date" with "16/08/1985"
    And I double-click the "Next" button
    Then I should see the message "KRA record found"
    And the investor has 1 KYC with PAN "ABCDE1234S"
    And the KRA registry was called 1 time

  # X8 — Error case: a lookup token pointing at another firm's KYC is ignored - a new KYC is created, the other untouched
  @kra
  Scenario: A token can't reach another firm's KYC
    Given my session remembers a lookup token for another firm's KYC
    When I navigate to the new individual KYC page
    And I submit the new KYC lookup with that token, PAN "ABCDE1234T" and date of birth "16/08/1985"
    Then I should see the message "KRA record found"
    And the investor has 1 KYC with PAN "ABCDE1234T"
    And the other firm's KYC is untouched

  # E20 — Edge case: "Start a separate KYC instead" on a continued lookup form creates a second KYC on purpose
  @kra
  Scenario: Start a separate KYC instead
    When I navigate to the new individual KYC page
    And I submit the KYC lookup with PAN "ABCDE1234U" and date of birth "16/08/1985"
    Then I should see the message "KRA record found"
    When I go back in the browser
    And I start a separate KYC instead
    And I submit the KYC lookup with PAN "ABCDE1234V" and date of birth "16/08/1985"
    Then I should see the message "KRA record found"
    And the investor has 1 KYC with PAN "ABCDE1234U"
    And the investor has 1 KYC with PAN "ABCDE1234V"

  # X9 — Error case: a new KYC's lookup skipped without an investor is refused on the form, and no KYC is created
  # (openspec/changes/kyc-signed-link-registry-lookup/design.md#worked-examples)
  @kra
  Scenario: Continue without KRA and no investor
    Given I note the number of KYCs
    When I open the blank new individual KYC page
    And I click the "Continue without KRA" button
    Then I should see the message "Investor must be chosen"
    And no new KYC was created

  # X10 — Error case: an API caller posting a new KYC's lookup without an investor gets a 422 naming it, and no KYC
  @kra
  Scenario: API lookup without an investor
    Given I note the number of KYCs
    When an API caller posts the lookup without an investor
    Then the lookup is refused naming the investor
    And no new KYC was created
