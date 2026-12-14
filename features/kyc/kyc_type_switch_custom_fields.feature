@kyc
Feature: A KYC's type and form are picked once, on the new KYC screen, then frozen
  As a fund admin creating a KYC
  When I change the KYC Type between Individual and Non Individual, or pick another of the firm's forms in the Form select
  I want the form to show that type's and form's custom fields, never the ones of the type or form I started with.
  Once the KYC is saved its KYC Type and Form are frozen: the edit screen shows them greyed out, and nothing - a
  URL, a tampered form, an import row - can change them. An older generic form (one form type for every KYC, from
  before the Individual / Non Individual split) is never offered, and a KYC still on one stays on it.

  Background:
    Given Im logged in as a user "first_name=TypeSwitchAdmin" for an entity "name=TypeSwitchFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=TypeSwitchInvestor" with "1" users
    And the entity has an Individual KYC form type and a Non Individual KYC form type, each with its own custom field

  # ── New KYC: picked in the New KYC menu ──────────────────────────────────────────────────────────────────────

  # TS-H1 — Happy path: the KYC list's New KYC menu item ("Individual (GIFT)") picks the KYC type and the form, so
  # the new KYC screen shows both greyed out with that form's custom fields, and Save keeps them
  @kyc_type_switch @kyc_frozen
  Scenario: A New KYC menu item's type and form are greyed out on the new KYC screen
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    When I start a new KYC from the "Individual (GIFT)" New KYC link
    Then the KYC Type is greyed out showing "Individual"
    And the Form is greyed out showing "GIFT"
    And I see the "GIFT" custom field and not the "individual" one
    When I finish the new KYC through "the full form"
    Then the new KYC is saved as "Individual" on the "GIFT" form type

  # TS-E1 — Edge case: the reloads the old selects made (?kyc_type=, ?form_type_id=) cannot change what the menu
  # picked on the new KYC screen either
  @kyc_type_switch @kyc_frozen
  Scenario: A KYC Type or form in the new KYC URL does not change the New KYC menu's choice
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    When I start a new KYC from the "Individual (Default)" New KYC link
    And I reload the new KYC with KYC Type "Non Individual" and the "GIFT" form in the URL
    Then the KYC Type is greyed out showing "Individual"
    And the Form is greyed out showing "Default"
    And I see the "individual" custom field and not the "GIFT" one

  # TS-E2 — Edge case: a link that names no KYC type (the KYC-required emails' Login to Access, an EOI's New KYC)
  # leaves the KYC Type - and, with several forms, the Form - to pick on the new KYC screen, until the first Save.
  # A KYC Type switch puts it on the new type's Default form (FormType.for_blank_tag), not the last-created SEBI
  @kyc_type_switch @kyc_form_select
  Scenario: A new KYC from a link without a KYC type lets staff pick the type and form before the first Save
    Given the entity has another "Non Individual" KYC form type tagged "SEBI" with the custom field "sebi_only_field"
    When I open a new KYC for the investor from a link that names no KYC type
    Then I see the "individual" custom field and not the "non individual" one
    When I change the KYC Type to "Non Individual"
    Then I see the "non individual" custom field and not the "SEBI" one
    And the Form select offers "Default, SEBI" with "Default" chosen
    When I pick the form "SEBI"
    Then I see the "SEBI" custom field and not the "non individual" one
    When I finish the new KYC through "the full form"
    Then the new KYC is saved as "Non Individual" on the "SEBI" form type

  # ── Existing KYC: the type and form are frozen ────────────────────────────────────────────────────────────────

  # TS-H2 — Happy path: one form per KYC type - the KYC Type shows greyed out, there is no Form to show, and a save
  # keeps both
  @kyc_type_switch @kyc_frozen
  Scenario: An existing KYC shows its KYC Type greyed out, and Save keeps its type and form
    Given there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    Then the KYC Type is greyed out showing "Individual"
    And I see no Form select
    And I see the "individual" custom field and not the "non individual" one
    When I save the KYC form
    Then the KYC is saved on the "individual" form type
    And the KYC is still Individual

  # TS-H3 — Happy path: several forms for the KYC type - the Form shows greyed out with the KYC's own form
  @kyc_type_switch @kyc_frozen
  Scenario: An existing KYC on one of several forms shows that form greyed out
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    Then the KYC Type is greyed out showing "Individual"
    And the Form is greyed out showing "Default"
    And I see the "individual" custom field and not the "GIFT" one

  # TS-E2 — Edge case: the URLs the old switches used (?kyc_type=, ?form_type_id=) used to change the KYC - the
  # ?kyc_type= one even saved it on the page load. Now they change nothing
  @kyc_type_switch @kyc_frozen
  Scenario: A KYC Type or form in the edit URL changes nothing
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form with KYC Type "Non Individual" in the URL
    Then the KYC Type is greyed out showing "Individual"
    And I see the "individual" custom field and not the "non individual" one
    And the KYC is still saved on the "individual" form type
    And the KYC is still Individual
    When I visit the investor kyc edit form with the "GIFT" form in the URL
    Then the Form is greyed out showing "Default"
    And I see the "individual" custom field and not the "GIFT" one
    And the KYC is still saved on the "individual" form type

  # TS-X1 — Error: a tampered page (the greyed-out selects re-enabled in the browser and set to another type and
  # form) is saved without them - the policy drops both from an existing KYC's update
  @kyc_type_switch @kyc_frozen
  Scenario: Re-enabling the greyed-out KYC Type and Form in the browser does not change them
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    When I visit the investor kyc edit form
    And in the browser I re-enable the KYC Type and Form and set them to "Non Individual" and the "GIFT" form
    And I save the KYC form
    Then the KYC is saved on the "individual" form type
    And the KYC is still Individual

  # TS-E3 — Edge case: a KYC still on the older shared form (from before the Individual / Non Individual split)
  # stays on it - shown greyed out as "Older shared form", with its own custom fields
  @kyc_type_switch @kyc_frozen
  Scenario: A KYC on the older shared form stays on it
    Given the entity has an older shared KYC form type with the custom field "shared_only_field"
    And the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the older shared form type
    When I visit the investor kyc edit form
    Then the Form is greyed out showing "Older shared form"
    And I see the "shared" custom field and not the "individual" one
    When I save the KYC form
    Then the KYC is saved on the "shared" form type

  # TS-X2 — Error: an Update Only import row asking for another KYC type, or another form, fails with a row error
  # naming it, and the KYC is left as it was
  @kyc_type_switch @kyc_frozen
  Scenario Outline: An Update Only import row cannot change the KYC type or form - <change>
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    When I upload an Update Only KYC row for the KYC with Kyc Type "<kyc type>" and Form Tag "<form tag>"
    Then the KYC import row fails with "<error>"
    And the KYC is still saved on the "individual" form type
    And the KYC is still Individual

    Examples:
      | change       | kyc type       | form tag | error                                            |
      | the KYC type | Non Individual |          | Kyc Type cannot be changed once the KYC is saved |
      | the form     | Individual     | GIFT     | Form Tag cannot be changed once the KYC is saved |

  # TS-H4 — Happy path: an Update Only row with blank Kyc Type and Form Tag keeps both - also on a Non Individual
  # KYC (a blank Kyc Type used to default to Individual) and on one still on the older shared form
  @kyc_type_switch @kyc_frozen
  Scenario: An Update Only import row with a blank Kyc Type and Form Tag keeps the KYC's type and form
    Given the entity has an older shared KYC form type with the custom field "shared_only_field"
    And there is a Non Individual KYC for the investor on the older shared form type
    When I upload an Update Only KYC row for the KYC with Kyc Type "" and Form Tag ""
    Then the KYC import row succeeds
    And the KYC is still saved on the "shared" form type
    And the KYC is still Non Individual

  # TS-E4 — Edge case: which form a KYC uses is the GP's call - an LP never sees the Form, and a ?form_type_id= they
  # put in the URL is ignored
  @kyc_type_switch @kyc_form_select
  Scenario: An LP editing their own KYC sees no Form select and cannot switch the form from the URL
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And there is an Individual KYC for the investor on the Individual form type
    And I log out
    And I am logged in as the investor user
    When I visit the investor kyc edit form with the "GIFT" form in the URL
    Then I see no Form select
    And I see the "individual" custom field and not the "GIFT" one
