@funds
Feature: Capital call — entity touches when remittances are generated
  Each remittance used to touch the fund manager's entity (to bust dashboard caches): the same row
  updated once per remittance. CapitalCallJob now touches it once after its loop (option B,
  2026-12-01); every LP's own entity is still touched as its remittance is created.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Alpha Fund I" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And the fund has capital call template

  # ET1 — Happy path: 4 remittances, the fund manager's entity touched 3 times whatever the number of
  # remittances - the job's one deferred touch, the fund's one touch after the loops (Fund belongs_to
  # :entity, touch: true) and the call's own save - instead of 11 (+2 per remittance: the create loop and
  # the re-save loop each touched it per row). Each LP entity is still touched; dashboards see a fresh timestamp
  Scenario: Generating remittances touches the fund manager's entity once and every LP's entity
    Given the fund manager and investor entities were last updated a day ago
    When a capital call "percentage_called=10" is created while counting touches of the fund manager entity
    Then the fund manager entity should have been touched at most 3 times for 4 remittances
    And every investor entity of the call should have been touched
