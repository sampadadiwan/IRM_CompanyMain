@security @auth
Feature: Login as — who support may become, through either door (LA1, LA3, PE3)
  Login as skips the target's own two-factor, so the rule sits on the target as well as the actor:
  never a CapHive super or support colleague (even one switched into the client firm), never someone
  who switched "Enable support" off, and the sign-in-link door applies the very same rule.
  Brief: docs/security/privilege_login_as_signed_links_fixes.md (LA1, LA3, PE3).
  People and firms: the two-factor cast (features/step_definitions/shared/two_factor_required_steps.rb).

  Background:
    Given it is "2026-12-02 10:00" in India

  # ── LA1 — the target's roles ────────────────────────────────────────────────

  # LA1-X1 — Edge case: support cannot Login as a super user who is switched into the client firm
  Scenario: LA1-X1 No Login as a switched-in super user
    Given "Anita" may Login as users of "Sahyadri Capital"
    And "Sam" is switched into "Sahyadri Capital"
    And "Anita" is signed in on the website with their code
    When I open the admin page of user "Sam"
    Then I see no "Click To Login" button
    When "Anita" posts Login as for "Sam"
    Then the direct request is refused with "Access Denied"
    And the session of "Anita" is not acting as anyone
    And no support sign-in to "Sam" is recorded

  # LA1-X2 — Edge case: support cannot Login as a support colleague who is switched into the client firm
  Scenario: LA1-X2 No Login as a switched-in support user
    Given "Anita" may Login as users of "Sahyadri Capital"
    And "Ravi" is switched into "Sahyadri Capital"
    And "Anita" is signed in on the website with their code
    When I open the admin page of user "Ravi"
    Then I see no "Click To Login" button
    When "Anita" posts Login as for "Ravi"
    Then the direct request is refused with "Access Denied"
    And the session of "Anita" is not acting as anyone
    And no support sign-in to "Ravi" is recorded

  # LA1-H1 — Happy path: support with an allowed mapping still logs in as a client employee, and the visit is recorded
  Scenario: LA1-H1 Login as a client employee
    Given "Anita" may Login as users of "Sahyadri Capital"
    And the people "Arjun" exist
    And "Anita" is signed in on the website with their code
    When I use Click To Login on the admin page of user "Arjun"
    Then I am acting as "Arjun"
    And a support sign-in to "Arjun" by "Anita" is recorded via "login_as"

  # ── PE3 — the user's own "Enable support" switch ─────────────────────────────

  # PE3-H1 — Happy path: a user switches "Enable support" off on their own profile
  Scenario: PE3-H1 User switches Enable support off
    Given the people "Arjun" exist
    And "Arjun" signs in with their password
    When I switch off Enable support on my profile
    Then "Arjun" has Enable support off

  # PE3-X2 — Edge case: a user who switched Enable support off cannot be logged in as, by button or direct request
  Scenario: PE3-X2 No Login as a user who opted out
    Given "Anita" may Login as users of "Sahyadri Capital"
    And the people "Arjun" exist
    And "Arjun" has switched off Enable support
    And "Anita" is signed in on the website with their code
    When I open the admin page of user "Arjun"
    Then I see no "Click To Login" button
    When "Anita" posts Login as for "Arjun"
    Then the direct request is refused with "Access Denied"
    And no support sign-in to "Arjun" is recorded

  # PE3-X1 — Edge case: a company admin can neither see nor set someone else's Enable support switch
  Scenario: PE3-X1 Only the user changes their own Enable support
    Given the people "Arjun" exist
    And "Arjun" has switched off Enable support
    And "Neha" is signed in on the website with their code
    When I open the edit form of user "Arjun"
    Then I see no Enable support switch
    When "Neha" posts Enable support on for "Arjun"
    Then "Arjun" has Enable support off

  # ── LA3 — the sign-in-link door ─────────────────────────────────────────────

  # LA3-X1 — Edge case: a signed-in support user without a verified two-factor method cannot use a client's sign-in link
  Scenario: LA3-X1 Unverified support refused at the link door
    Given "Ravi" may Login as users of "Sahyadri Capital"
    And the people "Arjun" exist
    And "Ravi" still has a website session from before the deploy
    When I open the sign-in link of "Arjun"
    Then I should see "Login delegation not permitted for this account."
    And no support sign-in to "Arjun" is recorded

  # LA3-X2 — Edge case: a signed-in super user opening a client's link is recorded as support access, never signed in silently
  Scenario: LA3-X2 Super user at the link door is support access
    Given "Sam" has set up the authenticator app
    And "Sam" may Login as users of "Sahyadri Capital"
    And the people "Arjun" exist
    And "Sam" is signed in on the website with their code
    When I open the sign-in link of "Arjun"
    Then I should see "Signed in successfully"
    And a support sign-in to "Arjun" by "Sam" is recorded via "magic_link"
    And no client sign-in by "Arjun" is recorded

  # LA3-X3 — Edge case: a signed-in super user with no Login as mapping is refused at the link door
  Scenario: LA3-X3 Super user without a mapping refused at the link door
    Given "Sam" has set up the authenticator app
    And the people "Arjun" exist
    And "Sam" is signed in on the website with their code
    When I open the sign-in link of "Arjun"
    Then I should see "Login delegation not permitted for this account."
    And no support sign-in to "Arjun" is recorded
    And no client sign-in by "Arjun" is recorded
