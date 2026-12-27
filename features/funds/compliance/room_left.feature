@funds
Feature: Room left
  Each limit says how much is left, or how far over it is, so a fund can act before a breach.
  Worked examples: openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 4)

  Background:
    Given the Horizon compliance setup

  # H13 — Happy path: ₹65.00 cr ÷ ₹270.00 cr = 24.07% of 25% → passes, close, ₹2.50 cr left
  @javascript
  Scenario: H13 Close to limit
    Given "Acme Foods" costs ₹65.0 cr
    When the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    And I open the compliance checks of "Horizon Growth Fund I"
    Then the check "Single-investee concentration" has the room "₹2.50 cr left"
    And the check "Single-investee concentration" is marked "Close to limit"
    And the fund's card "Close to limit" reads 1
    When I open Compliance home
    Then the funds grid says "1 close to limit" for "Horizon Growth Fund I"

  # H14 — Happy path: Acme ₹72.00 cr is 26.67% → a breach, ₹4.50 cr over, and the breaches are the first rows
  @javascript
  Scenario: H14 Over the limit
    When the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    And I open the compliance checks of "Horizon Growth Fund I"
    Then the check "Single-investee concentration" has the room "₹4.50 cr over"
    And the first checks listed are "Continuing interest — pro-rata, Single-investee concentration"

  # E28 — Edge case: exactly 90%: 22.50% of 25%
  Scenario: E28 Exactly 90%
    Given "Acme Foods" costs ₹60.75 cr
    When the nightly compliance run happens on "2026-12-26"
    Then the room left of "Single-investee concentration" is "₹6.75 cr left", close

  # E29 — Edge case: just under 90%: 22.49%
  Scenario: E29 Just under 90%
    Given "Acme Foods" costs ₹60.72 cr
    When the nightly compliance run happens on "2026-12-26"
    Then the room left of "Single-investee concentration" is "₹6.78 cr left", not close

  # E30 — Edge case: exactly at the limit passes, with nothing left
  Scenario: E30 Exactly at the limit
    Given "Acme Foods" costs ₹67.5 cr
    When the nightly compliance run happens on "2026-12-26"
    Then the room left of "Single-investee concentration" is "₹0.00 cr left", close

  # E31 — Edge case: a minimum met exactly is normal, so it is not flagged
  Scenario: E31 Minimum exactly met
    Given the sponsor's commitment to "Horizon Growth Fund I" is ₹5.0 cr
    When the nightly compliance run happens on "2026-12-26"
    Then the room left of "Continuing interest — amount" is "₹0.00 cr above the minimum", not close

  # E32 — Edge case: 900 of 1,000 investors
  Scenario: E32 Count limit
    Given "Horizon Wide Fund" has exactly 900 investors
    When the nightly compliance run happens on "2026-12-26" for "Horizon Wide Fund"
    Then the room left of "Investors in scheme" on "Horizon Wide Fund" is "100 left", close

  # E33 — Edge case: with an approved 24% limit, 22.22% is close; against the pack's 25% it would not be
  Scenario: E33 Stricter limit approved
    Given "Acme Foods" costs ₹60.0 cr
    And an approved override of "Single-investee concentration" on "Horizon Growth Fund I" at 24
    When the nightly compliance run happens on "2026-12-26"
    Then the room left of "Single-investee concentration" is "₹4.80 cr left", close

  # E34 — Edge case: a limit of zero that holds is not "close"
  Scenario: E34 Limit of zero
    Given "Horizon Growth Fund I" also carries the fund agreement pack
    And the fund agreement allows no investors at all in "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-12-26"
    Then the room left of "fa_count" is "0 left", not close

  # E35 — Edge case: a check on each investor has no single room: a dash that says why
  @javascript
  Scenario: E35 Per-investor check
    When the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    And I open the compliance checks of "Horizon Growth Fund I"
    Then the check "Minimum investment per investor" has no room because "This check tests each name on its own"

  # E36 — Edge case: at least USD 5,000,000 on an INR fund: ₹100.00 cr ÷ 83.00 = USD 12,048,193, so USD 7,048,193 above
  Scenario: E36 Limit in USD
    Given the IFSCA pack is published
    And "Horizon India Feeder" is an INR fund classified "Restricted Scheme" under IFSCA with an investor committing ₹90.0 cr
    And "Horizon Sponsor LLP" commits only ₹10.0 cr to "Horizon India Feeder"
    And the IFSCA pack also asks for a corpus of at least USD 5000000
    And the USD to INR rate is 83.0 on "2026-12-20"
    When the nightly compliance run happens on "2026-12-26" for "Horizon India Feeder"
    Then the room left of "ifsca_min_corpus" on "Horizon India Feeder" is "USD 7,048,193 above the minimum", not close

  # X11 — Error case: an input is missing: no room, and the tooltip names it
  @javascript
  Scenario: X11 Could not check
    Given the estimated expenses of "Horizon Growth Fund I" are blank
    When the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    And I open the compliance checks of "Horizon Growth Fund I"
    Then the check "Single-investee concentration" has no room because "estimated expenses is missing"
