Feature: Switching a KYC's type switches its form type
  Changing KYC Type (Individual <-> Non Individual) reloads the KYC form with ?kyc_type=. The KYC
  must then be on its firm's form type for the new type, so the form shows that type's custom
  fields. A legacy "InvestorKyc" form type fits both types and is kept.
  Worked examples H1, H2, E1-E3, X1, X2 in
  openspec/changes/fix-kyc-type-switch-form-type/report.md#verification

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_kycs=true"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And my firm has a "IndividualKyc" KYC form type tagged "Default" with the field "Passport Number"

  # H1 — Edit: the switch re-picks the form type of the new type
  @rack_test
  Scenario: Edit switches to the Non Individual form type
    Given my firm has a "NonIndividualKyc" KYC form type tagged "Default" with the field "GST Number"
    And the investor has an individual KYC on the "IndividualKyc" form type tagged "Default"
    When I open the KYC's edit page with kyc type "non_individual"
    Then the KYC should be a "NonIndividualKyc" on the "NonIndividualKyc" form type tagged "Default"
    And the KYC form should show the field "GST Number"
    And the KYC form should not show the field "Passport Number"

  # H2 — New: the dropdown's top-level kyc_type wins over the menu link's investor_kyc[kyc_type]
  @rack_test
  Scenario: New switches to the Non Individual form type
    Given my firm has a "NonIndividualKyc" KYC form type tagged "Default" with the field "GST Number"
    When I open the new KYC page from the "IndividualKyc" form type tagged "Default" with kyc type "non_individual"
    Then the KYC type select should show "Non Individual"
    And the new KYC form should be on the "NonIndividualKyc" form type tagged "Default"
    And the KYC form should show the field "GST Number"
    And the KYC form should not show the field "Passport Number"

  # E1 — a legacy generic form type fits both types and stays
  @rack_test
  Scenario: A legacy InvestorKyc form type is kept
    Given my firm has a "NonIndividualKyc" KYC form type tagged "Default" with the field "GST Number"
    And my firm has a "InvestorKyc" KYC form type tagged "Legacy" with the field "Common Ref"
    And the investor has an individual KYC on the "InvestorKyc" form type tagged "Legacy"
    When I open the KYC's edit page with kyc type "non_individual"
    Then the KYC should be a "NonIndividualKyc" on the "InvestorKyc" form type tagged "Legacy"
    And the KYC form should show the field "Common Ref"

  # E2 — New: the menu link's form type is used when it is of the new type
  @rack_test
  Scenario: New keeps the requested form type of the new type
    Given my firm has a "NonIndividualKyc" KYC form type tagged "Default" with the field "GST Number"
    And my firm has a "NonIndividualKyc" KYC form type tagged "Feeder" with the field "Feeder Ref"
    When I open the new KYC page from the "NonIndividualKyc" form type tagged "Feeder" with kyc type "non_individual"
    Then the KYC type select should show "Non Individual"
    And the new KYC form should be on the "NonIndividualKyc" form type tagged "Feeder"
    And the KYC form should show the field "Feeder Ref"

  # E3 — no form type for the new type: none, rather than the old type's fields
  @rack_test
  Scenario: Edit to a type with no form type
    Given my firm has no "NonIndividualKyc" KYC form types
    And the investor has an individual KYC on the "IndividualKyc" form type tagged "Default"
    When I open the KYC's edit page with kyc type "non_individual"
    Then the KYC should be a "NonIndividualKyc" with no form type
    And the KYC form should not show the field "Passport Number"

  # X1 — an unknown type is ignored, not a 500
  @rack_test
  Scenario: Edit with an unknown kyc type
    Given the investor has an individual KYC on the "IndividualKyc" form type tagged "Default"
    When I open the KYC's edit page with kyc type "Foo"
    Then the KYC should be a "IndividualKyc" on the "IndividualKyc" form type tagged "Default"
    And the KYC form should show the field "Passport Number"

  # X2 — another firm's form type id is never used
  @rack_test
  Scenario: New with another firm's form type id
    Given my firm has a "NonIndividualKyc" KYC form type tagged "Default" with the field "GST Number"
    And another firm has a "NonIndividualKyc" KYC form type tagged "Default" with the field "Other Firm Secret"
    When I open the new KYC page from the other firm's form type with kyc type "non_individual"
    Then the new KYC form should be on the "NonIndividualKyc" form type tagged "Default"
    And the KYC form should not show the field "Other Firm Secret"
