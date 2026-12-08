@funds
Feature: Evergreen dealing — carried remainders, fee undo, combined gates and refused requests
  Gaps from the 2026-12-08 coverage review (evergreen dealing, rows 20, 21, 32, 38, 39, 41, 42).
  Every action is driven through the screens in a browser; refused requests are sent from the browser
  the way a tampered page would, because the screens never offer them.

  Background:
    Given Im logged in as a user "first_name=Asha" for an entity "name=Caphive Demo;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has evergreen funds switched on
    And today is "2026-09-01"

  # EVG-COV-1 — a gated amount-form redemption's carried remainder (₹2.5 Cr − ₹2.11 Cr = ₹39,00,000) is priced
  # at the NEXT dealing date's NAV (₹10,500 → 371.42857143 units), the order closes as dealt, and after both
  # payments the folio holds 7,000 − 2,064.57925636 − 371.42857143 = 4,563.9922 units.
  Scenario: A carried amount remainder is priced at the next date's NAV and closes the order
    Given the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly;gate_pct=5;gate_method=fifo"
    And "A Ltd" is an investor of the fund with a portal user
    And "B LLP" is an investor of the fund with a portal user
    And "A Ltd" holds "12000" units of class "A" in folio "F-012" issued "2025-09-01"
    And "B LLP" holds "7000" units of class "A" in folio "F-031" issued "2025-09-01"
    And "Others" holds "81000" units of class "A" in folio "F-099" issued "2025-09-01"
    And an approved NAV for class "A" on "2026-08-31" with NAV per unit "10,000" and units "100000"
    And today is "2026-09-10"
    And "A Ltd" has placed a "redemption" order "folio=F-012;amount=30000000" received "2026-09-10 09:00"
    And "B LLP" has placed a "redemption" order "folio=F-031;amount=25000000" received "2026-09-18 09:15"
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "10,220" and units "100000"
    And today is "2026-11-02"
    And the fund admin confirms dealing date "2026-11-02"
    And the order of "B LLP" should be "partially_filled" on dealing date "2026-12-01"
    And an approved NAV for class "A" on "2026-11-30" with NAV per unit "10,500" and units "100000"
    And today is "2026-12-01"
    When the fund admin logs in
    And I open the dealing date "2026-12-01"
    And I confirm the dealing date
    Then I should see "Dealing date confirmed"
    And the evergreen coverage fill of "B LLP" on "2026-11-02" should be "2064.57925636" units for "2,11,00,000" at NAV per unit "10,220"
    And the evergreen coverage fill of "B LLP" on "2026-12-01" should be "371.42857143" units for "39,00,000" at NAV per unit "10,500"
    And the evergreen coverage fill of "B LLP" on "2026-12-01" should carry "0" units
    And the order of "B LLP" should be "dealt" on dealing date "2026-12-01"
    And the evergreen coverage fills of the order of "B LLP" should total "2,50,00,000" in 2 fills
    Given today is "2026-12-05"
    When I mark the redemption of "B LLP" paid on "2026-12-05" with reference "UTR-NOV" in the tracker of "2026-11-02"
    And I mark the redemption of "B LLP" paid on "2026-12-05" with reference "UTR-DEC" in the tracker of "2026-12-01"
    Then folio "F-031" should hold "4,563.9922" units

  # EVG-COV-2 — undoing 2 Nov, which charged A Ltd a 2% early-redemption fee (₹2,45,280 on 1,200 locked units
  # at ₹10,220), removes the fee entry and the payment; confirming 2 Nov again books exactly one fee entry and
  # one payment netting ₹1,22,64,000 − ₹2,45,280 = ₹1,20,18,720 — not two.
  Scenario: Undo a date that charged an early-redemption fee, then confirm it again
    Given the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly;lock_up_months=12;lock_up_type=soft"
    And the fund setting has "early_fee_pct=2"
    And "A Ltd" is an investor of the fund with a portal user
    And "A Ltd" holds "1200" units of class "A" in folio "F-012" issued "2026-03-15"
    And "Others" holds "98800" units of class "A" in folio "F-099" issued "2025-09-01"
    And today is "2026-09-30"
    And "A Ltd" has placed a "redemption" order "folio=F-012;units=1200" received "2026-09-30 09:00"
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "10,220" and units "100000"
    And today is "2026-11-02"
    And the fund admin confirms dealing date "2026-11-02"
    And folio "F-012" should have 1 early-redemption fee entry totalling "2,45,280"
    When the fund admin logs in
    And I open the dealing date "2026-11-02"
    And I undo the dealing date
    Then I should see "Confirmation undone"
    And the dealing date "2026-11-02" should be "open"
    And folio "F-012" should have 0 early-redemption fee entries totalling "0"
    And folio "F-012" should have 0 redemption payment rows
    And the dealing date "2026-11-02" should have no redemption settlement
    # Reload the page: the undo popup leaves a step tooltip open over the Confirm button
    When I open the dealing date "2026-11-02"
    And I confirm the dealing date
    Then I should see "Dealing date confirmed"
    And folio "F-012" should have 1 early-redemption fee entry totalling "2,45,280"
    And folio "F-012" should have 1 redemption payment row
    And the redemption payment of "A Ltd" on "2026-11-02" should have net payable "1,20,18,720"

  # EVG-COV-3 — P Family Trust sends a cancel for B LLP's pending redemption from its own browser: refused
  # ("Access Denied"), B LLP's order stays pending. P then places its own redemption with received_at
  # back-dated to 1 Sep and B LLP's investor_id slipped into the form: both are ignored — the order is P's,
  # on P's folio F-101, received today (10 Sep), and queues behind B LLP (received 5 Sep).
  Scenario: An investor cannot cancel another investor's order or back-date its own
    Given the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly"
    And "P Family Trust" is an investor of the fund with a portal user
    And "B LLP" is an investor of the fund with a portal user
    And "P Family Trust" holds "1000" units of class "A" in folio "F-101" issued "2025-09-01"
    And "B LLP" holds "7000" units of class "A" in folio "F-031" issued "2025-09-01"
    And an approved NAV for class "A" on "2026-08-31" with NAV per unit "10,000" and units "8000"
    And today is "2026-09-10"
    And "B LLP" has placed a "redemption" order "folio=F-031;units=500" received "2026-09-05 09:00"
    When "P Family Trust" logs in to the portal
    And the signed-in user sends a cancel for the order of "B LLP" from the browser
    Then I should see "Access Denied"
    And the order of "B LLP" should still be pending and not cancelled
    When I start a "redemption" for the fund
    And I fill the order with "folio=F-101;units=100"
    And I add hidden order fields "received_at=2026-09-01 09:00;investor_id=B LLP" to the form
    And I submit the order
    Then I should see "Redemption request received for 100 units"
    And the latest order should belong to "P Family Trust" on folio "F-101" received on "2026-09-10"
    And on its dealing date the order of "P Family Trust" should be queued behind "B LLP"
    And the order of "B LLP" should still be pending and not cancelled

  # EVG-COV-4 — investor gate (25% a quarter) and fund gate (5% FIFO) together: the ₹5 Cr pool is 5% of
  # 1,00,000 × ₹10,000. A Ltd asks all 4,000 units first but is capped at 25% = 1,000 units (₹1 Cr) BEFORE the
  # pool, so B LLP (₹5 Cr asked, cap 12,500 units) gets the remaining ₹4 Cr (4,000 units) and carries ₹1 Cr.
  # Were the cap applied after the pool, A Ltd would take ₹4 Cr and B LLP only ₹1 Cr.
  Scenario: Investor gate and fund gate on the same dealing date
    Given the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly;gate_pct=5;gate_method=fifo;gate_period=quarter;investor_gate_pct=25"
    And "A Ltd" is an investor of the fund with a portal user
    And "B LLP" is an investor of the fund with a portal user
    And "A Ltd" holds "4000" units of class "A" in folio "F-012" issued "2025-09-01"
    And "B LLP" holds "50000" units of class "A" in folio "F-031" issued "2025-09-01"
    And "Others" holds "46000" units of class "A" in folio "F-099" issued "2025-09-01"
    And an approved NAV for class "A" on "2026-08-31" with NAV per unit "10,000" and units "100000"
    And today is "2026-09-10"
    And "A Ltd" has placed a "redemption" order "folio=F-012;all_units=true" received "2026-09-10 09:00"
    And "B LLP" has placed a "redemption" order "folio=F-031;amount=50000000" received "2026-09-18 09:15"
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "10,000" and units "100000"
    And today is "2026-11-02"
    When the fund admin logs in
    And I open the dealing date "2026-11-02"
    And I confirm the dealing date
    Then I should see "Dealing date confirmed"
    And the fills of dealing date "2026-11-02" should be:
      | investor | units | amount      |
      | A Ltd    | 1000  | 1,00,00,000 |
      | B LLP    | 4000  | 4,00,00,000 |
    And the evergreen coverage fill of "A Ltd" on "2026-11-02" should carry "3000" units
    And the evergreen coverage fill of "B LLP" on "2026-11-02" should carry "1000" units
    And the order of "A Ltd" should be "partially_filled" on dealing date "2026-12-01"
    And the order of "B LLP" should be "partially_filled" on dealing date "2026-12-01"

  # EVG-COV-5 — Gary (another firm) and Vik (read-only on the fund) each send, from their own browser, a
  # confirm of the open 1 Dec date (with its real preview hash) and a mark-paid for A Ltd's unpaid 2 Nov
  # redemption: every request is refused and nothing changes. The same confirm sent by the fund admin works,
  # so the refusals are the users' rights, not a broken request.
  Scenario: Another firm's staff and a read-only employee cannot confirm or mark paid
    Given the evergreen fund "Alpha Long-Short Fund" with classes "A" and settings "redemption_calendar=monthly"
    And "A Ltd" is an investor of the fund with a portal user
    And "B LLP" is an investor of the fund with a portal user
    And "A Ltd" holds "12000" units of class "A" in folio "F-012" issued "2025-09-01"
    And "B LLP" holds "7000" units of class "A" in folio "F-031" issued "2025-09-01"
    And "Others" holds "81000" units of class "A" in folio "F-099" issued "2025-09-01"
    And an approved NAV for class "A" on "2026-08-31" with NAV per unit "10,000" and units "100000"
    And today is "2026-09-10"
    And "A Ltd" has placed a "redemption" order "folio=F-012;units=100" received "2026-09-10 09:00"
    And an approved NAV for class "A" on "2026-10-31" with NAV per unit "10,220" and units "100000"
    And today is "2026-11-02"
    And the fund admin confirms dealing date "2026-11-02"
    And today is "2026-11-10"
    And class "A" of the fund has "notice_days=7"
    And "B LLP" has placed a "redemption" order "folio=F-031;units=100" received "2026-11-10 10:00"
    And an approved NAV for class "A" on "2026-11-30" with NAV per unit "10,300" and units "100000"
    And today is "2026-12-01"
    And there is a user "Gary" of another entity "Gamma Advisors"
    And there is an employee "Vik" who can only read the fund
    When the user "Gary" signs in
    And the signed-in user sends a confirm for dealing date "2026-12-01" from the browser
    Then I should see "Access Denied"
    When the signed-in user sends mark paid for the redemption of "A Ltd" on "2026-11-02" from the browser
    Then I should see "Access Denied"
    And the dealing date "2026-12-01" should be "open"
    And the dealing date "2026-12-01" should have "0" fills
    And the redemption of "A Ltd" on "2026-11-02" should not be paid
    When the user "Vik" signs in
    And the signed-in user sends a confirm for dealing date "2026-12-01" from the browser
    Then I should see "Access Denied"
    When the signed-in user sends mark paid for the redemption of "A Ltd" on "2026-11-02" from the browser
    Then I should see "Access Denied"
    And the dealing date "2026-12-01" should be "open"
    And the dealing date "2026-12-01" should have "0" fills
    And the redemption of "A Ltd" on "2026-11-02" should not be paid
    When the fund admin logs in
    And the signed-in user sends a confirm for dealing date "2026-12-01" from the browser
    Then I should see "Dealing date confirmed"
    And the dealing date "2026-12-01" should be "confirmed"
