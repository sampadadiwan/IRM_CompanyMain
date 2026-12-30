# A capital call of an SPV warns when a member has not signed their agreement. It never blocks the call.
# IDs: openspec/changes/us-spv-vehicle-and-conversion/business-rules.md section 5
@funds @us_spv
Feature: Capital calls and members of an SPV who have not signed

  Background:
    Given Juniper Ventures runs the US SPV "Northstar SPV I"
    And "Maya Chen" is an individual investor with a KYC
    And "J. Romero" is an individual investor with a KYC
    And "Lee Park" is an individual investor with a KYC

  # H18, E29 — Happy path: signed online or on paper both count; the others are named, with where to follow up
  Scenario: H18 the members who have not signed are listed, and the call can still be made
    Given an approved call of "Northstar SPV I" with "Maya Chen", "J. Romero" and "Lee Park"
    And the agreement of "Maya Chen" was signed online
    And the agreement of "Lee Park" was signed on paper and uploaded
    When I start a new call of "Northstar SPV I"
    Then only "J. Romero" is listed as not having signed: "No agreement sent for signature"
    And the call form can still be filled in
    When I open the call
    Then only "J. Romero" is listed as not having signed: "No agreement sent for signature"
    And the list opens the commitment of "J. Romero"

  # E30 — Edge case: one of two signers has signed
  Scenario: E30 a partly signed agreement is not signed
    Given an approved call of "Northstar SPV I" with "Maya Chen", "J. Romero" and "Lee Park"
    And the agreement of "Maya Chen" was signed online
    And the agreement of "Lee Park" was signed on paper and uploaded
    And one of the two signers of the agreement of "J. Romero" has signed
    When I open the call
    Then only "J. Romero" is listed as not having signed: "Out for signature: 1 of 2 signed"

  # E31 — Edge case: an ordinary fund says nothing
  Scenario: E31 an ordinary fund's call has no such warning
    Given an approved call of "Northstar SPV I" with "Maya Chen", "J. Romero" and "Lee Park"
    And "Northstar SPV I" is an ordinary fund
    When I open the call
    Then nobody is listed as not having signed
    When I start a new call of "Northstar SPV I"
    Then nobody is listed as not having signed
