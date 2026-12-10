@kyc @kyc_card_view
Feature: A stakeholder's KYC tab shows KYCs as cards or as the grid
  As a fund admin on a stakeholder's page
  I want the KYC tab to show each KYC as a card, with a switch back to the grid
  So that I can read a stakeholder's KYCs at a glance, like the Users tab.

  Only the stakeholder page asks for the switch (kyc_cards=true on the tab's URL, InvestorKycsHelper); the
  firm-wide KYC list and the commitment page's KYC tab load the same list without it and stay a grid.

  Background:
    Given an entity with a fund and an investor exists
    And the investor has a "verified" KYC for "Asha Verified"
    And the investor has a "completed" KYC for "Bina Completed"
    And the investor has a "pending" KYC for "Chetan Pending"

  # KC-H1 — Happy path: the tab opens on Cards; each card's badge reads its status from completed + verified,
  # the grid's other columns are lines on the card, and the grid row's buttons are in its footer.
  # KC-H2 — Happy path: switching to Grid shows today's table, and the choice is remembered on the next visit.
  # KC-E1 — Edge case: a KYC that is both completed and verified shows Verified (verified wins), not Completed.
  # KC-E2 — Edge case: a verified KYC offers no Update KYC (InvestorKycPolicy#update? refuses verified KYCs),
  # on the card exactly as on the grid row - both render investor_kycs/_actions.
  Scenario: The KYC tab opens on Cards, switches to Grid and remembers the choice
    When I open the stakeholder's KYC tab
    Then the KYC tab shows the "cards" view
    And the KYC card for "Asha Verified" shows the status "Verified"
    And the KYC card for "Bina Completed" shows the status "Completed"
    And the KYC card for "Chetan Pending" shows the status "Pending"
    And the KYC card for "Asha Verified" lists the grid column "Expired" as "Valid"
    And the KYC card for "Bina Completed" offers "Update KYC"
    And the KYC card for "Asha Verified" does not offer "Update KYC"
    When I switch the KYC tab to the "grid" view
    Then the KYC tab shows the "grid" view
    And the KYC grid lists "Bina Completed"
    When I open the stakeholder's KYC tab
    Then the KYC tab shows the "grid" view
    When I switch the KYC tab to the "cards" view
    Then the KYC tab shows the "cards" view

  # KC-H3 — Happy path: a card's Show button opens that KYC, like the grid row's.
  Scenario: Show on a KYC card opens that KYC
    When I open the stakeholder's KYC tab
    And I click "Show" on the KYC card for "Bina Completed"
    Then I am on the KYC page for "Bina Completed"

  # KC-X1 — Excluded: the firm-wide KYC list never offers cards (no kyc_cards flag), it stays the grid.
  Scenario: The firm-wide KYC list stays a grid
    When I open the firm-wide KYC list
    Then the KYC list offers no card view
    And the KYC grid lists "Asha Verified"
