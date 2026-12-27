@funds @debt @loan_describe
Feature: Describe a loan in words
  A loan's first terms are filled in from a description or a term sheet, checked by code, corrected in words, and used only when a person says so.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And the Loan Setup agent is on
    And I am working on loans as Meera

  # H41
  Scenario: H41 A described loan becomes terms with their sentences and open questions
    Given the AI reads the bespoke NCD
    When I describe the bespoke NCD in words
    Then the draft shows these terms:
      | Term                            | Value               | Where from |
      | Loan amount                     | ₹10,00,00,000.00    | Sentence 1 |
      | First lent on                   | 01/04/2026          | Sentence 1 |
      | Matures on                      | 01/04/2029          | Sentence 1 |
      | Rate a year                     | 12%                 | Sentence 2 |
      | Interest added to the loan (PIK) | 4%                 | Sentence 2 |
      | Rate changes                    | 13% from 01/04/2028 | Sentence 4 |
      | No payments until               | 01/10/2026          | Sentence 3 |
    And 3 questions are open
    And sentence 2 is marked "Used: rate type, rate a year"
    And sentence 6 is marked "Not modelled: no effect on the payments"
    And the agent's own model was asked
    And the loan's terms are still empty

  # H42
  Scenario Outline: H42 A <kind> term sheet is read, quoted and kept with the loan
    Given the AI reads the bespoke NCD
    When I upload the bespoke NCD as a <kind> term sheet
    Then the draft shows these terms:
      | Term              | Value      | Where from |
      | No payments until | 01/10/2026 | <source>   |
    And the term sheet is one of the loan's documents

    Examples:
      | kind | source                                                 |
      | pdf  | Sentence 3 Page 2: “Six-month interest moratorium.” |
      | docx | Sentence 3                                             |

  # H43, and the described terms go into the form and nowhere else
  Scenario: H43 An answer settles the payments, and the terms fill the form
    Given the AI reads the bespoke NCD
    When I describe the bespoke NCD in words
    And I settle the bespoke NCD: waived, charged on what is still owed, equal instalments
    Then the described payment on "01/01/2027" is "₹30,60,300.00"
    When I use the described terms
    Then the terms form holds the described terms

  # H44
  Scenario: H44 A known first payment finds the reading that gives it
    Given the AI reads the bespoke NCD with everything settled
    And the AI will suggest charging interest on the full loan amount
    When I describe the bespoke NCD in words
    And I say the "First payment" should be "3000000"
    Then the change shows:
      | What                   | Before             | After                |
      | Interest is charged on | What is still owed | The full loan amount |
      | Payment on 01/01/2027  | ₹30,60,300.00      | ₹30,00,000.00        |
    And no change has been made to "01/01/2027", still "₹30,60,300.00"
    When I accept the change
    Then the described payment on "01/01/2027" is "₹30,00,000.00"
    And the page says "Matches"

  # H45
  Scenario: H45 A correction in words changes only what it names
    Given the AI reads the bespoke NCD with everything settled
    And the AI will suggest a 5% PIK rate from the step-up
    When I describe the bespoke NCD in words
    And I tell CapHive "The step-up applies to PIK too"
    Then the change is only to "Rate changes"
    And the change shows:
      | What         | Before              | After                       |
      | Rate changes | 13% from 01/04/2028 | 13%, PIK 5% from 01/04/2028 |
    When I accept the change
    Then the draft shows these terms:
      | Term                             | Value                       | Where from                    |
      | Rate changes                     | 13%, PIK 5% from 01/04/2028 | Sentence 4, your correction |
      | Interest added to the loan (PIK) | 4%                          | Sentence 2                    |

  # H46
  Scenario: H46 Undo puts back the round before and keeps the history
    Given the AI reads the bespoke NCD with everything settled
    And the AI will suggest charging interest on the full loan amount
    When I describe the bespoke NCD in words
    And I say the "First payment" should be "3000000"
    And I accept the change
    And I undo the last change
    Then the described payment on "01/01/2027" is "₹30,60,300.00"
    And the history lists 2 steps, one of them undone

  # E37
  Scenario: E37 A scanned file can't be read
    When I upload a scanned term sheet
    Then the page says "We couldn't read this file. Paste the text, or type the terms"
    And the loan's terms are still empty

  # E38
  Scenario: E38 A sentence that changes the payments but isn't modelled marks the loan
    Given the AI says insurance proceeds change the payments
    When I describe the bespoke NCD in words, adding "Holder shares insurance proceeds."
    Then sentence 7 is marked "Not modelled: changes the payments"
    When I use the described terms
    Then the loan is marked Partly modelled on every screen

  # E39
  Scenario: E39 A term typed by a person changes only when they agree
    Given the AI reads the bespoke NCD with everything settled
    And the AI will suggest a rate of 12.0% and monthly payments
    When I describe the bespoke NCD in words
    And I type "13.5" as the rate
    And I tell CapHive "Interest is 12% and paid every month"
    Then the page says "You set this to 13.5%. Change it?"
    When I accept the rest of the change
    Then the draft shows these terms:
      | Term             | Value       |
      | Rate a year      | 13.5%       |
      | Interest is paid | Every month |

  # E40
  Scenario: E40 Two readings that give the figure are both offered
    Given the AI reads the bespoke NCD with everything settled
    And the AI will suggest two readings that give the same first payment
    When I describe the bespoke NCD in words
    And I say the "First payment" should be "3000000"
    Then 2 readings are offered and none is chosen
    And reading 1 gives "₹30,00,000.00" on "01/01/2027"
    And reading 2 gives "₹30,00,000.00" on "01/01/2027"
    And reading 1 gives "₹30,00,000.00" on "01/07/2027"
    And reading 2 gives "₹30,30,000.00" on "01/07/2027"

  # E41
  Scenario: E41 A change made from an older page is refused
    Given the AI reads the bespoke NCD with everything settled
    And the AI will suggest charging interest on the full loan amount
    When I describe the bespoke NCD in words
    And I say the "First payment" should be "3000000"
    And Anita changes the rate to "11" while I look at the page
    And I accept the change on my older page
    Then the page says "These terms changed since you opened them"
    And the draft shows these terms:
      | Term                   | Value              |
      | Rate a year            | 11%                |
      | Interest is charged on | What is still owed |

  # E42
  Scenario: E42 The terms can't be used while something is open
    Given the AI reads the bespoke NCD with one question and one assumption
    When I describe the bespoke NCD in words
    Then I can't use the terms yet: "answer 1 question and confirm 1 assumption"
    And using the terms by direct request is refused
    When I answer "ask-moratorium.treatment" with "Waived"
    Then I can't use the terms yet: "confirm 1 assumption"
    When I confirm the assumption
    And I use the described terms
    Then the terms form holds the described terms

  # X27
  Scenario: X27 A figure no reading gives changes nothing
    Given the AI reads the bespoke NCD with everything settled
    And the AI will suggest charging interest on the full loan amount
    When I describe the bespoke NCD in words
    And I say the "First payment" should be "4100000"
    Then the page says "No reading of these terms gives ₹41,00,000.00. Nothing was changed"
    And no change is proposed
    And the described payment on "01/01/2027" is "₹30,60,300.00"

  # X29
  Scenario: X29 A term no sentence states is left out and listed
    Given the AI also gives an upfront fee that no sentence states
    When I describe the bespoke NCD in words
    Then the page says "Upfront fee: ₹5,00,000.00"
    And the described terms have no "Upfront fee"

  # X31
  Scenario: X31 When the AI fails the description is kept and nothing else changes
    Given the AI does not answer in time
    When I describe the bespoke NCD in words
    Then the page says "Drafting didn't work. Your description is saved"
    And the page says "Holder may nominate one director."
    And the loan's terms are still empty
    And the description is absent from the logs and scrubbed from a development copy

  # X32
  Scenario: X32 The hourly limit is said before anything is sent
    Given the AI reads the bespoke NCD with everything settled
    When I describe the bespoke NCD in words
    And Meera has used 30 AI rounds this hour
    And I tell CapHive "The rate is 11%"
    Then the page says "You've reached the limit for now. Try again in an hour, or type the terms"
    And the AI was asked 1 time

  Scenario: The page stays within its query budget however long the history
    Given the AI reads the bespoke NCD with everything settled
    When I describe the bespoke NCD in words
    And I count the queries of the described loan
    And 12 more corrections were made
    Then the page needs no more queries than before
    And "describe" ran at most 25 queries
