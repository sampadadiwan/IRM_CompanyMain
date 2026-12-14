# Excluded investors in a capital call — phase 1: calculation, storage and generation.
# Worked examples: openspec/changes/capital-call-excluded-investors/business-rules.md §1–3
# Amounts are ₹ crore. Shared setup: A Asha Investments ₹40 cr (First Close), B Bharat Holdings ₹30 cr (First),
# C Chitra Family Trust ₹20 cr (Second), D Dev Ventures ₹10 cr (Second); ICP 40 / 30 / 20 / 10.
@funds
Feature: Excluding investors from a capital call

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"

  # H1 — Happy path: 10% call, C excluded, box off → others pay their base share; C's ₹2.00 cr is a shortfall
  Scenario: Excluded investor, shortfall not covered
    Given the Acme exclusions fund
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=off" is created
    Then the call is created
    And the remittances are "A=4.00,B=3.00,C=none,D=1.00"
    And the call shortfall is "excluded=2.00,capped=0,no_room=0"

  # H2 — Happy path: 10% call, C excluded, box on → C's share spread 40 : 30 : 10; each pays 12.5% of commitment
  Scenario: Excluded investor's share spread on a commitment call
    Given the Acme exclusions fund
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    Then the remittances are "A=5.00,B=3.75,C=none,D=1.25"
    And the remittance percentages are "A=12.5,B=12.5,D=12.5"

  # H3 — Happy path: ICP ₹10 cr, C excluded, box on → rescaled shares 50 / 37.5 / 12.5
  Scenario: Excluded investor's share spread on an investable capital call
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20,D=10"
    When an exclusions call "basis=icp;amount=10;excluded=C;cover=on" is created
    Then the remittances are "A=5.00,B=3.75,C=none,D=1.25"
    And the remittance percentages are "A=50,B=37.5,D=12.5"

  # H4 — Happy path: ICP ₹10 cr, C excluded, box off → raw shares; ₹2.00 cr shortfall from C
  Scenario: Excluded investor's share not spread on an investable capital call
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20,D=10"
    When an exclusions call "basis=icp;amount=10;excluded=C;cover=off" is created
    Then the remittances are "A=4.00,B=3.00,C=none,D=1.00"
    And the remittance percentages are "A=40,B=30,D=10"
    And the call shortfall is "excluded=2.00,capped=0,no_room=0"

  # E1 — Edge case: First Close 10%, Second Close 5%, D excluded, box on → one factor for the call keeps the 2 : 1 ratio
  Scenario: Different close percentages keep their ratio
    Given the Acme exclusions fund
    When an exclusions call "basis=commitment;first=10;second=5;excluded=D;cover=on" is created
    Then the remittances are "A=4.25,B=3.1875,C=1.0625,D=none"
    And the remittance percentages are "A=10.625,B=10.625,C=5.3125"

  # E2 — Edge case: ₹1,000 shared by three after an exclusion → ₹333.34 / 333.33 / 333.33, the paisa to the first
  Scenario: Rounding makes the total exact
    Given an equal fund of four investors with "10" each and investable capital "25"
    When an exclusions call "basis=icp;amount_inr=1000;excluded=S;cover=on" is created
    Then the remittances in rupees are "P=333.34,Q=333.33,R=333.33,S=none"
    And the breakdown of "P" is "rounding_rupees=0.01"

  # E3 — Edge case: B, C and D excluded, box on → A pays the whole ₹10.00 cr (25% of commitment)
  Scenario: One investor left pays the whole call
    Given the Acme exclusions fund
    When an exclusions call "basis=commitment;pct=10;excluded=B|C|D;cover=on" is created
    Then the remittances are "A=10.00,B=none,C=none,D=none"
    And the call has 1 remittances
    And the remittance percentages are "A=25"

  # E4 — Edge case: an ordinary new call (nothing excluded, nobody over room) comes out exactly as today, no breakdown
  Scenario: Ordinary new call unchanged
    Given the Acme exclusions fund
    When an exclusions call "basis=commitment;pct=10" is created
    Then the remittances are "A=4.00,B=3.00,C=2.00,D=1.00"
    And the remittance percentages are "A=10,B=10,C=10,D=10"
    And no remittance has a breakdown

  # E5 — Edge case: close-limited ICP call with nothing excluded keeps today's amounts (not rescaled to ₹10 cr, D8)
  Scenario: Close-limited investable capital call unchanged
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20,D=10"
    When an exclusions call "basis=icp;amount=10;closes=Second Close" is created
    Then the remittances are "A=none,B=none,C=2.00,D=1.00"
    And the remittance percentages are "C=20,D=10"
    And no remittance has a breakdown

  # E6 — Edge case: close-limited ICP call, D excluded, box on → target is the call's own ₹3.00 cr; C pays it all
  Scenario: Close-limited investable capital call with an exclusion
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20,D=10"
    When an exclusions call "basis=icp;amount=10;closes=Second Close;excluded=D;cover=on" is created
    Then the remittances are "C=3.00,D=none"
    And the remittance percentages are "C=30"

  # E7 — Edge case: D's folio in USD ($1,250,000 at ₹80) → D pays ₹1.25 cr = $156,250
  Scenario: Folio in another currency
    Given the Acme exclusions fund with Dev Ventures in USD "1,250,000" at "80" rupees per dollar
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    Then the remittances are "A=5.00,B=3.75,C=none,D=1.25"
    And the folio amount of "D" is "156,250" dollars

  # X1 — Error case: every investor excluded is refused
  Scenario: Everyone excluded
    Given the Acme exclusions fund
    When an exclusions call "basis=commitment;pct=10;excluded=A|B|C|D;cover=on" is created
    Then the call is refused with "At least one investor must remain in the call"

  # X2 — Error case: a commitment of another fund of the same firm is refused
  Scenario: Commitment of another fund
    Given the Acme exclusions fund
    And another fund of the firm with commitment "Venture LP"
    When an exclusions call "basis=commitment;pct=10;excluded=Venture LP;cover=on" is created
    Then the call is refused with "Excluded investors must be commitments of this fund"

  # X3 — Error case: excluding an investor outside the call's closes is refused
  Scenario: Excluded investor outside the call's closes
    Given the Acme exclusions fund
    When an exclusions call "basis=commitment;pct=10;closes=First Close;excluded=D;cover=on" is created
    Then the call is refused with "Excluded investors must be in the closes this call applies to"

  # X4 — Error case: exclusions on an Upload call are refused
  Scenario: Upload call with exclusions
    Given the Acme exclusions fund
    When an exclusions call "basis=upload;excluded=C" is created
    Then the call is refused with "Excluded investors can't be used with Upload calls — the upload decides who pays"

  # H5 — Happy path: C excluded and D capped at its ₹0.55 cr room, box on → A 5.40, B 4.05, D 0.55
  Scenario: Exclusion and cap, covered
    Given the Acme exclusions fund
    And earlier calls of "A=20,B=15,D=9.45"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    Then the remittances are "A=5.40,B=4.05,C=none,D=0.55"
    And the remittance percentages are "A=13.5,B=13.5,D=5.5"

  # H6 — Happy path: same, box off → ₹7.55 cr called; shortfall ₹2.00 cr excluded and ₹0.45 cr capped
  Scenario: Exclusion and cap, not covered
    Given the Acme exclusions fund
    And earlier calls of "A=20,B=15,D=9.45"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=off" is created
    Then the remittances are "A=4.00,B=3.00,C=none,D=0.55"
    And the call shortfall is "excluded=2.00,capped=0.45,no_room=0"

  # H7 — Happy path: ICP ₹10 cr, D and C near fully drawn, box on → two passes: A 4.24, B 3.18, C 2.03, D 0.55
  Scenario: Two passes of capping
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20,D=10"
    And earlier calls of "C=17.97,D=9.45"
    When an exclusions call "basis=icp;amount=10;cover=on" is created
    Then the remittances are "A=4.24,B=3.18,C=2.03,D=0.55"
    And the call summary has target "10.00", called "10.00" and 2 passes

  # H8 — Happy path: same, box off → only D capped; ₹0.45 cr shortfall
  Scenario: Cap not covered
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20,D=10"
    And earlier calls of "C=17.97,D=9.45"
    When an exclusions call "basis=icp;amount=10;cover=off" is created
    Then the remittances are "A=4.00,B=3.00,C=2.00,D=0.55"
    And the call shortfall is "excluded=0,capped=0.45,no_room=0"

  # E8 — Edge case: D exactly at its ₹1.25 cr room is not capped
  Scenario: Exactly at room
    Given the Acme exclusions fund
    And earlier calls of "D=8.75"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    Then the remittances are "A=5.00,B=3.75,C=none,D=1.25"
    And the breakdown of "D" is "cut=0;excluded=0.25;capital=1.25"

  # E9 — Edge case: D fully drawn → capped to 0; its ₹0.90 cr spread 40 : 30 : 20
  Scenario: Fully drawn investor
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20,D=10"
    And earlier calls of "D=10"
    When an exclusions call "basis=icp;amount=9;cover=on" is created
    Then the remittances are "A=4.00,B=3.00,C=2.00,D=0.00"
    And the breakdown of "D" is "cut=0.90;capital=0.00"

  # E10 — Edge case: everyone left is at their room → nobody is called above commitment; ₹2.00 cr "no room" shortfall
  Scenario: Nobody has room left
    Given the Acme exclusions fund
    And earlier calls of "A=36,B=27,D=9"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    Then the remittances are "A=4.00,B=3.00,C=none,D=1.00"
    And the call shortfall is "excluded=0,capped=0,no_room=2.00"

  # E11 — Edge case: a call from before the release is never capped, even when recomputed
  Scenario: Call from before the release
    Given the Acme exclusions fund
    And earlier calls of "D=9.45"
    When an exclusions call "basis=commitment;pct=10" is created
    And the call was created before the release
    And the call is recomputed
    Then the remittances are "A=4.00,B=3.00,C=2.00,D=1.00"
    And no remittance has a breakdown

  # E12 — Edge case: recomputing a capped call does not count its own remittances as earlier called
  Scenario: Recompute is stable
    Given the Acme exclusions fund
    And earlier calls of "A=20,B=15,D=9.45"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And the call is recomputed
    Then the amounts are unchanged
    And the remittances are "A=5.40,B=4.05,C=none,D=0.55"
    When the call is recomputed
    Then the amounts are unchanged

  # H9 — Happy path: B's and D's stored lines add up to their capital called
  Scenario: Stored breakdown adds up
    Given the Acme exclusions fund
    And earlier calls of "A=20,B=15,D=9.45"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    Then the breakdown of "B" is "base=3.00;excluded=0.75;capped=0.30;cut=0;capital=4.05;excluded_names=Chitra Family Trust;capped_names=Dev Ventures"
    And the breakdown of "D" is "base=1.00;excluded=0.25;cut=0.70;room=0.55;capital=0.55"

  # E13 — Edge case: the call's stored summary (target, called, passes, excluded rows, shortfall by source)
  Scenario: Call summary
    Given the Acme exclusions fund
    And earlier calls of "A=20,B=15,D=9.45"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=off" is created
    Then the call summary has target "10.00", called "7.55" and 1 passes
    And the call summary lists "C" as excluded with base "2.00"
    And the call shortfall is "excluded=2.00,capped=0.45,no_room=0"

  # E14 — Edge case: D has no ICP entry → base 0, receives no spread; C's ₹2.00 cr goes to A and B 40 : 30
  Scenario: Investor with no investable capital entry
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20"
    When an exclusions call "basis=icp;amount=10;excluded=C;cover=on" is created
    Then the remittances in rupees are "A=51428571.43,B=38571428.57,C=none"
    And the remittances are "D=0.00"

  # E27 — Edge case (found on dev data): a commitment with a zero folio amount is not a participant; no remittance is attempted
  Scenario: Commitment with no folio amount
    Given the Acme exclusions fund
    And investable capital percentages of "A=40,B=30,C=20,D=10"
    And "D" has a zero folio commitment
    When an exclusions call "basis=icp;amount=10;excluded=C;cover=on" is created
    Then the remittances are "A=5.14,B=3.86,C=none,D=none"
    And the call has 2 remittances

  # E28 — Edge case (found on dev data): a room with fractions of a paisa caps to whole paise, so the lines add up exactly
  Scenario: Cap at a fractional room
    Given the Acme exclusions fund
    And earlier calls of "A=20,B=15,D=9.449999999925"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    Then the remittances are "A=5.40,B=4.05,C=none,D=0.55"
    And the breakdown of "D" adds up exactly
