@core @security @notification
Feature: The Audit Trail shows a client the full history of its own records, and nothing of other clients'
  The Audit Trail list (top menu → Audit Trail, a record's one-record view, the deleted-records
  "Audit Trail" button), its Excel download and CapHive's Admin → Audits list choose rows by the
  client that OWNS the changed record (audits.entity_id), not by who made the change.
  Report: openspec/changes/fix-audit-trail-client-scope/report.md (Verification table).

  Before the fix the list picked "changes made by the people who are in my firm now": an advisor's
  edits of another client's records followed them into every firm they switched to (a leak), and
  changes to the firm's own records by LPs, CapHive support or background jobs never showed.

  # H1 — Happy path: one record's history lists every change to it, whoever made it.
  #   Before: only changes by the firm's current employees; the LP's and the job's were missing.
  @security @rack_test
  Scenario: H1 A commitment's Audit Trail lists its changes by a colleague, an LP and a background job
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Uma" is a user of "Golden Angels" for the audit trail
    And "Golden Angels" has a commitment for the audit trail
    And "Uma" changes the "Golden Angels" commitment's notes to "Changed by Uma"
    And an LP user changes the "Golden Angels" commitment's notes to "Changed by the LP"
    And a background job changes the "Golden Angels" commitment's notes to "Changed by the job"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail of the "Golden Angels" commitment
    Then the Audit Trail lists the changes "Changed by Uma, Changed by the LP, Changed by the job"

  # H5 — Happy path: Download from one record's Audit Trail emails that record's history only.
  #   Before: the download job applied only q[], so it emailed the firm's whole history (uncapped).
  @security @rack_test
  Scenario: H5 Download from a commitment's Audit Trail emails only that commitment's changes
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Uma" is a user of "Golden Angels" for the audit trail
    And "Golden Angels" has a commitment for the audit trail
    And "Uma" changes the "Golden Angels" commitment's notes to "Changed by Uma"
    And "Uma" renames the "Golden Angels" fund to "Another record's change"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail of the "Golden Angels" commitment
    And I press Download on the Audit Trail
    Then the emailed audit Excel holds exactly the changes the Audit Trail listed
    And the emailed audit Excel holds no change "Another record's change"

  # H2 — Happy path: the menu's Audit Trail lists changes to the firm's own records, newest first.
  @security @rack_test
  Scenario: H2 The Audit Trail menu lists changes to the firm's fund and investor, newest first
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Uma" is a user of "Golden Angels" for the audit trail
    And "Uma" renames the "Golden Angels" fund to "Golden Growth Fund"
    And "Uma" renames the "Golden Angels" investor to "Golden LP Renamed"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail lists the changes "Golden LP Renamed, Golden Growth Fund" in that order

  # H3 — Happy path: a user who isn't a company admin sees only their own changes, in their own firm.
  @security @rack_test
  Scenario: H3 A non-admin sees their own change and not a colleague's
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Uma" is a user of "Golden Angels" for the audit trail
    And "Uma" renames the "Golden Angels" fund to "Uma's Fund Name"
    And "Gita" renames the "Golden Angels" investor to "Gita's Investor Name"
    And I am signed in as "Uma" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail lists the changes "Uma's Fund Name"
    And the Audit Trail does not list the changes "Gita's Investor Name"

  # H4 — Happy path: the emailed Excel holds the same rows as the screen.
  @security @rack_test
  Scenario: H4 Download emails the same changes the screen lists
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Uma" is a user of "Golden Angels" for the audit trail
    And "Uma" renames the "Golden Angels" fund to "Golden Growth Fund"
    And "Uma" renames the "Golden Angels" investor to "Golden LP Renamed"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    And I press Download on the Audit Trail
    Then I should see "Your request is being processed. You will receive an email shortly."
    And the emailed audit Excel holds exactly the changes the Audit Trail listed

  # E1 — Edge case: a Group Company's admin sees the history of every child firm, and of the group itself.
  @security @rack_test
  Scenario: E1 A Group Company's admin sees changes in both child firms
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And the group "Angels Group" has the child firms "Golden Angels" and "Blue Peak"
    And "Grace" is a company admin of "Angels Group" for the audit trail
    And "Uma" is a user of "Golden Angels" for the audit trail
    And "Bina" is a user of "Blue Peak" for the audit trail
    And "Uma" renames the "Golden Angels" fund to "Child One Fund"
    And "Bina" renames the "Blue Peak" fund to "Child Two Fund"
    And "Grace" renames the firm "Angels Group" to "Angels Holdings"
    And I am signed in as "Grace" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail lists the changes "Child One Fund, Child Two Fund, Angels Holdings"

  # E2 — Edge case: a change to the firm itself (its Entity row) is the firm's own history, even when
  #   CapHive support made it. Before: support is not an employee, so the change never showed.
  @security @rack_test
  Scenario: E2 A firm-settings change by CapHive support shows in the firm's Audit Trail
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And CapHive support changes the "Golden Angels" firm's name to "Golden Angels Capital"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail lists the changes "Golden Angels Capital"

  # E3 — Edge case: a deleted record's history is complete, from its creation by an import job to its
  #   deletion. Before: the job's create row (no user) was missing.
  @security @rack_test
  Scenario: E3 A deleted investor's Audit Trail lists its import and its deletion
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And an import job creates the investor "Imported LP" in "Golden Angels"
    And "Gita" deletes the investor "Imported LP"
    And I am signed in as "Gita" for the audit trail
    When I open the deleted investors and press Audit Trail on "Imported LP"
    Then the Audit Trail lists the create and the delete of "Imported LP"

  # E4 — Edge case: the one-off backfill (rake audits:backfill_entity_id EXECUTE=1, run after the deploy)
  #   gives old rows their owner by all three passes — the live record, the row's own create data, and a
  #   create row of the same record.
  @security @rack_test
  Scenario: E4 Old changes get their owner from the record, their own data or a sibling row
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Golden Angels" has a commitment for the audit trail
    And "Gita" changes the "Golden Angels" commitment's notes to "Old live change"
    And "Golden Angels" has an old create record of a ledger entry that no longer exists, noting "Old gone entry"
    And "Golden Angels" has an old change of a remittance that no longer exists, noting "Old sibling change", whose create record names the firm
    And none of those old changes has an owner yet
    And the audit owner backfill has been run after the deploy
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail lists the changes "Old live change, Old gone entry, Old sibling change"
    And the backfill check reports 0 left for "CapitalCommitment, AccountEntry, CapitalRemittance"

  # E7 — Edge case: an old change of a model that no longer exists in the code (Holding, FundingRound…) lists
  #   and downloads without an error. The backfill gives it an owner from its own data, and the list reads
  #   its record as gone instead of raising NameError on the missing class.
  @security @rack_test
  Scenario: E7 An old change of a removed model is listed and downloaded without an error
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Golden Angels" has an old create record of a removed "Holding" model, noting "Old holding"
    And the audit owner backfill has been run after the deploy
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    And I press Download on the Audit Trail
    Then the Audit Trail lists the changes "Old holding"
    And the emailed audit Excel holds exactly the changes the Audit Trail listed

  # E5 — Edge case: CapHive's own FAQ entries belong to no client and stay out of every client's list.
  @security @rack_test
  Scenario: E5 A CapHive FAQ change is not in a client's Audit Trail
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And a CapHive super user edits a FAQ entry to read "CapHive FAQ wording"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail does not list the changes "CapHive FAQ wording"

  # E6 — Edge case: an old change whose owner can't be traced stays hidden (fails closed), even from the
  #   person who made it, and the backfill check counts it.
  @security @rack_test
  Scenario: E6 An untraceable old change stays hidden and is counted
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Gita" has an old change of a KPI that no longer exists, noting "Untraceable change"
    And the audit owner backfill has been run after the deploy
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail does not list the changes "Untraceable change"
    And the backfill check reports 1 left for "Kpi"

  # E8 — Edge case: an old change to an advisor's own profile stays hidden. The advisor moves between client
  #   firms, so the firm they are in today may not be where the change was made; User rows don't record the
  #   firm, so nothing else can place it (fails closed, like E6).
  @security @rack_test
  Scenario: E8 An advisor's old profile change isn't given today's firm
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And the advisor "Asha" from "Blue Peak" is working in "Golden Angels"
    And "Asha" has an old profile change with no owner, noting "Asha Old Name"
    And the audit owner backfill has been run after the deploy
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail does not list the changes "Asha Old Name"
    And the backfill check reports 1 left for "User"

  # X1 — Error case: an advisor's edit of another client's record is not in this client's list.
  #   Before: listed, with Blue Peak's values, because the advisor is in Golden Angels now.
  @security @rack_test
  Scenario: X1 An advisor's change to another client's commitment is hidden from this client's admin
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Blue Peak" has a commitment for the audit trail
    And the advisor "Asha" changed the "Blue Peak" commitment's notes to "Blue Peak secret" while working in "Blue Peak"
    And "Asha" has since switched to "Golden Angels"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail does not list the changes "Blue Peak secret"

  # X2 — Error case: the advisor herself doesn't see her other-client change from this client.
  @security @rack_test
  Scenario: X2 An advisor doesn't see her change to another client's commitment from this client
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Blue Peak" has a commitment for the audit trail
    And the advisor "Asha" changed the "Blue Peak" commitment's notes to "Blue Peak secret" while working in "Blue Peak"
    And "Asha" has since switched to "Golden Angels"
    And I am signed in as "Asha" for the audit trail
    When I open the Audit Trail from the top menu
    Then the Audit Trail does not list the changes "Blue Peak secret"

  # X3 — Error case: typing another client's record into the one-record URL shows nothing of it.
  @security @rack_test
  Scenario: X3 A typed one-record URL for another client's commitment shows an empty list
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Blue Peak" has a commitment for the audit trail
    And the advisor "Asha" changed the "Blue Peak" commitment's notes to "Blue Peak secret" while working in "Blue Peak"
    And "Asha" has since switched to "Golden Angels"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail of the "Blue Peak" commitment
    Then the Audit Trail is empty

  # X4 — Error case: the Excel download with another client's record id carries none of its rows.
  @security @rack_test
  Scenario: X4 Download filtered to another client's commitment emails no rows of it
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Gita" is a company admin of "Golden Angels" for the audit trail
    And "Blue Peak" has a commitment for the audit trail
    And the advisor "Asha" changed the "Blue Peak" commitment's notes to "Blue Peak secret" while working in "Blue Peak"
    And "Asha" has since switched to "Golden Angels"
    And I am signed in as "Gita" for the audit trail
    When I open the Audit Trail filtered to the "Blue Peak" commitment's id
    And I press Download on the Audit Trail
    Then the emailed audit Excel holds no changes of the "Blue Peak" commitment

  # X5 — Error case: a support user sees only the clients mapped to them in Admin → Audits.
  #   Before: the admin audit scope returned the whole table to any support user.
  @security @rack_test
  Scenario: X5 Support sees only mapped clients' audits in Admin → Audits
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Sam" is a CapHive support user mapped to "Golden Angels" for the audit trail
    And "Uma" is a user of "Golden Angels" for the audit trail
    And "Bina" is a user of "Blue Peak" for the audit trail
    And "Uma" renames the "Golden Angels" fund to "Mapped Client Fund"
    And "Bina" renames the "Blue Peak" fund to "Unmapped Client Fund"
    And I am signed in as "Sam" for the audit trail
    When I open Admin → Audits, newest first
    Then the admin audit list shows the change "Mapped Client Fund"
    And the admin audit list does not show the change "Unmapped Client Fund"

  # X6 — Error case: a support user can't open an unmapped client's audit by its URL.
  #   Before: Audited::AuditPolicy#show? was true for any audit.
  @security @rack_test
  Scenario: X6 Support can't open an unmapped client's audit by URL
    Given the audit-scope firms "Golden Angels" and "Blue Peak" exist
    And "Sam" is a CapHive support user mapped to "Golden Angels" for the audit trail
    And "Bina" is a user of "Blue Peak" for the audit trail
    And "Bina" renames the "Blue Peak" fund to "Unmapped Client Fund"
    And I am signed in as "Sam" for the audit trail
    When I open the admin page of the audit "Unmapped Client Fund"
    Then I should see "Access Denied"
    And the page does not show the change "Unmapped Client Fund"
