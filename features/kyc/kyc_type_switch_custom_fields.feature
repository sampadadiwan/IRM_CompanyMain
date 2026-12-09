@kyc
Feature: The KYC form shows the custom fields of the KYC's own type and form
  As a fund admin filling in a KYC
  When I change the KYC Type between Individual and Non Individual, or pick another of the firm's forms in the Form select
  I want the form to show that type's and form's custom fields, never the ones of the type or form I started with.
  An older generic form (one form type for every KYC, from before the Individual / Non Individual split) is left
  behind on a KYC Type switch and never offered in the Form select.

  Background:
    Given Im logged in as a user "first_name=TypeSwitchAdmin" for an entity "name=TypeSwitchFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=TypeSwitchInvestor" with "1" users
    And the entity has an Individual KYC form type and a Non Individual KYC form type, each with its own custom field

  # Edit path: the KYC was saved with the Individual form type. The switch used to keep that form type
  # (setup_custom_fields never replaces an existing record's form type), so the Individual fields stayed.
  # One form type per KYC type here, so there is nothing to choose and no Form select.
  @kyc_type_switch
  Scenario: Switching an existing Individual KYC to Non Individual shows the Non Individual custom fields
    Given there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    Then I see the "individual" custom field and not the "non individual" one
    And I see no Form select
    When I change the KYC Type to "Non Individual"
    Then I see the "non individual" custom field and not the "individual" one
    And the KYC is saved as Non Individual on the Non Individual form type

  # Edit path, back again: the switch back puts the KYC on the Individual form again, and a value saved in an
  # Individual custom field is still in json_fields, so it shows again.
  @kyc_type_switch
  Scenario: Switching back to Individual brings back the Individual custom fields and their saved values
    Given there is an Individual KYC for the investor on the Individual form type with "Saved before the switch" in its custom field
    When I visit the investor kyc edit form
    And I change the KYC Type to "Non Individual"
    And I change the KYC Type to "Individual"
    Then I see the "individual" custom field and not the "non individual" one
    And the "individual" custom field shows "Saved before the switch"
    And the KYC is back on the "individual" form type

  # New path: the New KYC link carries investor_kyc[kyc_type]=Individual and the Individual form_type_id.
  # The Form select works on a new KYC too, and a KYC Type switch drops the form picked for the old type: the
  # select's ?kyc_type= used to be ignored, so the page came back as Individual.
  @kyc_type_switch @kyc_form_select
  Scenario: On a new KYC, picking a form swaps its fields and switching to Non Individual shows the Non Individual fields
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    When I open a new KYC for the investor from the Individual link with the Individual form type
    Then I see the "individual" custom field and not the "non individual" one
    And the Form select offers "Default, GIFT" with "Default" chosen
    When I pick the form "GIFT"
    Then I see the "GIFT" custom field and not the "individual" one
    When I change the KYC Type to "Non Individual"
    Then I see the "non individual" custom field and not the "GIFT" one

  # Form select: a firm with several form types for one KYC type lets staff pick the form (and so its custom
  # fields) on the KYC itself. The page reloads with ?form_type_id=; only Save stores the choice. A form type of
  # the other KYC type in the URL is not one of the choices, so it is ignored.
  @kyc_type_switch @kyc_form_select
  Scenario: Staff pick another form in the Form select, the custom fields swap and Save stores it
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form with the "non individual" form in the URL
    Then the Form select offers "Default, GIFT" with "Default" chosen
    And I see the "individual" custom field and not the "non individual" one
    When I pick the form "GIFT"
    Then I see the "GIFT" custom field and not the "individual" one
    And the KYC is still saved on the "individual" form type
    When I save the KYC form
    Then the KYC is saved on the "GIFT" form type

  # A KYC Type switch puts the KYC on the new type's form tagged Default (FormType.for_blank_tag, as imports
  # and Onboard Stakeholder do), not on the last-created one - here SEBI, created after Default
  @kyc_type_switch @kyc_form_select
  Scenario: Switching the KYC Type picks the new type's Default form when it has several
    Given the entity has another "Non Individual" KYC form type tagged "SEBI" with the custom field "sebi_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    And I change the KYC Type to "Non Individual"
    Then I see the "non individual" custom field and not the "SEBI" one
    And the Form select offers "Default, SEBI" with "Default" chosen

  # Which form a KYC uses is the GP's call (InvestorKycPolicy#change_form_type?): an LP never sees the select,
  # and a ?form_type_id= they put in the URL is ignored, so they cannot move to a shorter form
  @kyc_type_switch @kyc_form_select
  Scenario: An LP editing their own KYC sees no Form select and cannot switch the form from the URL
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    And I log out
    And I am logged in as the investor user
    When I visit the investor kyc edit form with the "GIFT" form in the URL
    Then I see no Form select
    And I see the "individual" custom field and not the "GIFT" one

  # An older KYC on the generic form with one form for its type: the Form select shows even with one form to
  # pick (that is how the KYC moves off the generic form), with the generic one greyed out. A KYC Type switch moves
  # the KYC to the new type's Default form; that type has one form and the KYC is on it, so no select.
  @kyc_type_switch @kyc_form_select
  Scenario: A KYC on the older shared form moves to the new type's Default form on a KYC Type switch
    Given the entity has an older shared KYC form type with the custom field "shared_only_field"
    And there is an Individual KYC for the investor on the older shared form type
    When I visit the investor kyc edit form
    Then the Form select offers "Older shared form (current), Default" with "Older shared form (current)" chosen
    And I see the "shared" custom field and not the "individual" one
    When I change the KYC Type to "Non Individual"
    Then I see the "non individual" custom field and not the "shared" one
    And I see no Form select
    And the KYC is saved as Non Individual on the Non Individual form type

  # The edit page saves on a ?kyc_type= GET, so an older KYC must only leave the generic form on a real switch:
  # a link that repeats its own type leaves it where it is. And a firm with no form for the new type keeps the
  # KYC on the generic form, rather than leave it with no custom fields at all.
  @kyc_type_switch @kyc_form_select
  Scenario: A KYC on the older shared form keeps it on a same-type reload, and on a switch to a type with no form
    Given the entity has an older shared KYC form type with the custom field "shared_only_field"
    And the entity has no Non Individual KYC form type
    And there is an Individual KYC for the investor on the older shared form type
    When I visit the investor kyc edit form with KYC Type "Individual" in the URL
    Then I see the "shared" custom field and not the "individual" one
    And the KYC is still saved on the "shared" form type
    When I change the KYC Type to "Non Individual"
    Then I see the "shared" custom field and not the "non individual" one
    And the KYC is still saved on the "shared" form type

  # Untouched older KYCs: the select shows a greyed-out "Older shared form (current)" first, so Save does not quietly
  # move the KYC to the first listed form; it stays on its generic form until a real one is picked
  @kyc_type_switch @kyc_form_select
  Scenario: A KYC still on the older shared form keeps it on Save until a form is picked
    Given the entity has an older shared KYC form type with the custom field "shared_only_field"
    And the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the older shared form type
    When I visit the investor kyc edit form
    Then the Form select offers "Older shared form (current), Default, GIFT" with "Older shared form (current)" chosen
    And I see the "shared" custom field and not the "individual" one
    When I save the KYC form
    Then the KYC is saved on the "shared" form type
    When I visit the investor kyc edit form
    And I pick the form "GIFT"
    And I save the KYC form
    Then the KYC is saved on the "GIFT" form type
