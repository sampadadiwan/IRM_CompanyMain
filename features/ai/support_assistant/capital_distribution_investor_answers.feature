# Support Assistant plan: Distributions (docs/modules/ai/support_assistant_plans/distributions.md § 7) — one investor in a
# capital distribution: why they get that amount, and why they have no payment (DistributionReview::AmountExplanation,
# MissingPayment). Distributions are made through CapitalDistributionCreate; the amounts the lookup returns are the
# payment's own stored columns and fee lines (json_fields["ae_audit"]), never a sum worked out again.
# A payment the job made carries its share working (D-G1: exact percentage, basis, the ICP entry used, the totals shared), so the
# answer shows the exact percentage. Older payments, with no working, still show the percentage "as stored, rounded".
#
# Distribution 2: Ravi Shah (GA-1, 40%), Ankit Das (GA-3, 35%) and Kiran Rao (GA-4, 25%, a dollar folio) share
# Income ₹1,00,00,000 and face value for redemption ₹40,00,000, less TDS of 10% of each share's income.
# Ravi: income ₹40,00,000 + face value ₹16,00,000 - TDS ₹4,00,000 = net ₹52,00,000; gross ₹56,00,000 (tax does not reduce gross).
@support_assistant @ai @capital_distribution_answers
Feature: Support Assistant answers about one investor in a capital distribution

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And the entity's capital distribution journeys are seeded
    And the fund has a Distribution Template
    And one US dollar is "80" rupees on "2026-11-01"
    And one rupee is "0.012" US dollars on "2026-12-15"
    And Golden Angels Fund I has the folios:
      | folio | investor  | committed | close       | unit_type | currency | kyc      |
      | GA-1  | Ravi Shah | 4000000   | First Close | Class A   |          | verified |
      | GA-3  | Ankit Das | 3500000   | First Close | Class A   |          | verified |
      | GA-4  | Kiran Rao | 31250     | First Close | Class A   | USD      | verified |
    And the folios hold these ledger entries:
      | folio | name | amount | date       |
      | GA-1  | TDS  | 400000 | 2026-12-31 |
      | GA-3  | TDS  | 350000 | 2026-12-31 |
      | GA-4  | TDS  | 250000 | 2026-12-31 |

  # ── Why an investor gets that amount ──────────────────────────────────────────

  # H6 — Happy path: the share by commitment percentage, then the TDS line, then net and gross
  Scenario: Amount by commitment percentage
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will explain the payment of "Ravi" in "Distribution 2"
    And the model will answer "Ravi Shah gets ₹52,00,000: his 40% share, less ₹4,00,000 TDS."
    When Meera asks the Support Assistant "Why does Ravi get ₹52,00,000?"
    Then the Support Assistant answers "less ₹4,00,000 TDS"
    And the payment was explained as "breakdown"
    And the payment is worked out as:
      | label                                                                      | amount  |
      | Income: 40% of ₹10,000,000.00 (Commitment Percentage on           | 4000000 |
      | Face value for redemption: 40% of ₹4,000,000.00                   | 1600000 |
      | TDS (Tax,                                                                  | -400000 |
    And the net payable is "5200000" rupees and the gross payable "5600000" rupees
    And the payment explanation says "Tax and Expense lines reduce net payable, not gross payable"

  # H7 — Happy path: reinvestment is a line that comes off, so net is lower than the income
  Scenario: Reinvestment
    Given the folios hold these ledger entries:
      | folio | name                   | amount | date       | entry_type |
      | GA-1  | Reinvested in the fund | 500000 | 2026-12-31 | Income     |
    And the distribution "Distribution 2" of "fees=TDS:Tax|Reinvested in the fund:Reinvestment" was made
    And the model will explain the payment of "Ravi" in "Distribution 2"
    When Meera asks the Support Assistant "Why is Ravi's net lower than his income?"
    Then the payment is worked out as:
      | label                                          | amount  |
      | Reinvested in the fund (Reinvestment,          | -500000 |
    And the net payable is "4700000" rupees

  # H8 — Happy path: Priya's commitment is newer than the distribution: payments are made for those the fund had
  Scenario: Joined after the distribution
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And "Priya Nair" joined the fund after the distribution with folio "GA-5", committing "3000000" rupees
    And the model will ask why "Priya" has no payment in "Distribution 2"
    And the model will answer "Priya Nair joined after Distribution 2 was created. Add her payment on the Payments tab or with Upload Payments."
    When Meera asks the Support Assistant "Why isn't Priya in Distribution 2?"
    Then the Support Assistant answers "Add her payment on the Payments tab"
    And the reason there is no payment is "joined_after"
    And the reason for no payment says "after Distribution 2 was created"
    And the reason for no payment says "Payments tab"
    And the reason for no payment says "Upload Payments"

  # H9 — Happy path: Ravi has a payment: it is named, with its amount and a link
  Scenario: Has a payment
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will ask why "Ravi" has no payment in "Distribution 2"
    When Meera asks the Support Assistant "Why isn't Ravi in Distribution 2?"
    Then the reason there is no payment is "has_payment"
    And the reason for no payment says "₹5,200,000.00"
    And the reason for no payment says "/capital_distribution_payments/"

  # H13 — Happy path: "why didn't Ankit get the email?" goes to the notices guide's own lookup, not a new one
  Scenario: Hands over to the notices guide
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the payments of "GA-3" in "Distribution 2" are marked completed
    And the model will load the guide "notices_not_sent"
    And the model will ask why the distribution notice of "GA-3" in "Distribution 2" was not sent
    And the model will answer "Ankit Das's distribution notice has not been sent: the distribution is not approved."
    When Meera asks the Support Assistant "Why didn't Ankit get the distribution email?"
    Then the Support Assistant answers "the distribution is not approved"
    And the lookup "load_skill" returned "Notices not sent"
    And the lookup "explain_notice_status" returned "the distribution is not approved"
    And the lookup "explain_notice_status" returned "Ankit Das"

  # H14 — Happy path: carry is an account entry a fee line picks up, so the allocation runs guide answers it
  Scenario: Hands over to the allocation runs guide
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will load the guide "distributions"
    And the model will load the guide "allocation_runs"
    And the model will answer "Carry comes into a distribution as an account entry; the allocation run explains its amount."
    When Meera asks the Support Assistant "Why is the carry on Distribution 2 ₹4,00,000?"
    Then the lookup "load_skill" returned "Capital distributions — from payments to units"
    And the lookup "load_skill" returned "Allocation runs — how to troubleshoot them"
    And the lookup "load_skill" returned "load_skill allocation_runs"

  # E14 — Edge case: a commitment with a 0% share gets 0.00% of each total: no amounts, and the lookup says why
  Scenario: Zero share
    Given Golden Angels Fund I has the folios:
      | folio | investor    | committed | close       | unit_type | currency | kyc      |
      | GA-6  | Neha Kapoor | 0         | First Close | Class A   |          | verified |
    And the stored percentage of folio "GA-6" is "0"
    And the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will explain the payment of "Neha" in "Distribution 2"
    When Meera asks the Support Assistant "Why does GA-6 get nothing?"
    Then the payment was explained as "breakdown"
    And the payment has no lines at all
    And the net payable is "0" rupees
    And the payment explanation says "The commitment's share was 0%"

  # E15 — Edge case: 1/7 of ₹1,00,00,000 is ₹14,28,571.43; the stored 14.29% would give ₹14,29,000, and the lookup never multiplies
  Scenario: Rounded percentage
    Given the stored percentage of folio "GA-1" is "14.2857142857"
    And the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will explain the payment of "Ravi" in "Distribution 2"
    When Meera asks the Support Assistant "14.29% of ₹1 Cr is ₹14,29,000, so why ₹14,28,571.43?"
    Then the payment is worked out as:
      | label                                                    | amount     |
      | Income: 14.2857142857% of ₹10,000,000.00 (Commitment Percentage on | 1428571.43 |
    And the payment explanation does not say "14,29,000"

  # E16 — Edge case: an Investable Capital Percentage basis: Ravi has an entry of 42%; the entry used is stored (D-G1)
  Scenario: Investable capital percentage basis
    Given the folios hold these ledger entries:
      | folio | name                          | amount | date       | entry_type         |
      | GA-1  | Investable Capital Percentage | 42     | 2026-11-30 | Investable Capital |
    And the distribution "Distribution 2" of "basis=icp;fees=TDS:Tax" was made
    And the model will explain the payment of "Ravi" in "Distribution 2"
    When Meera asks the Support Assistant "Why 42%, not 40%?"
    Then the payment is worked out as:
      | label                                                                                | amount  |
      | Income: 42% of ₹10,000,000.00 (Investable Capital Percentage entry of     | 4200000 |
    And the payment explanation says "The share is the Investable Capital Percentage entry of"

  # E17 — Edge case: an Upload distribution: the amount came from the sheet, and no percentage is shown as the basis
  Scenario: Uploaded amount
    Given the distribution "Distribution 3" of "basis=upload" was made
    And "GA-1" was uploaded for "5000000" rupees of income in "Distribution 3"
    And the model will explain the payment of "Ravi" in "Distribution 3"
    When Meera asks the Support Assistant "Why ₹50,00,000?"
    Then the payment was explained as "uploaded"
    And the payment is worked out as:
      | label                                | amount  |
      | Income (uploaded for this folio)     | 5000000 |
    And the payment explanation says "/import_uploads/"
    And the payment explanation says "The amounts came from a payment upload"
    And the payment explanation does not say "percentage as stored"
    And the payment explanation does not say "40.00%"

  # E18 — Edge case: a payment from before the distribution kept its totals: only the payment's own figures
  Scenario: Older distribution
    Given the distribution "Distribution 5" of "income=0;fvr=0;generate=off" was made
    And "GA-1" has an older payment of "707645" rupees in "Distribution 5"
    And the model will explain the payment of "Ravi" in "Distribution 5"
    When Meera asks the Support Assistant "Why this amount?"
    Then the payment was explained as "stored_only"
    And the payment is worked out as:
      | label                | amount |
      | Income (as stored)   | 707645 |
    And the payment explanation says "older than its current layout"

  # E19 — Edge case: Kiran's folio is in dollars: net in rupees, and the amount in dollars at the rate
  Scenario: Folio in another currency
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will explain the payment of "Kiran" in "Distribution 2"
    When Meera asks the Support Assistant "Why is Kiran's amount in dollars?"
    Then the net payable is "3250000" rupees
    And the payment explanation gives the folio amount "39000" dollars at the rate "1 INR = 0.012 USD"

  # E20 — Edge case: Ravi holds two folios: the lookup asks which one, with no amounts
  Scenario: Two folios of one investor
    Given "Ravi Shah" also holds "GA-7" of "1000000" rupees in "First Close"
    And the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will explain the payment of "Ravi" in "Distribution 2"
    When Meera asks the Support Assistant "Why does Ravi get this?"
    Then the payment explanation offers the folios "GA-1, GA-7"
    And the payment explanation does not say "net_payable"

  # E21 — Edge case: nobody by that name: the names it may have meant
  Scenario: Unknown name
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will explain the payment of "Rahul" in "Distribution 2"
    When Meera asks the Support Assistant "Why does Rahul get this?"
    Then the payment explanation names no investor, the closest names being "Ravi Shah, Ankit Das"

  # E22 — Edge case: Priya joined after: Ravi's stored 40% stays; today's is 30.77% and nothing shares it out again
  Scenario: Share did not change
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And "Priya Nair" joined the fund after the distribution with folio "GA-5", committing "3000000" rupees
    And the model will explain the payment of "Ravi" in "Distribution 2"
    When Meera asks the Support Assistant "Why didn't Ravi's share change when Priya joined?"
    Then the percentage moved from "40.00%" to "30.77%" since
    And the payment explanation says "Nothing works an existing distribution out again"

  # E23 — Edge case: Meera changed Ravi's income by hand: who, when, from what
  Scenario: Edited by hand
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And Meera changed the income of the payment of "GA-1" in "Distribution 2" to "3800000" rupees
    And the model will explain the payment of "Ravi" in "Distribution 2"
    When Meera asks the Support Assistant "Why ₹50,00,000?"
    Then the payment was edited by "Meera Iyer" from "4000000" to "3800000" rupees
    And the net payable is "5000000" rupees

  # E24 — Edge case: a Display Only line is shown on the notice and changes nothing in the net
  Scenario: Display only line
    Given the folios hold these ledger entries:
      | folio | name              | amount | date       | entry_type |
      | GA-1  | Gross-up (info)   | 100000 | 2026-12-31 | Income     |
    And the distribution "Distribution 2" of "fees=TDS:Tax|Gross-up (info):Display Only" was made
    And the model will explain the payment of "Ravi" in "Distribution 2"
    When Meera asks the Support Assistant "What is the Gross-up line?"
    Then the payment is worked out as:
      | label                                    | amount |
      | Gross-up (info) (Display Only,           | 100000 |
    And the payment explanation says "shown on the notice, not deducted"
    And the net payable is "5200000" rupees

  # E25 — Edge case: a transferred payment: the transfer note and the payment it came from
  Scenario: Transferred
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the payment of "GA-3" in "Distribution 2" was split off the payment of "GA-1"
    And the model will explain the payment of "Ankit" in "Distribution 2"
    When Meera asks the Support Assistant "Why does Ankit have a payment that looks like Ravi's?"
    Then the payment was explained as "transferred"
    And the payment explanation says "Transfer from GA-1 to GA-3"
    And the payment explanation says "original_payment_link"

  # E26 — Edge case: "he only got half": a payment is completed or not, never part paid
  Scenario: Paid half
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And the model will explain the payment of "Ravi" in "Distribution 2"
    When Meera asks the Support Assistant "Ravi says he only got half"
    Then the payment is marked completed on "2026-12-15"
    And the payment explanation says "either marked completed or not; CapHive does not record part payments"
    And the net payable is "5200000" rupees

  # ── Why an investor has no payment ────────────────────────────────────────────

  # E27 — Edge case: Ravi's payment was deleted: when, and by whom
  Scenario: Deleted payment
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And Meera deleted the payment of "GA-1" in "Distribution 2"
    And the model will ask why "Ravi" has no payment in "Distribution 2"
    When Meera asks the Support Assistant "Why isn't Ravi in Distribution 2?"
    Then the reason there is no payment is "deleted"
    And the reason for no payment says "was deleted on"
    And the reason for no payment says "by Meera Iyer"

  # E28 — Edge case: payments are not generated for this distribution: they are uploaded
  Scenario: Generation switched off
    Given the distribution "Distribution 3" of "generate=off" was made
    And the model will ask why "Ravi" has no payment in "Distribution 3"
    When Meera asks the Support Assistant "Why is nobody in Distribution 3?"
    Then the reason there is no payment is "not_uploaded"
    And the reason for no payment says "are uploaded"
    And the reason for no payment says "Upload Payments"

  # E29 — Edge case: an Upload distribution: Ravi was uploaded, Ankit was not in the sheet
  Scenario: Not in the upload
    Given the distribution "Distribution 3" of "basis=upload" was made
    And "GA-1" was uploaded for "5000000" rupees of income in "Distribution 3"
    And the model will ask why "Ankit" has no payment in "Distribution 3"
    When Meera asks the Support Assistant "Why isn't Ankit in Distribution 3?"
    Then the reason there is no payment is "not_uploaded"

  # E30 — Edge case: Kiran's folio is in dollars and nobody entered a rupee-dollar rate for the date
  Scenario: Missing exchange rate
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the payment of "GA-4" in "Distribution 2" was never made
    And Golden Angels has no exchange rates left
    And the model will ask why "Kiran" has no payment in "Distribution 2"
    When Meera asks the Support Assistant "Why isn't Kiran in Distribution 2?"
    Then the reason there is no payment is "missing_rate"
    And the reason for no payment says "no exchange rate from INR to USD on"
    And the reason for no payment says "Add the INR to USD exchange rate"

  # E31 — Edge case: nothing else applies: the errors went to whoever created it, and are not kept
  Scenario: Not generated, reason unknown
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the payment of "GA-3" in "Distribution 2" was never made
    And the model will ask why "Ankit" has no payment in "Distribution 2"
    When Meera asks the Support Assistant "Why isn't Ankit in Distribution 2?"
    Then the reason there is no payment is "not_generated"
    And the reason for no payment says "they are not kept"

  # E32 — Edge case: an evergreen settlement pays only those who redeemed on the dealing date
  Scenario: Evergreen redemption
    Given the distribution "Distribution 4" of "fees=TDS:Tax" was made
    And the payment of "GA-1" in "Distribution 4" was never made
    And the distribution "Distribution 4" was made by a dealing date
    And the model will ask why "Ravi" has no payment in "Distribution 4"
    When Meera asks the Support Assistant "Why isn't Ravi in Distribution 4?"
    Then the reason there is no payment is "evergreen_redemption"
    And the reason for no payment says "only investors who redeemed on that dealing date are paid"

  # X2 — Not allowed: Blue Peak's payment, asked for by its id, reads as missing
  Scenario: Another firm's payment
    Given Blue Peak Capital has the fund "BP Fund I" with the distribution "BP Distribution 1" and a payment for folio "BP-1"
    And the model will explain and ask the units of Blue Peak's payment by its id
    When Meera asks the Support Assistant "Explain payment of BP-1"
    Then the lookup "explain_distribution_payment" returned "not found or no access"
    And the lookup "why_no_units_redeemed" returned "not found or no access"
