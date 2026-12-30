# "IO to SPV": create, freeze and undo (openspec/changes/us-spv-vehicle-and-conversion, phase 3).
@funds
Feature: IO to SPV creation

  Background:
    Given I am the admin of an SPV firm
    And the SPV template "US co-invest" without a source fund
    And the opportunity "Northstar Robotics" with allocations locked
    And the three approved and allocated expressions of interest

  Scenario: H6 the SPV is created with one commitment per allocation
    When I create the SPV from the opportunity
    Then the SPV has 3 commitments numbered "F-0001" to "F-0003" in unit class "Member" dated today
    And every investor of the SPV has access to it

  Scenario: H7 existing investors and KYCs are reused
    Given the SPV investor "Lena" has a verified KYC
    And an RM sent the expression of interest of "Cedar" with the client's KYC
    When I create the SPV from the opportunity
    Then the commitments reuse those investors and KYCs

  Scenario: H8 undo removes the SPV and keeps the investors
    Given the SPV has been created from the opportunity
    When I undo the SPV creation
    Then the SPV creation is undone
    And the investors and KYCs are kept and the opportunity can be edited again

  Scenario: H9 an SPV can be created again after undo
    Given the SPV has been created from the opportunity
    When I undo the SPV creation
    Then the SPV creation is undone
    When I create the SPV from the opportunity
    Then a new SPV exists with the same investors

  Scenario: H10 the commitment date can be edited later
    Given the SPV has been created from the opportunity
    When I change the commitment date of "F-0001" to yesterday
    Then the commitment "F-0001" is dated yesterday

  Scenario: E12 a repeated confirm makes one SPV
    When the confirm is submitted twice
    Then there is one SPV with 3 commitments

  Scenario: E13 the job running twice creates nothing new
    Given the SPV has been created from the opportunity
    When the creation job runs again
    Then there is one SPV with 3 commitments

  Scenario: E14 an investor without KYC gets a commitment without one
    When I create the SPV from the opportunity
    Then the commitment of "Cedar" has no KYC and no KYC was made

  Scenario: H16, E26 each investor is told once what to do next
    Given the SPV investor "Lena" has a verified KYC
    And a second expression of interest from "Harbor" allocated 30000
    When I create the SPV from the opportunity
    Then "Harbor, Lena, Cedar" are each told once of their commitment in the new SPV
    And the notice of "Lena" opens her KYC
    When the member notice jobs run again
    Then "Harbor, Lena, Cedar" are each told once of their commitment in the new SPV

  Scenario: E27 a member with no login is listed and can be invited
    Given the investor "Cedar" has no login
    When I create the SPV from the opportunity
    Then only "Cedar" is listed as a member with no login
    When I invite "cedar.contact@example.com" for the member "Cedar"
    Then "Cedar" has the login "cedar.contact@example.com" and is no longer listed

  # An advisor's login is not the member's. One whose own firm is the member is that firm's ordinary contact
  Scenario: E27 a member whose only login is their advisor's is listed
    Given only the advisor "priya@wealthwise.example" has a login for the investor "Cedar"
    And the contact of the investor "Lena" is an advisor at that firm
    When I create the SPV from the opportunity
    Then only "Cedar" is listed as a member with no login
    And the reason for "Cedar" is "Only their advisor has a login"
    When I invite "cedar.contact@example.com" for the member "Cedar"
    Then "Cedar" has the login "cedar.contact@example.com" and is no longer listed

  Scenario: H16 a member added to an SPV by hand is told, a member of an ordinary fund is not
    Given the SPV has been created from the opportunity
    When "Dune" is added by hand to the new SPV and to an ordinary fund
    Then "Harbor, Lena, Cedar, Dune" are each told once of their commitment in the new SPV

  Scenario: E16 an SPV deleted by support unfreezes the opportunity
    Given the SPV has been created from the opportunity
    When support deletes the SPV fund
    Then the opportunity can be previewed again

  Scenario: E17 undo removes an unpaid capital call
    Given the SPV has been created from the opportunity
    And a capital call on the SPV with nothing paid
    When I undo the SPV creation
    Then the SPV creation is undone
    And the call and its remittances are removed

  Scenario: X14 a blocker that appears after the preview refuses the creation
    When I open the preview and the allocations are then unlocked
    And I confirm the SPV
    Then the preview is blocked with "Lock allocations on this opportunity before creating the SPV."
    And there are 0 SPV funds

  Scenario: X15 one rejected commitment saves nothing
    Given a commitment rule that rejects amounts above 150000
    When I confirm the SPV from the preview
    Then no SPV was saved and the status page names "Lena"

  Scenario: X16 expressions of interest are frozen
    Given the SPV has been created from the opportunity
    Then every change to an expression of interest is refused

  Scenario: X17 the opportunity is frozen
    Given the SPV has been created from the opportunity
    Then running allocation, unlocking and deleting the opportunity are refused

  Scenario: X18 undo is refused once money is received
    Given the SPV has been created from the opportunity
    And one payment is recorded against a capital call of the SPV
    When I undo the SPV creation
    Then the undo is refused with "Money has been received, so this SPV cannot be undone."

  Scenario: X19 undo is refused when records were added by hand
    Given the SPV has been created from the opportunity
    And a commitment added to the SPV by hand
    When I undo the SPV creation
    Then the undo is refused with "This SPV has units, ledger entries, distributions or commitments added by hand, so it cannot be undone."

  Scenario: X20 undo is refused once a document is signed
    Given the SPV has been created from the opportunity
    And a document of the SPV has been signed
    When I undo the SPV creation
    Then the undo is refused with "A document has been signed, so this SPV cannot be undone."

  Scenario Outline: X25, X26 undo is refused once anyone has signed anything for the SPV
    Given the SPV has been created from the opportunity
    And <signed>
    When I undo the SPV creation
    Then the undo is refused with "A document has been signed, so this SPV cannot be undone."

    Examples:
      | signed                                                                |
      | one of the two signers of a "commitment" document of the SPV has signed |
      | one of the two signers of a "fund" document of the SPV has signed       |
      | one of the two signers of a "remittance" document of the SPV has signed |
      | a signed copy is filed on the SPV                                     |

  Scenario: E21 a document only sent for signature does not stop undo
    Given the SPV has been created from the opportunity
    And a commitment document of the SPV is sent for signature but not signed
    When I undo the SPV creation
    Then the SPV creation is undone

  Scenario: X27 undo is refused when a remittance shows money collected without a payment
    Given the SPV has been created from the opportunity
    And a remittance of the SPV shows money collected but not verified
    When I undo the SPV creation
    Then the undo is refused with "Money has been received, so this SPV cannot be undone."

  # X28 — Error case: the SEC or a state may already hold a record of the SPV
  Scenario Outline: X28 undo is refused once the first sale is confirmed or a filing was made
    Given the SPV has been created from the opportunity
    And <filed>
    When I undo the SPV creation
    Then the undo is refused with "The first sale is confirmed or a filing has been made, so this SPV cannot be undone."

    Examples:
      | filed                                              |
      | the first sale of the new SPV is confirmed         |
      | proof of the Form D of the new SPV was uploaded    |
      | the Form D of the new SPV was found on the SEC site |

  # E25 — Edge case: a filing that is only owed goes with the SPV
  Scenario: E25 a filing that is only owed does not stop undo
    Given the SPV has been created from the opportunity
    And the new SPV owes a Form D
    When I undo the SPV creation
    Then the SPV creation is undone
