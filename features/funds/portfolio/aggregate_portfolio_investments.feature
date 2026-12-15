@funds
Feature: AggregatePortfolioInvestment
  Can create and view a fund Aggregate Portfolio Investment

Scenario Outline: Create new Aggregate Portfolio Investment
  Given Im logged in as a user "" for an entity "<entity>"
  And the user has role "company_admin"
  And there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  And there is a fund "<fund1>" for the entity
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  And there is a fund "<fund2>" for the entity
  Given there are "3" portfolio investments "quantity=100;category=Unlisted"
  Then 2 aggregate portfolio investments should be created
  Then I search for Merger

Examples:
  | entity                             | fund1                | fund2                                    |
  | entity_type=Investment Fund;       | name=Test fund       | name=Merger Fund;unit_types=Series A,Series B |


# ---------------------------------------------------------------------------------------------------------
# Holding page: how the fair value was worked out, and the Recompute fair value action (PF-G1, PF-G3).
# Screen: docs/modules/ai/support_assistant_fixes_mocks.html, screen 5. Steps: fair_value_working_steps.rb
# ---------------------------------------------------------------------------------------------------------

Scenario: The holding page shows the date, price and rate behind the fair value, and Recompute fair value records them for older buys (PF-G1, PF-G3)
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
  And the user has role "company_admin"
  And these funds exist with rate sources:
    | fund                 | currency | sources |
    | Golden Angels Fund I | INR      | manual  |
  And these exchange rates exist:
    | from | to  | rate  | as_of       | source | provider |
    | USD  | INR | 83.00 | 01 Apr 2026 | manual | User     |
    | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
  And "Golden Angels Fund I" holds 2000 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
  And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
  When I open the holding page of "Series B Preferred" in "Golden Angels Fund I"
  Then the fair value working should read "as of"
  And the fair value working should read "price $60.00 (Manual, 30/09/2026)"
  And the fair value working should read "1 USD = ₹84.50 (Manual, 30/11/2026)"
  And the fair value working should not mention "Older buys"
  # A buy computed before the three fields existed: a price but no stored date or rate
  When the stored fair value date and rate of "Series B Preferred" in "Golden Angels Fund I" are cleared
  And I open the holding page of "Series B Preferred" in "Golden Angels Fund I"
  Then the fair value working should read "Older buys: 1 held buy computed before the date and rate were stored. Recompute to record them."
  # The popup lists what will happen, from this holding's own data
  When I press Recompute fair value
  Then the confirm popup should show the fair value cards for "2,000 shares"
  And the confirm popup should show the fair value cards for "1 USD = ₹84.50 (Manual, 30/11/2026)"
  When I confirm the popup
  Then I should see the fair value is being recomputed
  And the stored fair value of "Series B Preferred" in "Golden Angels Fund I" should be "10140000" as of "today" using a rate of "84.5" dated "30 Nov 2026"
  When I open the holding page of "Series B Preferred" in "Golden Angels Fund I"
  Then the fair value working should not mention "Older buys"
  # The finished screen, beside mock 5 (the older-buys line and the popup, as the mock shows them)
  When the stored fair value date and rate of "Series B Preferred" in "Golden Angels Fund I" are cleared
  And I open the holding page of "Series B Preferred" in "Golden Angels Fund I"
  And I press Recompute fair value
  Then I save a screenshot to "tmp/screens/holding_fair_value.png"

@rack_test
Scenario: A firm member who can only read the fund has no Recompute fair value button and a direct request does nothing (PF-G3)
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
  And the user has role "company_admin"
  And these funds exist with rate sources:
    | fund                 | currency | sources |
    | Golden Angels Fund I | INR      | manual  |
  And these exchange rates exist:
    | from | to  | rate  | as_of       | source | provider |
    | USD  | INR | 83.00 | 01 Apr 2026 | manual | User     |
    | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
  And "Golden Angels Fund I" holds 2000 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
  And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
  And an employee "Vikram" can only read the fund "Golden Angels Fund I"
  When the stored fair value date and rate of "Series B Preferred" in "Golden Angels Fund I" are cleared
  And "Vikram" opens the holding page of "Series B Preferred" in "Golden Angels Fund I"
  Then there is no Recompute fair value button
  When "Vikram" sends Recompute fair value for "Series B Preferred" in "Golden Angels Fund I" directly
  Then the direct request should not have started a recompute
  And the stored fair value date and rate of "Series B Preferred" in "Golden Angels Fund I" should be empty

# B4 review items 3 and 12: a buy that cannot be saved is reported as a failure, never as recomputed
Scenario: Recompute fair value tells the user how many buys could not be saved (PF-G3)
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
  And the user has role "company_admin"
  And these funds exist with rate sources:
    | fund                 | currency | sources |
    | Golden Angels Fund I | INR      | manual  |
  And these exchange rates exist:
    | from | to  | rate  | as_of       | source | provider |
    | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
  And "Golden Angels Fund I" holds 2000 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
  And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
  And the buy of "Series B Preferred" in "Golden Angels Fund I" cannot be saved
  And the fair value alerts are being recorded
  When I open the holding page of "Series B Preferred" in "Golden Angels Fund I"
  And I press Recompute fair value
  And I confirm the popup
  Then I should see the fair value is being recomputed
  And the fair value alert should say "0 recomputed, 1 could not be saved"

# B4 review items 1 and 12: a fund that accepts derived rates opens the holding page and its popup without error
Scenario: A holding whose rate is derived opens its page and popup without writing a rate (PF-G3)
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
  And the user has role "company_admin"
  And these funds exist with rate sources:
    | fund                 | currency | sources         |
    | Golden Angels Fund I | INR      | manual,derived  |
  And these exchange rates exist:
    | from | to  | rate  | as_of       | source | provider |
    | INR  | USD | 0.012 | 30 Nov 2026 | manual | User     |
  And "Golden Angels Fund I" holds 2000 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
  And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
  And the derived rates stored for "Series B Preferred" in "Golden Angels Fund I" are removed
  When I open the holding page of "Series B Preferred" in "Golden Angels Fund I"
  And I press Recompute fair value
  Then the confirm popup should show the derived rate worked out from the manual rate
  And opening the holding page should not have stored a derived rate
