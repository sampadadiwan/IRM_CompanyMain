@funds
Feature: Approvals
  Every request that needs a second person is in one list, and shows what it would change before anyone decides.
  Worked examples: openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 2)

  Background:
    Given the Horizon compliance setup
    And the nightly compliance run happens on "2026-12-26"

  # H5 — Happy path: one waiting request of each kind, longest wait first
  @javascript
  Scenario: H5 All six kinds listed
    Given "Meera" asked for each of the six kinds of change
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    Then Approvals lists "Explanation, Limit change, Disable check, Detach pack, Classification, Early version"

  # H6 — Happy path: a stricter limit is approved from the list and applies from the next run
  @javascript
  Scenario: H6 Approve a limit change
    Given "Meera" asked to change the limit of "Single-investee concentration" on "Horizon Growth Fund I" to 20
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Limit change" request
    And I approve it
    Then Approvals says "Request approved. Meera Test has been told."
    And "Horizon Growth Fund I" runs "Single-investee concentration" at a limit of 20

  # H7 — Happy path: a detach is rejected with a reason; the pack stays and Meera sees why
  @javascript
  Scenario: H7 Reject with a reason
    Given "Meera" asked to detach the SEBI pack from "Horizon Growth Fund I"
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Detach pack" request
    And I reject it because "Audit in March"
    Then Approvals says "Request rejected. Meera Test has been told."
    And "Horizon Growth Fund I" still carries the SEBI pack
    And "Meera" got the compliance notice "Your detach request was rejected: Audit in March"

  # H8 — Happy path: Acme at ₹65.00 cr is 24.07%; at a 20% limit the fund would breach
  @javascript
  Scenario: H8 Effect shown first
    Given "Acme Foods" costs ₹65.0 cr
    And the nightly compliance run happens on "2026-12-27"
    And "Meera" asked to change the limit of "Single-investee concentration" on "Horizon Growth Fund I" to 20
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Limit change" request
    Then the review shows "25.00% → 20.00%"
    And the review shows "This fund would breach: 24.07% > 20.00%"
    And the review shows "₹11.00 cr over: ₹65.00 cr − ₹54.00 cr"

  # H9 — Happy path: the notice opens the request itself
  @javascript
  Scenario: H9 Notice opens the request
    Given "Meera" asked to detach the SEBI pack from "Horizon Growth Fund I"
    And I am signed in to compliance as "Rahul"
    When I open my notice "Detach request from Meera Test needs approval"
    Then the review shows "Attached → Detached"
    When I approve it
    Then the "Detach pack" request is decided on its page as "Approved"

  # E17 — Edge case: the only approver may approve their own request, and is told how it is labelled
  @javascript
  Scenario: E17 Only approver
    Given "Rahul" is the only approver of Horizon
    And "Rahul" can also ask for changes
    And "Rahul" asked to detach the SEBI pack from "Horizon Growth Fund I"
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Detach pack" request
    Then the review shows "your approval is labelled Self-approved"
    When I approve it
    Then Approvals says "Request approved"
    And the latest request is labelled "Self-approved — single approver"

  # E18 — Edge case: a classification request names the checks that start and stop
  @javascript
  Scenario: E18 Classification effect
    Given "Meera" asked to classify "Horizon Growth Fund I" as "Category III"
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Classification" request
    Then the review shows "Category II → Category III"
    And the review shows "Single-investee concentration (Category III)"
    And the review shows "3 checks stop"

  # E19 — Edge case: the breach clears while the explanation waits → withdrawn, and the maker is told
  Scenario: E19 Breach cleared while waiting
    Given "Meera" asked to accept the "Single-investee concentration" breach
    And "Acme Foods" costs ₹50.0 cr
    When the nightly compliance run happens on "2026-12-27"
    Then the "Explanation" request is "dropped"
    And "Meera" got the compliance notice "Your explanation request is no longer needed"

  # E20 — Edge case: the pack is detached while a limit change waits → the limit change is withdrawn
  Scenario: E20 Pack detached while waiting
    Given "Meera" asked to change the limit of "Single-investee concentration" on "Horizon Growth Fund I" to 20
    And "Meera" asked to detach the SEBI pack from "Horizon Growth Fund I"
    When "Rahul" approves the latest request
    Then the "Limit change" request is "dropped"
    And "Meera" got the compliance notice "Your override request is no longer needed"

  # E21 — Edge case: the person who asked sees who decides, and no buttons
  @javascript
  Scenario: E21 Requester's own view
    Given "Arjun" asked to detach the SEBI pack from "Horizon Growth Fund I"
    And I am signed in to compliance as "Arjun"
    When I open Approvals
    Then Approvals says "Waiting for"
    When I open the "Detach pack" request by its link
    Then there is nothing for me to approve

  # E22 — Edge case: a second approval changes nothing
  @javascript
  Scenario: E22 Double click
    Given "Meera" asked to change the limit of "Single-investee concentration" on "Horizon Growth Fund I" to 20
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Limit change" request
    And I approve it
    Then Approvals says "Request approved"
    When I send the approval of the "Limit change" request again
    Then Approvals says "Already decided"
    And "Meera" got 1 notice containing "Your override request was approved"

  # E23 — Edge case: the fund has never run, so the effect isn't known and the popup says so
  @javascript
  Scenario: E23 No result yet
    Given "Horizon Seed Fund" carries "SEBI — AIF" as "Category II"
    And "Meera" asked to change the limit of "Single-investee concentration" on "Horizon Seed Fund" to 20
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Limit change" request
    Then the review shows "No result yet, so the effect isn’t known"

  # E54 — Edge case: a run adds Arun while the review shows only Kavya → look again
  @javascript
  Scenario: E54 Names changed while reviewing
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-27"
    And "Meera" asked to accept the "Minimum investment per investor" breach
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Explanation" request
    Then the review shows "You accept 1 name"
    Given "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-28"
    When I approve it
    Then the review is refused with "The names have changed. Look again"
    And the "Explanation" request is "pending"

  # X3 — Error case: rejecting without a reason is refused
  @javascript
  Scenario: X3 Reject without a reason
    Given "Meera" asked to detach the SEBI pack from "Horizon Growth Fund I"
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Detach pack" request
    And I reject it because ""
    Then the review is refused with "Say why you are rejecting this"

  # X4 — Error case: the breach closed while the review was open
  @javascript
  Scenario: X4 Approve after the breach closed
    Given "Meera" asked to accept the "Single-investee concentration" breach
    And I am signed in to compliance as "Rahul"
    When I open Approvals
    And I review the "Explanation" request
    Given "Acme Foods" costs ₹50.0 cr
    And the nightly compliance run happens on "2026-12-27"
    When I approve it
    Then Approvals says "No longer needed"
    And the "Single-investee concentration" item on "Horizon Growth Fund I" is closed as "Cleared by data"

  # X5 — Error case: a classification the pack does not have
  @javascript
  Scenario: X5 Unknown classification
    Given I am signed in to compliance as "Meera"
    When I ask for the classification "Category 9" by a direct request
    Then Approvals says "Choose a classification from this pack"

  # X6 — Error case: Meera is an approver too, but others can decide her request
  @javascript
  Scenario: X6 Own request, others can approve
    Given "Meera" asked to detach the SEBI pack from "Horizon Growth Fund I"
    And I am signed in to compliance as "Meera"
    When I send the approval of the "Detach pack" request again
    Then Approvals says "Another approver must approve your request"
    And the "Detach pack" request is "pending"
