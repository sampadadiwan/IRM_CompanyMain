@security @core @notification
Feature: Support edits only users of firms it is mapped to (PE1)
  A CapHive support user opens and edits a client's user only when they hold the support role in their
  own right AND have an enabled mapping to that user's firm, and the firm lets support in. An acting
  session (support signed in as a client through Login as) has the client's own rights only, and a
  CapHive super or support user is edited only by themselves or a super user — never by another
  support user, and never by a client's company admin (UserPolicy#update?, #show?).
  Brief: docs/security/privilege_login_as_signed_links_fixes.md (PE1).
  People and firms: the two-factor cast (features/step_definitions/shared/two_factor_required_steps.rb) —
  Anita (support), Sam (super), Ravi (support) at CapHive; Neha (company admin) and Arjun (employee) at
  Sahyadri Capital; Tara (company admin) at Western Ghats Ventures.

  Background:
    Given it is "2026-12-02 10:00" in India

  # PE1-X1 — Edge case: support cannot open or edit a user of a firm they are not mapped to (the doc's worked example: a phone number and WhatsApp added to a user who has none)
  Scenario: PE1-X1 Support cannot open or edit a user of an unmapped firm
    Given "Anita" may Login as users of "Sahyadri Capital"
    And the people "Tara" exist
    And "Tara" has no phone number on file
    And "Anita" is signed in on the website with their code
    When I try to open the user page of "Tara"
    Then I should see "Access Denied"
    When "Anita" sends the phone number "9800000000" with WhatsApp on for "Tara"
    Then the direct request is refused with "Access Denied"
    And "Tara" still has no phone number and WhatsApp off

  # PE1-X2 — Edge case: an acting session (support Logged in as a plain employee) cannot edit another user of that firm
  Scenario: PE1-X2 An acting session has the client's rights only
    Given "Anita" may Login as users of "Sahyadri Capital"
    And the people "Arjun, Neha" exist
    And "Anita" has a website session
    And "Anita" posts Login as for "Arjun"
    And the session of "Anita" is acting as "Arjun"
    When "Anita" sends a new first name "Changed" for "Neha"
    Then the direct request is refused with "Access Denied"
    And the first name of "Neha" is "Neha"

  # PE1-X3 — Edge case: support cannot edit a super user, even one switched into a firm the support user is mapped to
  Scenario: PE1-X3 Support cannot edit a switched-in super user
    Given "Anita" may Login as users of "Sahyadri Capital"
    And "Sam" is switched into "Sahyadri Capital"
    And "Anita" is signed in on the website with their code
    When I open the user page of "Sam"
    Then the page offers no Edit link
    When "Anita" sends a new first name "Changed" for "Sam"
    Then the direct request is refused with "Access Denied"
    And the first name of "Sam" is "Sam"

  # PE1-X3 — Edge case: a client's company admin cannot edit a support user switched into their firm
  Scenario: PE1-X3 A company admin cannot edit a switched-in support user
    Given "Ravi" is switched into "Sahyadri Capital"
    And "Neha" is signed in on the website with their code
    When I open the user page of "Ravi"
    Then the page offers no Edit link
    When "Neha" sends a new first name "Changed" for "Ravi"
    Then the direct request is refused with "Access Denied"
    And the first name of "Ravi" is "Ravi"

  # PE1-H1 — Happy path: support mapped to a firm opens a user there and edits their name through the Edit screen
  Scenario: PE1-H1 Support edits a user of a mapped firm
    Given "Anita" may Login as users of "Sahyadri Capital"
    And the people "Arjun" exist
    And "Anita" is signed in on the website with their code
    When I open the user page of "Arjun"
    And I press the Edit link on this page
    And I save the first name "Arjunan" on the edit form
    Then I should see "User was successfully updated."
    And the first name of "Arjun" is "Arjunan"
