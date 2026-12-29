# add-jarvis-console (Phase 5) — the figure check understands what people SAY: number words, "point", "and a half", lakh / crore,
# Hindi, and "about". Business rules: openspec/changes/add-jarvis-console/business-rules.md § 6 (H113, E152–E160).
# Gemini is never called: the browser's turn report is posted directly.
@jarvis @ai @rack_test
Feature: Jarvis figure check

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera has started Jarvis

  # H113 — Happy path: a hedged figure in words matches within the stated precision; the note says what it matched
  Scenario: Number words with approximately
    Given Meera's turn 2 had a lookup "fc_1" with the figures "3746000000"
    When the browser reports turn 2 spoken "It is approximately three hundred seventy-five crore rupees"
    Then Jarvis answers 201
    And Meera's turn 2 has the figure check "ok"
    And the figure note of turn 2 for "three hundred seventy five crore" is matched to 3746000000

  # E156 — Edge case: a decimal in words
  Scenario: Decimal in words
    Given Meera's turn 1 had a lookup "fc_1" with the figures "42000000"
    When the browser reports turn 1 spoken "That is four point two crore"
    Then Meera's turn 1 has the figure check "ok"

  # E158 — Edge case: small plain numbers and years are not money
  Scenario: Not money
    Given Meera's turn 1 had a lookup "fc_1" with the figures "7"
    When the browser reports turn 1 spoken "seven investors, in twenty twenty-six"
    Then Meera's turn 1 has the figure check "none"
    And Meera's turn 1 has no figure notes

  # E160 — Edge case: a Hindi hedge
  Scenario: Hindi hedge
    Given Meera's turn 1 had a lookup "fc_1" with the figures "3746000000"
    When the browser reports turn 1 spoken "लगभग 375 करोड़ रुपये"
    Then Meera's turn 1 has the figure check "ok"

  # E152 — Edge case: lakh and thousand said together
  Scenario: Compound Indian amount
    Given Meera's turn 1 had a lookup "fc_1" with the figures "750000"
    When the browser reports turn 1 spoken "seven lakh fifty thousand rupees"
    Then Meera's turn 1 has the figure check "ok"

  # E157 — Edge case: a fraction
  Scenario: One and a half crore
    Given Meera's turn 1 had a lookup "fc_1" with the figures "15000000"
    When the browser reports turn 1 spoken "one and a half crore"
    Then Meera's turn 1 has the figure check "ok"

  # E153 — Edge case: a rounded figure without a hedge is 7% off
  Scenario: Rounded figure without a hedge
    Given Meera's turn 1 had a lookup "fc_1" with the figures "43000000"
    When the browser reports turn 1 spoken "It is four crore"
    Then Meera's turn 1 has the figure check "mismatch"

  # E154, E155 — Edge case: "about" widens the tolerance to half the unit stated, no wider
  Scenario Outline: Rounded figure with a hedge
    Given Meera's turn 1 had a lookup "fc_1" with the figures "<known>"
    When the browser reports turn 1 spoken "<said>"
    Then Meera's turn 1 has the figure check "<check>"

    Examples:
      | known    | said                    | check    |
      | 43000000 | It is about four crore  | ok       |
      | 42600000 | It is about 4.2 crore   | mismatch |

  # E159 — Edge case: one right and one wrong figure; the notes say which
  Scenario: Spoken figure differs from looked-up figure
    Given Meera's turn 1 had a lookup "fc_1" with the figures "42000000"
    When the browser reports turn 1 spoken "4.2 crore outstanding, 5.1 crore called"
    Then Meera's turn 1 has the figure check "mismatch"
    And the figure note of turn 1 for "4.2 crore" is hedged "false" and found "true"
    And the figure note of turn 1 for "5.1 crore" is hedged "false" and found "false"
