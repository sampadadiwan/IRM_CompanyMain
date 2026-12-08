@funds
Feature: Capital call journey — reviewing "Create remittances" and its buttons
  When an investor is deliberately left out of a call, "Create remittances" can be marked reviewed with a
  reason. The review stops counting when a new remittance is created or the call's figures change. Step 1's
  button matches the problem: Generate Remittances when remittances are missing, Recompute Call after a
  figures edit. Here investor 1 stands for Rohan Capital, so "11 of 12" reads "3 of 4".
  Worked examples H1–H6, E1–E14, X1–X5 in openspec/changes/capital-call-journey-fixes/business-rules.md#1-review-on-create-remittances--phase-1

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the user has role "approver"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Alpha Fund I" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And each investor has a "verified" kyc linked to the commitment
    And the entity's capital call journeys are seeded
    And the fund has capital call template

  # H1 — Happy path: one remittance deleted on purpose; Mark reviewed with a reason passes the step
  Scenario: Accept a deliberate shortfall
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    When I open Mark reviewed in the journey panel and save the reason "Rohan Capital not in this call"
    Then the step bar should show:
      | task               | mark |
      | Create remittances | ✓    |
      | Generate notices   | ●    |
    And hovering "Create remittances" should read "Reviewed by <me>: 3 of 4 remittances created — Rohan Capital not in this call"
    And the "Create remittances" history should record "passed" from "current" by me via "ui"

  # H2 — Happy path: a late investor's remittance ends the review; reviewing again replaces the old review
  @rack_test
  Scenario: A new remittance ends the review, and it can be reviewed again
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    When a new investor joins the fund with a commitment of "orig_folio_committed_amount_cents=100000000"
    And I open the capital call page
    Then the panel should say "Create remittances: 4 of 5 remittances created"
    And the journey panel should offer Mark reviewed
    When I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    Then the "Create remittances" step should read "Reviewed by <me>: 4 of 5 remittances created — Rohan Capital not in this call"
    And "Create remittances" should have 1 active review
    And "Create remittances" should have 1 archived review

  # H3 — Happy path: the missing remittance is created after the review; the step passes on its own
  @rack_test
  Scenario: Missing remittance created later
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    When I request Generate Remittances directly
    And the call's journey is evaluated
    Then the "Create remittances" step should read "4 remittances created"

  # H4 — Happy path: with remittances missing the panel offers Mark reviewed and Generate Remittances
  @rack_test
  Scenario: Step 1's buttons when remittances are missing
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    When I open the capital call page
    Then the panel should say "Create remittances: 3 of 4 remittances created"
    And the journey panel should offer Mark reviewed
    And the panel action "Generate Remittances" should click "capital_call_generate_remittances_btn"

  # H5 — Happy path: after a figures edit with nothing missing, step 1 offers Recompute Call and passes after it
  @rack_test
  Scenario: Waiting for a recompute with nothing missing
    Given there is a capital call "percentage_called=10"
    When I changes the call's percentage called to "20"
    And I open the capital call page
    Then the panel should say "Create remittances: Remittances were calculated before the call figures changed — recompute"
    And the panel action "Recompute Call" should click "capital_call_recompute_fees_btn"
    And the journey panel should have no review note
    And the journey panel should not offer Mark reviewed
    When I recompute the call
    And the call's journey is evaluated
    Then the call's journey should show:
      | task               | status |
      | Create remittances | passed |

  # H6 — Happy path: the step popup says what each action does, and no longer that Recompute creates remittances
  @rack_test
  Scenario: Step 1's help popup
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And the call's journey is evaluated
    When I open the step popup of "Create remittances"
    Then I should see "Generate Remittances (Actions menu) creates missing remittances"
    And I should see "Recompute Call recalculates existing ones"
    And I should not see "Recompute Call creates"

  # E1 — Edge case: deleting another remittance after the review keeps the step passed
  @rack_test
  Scenario: Deletion keeps the review
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    When the remittance of investor 2 on the call is deleted
    And the call's journey is evaluated
    Then the call's journey should show:
      | task               | status | message                                                                                   |
      | Create remittances | passed |                                                                                           |
    And the call's journey current task should be "Generate notices"

  # E2 — Edge case: a figures edit ends the review; the step waits for Recompute Call. The edit recreated the
  # missing remittance, so nothing is left to review and the panel doesn't promise Mark reviewed
  @rack_test
  Scenario: Figures edit ends the review
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    When I changes the call's percentage called to "20"
    And I open the capital call page
    Then the panel should say "Create remittances: Remittances were calculated before the call figures changed — recompute"
    And the panel action "Recompute Call" should click "capital_call_recompute_fees_btn"
    And the journey panel should have no review note
    And the journey panel should not offer Mark reviewed

  # E26 — Edge case: a figures edit while a remittance is still missing: the note says Mark reviewed comes after Recompute Call
  @rack_test
  Scenario: Figures edit with a remittance still missing
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    And I changes the call's percentage called to "20"
    And the remittance of investor 1 on the call is deleted
    When I open the capital call page
    Then the panel should say "Create remittances: Remittances were calculated before the call figures changed — recompute"
    And the journey panel should note "Mark reviewed is available after Recompute Call"
    And the journey panel should not offer Mark reviewed

  # E3 — Edge case: still missing after the recompute; the old review doesn't count, Mark reviewed is back
  @rack_test
  Scenario: Still missing after the recompute
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    And I changes the call's percentage called to "20"
    And the remittance of investor 1 on the call is deleted
    When I recompute the call
    And I open the capital call page
    Then the panel should say "Create remittances: 3 of 4 remittances created"
    And the journey panel should offer Mark reviewed
    And the panel action "Generate Remittances" should click "capital_call_generate_remittances_btn"
    And the journey panel should have no review note

  # E4 — Edge case: nothing created yet (0 of 4) is never reviewable
  @rack_test
  Scenario: Nothing created yet
    Given there is a capital call "percentage_called=10"
    And the remittances of every investor on the call are deleted
    When I open the capital call page
    Then the panel should say "Create remittances: 0 of 4 remittances created"
    And the journey panel should not offer Mark reviewed
    And the panel action "Generate Remittances" should be shown

  # E5 — Edge case: an upload call with nothing uploaded offers Upload Remittances, never Mark reviewed
  @rack_test
  Scenario: Upload call
    Given there is a capital call "call_basis=Upload;percentage_called=0"
    When I open the capital call page
    Then the panel should say "Create remittances: No remittances uploaded yet"
    And the journey panel should not offer Mark reviewed
    And the panel action "Upload Remittances" should be shown

  # E6 — Edge case: a reason of exactly 250 characters is accepted
  @rack_test
  Scenario: Reason of exactly 250 characters
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    When I mark "Create remittances" reviewed with a reason of 250 characters
    Then the call's journey should show:
      | task               | status |
      | Create remittances | passed |
    And "Create remittances" should have 1 active review

  # E7 — Edge case: the Light journey's step 1 can be reviewed too
  @rack_test
  Scenario: Light journey
    Given an imported capital call "percentage_called=10" is created
    And the call has the "Capital Call — Light: Record Only" journey
    And the remittance of investor 1 on the call is deleted
    When I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    Then the call's journey should show:
      | task               | status |
      | Create remittances | passed |
    And the call's journey current task should be "Collect payments"

  # E8 — Edge case: a call stuck before the release gets Mark reviewed on its next view
  @rack_test
  Scenario: Call stuck before the release
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And the call's journey is evaluated
    And the journey was last evaluated before the release
    When I open the capital call page
    Then the journey panel should offer Mark reviewed
    When I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    Then the call's journey current task should be "Generate notices"

  # E9 — Edge case: a remittance created in the same second as the review ends it (a tie counts as a change)
  @rack_test
  Scenario: Tie on the same second
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And the call's journey is evaluated
    And time stands still
    When I review "Create remittances" with reason "Rohan Capital not in this call" now
    And a new investor joins the fund with a commitment of "orig_folio_committed_amount_cents=100000000"
    And the call's journey is evaluated
    Then the call's journey should show:
      | task               | status  | message                       |
      | Create remittances | current | 4 of 5 remittances created    |

  # E10 — Edge case: step 1 passed on data, then a remittance is deleted: back to step 1 with Mark reviewed
  @rack_test
  Scenario: Passed by data, then a deletion
    Given there is a capital call "percentage_called=10"
    And the call's journey is evaluated
    When the remittance of investor 1 on the call is deleted
    And I open the capital call page
    Then the step bar should show:
      | task               | mark |
      | Create remittances | ↺    |
    And the panel should say "Create remittances: 3 of 4 remittances created"
    And the journey panel should offer Mark reviewed

  # E11 — Edge case: the 15-minute evaluation keeps a valid review and records nothing new
  @rack_test
  Scenario: Tick keeps a valid review
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    When the journey tick runs twice
    Then the call's journey should show:
      | task               | status |
      | Create remittances | passed |
    And the journey history should have no new rows

  # E12 — Edge case: another stale step (Generate notices) keeps today's message and no review note
  @rack_test
  Scenario: Other stale steps unchanged
    Given there is a capital call "percentage_called=10"
    And the call's notices are generated and approved
    And I changes the call's percentage called to "20"
    When I recompute the call
    And I open the capital call page
    Then the panel should say "Generate notices: Notices were generated before the remittances changed"
    And the journey panel should have no review note
    And the journey panel should not offer Mark reviewed

  # E13 — Edge case: a recompute with a failed row records no refresh; step 1 still waits for Recompute Call
  @rack_test
  Scenario: Recompute with row errors
    Given there is a capital call "percentage_called=10"
    And I changes the call's percentage called to "20"
    When I recompute the call and one remittance fails
    And I open the capital call page
    Then the panel should say "Create remittances: Remittances were calculated before the call figures changed — recompute"
    And the panel action "Recompute Call" should click "capital_call_recompute_fees_btn"

  # E14 — Edge case: an upload call made stale offers Recompute Call, without the review note
  @rack_test
  Scenario: Upload call made stale
    Given there is a capital call "call_basis=Upload;percentage_called=0"
    And remittances are uploaded for 4 investors on the call
    And the call's journey is evaluated
    When I change the call date
    And I open the capital call page
    Then the panel should say "Create remittances: Remittances were calculated before the call figures changed — recompute"
    And the panel action "Recompute Call" should click "capital_call_recompute_fees_btn"
    And the journey panel should have no review note

  # X1 — Error case: an empty reason is refused and nothing is recorded
  @rack_test
  Scenario: Empty reason
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    When I mark "Create remittances" reviewed with reason ""
    Then I should see the alert "A reason is required (max 250 characters)."
    And "Create remittances" should have 0 active reviews
    And the call's journey current task should be "Create remittances"

  # X2 — Error case: a reason over 250 characters, sent around the field's limit, is refused
  @rack_test
  Scenario: Reason too long
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I open the capital call page
    When I send a review of "Create remittances" with a reason of 251 characters directly
    Then I should see the alert "A reason is required (max 250 characters)."
    And "Create remittances" should have 0 active reviews

  # X3 — Error case: a direct review of a failure that isn't reviewable (0 of 4) is refused
  @rack_test
  Scenario: Reviewing a non-reviewable failure directly
    Given there is a capital call "percentage_called=10"
    And the remittances of every investor on the call are deleted
    And I open the capital call page
    When I send a review of "Create remittances" with reason "skip it" directly
    Then I should see the alert "This step is not waiting for a review."
    And "Create remittances" should have 0 active reviews

  # X4 — Error case: markup in the reason is shown as text, never run
  @rack_test
  Scenario: Markup in the reason
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    When I mark "Create remittances" reviewed with reason "<b>Rohan</b> <script>x</script>"
    And I open the capital call page
    Then hovering "Create remittances" should read "<b>Rohan</b> <script>x</script>"
    And the page should not contain the raw markup "<script>x</script>"

  # X5 — Error case: the same review sent twice records one review; the second is refused
  @rack_test
  Scenario: Double submit
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I open the capital call page
    When the same review of "Create remittances" with reason "Rohan Capital not in this call" is sent twice
    Then I should see the alert "This step is not waiting for a review."
    And "Create remittances" should have 1 active review

  # E24 — Edge case: a late investor whose remittance was never created ends the review
  @rack_test
  Scenario: A late commitment without a remittance ends the review
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    When a new investor joins the fund with a commitment of "orig_folio_committed_amount_cents=100000000"
    And the remittance of investor 5 on the call is deleted
    And I open the capital call page
    Then the panel should say "Create remittances: 3 of 5 remittances created"
    And the journey panel should offer Mark reviewed

  # E25 — Edge case: editing a commitment that has its remittance keeps the review
  @rack_test
  Scenario: Editing a called investor's commitment keeps the review
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I mark "Create remittances" reviewed with reason "Rohan Capital not in this call"
    When investor 2's commitment is edited
    And the call's journey is evaluated
    Then the call's journey should show:
      | task               | status |
      | Create remittances | passed |

  # X17 — Error case: a second review arriving before the first one's evaluation has run is refused
  @rack_test
  Scenario: Second review before the first one's evaluation
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I open the capital call page
    When a review of "Create remittances" with reason "Rohan Capital not in this call" is recorded without its evaluation
    And I send a review of "Create remittances" with reason "Someone else" directly
    Then I should see the alert "This step is not waiting for a review."
    And "Create remittances" should have 1 active review
    And "Create remittances" should have 0 archived reviews

  # Query budget (design › Performance): the call page with a reviewable step 1
  # 65 = 64 + 1 for the sidebar Favorites menu (layouts/modernize/_favs.html.erb), which since e988a1552c
  # loads "Pinned for everyone" and "Mine" as two LIMIT 10 queries so pins never push mine out (E14).
  # A fixed one-per-page cost, not an N+1 - the budget guards the journey panel's queries.
  @rack_test
  Scenario: Call page query budget with a reviewable step
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And the call's journey is evaluated
    Then opening the call page runs at most 65 database queries
