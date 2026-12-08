@funds @security
Feature: Formula call fees are changed by CapHive support only
  A call fee with Formula on keeps Ruby in its Notes; the Ruby is evaluated for every remittance of the call.
  Only CapHive support may change that Ruby or delete the fee. Everyone who may edit the call keeps editing
  normal fees. The JSON PATCH and delete attempts are in features/api/call_fee_formula_support_only_api.feature.
  Brief: docs/security/eval_entry_points_fixes.md#ev1

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And there is a fund "name=Golden Angels Fund I" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And there is a capital call "percentage_called=10"
    And the call has a formula fee "Setup Fee" with the formula "capital_commitment.committed_amount_cents * 0.01"
    And the call has a normal fee "Admin Fee" with the notes "Quarterly admin"

  # EV1-X1 — Edge case: a fund manager cannot change the notes of a formula fee; the screen shows them read-only, and
  # saving the form leaves the formula as it was
  @security
  Scenario: EV1-X1 A fund manager sees a formula fee's notes read-only
    When I open the edit form of the call
    Then the fee "Setup Fee" shows "capital_commitment.committed_amount_cents * 0.01" read-only, marked "Formula — support only"
    And the fee "Setup Fee" has no Notes box
    When I save the call form
    Then I see "Capital call was successfully updated"
    And the fee "Setup Fee" has the notes "capital_commitment.committed_amount_cents * 0.01"

  # EV1-X3 — Edge case: a fund manager cannot delete a formula fee; its delete button is gone, a normal fee keeps one
  @security
  Scenario: EV1-X3 A fund manager cannot delete a formula fee
    When I open the edit form of the call
    Then the fee "Setup Fee" has no delete button
    And the fee "Admin Fee" has a delete button

  # EV1-H1 — Happy path: the same fund manager still edits the notes of a normal fee
  @security
  Scenario: EV1-H1 A fund manager edits a normal fee's notes
    When I open the edit form of the call
    And I change the notes of the fee "Admin Fee" to "Half-yearly admin"
    And I save the call form
    Then I see "Capital call was successfully updated"
    And the fee "Admin Fee" has the notes "Half-yearly admin"
    And the fee "Setup Fee" has the notes "capital_commitment.committed_amount_cents * 0.01"

  # EV1-H2 — Happy path: CapHive support edits a formula fee's notes
  @security
  Scenario: EV1-H2 Support edits a formula fee
    Given the user has role "support"
    When I open the edit form of the call
    And I change the notes of the fee "Setup Fee" to "capital_commitment.committed_amount_cents * 0.02"
    And I save the call form
    Then I see "Capital call was successfully updated"
    And the fee "Setup Fee" has the notes "capital_commitment.committed_amount_cents * 0.02"
