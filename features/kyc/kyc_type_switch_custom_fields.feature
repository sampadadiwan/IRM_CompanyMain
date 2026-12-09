@kyc
Feature: Switching the KYC Type swaps the custom fields
  As a fund admin filling in a KYC
  When I change the KYC Type between Individual and Non Individual
  I want the form to show the custom fields of the type I picked, not the ones of the type I started with

  Background:
    Given Im logged in as a user "first_name=TypeSwitchAdmin" for an entity "name=TypeSwitchFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=TypeSwitchInvestor" with "1" users
    And the entity has an Individual KYC form type and a Non Individual KYC form type, each with its own custom field

  # Edit path: the KYC was saved with the Individual form type. The switch used to keep that form type
  # (setup_custom_fields never replaces an existing record's form type), so the Individual fields stayed.
  @kyc_type_switch
  Scenario: Switching an existing Individual KYC to Non Individual shows the Non Individual custom fields
    Given there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    Then I see the "individual" custom field and not the "non individual" one
    When I change the KYC Type to "Non Individual"
    Then I see the "non individual" custom field and not the "individual" one
    And the KYC is saved as Non Individual on the Non Individual form type

  # Edit path, back again: values typed for a type are kept in json_fields, so they reappear.
  @kyc_type_switch
  Scenario: Switching back to Individual brings back the Individual custom fields
    Given there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    And I change the KYC Type to "Non Individual"
    And I change the KYC Type to "Individual"
    Then I see the "individual" custom field and not the "non individual" one

  # New path: the New KYC link carries investor_kyc[kyc_type]=Individual and the Individual form_type_id;
  # the select's ?kyc_type= used to be ignored, so the page came back as Individual.
  @kyc_type_switch
  Scenario: Switching a new KYC opened from the Individual link to Non Individual shows the Non Individual custom fields
    When I open a new KYC for the investor from the Individual link with the Individual form type
    Then I see the "individual" custom field and not the "non individual" one
    When I change the KYC Type to "Non Individual"
    Then I see the "non individual" custom field and not the "individual" one

  # Form select: a firm with several form types for one KYC type lets staff pick the form (and so its custom
  # fields) on the KYC itself. The page reloads with ?form_type_id=; only Save stores the choice.
  @kyc_type_switch @kyc_form_select
  Scenario: Staff pick another form in the Form select, the custom fields swap and Save stores it
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    Then the Form select offers "Default, GIFT" with "Default" chosen
    When I pick the form "GIFT"
    Then I see the "GIFT" custom field and not the "individual" one
    And the KYC is still saved on the "individual" form type
    When I save the KYC form
    Then the KYC is saved on the "GIFT" form type

  # Nothing to choose: one form type for the KYC's type, so no Form select
  @kyc_type_switch @kyc_form_select
  Scenario: With one form type for the KYC type there is no Form select
    Given there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    Then I see no Form select

  # Decision 6: a KYC Type switch puts the KYC on the new type's Default form, not the last-created one
  @kyc_type_switch @kyc_form_select
  Scenario: Switching the KYC Type picks the new type's Default form when it has several
    Given the entity has another "Non Individual" KYC form type tagged "SEBI" with the custom field "sebi_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    And I change the KYC Type to "Non Individual"
    Then I see the "non individual" custom field and not the "SEBI" one
    And the Form select offers "Default, SEBI" with "Default" chosen

  # Decisions 1 + 4: an LP never sees the select, and a ?form_type_id= in the URL is ignored for them
  @kyc_type_switch @kyc_form_select
  Scenario: An LP editing their own KYC sees no Form select and cannot switch the form from the URL
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    And I log out
    And I am logged in as the investor user
    When I visit the investor kyc edit form with the "GIFT" form in the URL
    Then I see no Form select
    And I see the "individual" custom field and not the "GIFT" one
