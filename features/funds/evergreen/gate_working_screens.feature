@funds
Feature: Evergreen screens built from stored working — gate tooltip and KYC hold
  EV-G1 (mock ⑥) and EV-K1 (mock ⑦) — docs/modules/ai/support_assistant_engine_fixes.md#6-evergreen
  Browser scenarios: each ends by saving the page to tmp/screens/<name>.png to compare with the approved mock.

  Background:
    Given Im logged in as a user "first_name=Asha" for an entity "name=Caphive Demo;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has evergreen funds switched on
    And today is "2026-09-01"

  # EV-G1 — the order page's fills table has an "At the gate" badge whose tooltip is the working stored at Confirm
  Scenario: The fills table shows the gate working stored at confirm
    Given the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly;gate_pct=5;gate_method=pro_rata"
    And "A Ltd" holds "12000" units of class "A" in folio "F-012" issued "2025-09-01"
    And "B LLP" holds "7000" units of class "A" in folio "F-031" issued "2025-09-01"
    And "Others" holds "81000" units of class "A" in folio "F-099" issued "2025-09-01"
    And an approved NAV for class "A" on "2026-08-31" with NAV per unit "10,000" and units "100000"
    And today is "2026-09-10"
    And "A Ltd" has placed a "redemption" order "folio=F-012;amount=30000000" received "2026-09-10 09:00"
    And "B LLP" has placed a "redemption" order "folio=F-031;amount=25000000" received "2026-09-18 09:15"
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "10,220" and units "100000"
    And today is "2026-11-02"
    When the fund admin confirms dealing date "2026-11-02"
    And I open the order of "B LLP"
    Then I should see "At the gate"
    And I should see "Part-filled"
    # B3 review 9: the stored working itself, not just the badge (class-less fund, per-date pro-rata gate, no cap)
    And the gate working of the latest fill of "B LLP" should say "No investor cap applied."
    And the gate working of the latest fill of "B LLP" should say "Pro rata: the fund's per-date gate (5 % of NAV) let out"
    And the gate working of the latest fill of "B LLP" should say "Limited by: the fund's gate."
    And the gate working of the latest fill of "B LLP" should say "carried to "
    And I save a screenshot of "#fill_gate_%d" for the order of "B LLP" as "evergreen_gate_working_order"

  # EV-K1 — the dealing-day page lists the held order with the KYC named; the order book shows the "KYC not verified" status
  Scenario: The dealing day and order book show the KYC hold
    Given the evergreen fund "Alpha Evergreen Fund" with classes "A" and settings "payment_timing=after"
    And "P Family Trust" is an investor of the fund with a portal user
    And today is "2026-10-20"
    And "P Family Trust" has placed a "subscription" order "amount=50000000" received "2026-10-20 09:00"
    And "P Family Trust" has no approved KYC
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "10,220" and units "100000"
    And today is "2026-11-02"
    When I open the dealing date "2026-11-02"
    Then I should see "KYC of P Family Trust is not verified"
    And I save a screenshot of "#unready_order_%d" for the order of "P Family Trust" as "evergreen_kyc_hold_dealing_day"
    When I open the order book
    Then I should see "KYC not verified"
    And I save a screenshot of "#order_%d" for the order of "P Family Trust" as "evergreen_kyc_hold_order_book"

  # EV-G1 (B3 review, HIGH) — Edge case: a 25 % investor gate (1,000 of 4,000 units) with two 600-unit orders from the
  # same investor (on two of its folios — Confirm settles one payment per folio, so one folio cannot carry two redemptions on a date, a pre-existing rule of DealingSettlement / CapitalDistributionPayment#folio_id uniqueness): the first is filled in full, the second only the 400 units the cap has left, and nothing raises.
  @rack_test
  Scenario: An investor gate shared by two orders of one investor
    Given the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly;investor_gate_pct=25;gate_period=quarter"
    And "A Ltd" holds "2000" units of class "A" in folio "F-012" issued "2025-09-01"
    And "A Ltd" holds "2000" units of class "A" in folio "F-013" issued "2025-09-01"
    And "A Ltd" has placed a "redemption" order "folio=F-012;units=600" received "2026-09-10 09:00"
    And "A Ltd" has placed a "redemption" order "folio=F-013;units=600" received "2026-09-10 09:30"
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "10,000" and units "4000"
    And today is "2026-11-02"
    Then the pricing of "2026-11-02" should fill the orders of "A Ltd" in queue order:
      | filled    | carried   |
      | 60,00,000 | 0         |
      | 40,00,000 | 20,00,000 |
    When the fund admin confirms dealing date "2026-11-02"
    Then the dealing date "2026-11-02" should have "2" fills

  # EV-G1 (B3 review, HIGH) — Edge case: 1 Oct used the whole ₹5 Cr quarterly FIFO gate, then the NAV falls so the quarter's gate
  # is worth only ₹4 Cr: the pool for 2 Nov is below zero. It is read as nothing left (never a crash on the dealing-day page
  # or at Confirm): A's ₹1 Cr fills nothing and rolls to 1 Dec.
  @rack_test
  Scenario: A quarterly FIFO gate more than used up reads as nothing left
    Given the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly;gate_pct=5;gate_method=fifo;gate_period=quarter"
    And "A Ltd" holds "50000" units of class "A" in folio "F-012" issued "2025-09-01"
    And "Others" holds "50000" units of class "A" in folio "F-099" issued "2025-09-01"
    And an approved NAV for class "A" on "2026-08-31" with NAV per unit "10,000" and units "100000"
    And "Others" has placed a "redemption" order "folio=F-099;amount=50000000" received "2026-08-25 09:00"
    And an approved NAV for class "A" on "2026-09-30" with NAV per unit "10,000" and units "100000"
    And today is "2026-10-01"
    And the fund admin confirms dealing date "2026-10-01"
    And "A Ltd" has placed a "redemption" order "folio=F-012;amount=10000000" received "2026-10-01 11:00"
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "8,000" and units "100000"
    And today is "2026-11-02"
    Then the pricing of "2026-11-02" should be produced without error
    And the pricing of "2026-11-02" should fill:
      | investor | filled | carried     |
      | A Ltd    | 0      | 1,00,00,000 |
    When the fund admin confirms dealing date "2026-11-02"
    Then the order of "A Ltd" should be "pending" on dealing date "2026-12-01"

  # EV-K1 / D-EV1 (B3 review 3) — Edge case: a pre-funded subscription that is unpaid AND whose KYC is unverified is not "held for
  # KYC" (it would not have dealt anyway): the fund's non-payment rule applies, so a fund that cancels unready orders cancels it.
  @rack_test
  Scenario: An unpaid order with an unverified KYC follows the non-payment rule
    Given the evergreen fund "Alpha Evergreen Fund" with classes "A" and settings "payment_timing=before;unready_handling=cancel"
    And "P Family Trust" is an investor of the fund with a portal user
    And today is "2026-10-20"
    And "P Family Trust" has placed a "subscription" order "amount=50000000" received "2026-10-20 09:00"
    And "P Family Trust" has no approved KYC
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "10,220" and units "100000"
    And today is "2026-11-02"
    Then the pricing of "2026-11-02" should list "P Family Trust" as "Not paid by cut-off — will be cancelled"
    When the fund admin confirms dealing date "2026-11-02"
    Then the order of "P Family Trust" should be "cancelled" on dealing date "2026-11-02"
