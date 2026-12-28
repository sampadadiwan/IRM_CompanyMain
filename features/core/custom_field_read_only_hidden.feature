@form_custom_fields @core
Feature: Read only and Hidden custom fields on a record's form
  Read only: the field is shown to everyone, but its input can't be changed, and saving the form keeps its value.
  Choice inputs (select, check box) can't be made readonly in HTML, so they are disabled and the stored value is
  posted from a hidden input instead (form_custom_fields/_locked_value).
  Hidden: the field is not shown on the form, but its input is still there, so its value is posted and kept.
  Internal: the same, but only when the person filling the form is an investor.

  Background:
    Given Im logged in as a user "" for an entity "name=Fund1;entity_type=Investment Fund"
    Given the user has role "company_admin"

  Scenario: A read only text field is shown, locked, and keeps its value on save
    Given the entity has a persisted TextField FCF named "Ref Code" for "Investor"
    And the "Ref Code" FCF is read only
    And there is a test investor
    And the test investor has custom field "ref_code" set to "ABC-1"
    When I visit the investor edit page
    Then custom field "ref_code" is shown but cannot be changed
    When I submit the investor form
    Then the investor's custom field "ref_code" is "ABC-1"

  Scenario: A read only select is shown, disabled, and keeps its value on save
    Given the entity has a persisted Select FCF named "Tier" for "Investor" with the choices "Gold,Silver"
    And the "Tier" FCF is read only
    And there is a test investor
    And the test investor has custom field "tier" set to "Silver"
    When I visit the investor edit page
    Then custom field "tier" is shown but cannot be changed
    When I submit the investor form
    Then the investor's custom field "tier" is "Silver"

  Scenario: A field that is not read only can still be changed
    Given the entity has a persisted TextField FCF named "Ref Code" for "Investor"
    And there is a test investor
    When I visit the investor edit page
    Then custom field "ref_code" can be changed

  Scenario: A hidden field is not shown, but its value is still posted and kept
    Given the entity has a persisted TextField FCF named "Source" for "Investor"
    And the "Source" FCF is hidden
    And there is a test investor
    And the test investor has custom field "source" set to "Referral"
    When I visit the investor edit page
    Then custom field "source" is not shown
    When I submit the investor form
    Then the investor's custom field "source" is "Referral"

  # Edge case: FormCustomField#hidden_and_required — nobody could fill it, so the browser would block every save
  Scenario: A hidden field cannot be required
    Given the entity has a persisted TextField FCF named "Source" for "Investor"
    Then the "Source" FCF cannot be both hidden and required

  Scenario: An internal field is shown to the fund team and not to the investor
    Given there is an existing investor "name=Investor 1" with "1" users
    And the entity has a persisted TextField FCF named "Screening" for "IndividualKyc"
    And the "Screening" FCF is internal and required
    And there is an individual KYC with custom field "screening" set to "Clear"
    When I visit that KYC's edit page
    Then KYC custom field "screening" is on the form
    Given I log out
    When I log in as the investor user
    And I visit that KYC's edit page
    Then KYC custom field "screening" is hidden from me

  Scenario: Required on an internal field is asked of the fund team, not of an investor
    Given the entity has a persisted TextField FCF named "Source" for "Investor"
    And the "Source" FCF is internal and required
    Then a blank "source" is refused from the fund team but not from an investor
