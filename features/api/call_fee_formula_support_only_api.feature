@funds @api
Feature: Formula call fees cannot be changed over the JSON API except by CapHive support
  The capital call's JSON PATCH takes the same call_fees_attributes as the edit form. Naming a formula fee by its id
  does not let a fund manager rewrite its Ruby or delete it; the request fails with the reason and nothing changes.
  The screen side is features/security/call_fee_formula_support_only.feature.
  Brief: docs/security/eval_entry_points_fixes.md#ev1

  Background:
    Given there is a user "first_name=Meera" for an entity "name=Golden Angels;entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And there is a fund "name=Golden Angels Fund I;currency=INR" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And there is a capital call "percentage_called=10"
    And I have an API token
    And the call has a formula fee "Setup Fee" with the formula "capital_commitment.committed_amount_cents * 0.01"
    And the call has a normal fee "Admin Fee" with the notes "Quarterly admin"

  # EV1-X2 — Edge case: a direct PATCH naming the formula fee's id is refused and nothing changes
  @security
  Scenario: EV1-X2 A PATCH that rewrites a formula fee's Ruby is refused
    When "me" sends PATCH "/capital_calls/{call}.json" with:
      """
      {"capital_call": {"call_fees_attributes": [{"id": {formula_fee}, "notes": "User.find_by(email: \"meera@golden.example\").add_role(:super); 0"}]}}
      """
    Then the API status is 422
    And the API answer at "base.0" is "Formula fees can only be changed by CapHive support"
    And the fee "Setup Fee" has the notes "capital_commitment.committed_amount_cents * 0.01"

  # EV1-X3 — Edge case: a direct request deleting the formula fee is refused and the fee stays
  @security
  Scenario: EV1-X3 A PATCH that deletes a formula fee is refused
    When "me" sends PATCH "/capital_calls/{call}.json" with:
      """
      {"capital_call": {"call_fees_attributes": [{"id": {formula_fee}, "_destroy": "1"}]}}
      """
    Then the API status is 422
    And the API answer at "base.0" is "Formula fees can only be changed by CapHive support"
    And the fee "Setup Fee" still exists

  # EV1-H1 — Happy path: the same PATCH on a normal fee, and a formula fee's notes sent back unchanged, both save
  @security
  Scenario: EV1-H1 A PATCH on a normal fee still saves
    When "me" sends PATCH "/capital_calls/{call}.json" with:
      """
      {"capital_call": {"call_fees_attributes": [{"id": {normal_fee}, "notes": "Half-yearly admin"},
        {"id": {formula_fee}, "notes": "capital_commitment.committed_amount_cents * 0.01"}]}}
      """
    Then the API status is 200
    And the fee "Admin Fee" has the notes "Half-yearly admin"

  # EV1-H2 — Happy path: CapHive support may rewrite and delete a formula fee over the API
  @security
  Scenario: EV1-H2 Support changes and deletes a formula fee
    Given "Sam" is a CapHive support user who administers my firm
    When "Sam" sends PATCH "/capital_calls/{call}.json" with:
      """
      {"capital_call": {"call_fees_attributes": [{"id": {formula_fee}, "notes": "capital_commitment.committed_amount_cents * 0.02"}]}}
      """
    Then the API status is 200
    And the fee "Setup Fee" has the notes "capital_commitment.committed_amount_cents * 0.02"
    When "Sam" sends PATCH "/capital_calls/{call}.json" with:
      """
      {"capital_call": {"call_fees_attributes": [{"id": {formula_fee}, "_destroy": "1"}]}}
      """
    Then the API status is 200
    And the fee "Setup Fee" is gone
