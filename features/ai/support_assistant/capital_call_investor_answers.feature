# add-support-assistant-capital-calls — one investor in a call: why they are called that amount, why they have no
# remittance, why they have no units (CallReview::AmountExplanation, MissingRemittance, MissingUnits).
# Calls are made through CapitalCallCreate, as the New Capital Call form makes them; Meera asks in the real window.
# Worked examples: openspec/changes/add-support-assistant-capital-calls/business-rules.md §§ 2–4
#
# Ravi Shah (GA-1) has ₹50,00,000 committed, ₹45,80,000 of it already called: 10% of First Close is ₹5,00,000, and only
# ₹4,20,000 is left uncalled, so his share is cut by ₹80,000.
@support_assistant @ai @capital_call_answers
Feature: Support Assistant answers about one investor in a capital call

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And one US dollar is "83" rupees on "2026-11-01"
    And Golden Angels Fund I has the folios:
      | folio | investor    | committed | close        | unit_type | currency | kyc      |
      | GA-1  | Ravi Shah   | 5000000   | First Close  | Class B   |          | verified |
      | GA-2  | Priya Nair  | 2000000   | Second Close | Class A   |          | verified |
      | GA-3  | Ankit Das   | 1000000   | First Close  | Class A   |          | verified |
      | GA-4  | Sara Iqbal  | 1000000   | First Close  | Class A   |          | verified |
      | GA-5  | Kiran Rao   | 20000     | First Close  | Class A   | USD      | verified |
      | GA-6  | Neha Kapoor | 0         | First Close  | Class A   |          | verified |
      | GA-7  | Arun Mehta  | 1000000   | First Close  | Class A   |          | verified |
      | GA-8  | Bina Shah   | 1000000   | First Close  |           |          | verified |
    And "GA-1" was called "4580000" rupees in an earlier call

  # ── § 2 Why an investor is called what they are ───────────────────────────────

  # H4 — Happy path: Ravi's share is cut to what he has left, and the cut is spread over the others
  Scenario: Capped investor
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And the model will explain the amount of "Ravi" in "Drawdown 3"
    And the model will answer "Ravi Shah is called ₹4,20,000: his ₹5,00,000 share was cut to what he had left uncalled."
    When Meera asks the Support Assistant "Why is Ravi called ₹4,20,000 in Drawdown 3?"
    Then the Support Assistant answers "cut to what he had left uncalled"
    And the amount was explained as "breakdown"
    And the amount is worked out as:
      | label                            | amount  |
      | 10% of ₹5,000,000.00 committed   | 500000  |
      | Cut to what is left uncalled     | -80000  |
      | Capital called                   | 420000  |
    And the explanation says "spread over the other investors in the call"

  # H5 — Happy path: Sara is left out of the call, and her share falls on the others
  Scenario: Share of an excluded investor
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;excluded=GA-4;cover=on" was made
    And the model will explain the amount of "Ankit" in "Drawdown 3"
    And the model will answer "Ankit Das pays more than 10% because Sara Iqbal was left out of the call."
    When Meera asks the Support Assistant "Why is Ankit's amount more than 10%?"
    Then the Support Assistant answers "because Sara Iqbal was left out"
    And the explanation says "Share of excluded investors (Sara Iqbal)"

  # E18 — Edge case: nothing was excluded, capped or spread for Arun: the amount is the basis alone
  Scenario: Nothing adjusted
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=off" was made
    And the model will explain the amount of "Arun" in "Drawdown 3"
    When Meera asks the Support Assistant "Why is Arun called ₹1,00,000?"
    Then the amount was explained as "not_adjusted"
    And the amount is worked out as:
      | label                           | amount |
      | 10% of ₹1,000,000.00 committed  | 100000 |
    And the explanation does not say "before CapHive stored the working"

  # E19 — Edge case: a call from before the working was stored shows the remittance's own figures and says so
  Scenario: Older call without stored working
    Given the capital call "Drawdown 1" of "pct=10;closes=First Close;cover=off" was made
    And the call was made before CapHive stored the working
    And the model will explain the amount of "Arun" in "Drawdown 1"
    When Meera asks the Support Assistant "Why is Arun called that in Drawdown 1?"
    Then the amount was explained as "stored_only"
    And the explanation says "made before CapHive stored the working"

  # E20 — Edge case: Ravi's commitment was raised after the call; his remittance still reads the old one
  Scenario: Commitment changed since
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And "GA-1" is now committed "6000000" rupees
    And the model will explain the amount of "Ravi" in "Drawdown 3"
    When Meera asks the Support Assistant "Why is Ravi still ₹4,20,000 after his top-up?"
    Then the commitment changed from "5000000" to "6000000" rupees since
    And the explanation says "Recompute Call"

  # E21 — Edge case: an Upload call's amount came from the sheet
  Scenario: Uploaded amount
    Given the capital call "Drawdown 4" of "basis=upload" was made
    And "GA-2" was uploaded for "300000" rupees in "Drawdown 4"
    And the model will explain the amount of "Priya" in "Drawdown 4"
    When Meera asks the Support Assistant "Why is Priya ₹3,00,000 in Drawdown 4?"
    Then the amount was explained as "uploaded"
    And the amount is worked out as:
      | label                      | amount |
      | Uploaded for this investor | 300000 |

  # E22 — Edge case: Kiran's folio is in dollars: the amount in both currencies, and the day of the rate
  Scenario: Folio in another currency
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=off" was made
    And the model will explain the amount of "Kiran" in "Drawdown 3"
    When Meera asks the Support Assistant "Why is Kiran called that?"
    Then the explanation says "\"folio_currency\":\"USD\""
    And the explanation says "$2,000.00"

  # E23 — Edge case: fees are shown, and parts that are zero are left out
  Scenario: Fees on the remittance
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And "GA-1" has a capital fee of "10000" and other fees of "2500" on "Drawdown 3"
    And the model will explain the amount of "Ravi" in "Drawdown 3"
    When Meera asks the Support Assistant "Why is Ravi due more than he is called?"
    Then the amount is worked out as:
      | label                                     | amount |
      | Capital fee (included in the called amount) | 10000  |
      | Other fees (due on top of the called amount) | 2500   |
    And the amount has no line "Investment amount"

  # E24 — Edge case: an Investable Capital Percentage call: the share is of the amount to be called
  Scenario: Investable capital basis
    Given one rupee is "0.012" US dollars on "2026-09-01"
    And the investable capital percentages are "GA-1=10, GA-3=12.5, GA-4=12.5, GA-5=10, GA-7=45, GA-8=10"
    And the capital call "Drawdown 3" of "basis=icp;amount=100000;closes=First Close;cover=off" was made
    And the model will explain the amount of "Ankit" in "Drawdown 3"
    When Meera asks the Support Assistant "Why is Ankit called that?"
    Then the explanation says "12.5% of ₹100,000.00 to be called"

  # E25 — Edge case: Ravi holds two folios: the lookup asks which one, with no amounts
  Scenario: Two folios of one investor
    Given "Ravi Shah" also holds "GA-13" of "1000000" rupees in "First Close"
    And the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And the model will explain the amount of "Ravi" in "Drawdown 3"
    When Meera asks the Support Assistant "Why is Ravi called that?"
    Then the explanation offers the folios "GA-1, GA-13"
    And the explanation does not say "Capital called"

  # E26 — Edge case: the cent the call moved so its total is exact is a line of its own
  Scenario: Rounding
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And the stored working of "GA-8" in "Drawdown 3" has a rounding of "0.01" rupees
    And the model will explain the amount of "Bina" in "Drawdown 3"
    When Meera asks the Support Assistant "Why is Bina's amount not a round number?"
    Then the amount was explained as "breakdown"
    And the amount is worked out as:
      | label    | amount |
      | Rounding | 0.01   |

  # X5 — Not allowed: Blue Peak's call reads as missing
  Scenario: Another firm's remittance
    Given Blue Peak Capital has the fund "BP Fund I" with the call "BP Drawdown 1"
    And the model will explain the amount of "Ravi" in Blue Peak's call
    When Meera asks the Support Assistant "Why is Ravi called that in BP Drawdown 1?"
    Then the lookup "explain_remittance_amount" returned "not found or no access"

  # ── § 3 Why an investor has no remittance ─────────────────────────────────────

  # H6 — Happy path: Priya's commitment is in the Second Close; the call covers the First
  Scenario: Close not in the call
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And the model will ask why "Priya" has no remittance in "Drawdown 3"
    And the model will answer "Priya Nair is in the Second Close; Drawdown 3 covers the First Close only."
    When Meera asks the Support Assistant "Why isn't Priya in Drawdown 3?"
    Then the Support Assistant answers "Drawdown 3 covers the First Close only"
    And the reason there is no remittance is "close_not_in_call"
    And the reason says "covers First Close"

  # H7 — Happy path: a commitment added after the remittances were made is not picked up by itself
  Scenario: Added after generation
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And "Dev Menon" committed "1000000" rupees in "First Close" after the remittances were made
    And the model will ask why "Dev" has no remittance in "Drawdown 3"
    When Meera asks the Support Assistant "Why no remittance for Dev Menon?"
    Then the reason there is no remittance is "not_generated"
    And the reason says "Generate Remittances"

  # E27 — Edge case: Sara was left out when the call was made
  Scenario: Excluded
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;excluded=GA-4;cover=on" was made
    And the model will ask why "Sara" has no remittance in "Drawdown 3"
    When Meera asks the Support Assistant "Why isn't Sara in Drawdown 3?"
    Then the reason there is no remittance is "excluded"

  # E28 — Edge case: nothing to call from a commitment of zero
  Scenario: Zero commitment
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And the model will ask why "Neha" has no remittance in "Drawdown 3"
    When Meera asks the Support Assistant "Why isn't Neha in Drawdown 3?"
    Then the reason there is no remittance is "zero_commitment"

  # E29 — Edge case: Ravi has one
  Scenario: Has a remittance
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And the model will ask why "Ravi" has no remittance in "Drawdown 3"
    When Meera asks the Support Assistant "Why isn't Ravi in Drawdown 3?"
    Then the reason there is no remittance is "has_remittance"
    And the reason says "/capital_remittances/"

  # E30 — Edge case: an Upload call's failed rows name rows, not investors: they are listed for Meera to recognise
  Scenario: Upload row failed
    Given the capital call "Drawdown 4" of "basis=upload" was made
    And the remittance upload of "Drawdown 4" failed on row 7 with "Folio not found"
    And the model will ask why "Sara" has no remittance in "Drawdown 4"
    When Meera asks the Support Assistant "Why isn't Sara in Drawdown 4?"
    Then the reason there is no remittance is "upload_rows_failed"
    And the failed row 7 reads "Folio not found"

  # E31 — Edge case: the call has no remittances at all yet
  Scenario: None created yet
    Given the capital call "Drawdown 5" of "pct=10;closes=First Close;cover=on" has no remittances yet
    And the model will ask why "Ravi" has no remittance in "Drawdown 5"
    When Meera asks the Support Assistant "Why isn't Ravi in Drawdown 5?"
    Then the reason there is no remittance is "none_created"

  # E32 — Edge case: nobody by that name: the names it may have meant
  Scenario: Unknown name
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And the model will ask why "Rahul" has no remittance in "Drawdown 3"
    When Meera asks the Support Assistant "Why isn't Rahul in Drawdown 3?"
    Then no investor matched, the closest being "Ankit Das, Arun Mehta"

  # X6 — Not allowed: Blue Peak's call reads as missing
  Scenario: Another firm's call, for a missing remittance
    Given Blue Peak Capital has the fund "BP Fund I" with the call "BP Drawdown 1"
    And the model will ask why "Ravi" has no remittance in Blue Peak's call
    When Meera asks the Support Assistant "Why isn't Ravi in BP Drawdown 1?"
    Then the lookup "why_no_remittance" returned "not found or no access"

  # ── § 4 Why an investor has no units ──────────────────────────────────────────

  # H8 — Happy path: Ravi paid, but his remittance is not verified
  Scenario: Not verified
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on;prices=Class A:100|Class B:100" was made
    And "GA-1" paid in full and the payment is not verified
    And the model will ask why "Ravi" has no units in "Drawdown 3"
    When Meera asks the Support Assistant "Why no units for Ravi?"
    Then the units are withheld because "Remittance not verified"

  # H9 — Happy path: Arun has units: what he got
  Scenario: Units exist
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on;prices=Class A:100|Class B:100" was made
    And "GA-7" was issued 1000 "Class A" units at "100" rupees on "Drawdown 3"
    And the model will ask why "Arun" has no units in "Drawdown 3"
    When Meera asks the Support Assistant "Did Arun get units for Drawdown 3?"
    Then "GA-7" has "1000" "Class A" units at "100" rupees

  # E33 — Edge case: Ravi is Class B; the call prices Class A only
  Scenario: No price for the unit type
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on;prices=Class A:100" was made
    And "GA-1" paid in full and the payment is verified
    And the model will ask why "Ravi" has no units in "Drawdown 3"
    When Meera asks the Support Assistant "Why no units for Ravi?"
    Then the units are withheld because "Invalid unit price in call, for unit type"

  # E34 — Edge case: Bina's commitment has no unit type
  Scenario: No unit type on the commitment
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on;prices=Class A:100|Class B:100" was made
    And "GA-8" paid in full and the payment is verified
    And the model will ask why "Bina" has no units in "Drawdown 3"
    When Meera asks the Support Assistant "Why no units for Bina?"
    Then the units are withheld because "No unit type in commitment"

  # E35 — Edge case: the call has no unit prices at all (said once, not again per unit type)
  Scenario: No unit prices in the call
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
    And "GA-1" paid in full and the payment is verified
    And the model will ask why "Ravi" has no units in "Drawdown 3"
    When Meera asks the Support Assistant "Why no units?"
    Then the units are withheld because "No unit prices in call"

  # E36 — Edge case: the fund has no unit types, so Allocate Units skips the whole call
  Scenario: Fund without unit types
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on;prices=Class A:100|Class B:100" was made
    And "GA-1" paid in full and the payment is verified
    And Golden Angels Fund I has no unit types
    And the model will ask why "Ravi" has no units in "Drawdown 3"
    When Meera asks the Support Assistant "Why no units?"
    Then the units are withheld because "The fund has no unit types"

  # E37 — Edge case: verified with nothing collected
  Scenario: Nothing collected
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on;prices=Class A:100|Class B:100" was made
    And "GA-7" is verified with nothing collected
    And the model will ask why "Arun" has no units in "Drawdown 3"
    When Meera asks the Support Assistant "Why no units for Arun?"
    Then the units are withheld because "No collected amount"
