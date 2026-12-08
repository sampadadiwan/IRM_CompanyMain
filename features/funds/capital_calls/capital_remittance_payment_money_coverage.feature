@funds
Feature: Capital remittance coverage — payment status, deleting a payment, foreign-currency folio
  The money a remittance shows after payments: the status a verified payment gives it (Paid when the
  folio due is within 10 of zero, Overpaid below that, otherwise Pending/Overdue by the due date),
  what deleting a verified payment unwinds, and the call amount of a USD folio in an INR fund.

  # CC-COV-3 — a verified partial payment leaves the remittance Overdue (due date passed), an exact one Paid, an over one Overpaid; the call collects the sum
  Scenario: Remittance status and collected amount follow the verified payment
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is a fund "name=Status Fund;currency=INR" for the entity
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And there is a capital call "percentage_called=20"
    Then the corresponding remittances should be created
    Given the capital calls are approved
    And the remittance coverage call's due date has passed
    When I record and verify remittance coverage payments:
      | folio | percent |
      | 1     | 80      |
      | 2     | 100     |
      | 3     | 120     |
    Then the remittance coverage remittance pages should show:
      | folio | verified | status   | collected_percent |
      | 1     | Yes      | Overdue  | 80                |
      | 2     | Yes      | Paid     | 100               |
      | 3     | Yes      | Overpaid | 120               |
    And the coverage call's collected total should be the sum of the verified payments

  # CC-COV-4 — deleting the only verified payment un-verifies the remittance and takes the money back out of the remittance, call, fund and commitment
  Scenario: Deleting a verified payment lowers the collected amounts and un-verifies the remittance
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is a fund "name=Delete Fund;currency=INR" for the entity
    And there is an existing investor "" with "1" users
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And there is a capital call "percentage_called=20"
    Then the corresponding remittances should be created
    Given the capital calls are approved
    And the first remittance is paid in full and verified for remittance coverage
    When I delete the remittance coverage payment from its page
    Then the remittance coverage remittance should be unverified with nothing collected
    And the remittance coverage call, fund and commitment collected totals should fall to zero

  # CC-COV-5 — USD folio $1,000,000 at ₹80 in an INR fund, 10% call + ₹50,000 fee: ₹80,00,000 + ₹50,000 = ₹80,50,000; $100,000 + $625 = $100,625
  Scenario: USD folio in an INR fund, Percentage of Commitment call with a fee line
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is a fund "name=FX Fund;currency=INR" for the entity
    And there is an existing investor "" with "1" users
    And the investors are added to the fund
    And the coverage USD folio of "1,000,000" dollars at "80" rupees per dollar with a "Management Fee" entry of "50,000" rupees
    When I create a remittance coverage "Percentage of Commitment" call of "10" percent with the fee "Management Fee" as "Fees Part Of Capital"
    Then the coverage USD remittance should be called "8,050,000" rupees and "100,625" dollars including the fee
