# Excluded investors in a capital call — phase 2: the screens.
# Worked examples: openspec/changes/capital-call-excluded-investors/business-rules.md §4
# Shared setup as in capital_call_exclusions.feature. The allocation tables show crores ("₹4.00 Cr");
# the checkbox line and the remittance card show exact rupees (₹1 cr = ₹1,00,00,000.00).
@funds
Feature: Excluded investors on the capital call screens

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the Acme exclusions fund

  # H10 — Happy path: picking C on a 10% call updates the preview, shows the checkbox unticked and names the shortfall;
  # the preview frame stays within its query budget with 60 commitments
  Scenario: Live preview
    When I open the new call form for the fund
    And I choose the call basis "Percentage of Commitment"
    And I set the close percentages to "10"
    And I exclude "C"
    Then the allocation preview shows "Excluded" for "C"
    And the allocation preview shows "₹4.00 Cr" for "A"
    And the shortfall checkbox is shown and unticked
    And the shortfall line reads "Total drops to ₹8,00,00,000.00. Shortfall ₹2,00,00,000.00: ₹2,00,00,000.00 excluded (Chitra Family Trust)"
    Given the fund has 56 more commitments of "1" crore
    Then the allocation preview for "basis=commitment;pct=10;excluded=C;cover=off" runs at most 12 database queries

  # H11 — Happy path: the Allocation tab lists every investor with the stored working and totals;
  # the tab stays within its query budget with 60 remittances
  Scenario: Allocation tab
    Given earlier calls of "A=20,B=15,D=9.45"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And I open the call's Allocation tab
    Then the Allocation tab shows "₹5.40 Cr" for "A"
    And the Allocation tab shows "Excluded" for "C"
    And the Allocation tab shows "−₹0.70 Cr" for "D"
    And the Allocation tab totals read "₹10.00 Cr"
    And the working for "B" includes "Base: 10% of ₹30,00,00,000.00 commitment = ₹3,00,00,000.00"
    And the working for "D" includes "cut to the undrawn commitment of ₹55,00,000.00"
    And the Allocation card "Excluded Investors" reads "1"
    And the Allocation card "Capped At Undrawn" reads "1"
    When I search the Allocation tab for the folio of "C"
    Then the Allocation tab lists only "C"
    And the Allocation explanation includes "Chitra Family Trust pays nothing"
    And the Allocation explanation includes "Dev Ventures would have gone over"
    Given the fund has 56 more commitments of "1" crore
    When the call is recomputed
    Then opening the Allocation tab runs at most 8 database queries

  # H12 — Happy path: B's remittance shows how its ₹4.05 cr was worked out
  Scenario: Remittance breakdown card
    Given earlier calls of "A=20,B=15,D=9.45"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And I open the remittance of "B"
    Then the remittance shows the line "Base: 10% of ₹30,00,00,000.00 commitment"
    And the remittance shows the line "+ Share of excluded investors (Chitra Family Trust)"
    And the remittance shows the line "₹75,00,000.00"
    And the remittance shows the line "+ Share of capped investors (Dev Ventures)"
    And the remittance shows the line "= Capital called"
    And the remittance shows the line "₹4,05,00,000.00"
    And the remittance shows the line "13.5% of commitment"

  # E15 — Edge case: the checkbox follows the basis until touched — ticked for ICP, unticked for Percentage of Commitment
  Scenario: Checkbox defaults
    Given investable capital percentages of "A=40,B=30,C=20,D=10"
    When I open the new call form for the fund
    And I choose the call basis "Investable Capital Percentage"
    And I apply the call to "First Close|Second Close"
    And I set the amount to be called to "100000000" rupees
    And I exclude "C"
    Then the shortfall checkbox is shown and ticked
    When I choose the call basis "Percentage of Commitment"
    And I set the close percentages to "10"
    Then the shortfall checkbox is shown and unticked

  # E16 — Edge case: a choice made by hand is kept when the basis changes
  Scenario: Hand choice kept
    Given investable capital percentages of "A=40,B=30,C=20,D=10"
    When I open the new call form for the fund
    And I choose the call basis "Investable Capital Percentage"
    And I apply the call to "First Close|Second Close"
    And I set the amount to be called to "100000000" rupees
    And I exclude "C"
    And I untick the shortfall checkbox
    And I choose the call basis "Percentage of Commitment"
    And I set the close percentages to "10"
    And I choose the call basis "Investable Capital Percentage"
    And I apply the call to "First Close|Second Close"
    And I set the amount to be called to "100000000" rupees
    Then the shortfall checkbox is shown and unticked

  # E17 — Edge case: with nothing excluded and nobody over their room there is no shortfall and no checkbox
  Scenario: No shortfall, no checkbox
    When I open the new call form for the fund
    And I choose the call basis "Percentage of Commitment"
    And I set the close percentages to "10"
    Then the allocation preview shows "No shortfall — every investor pays their base share"
    And the shortfall checkbox is hidden

  # E18 — Edge case: exclusions are read-only on edit, and a direct request can't change them
  Scenario: Exclusions locked on edit
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And I open the edit form of the call
    Then the edit form lists the excluded investors as "Chitra Family Trust – F-003"
    When a direct request changes the call's excluded investors to "A"
    Then the call's excluded investors are still "C"

  # E19 — Edge case: more than 50 investors — 50 rows, a note, and totals that cover everyone
  Scenario: More than 50 investors in the preview
    Given the fund has 56 more commitments of "1" crore
    When I open the new call form for the fund
    And I choose the call basis "Percentage of Commitment"
    And I set the close percentages to "10"
    And I exclude "C"
    Then the allocation preview shows "Showing 50 of 59 investors — totals cover all"
    And the allocation preview shows "₹15.60 Cr"

  # E20 — Edge case: Upload calls hide the excluded investors field and the preview
  Scenario: Upload hides the field
    When I open the new call form for the fund
    And I choose the call basis "Upload"
    Then the excluded investors field is hidden

  # E21 — Edge case: an ordinary call shows no Allocation tab and no breakdown card
  Scenario: Ordinary call shows nothing new
    When an exclusions call "basis=commitment;pct=10" is created
    Then the call page has no Allocation tab
    When I open the remittance of "A"
    Then the remittance has no breakdown card

  # E22 — Edge case: an investor name containing HTML shows as text in the preview
  Scenario: Name with HTML
    Given a commitment named "<b>Evil</b> LLP" of "5" crore
    When I open the new call form for the fund
    And I choose the call basis "Percentage of Commitment"
    And I set the close percentages to "10"
    And I exclude "<b>Evil</b> LLP"
    Then the allocation preview shows "<b>Evil</b> LLP"

  # E23 — Edge case: unticked, the line names both sources of the shortfall
  Scenario: Unticked line names both sources
    Given earlier calls of "A=20,B=15,D=9.45"
    When I open the new call form for the fund
    And I choose the call basis "Percentage of Commitment"
    And I set the close percentages to "10"
    And I exclude "C"
    Then the shortfall line reads "Total drops to ₹7,55,00,000.00. Shortfall ₹2,45,00,000.00: ₹2,00,00,000.00 excluded (Chitra Family Trust), ₹45,00,000.00 capped (Dev Ventures)"

  # X5 — Error case: everyone excluded — the preview says so, and Save re-renders the form with the same message
  Scenario: Everyone excluded on the form
    When I open the new call form for the fund
    And I choose the call basis "Percentage of Commitment"
    And I set the close percentages to "10"
    And I exclude "A|B|C|D"
    Then the allocation preview shows "At least one investor must remain in the call"
    When I name the call "Everyone out" and save it
    Then I see "At least one investor must remain in the call"

  # E29 — Edge case (user feedback): the edit form says up front that the call has exclusions, and shows them and the
  # shortfall switch read-only in step 3
  Scenario: Exclusions visible on edit
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And I open the edit form of the call
    Then I see "This call excludes 1 investor (Chitra Family Trust – F-003), also shown read-only in step 3."
    And the edit form lists the excluded investors as "Chitra Family Trust – F-003"
    And I see "Others make up shortfall"

  # E30 — Edge case (user feedback): the call page shows the exclusions and the switch, linking to the Allocation tab;
  # an ordinary call shows neither
  Scenario: Exclusions visible on the call page
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And I open the call page
    Then I see "Excludes 1 investor: Chitra Family Trust – F-003. Other investors make up the shortfall."
    When I follow the link "See the Allocation tab"
    Then the Allocation tab shows "Excluded" for "C"
    When an exclusions call "basis=commitment;pct=10" is created
    And I open the call page
    Then I do not see "Excludes 1 investor"
