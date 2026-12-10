@form_custom_fields @core
Feature: FormCustomField Validations
  Browser-based end-to-end tests for custom field validation rules,
  covering both the admin setup UI and the data-capture forms.
  Each scenario includes a "without validation rules" counterpart to confirm
  that unconstrained fields accept any value without blocking the save.

  Background:
    Given Im logged in as a user "" for an entity "name=Fund1;entity_type=Investment Fund"
    Given the user has role "company_admin"

  # ── FCF Setup: validation-rule UI is field-type-aware ────────────────────
  # The Stimulus fcf-setup controller hides inputs irrelevant to the chosen
  # field type. These scenarios confirm that behaviour in a real browser.

  @ui
  Scenario: Validation Rules panel hides date inputs for a NumberField
    Given the entity has a persisted NumberField FCF named "Score" for "Investor"
    When I visit the form type edit page for "Investor"
    And I expand the validation rules panel for the "Score" custom field
    Then the date-range inputs should not be visible within that panel
    And the number-range inputs should be visible within that panel

  @ui
  Scenario: Validation Rules panel hides number inputs for a TextField
    Given the entity has a persisted TextField FCF named "Code" for "Investor"
    When I visit the form type edit page for "Investor"
    And I expand the validation rules panel for the "Code" custom field
    Then the number-range inputs should not be visible within that panel
    And the text-length inputs should be visible within that panel

  @ui
  Scenario: Admin saves min/max value rules for a NumberField via the UI
    Given the entity has a persisted NumberField FCF named "Score" for "Investor"
    When I visit the form type edit page for "Investor"
    And I expand the validation rules panel for the "Score" custom field
    And I fill in the "Min Value" validation input with "0"
    And I fill in the "Max Value" validation input with "100"
    And I save the form type
    Then the "Score" FCF should have validation rule "min_value" equal to "0"
    And the "Score" FCF should have validation rule "max_value" equal to "100"

  @ui
  Scenario: Admin saves max_length rule for a TextField via the UI
    Given the entity has a persisted TextField FCF named "Code" for "Investor"
    When I visit the form type edit page for "Investor"
    And I expand the validation rules panel for the "Code" custom field
    And I fill in the "Max Length" validation input with "5"
    And I save the form type
    Then the "Code" FCF should have validation rule "max_length" equal to "5"

  # Unique is accepted only for Text, Long text, Number and Money (FormCustomField#validation_rules_consistent)
  @ui
  Scenario: The Unique switch is offered for a TextField and saved
    Given the entity has a persisted TextField FCF named "Code" for "Investor"
    When I visit the form type edit page for "Investor"
    And I expand the validation rules panel for the "Code" custom field
    Then the Unique switch should be visible within that panel
    When I turn on the Unique switch
    And I save the form type
    Then the "Code" FCF should have validation rule "unique" equal to "true"

  @ui
  Scenario: The Unique switch is not offered for a CheckBox
    Given the entity has a persisted CheckBox FCF named "Consent" for "Investor"
    When I visit the form type edit page for "Investor"
    And I expand the validation rules panel for the "Consent" custom field
    Then the Unique switch should not be visible within that panel

  # Was: the hidden switch stayed on and every save failed with "invalid keys for CheckBox: unique"
  @ui
  Scenario: Changing a Unique field to a Check box turns Unique off and the form saves
    Given the entity has a persisted TextField FCF named "Code" for "Investor"
    And the "Code" FCF has the Unique rule on
    When I visit the form type edit page for "Investor"
    And I expand the validation rules panel for the "Code" custom field
    And I change the type of the "Code" custom field to "Check box"
    Then the Unique switch should not be visible within that panel
    When I save the form type
    Then the "Code" FCF should be saved as a CheckBox with no Unique rule

  # ── Data Capture: WITHOUT validation rules — anything is accepted ─────────
  # These confirm that the absence of validation_rules does not block any value.

  @ui
  Scenario: TextField with no validation rules accepts any text
    Given the entity has a persisted TextField FCF named "Notes" for "Investor"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "notes" with "Hello — this is a very long note with special chars #@!"
    And I submit the investor form
    Then I should see "successfully" on the page

  @ui
  Scenario: NumberField with no validation rules accepts any number
    Given the entity has a persisted NumberField FCF named "Score" for "Investor"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "score" with "99999"
    And I submit the investor form
    Then I should see "successfully" on the page

  # Edge case: a decimal typed without a leading zero (".02") was refused as "must be a number"
  @ui
  Scenario: NumberField accepts a decimal typed without a leading zero
    Given the entity has a persisted NumberField FCF named "Advisor Fees Percentage" for "Investor"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "advisor_fees_percentage" with ".02"
    And I submit the investor form
    Then I should see "successfully" on the page

  @ui
  Scenario: DateField with no validation rules accepts any date
    Given the entity has a persisted DateField FCF named "Join Date" for "Investor"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "join_date" with "2000-01-01"
    And I submit the investor form
    Then I should see "successfully" on the page

  # ── Data Capture: WITH validation rules — required ────────────────────────

  @ui
  Scenario: Required TextField left blank shows an error in the browser
    Given the entity has a persisted TextField FCF named "Ref Number" for "Investor" with required true
    And there is a test investor
    When I visit the investor edit page
    And I clear custom field "ref_number"
    And I submit the investor form
    Then I should see "required" on the page

  @ui
  Scenario: Required TextField filled saves successfully
    Given the entity has a persisted TextField FCF named "Ref Number" for "Investor" with required true
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "ref_number" with "REF-001"
    And I submit the investor form
    Then I should see "successfully" on the page

  # ── Data Capture: WITH validation rules — numeric range ──────────────────

  @ui
  Scenario: NumberField value below min_value shows an error
    Given the entity has a persisted NumberField FCF named "Age" for "Investor" with validation_rules "min_value=18"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "age" with "5"
    And I submit the investor form
    Then I should see "at least 18" on the page

  @ui
  Scenario: NumberField value within the valid range saves successfully
    Given the entity has a persisted NumberField FCF named "Age" for "Investor" with validation_rules "min_value=18,max_value=100"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "age" with "25"
    And I submit the investor form
    Then I should see "successfully" on the page

  @ui
  Scenario: NumberField value above max_value shows an error
    Given the entity has a persisted NumberField FCF named "Age" for "Investor" with validation_rules "max_value=100"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "age" with "150"
    And I submit the investor form
    Then I should see "at most 100" on the page

  # ── Data Capture: WITH validation rules — text length ────────────────────

  @ui
  Scenario: TextField exceeding max_length shows an error
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "max_length=5"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "code" with "TOOLONGVALUE"
    And I submit the investor form
    Then I should see "at most 5 characters" on the page

  @ui
  Scenario: TextField within max_length saves successfully
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "max_length=5"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "code" with "AB123"
    And I submit the investor form
    Then I should see "successfully" on the page

  @ui
  Scenario: TextField below min_length shows an error
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "min_length=5"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "code" with "AB"
    And I submit the investor form
    Then I should see "at least 5 characters" on the page

  # ── Data Capture: WITH validation rules — format ──────────────────────────

  # Named "Investor PAN": Investor has its own pan column, and a custom field may not take a standard field's name
  @ui
  Scenario: TextField with invalid PAN format shows an error
    Given the entity has a persisted TextField FCF named "Investor PAN" for "Investor" with validation_rules "format=pan"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "investor_pan" with "INVALID"
    And I submit the investor form
    Then I should see "valid pan" on the page

  @ui
  Scenario: TextField with valid PAN format saves successfully
    Given the entity has a persisted TextField FCF named "Investor PAN" for "Investor" with validation_rules "format=pan"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "investor_pan" with "ABCDE1234F"
    And I submit the investor form
    Then I should see "successfully" on the page

  # ── Data Capture: WITH validation rules — date range ─────────────────────

  @ui
  Scenario: DateField before min_date shows an error
    Given the entity has a persisted DateField FCF named "Join Date" for "Investor" with validation_rules "min_date=today"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "join_date" with a date 1 year ago
    And I submit the investor form
    Then I should see "cannot be before" on the page

  @ui
  Scenario: DateField on or after min_date saves successfully
    Given the entity has a persisted DateField FCF named "Join Date" for "Investor" with validation_rules "min_date=today"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "join_date" with today's date
    And I submit the investor form
    Then I should see "successfully" on the page

  # ── Data Capture: the rules are checked in the browser too ──────────────────
  # The investor form is built with client_side_validations, which marks it novalidate: the browser never checked the
  # rules on the inputs, so a value outside them reached the server (reported on the Valuation form).
  # form_custom_fields_controller#checkCustomFields now checks them on Save; the server still checks on save.

  # CV-X1 — Edge case: above the maximum, with the field's own Custom Error Message — refused before anything is sent
  @ui
  Scenario: The browser refuses a number above its maximum with the field's own message
    Given the entity has a persisted NumberField FCF named "Multiple" for "Investor" with validation_rules "min_value=1,max_value=10,error_message=Value is out of bounds"
    And there is a test investor
    When I visit the investor edit page
    And I type "100" into custom field "multiple"
    And I press Save on the investor form
    Then the custom field "multiple" shows "Value is out of bounds"
    And the investor's custom field "multiple" was not saved

  # CV-X2 — Edge case: no Custom Error Message — the browser says what the server would
  @ui
  Scenario: The browser refuses a number below its minimum in the server's words
    Given the entity has a persisted NumberField FCF named "Age" for "Investor" with validation_rules "min_value=18"
    And there is a test investor
    When I visit the investor edit page
    And I type "5" into custom field "age"
    And I press Save on the investor form
    Then the custom field "age" shows "Age must be at least 18"
    And the investor's custom field "age" was not saved

  # CV-H1 — Happy path: correcting the value clears the message and the form saves
  @ui
  Scenario: A corrected value passes the browser check and saves
    Given the entity has a persisted NumberField FCF named "Multiple" for "Investor" with validation_rules "min_value=1,max_value=10"
    And there is a test investor
    When I visit the investor edit page
    And I type "100" into custom field "multiple"
    And I press Save on the investor form
    Then the custom field "multiple" shows "Multiple must be at most 10"
    When I type "7" into custom field "multiple"
    And I press Save on the investor form
    Then I should see "successfully" on the page

  # ── Format shortcut, pattern and unique ──────────────────────────────────────
  # Format shortcuts are FormCustomField::FORMAT_PATTERNS. The server checks them on save
  # (WithCustomField#validate_text_field); the browser checks the same patterns on Save
  # (FormCustomField.format_js_pattern → form_custom_fields_controller#textRuleFailure).

  # FMT-H1 — Happy path: the format picked in the editor is what is stored
  @ui
  Scenario: Admin saves a format shortcut for a TextField via the UI
    Given the entity has a persisted TextField FCF named "Code" for "Investor"
    When I visit the form type edit page for "Investor"
    And I expand the validation rules panel for the "Code" custom field
    And I pick "pan" as the Format Shortcut
    And I save the form type
    Then the "Code" FCF should have validation rule "format" equal to "pan"

  # FMT-X1 — Edge case: each format refuses a wrong value at the server (browser checks removed)
  @ui
  Scenario Outline: The server refuses a value that breaks the <format> format
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "format=<format>"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "code" with "<bad>"
    And I submit the investor form
    Then I should see "Code is not a valid <format>" on the page

    Examples:
      | format       | bad             |
      | email        | not-an-email    |
      | phone        | 12-ab           |
      | url          | caphive.com     |
      | alphanumeric | abc-123         |
      | pan          | abcde1234f      |
      | gstin        | 27ABCDE1234F1X5 |
      | ifsc         | HDFC1001234     |

  # FMT-X2 / FMT-H2 — Edge case then happy path: the browser refuses the wrong value before sending anything, and
  # the right one saves (lowercase PAN is wrong: the formats are case-sensitive, as on the server)
  @ui
  Scenario Outline: The browser refuses a value that breaks the <format> format and saves a right one
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "format=<format>"
    And there is a test investor
    When I visit the investor edit page
    And I type "<bad>" into custom field "code"
    And I press Save on the investor form
    Then the custom field "code" shows "Code is not a valid <format>"
    And the investor's custom field "code" was not saved
    When I type "<good>" into custom field "code"
    And I press Save on the investor form
    Then I should see "successfully" on the page

    Examples:
      | format       | bad             | good                |
      | email        | not-an-email    | meera@example.com   |
      | phone        | 12-ab           | +91 98765 43210     |
      | url          | caphive.com     | https://caphive.com |
      | alphanumeric | abc-123         | abc123              |
      | pan          | abcde1234f      | ABCDE1234F          |
      | gstin        | 27ABCDE1234F1X5 | 27ABCDE1234F1Z5     |
      | ifsc         | HDFC1001234     | HDFC0001234         |

  # PAT-X1 — Edge case: a field's own Pattern (regex), in the browser and at the server
  @ui
  Scenario: The browser refuses a value that breaks the field's pattern
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "pattern=^[A-Z]{3}-[0-9]{2}$"
    And there is a test investor
    When I visit the investor edit page
    And I type "AB-1" into custom field "code"
    And I press Save on the investor form
    Then the custom field "code" shows "Code format is invalid"
    And the investor's custom field "code" was not saved

  @ui
  Scenario: The server refuses a value that breaks the field's pattern
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "pattern=^[A-Z]{3}-[0-9]{2}$"
    And there is a test investor
    When I visit the investor edit page
    And I fill in custom field "code" with "AB-1"
    And I submit the investor form
    Then I should see "Code format is invalid" on the page

  # UNQ-X1 — Edge case: Unique refuses a value another record of the firm already holds (checked on the server only)
  @ui
  Scenario: A value another investor already holds is refused when the field is Unique
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "unique=true"
    And another investor of the firm holds "ABC-12" in custom field "code"
    And there is a test investor
    When I visit the investor edit page
    And I type "ABC-12" into custom field "code"
    And I press Save on the investor form
    Then I should see "Code must be unique" on the page

  # VAL-X1 — Edge case (reported on the Valuation form): Notes with the PAN format holding "10000" and Valuation
  # multiple (max 10, own message) holding "100" are both flagged on Save, and nothing is saved. The Valuation form
  # also runs rule-validation, which intercepts the submit to ask the server about validation rules first
  @ui
  Scenario: The Valuation form refuses custom field values that break their format and range
    Given the entity has a persisted TextField FCF named "Notes" for "Valuation" with validation_rules "format=pan"
    And the entity has a persisted NumberField FCF named "Valuation Multiple" for "Valuation" with validation_rules "min_value=1,max_value=10,error_message=Value is out of bounds"
    And there is an existing portfolio company ""
    And there is a fund "name=ValuationFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    When I visit the new valuation page for the portfolio company
    And I fill the valuation form with date "2026-03-31" and per_share_value "100"
    And I type "10000" into the valuation's custom field "notes"
    And I type "100" into the valuation's custom field "valuation_multiple"
    And I submit the valuation form
    Then the valuation's custom field "notes" shows "Notes is not a valid pan"
    And the valuation's custom field "valuation_multiple" shows "Value is out of bounds"
    And no valuation was saved for the portfolio company

  # ── Checked on leaving the field (form_custom_fields_controller: focusout) ──

  # TAB-X1 / TAB-H1 — Edge case then happy path: a wrong value is flagged as soon as you leave the field, without
  # pressing Save; correcting it clears the message as you type
  @ui
  Scenario: A custom field is checked when you leave it and the message clears once it is right
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with validation_rules "format=pan"
    And there is a test investor
    When I visit the investor edit page
    And I type "abcde1234f" into custom field "code"
    And I tab out of custom field "code"
    Then the custom field "code" shows "Code is not a valid pan"
    When I type "ABCDE1234F" into custom field "code"
    Then the custom field "code" shows no error

  # TAB-X2 — Edge case: a number out of range is flagged on leaving it too
  @ui
  Scenario: A number out of range is flagged when you leave the field
    Given the entity has a persisted NumberField FCF named "Multiple" for "Investor" with validation_rules "min_value=1,max_value=10"
    And there is a test investor
    When I visit the investor edit page
    And I type "100" into custom field "multiple"
    And I tab out of custom field "multiple"
    Then the custom field "multiple" shows "Multiple must be at most 10"

  # TAB-E1 — Edge case: tabbing past a required field without typing shows nothing (Save still checks it)
  @ui
  Scenario: Tabbing past an untouched required field shows no error
    Given the entity has a persisted TextField FCF named "Code" for "Investor" with required true
    And there is a test investor
    When I visit the investor edit page
    And I tab out of custom field "code"
    Then the custom field "code" shows no error

  # COND-X1 — Edge case: a bad value typed into a conditional field that its condition then hides (clearing it) does
  # not block Save - before, its stale format verdict made the browser refuse the submit with no message
  @ui
  Scenario: A conditional field hidden after a bad value does not block Save
    Given the entity has a persisted TextField FCF named "Has Pan" for "Investor" with validation_rules ""
    And the entity has a persisted TextField FCF named "Code" for "Investor" shown when "has_pan" is "yes" with validation_rules "format=pan"
    And there is a test investor
    When I visit the investor edit page
    And I type "yes" into custom field "has_pan"
    And I type "abcde1234f" into custom field "code"
    And I type "no" into custom field "has_pan"
    And I press Save on the investor form
    Then I should see "successfully" on the page

  # ── Imports get the same checks (ImportUtil#setup_custom_fields, ImportInvestorKyc#save_kyc) ──

  # IMP-X1 — Edge case: a Valuation import (which passes no form type) used to save new rows unchecked. Row 1 is
  # good; row 2's Notes 10000 breaks PAN; row 3's Valuation Multiple 100 breaks max 10. Only row 1 is saved
  @import
  Scenario: A Valuation import refuses rows that break the custom field rules
    Given there is a fund "name=SAAS Fund;currency=INR" for the entity
    And Given I upload the portfolio companies
    And the portfolio companies have investment instruments "name=Common Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And the entity has a persisted TextField FCF named "Notes" for "Valuation" with validation_rules "format=pan"
    And the entity has a persisted NumberField FCF named "Valuation Multiple" for "Valuation" with validation_rules "min_value=1,max_value=10,error_message=Value is out of bounds"
    When I upload "valuations_custom_field_rules.xlsx" as a "Valuation" import for the fund
    Then the import saved "1" rows and failed "2"
    And the import's errors include "Notes is not a valid pan"
    And the import's errors include "Value is out of bounds"
    And the only imported valuation has custom field "notes" "ABCDE1234F"

  # IMP-X2 — Edge case: a KYC import saves without validation (partial KYCs), which skipped the custom field rules.
  # Investor 1's PAN is good, Investor 2's is lowercase: only Investor 1's KYC is imported - partial as it is
  @import
  Scenario: A KYC import refuses a row that breaks a custom field format and still imports partial KYCs
    Given Given import file "investors.xlsx" for "Investor"
    And the entity has a persisted TextField FCF named "Investor Pan" for "IndividualKyc" with validation_rules "format=pan"
    When I upload "investor_kycs_custom_field_rules.xlsx" as a "InvestorKyc" import
    Then the import saved "1" rows and failed "1"
    And the import's errors include "Investor pan is not a valid pan"
    And only "Investor 1" has an imported KYC

  # ── Wizards with client_side_validations (wizard_controller#validateFields) ──

  # WIZ-X1 / WIZ-H1 — Edge case then happy path: on the Fund wizard, Next stops on a custom field that breaks its
  # format and says why under the field (before, only a red border and the "Please correct" popup); once corrected,
  # Next moves on and the message is gone
  @ui
  Scenario: A wizard's Next shows the custom field's message and moves on once it is right
    Given the entity has a persisted TextField FCF named "Code" for "Fund" on step "one" with validation_rules "format=pan"
    When I start a new fund named "Wizard Fund"
    And I type "abcde1234f" into the fund's custom field "code"
    And I press Next on the fund wizard
    Then the fund's custom field "code" shows "Code is not a valid pan"
    And the fund wizard is still on step 1
    When I close the wizard's error popup
    And I type "ABCDE1234F" into the fund's custom field "code"
    And I press Next on the fund wizard
    Then the fund wizard is on step 2
    And the fund's custom field "code" has no message
