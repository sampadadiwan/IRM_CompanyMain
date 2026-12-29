@ai
Feature: Who at our investors has access, who gets our emails, and who was told
  As a company admin asking Jarvis or the Support Assistant
  I want the people at my investors, and what reaches them, worked out from the records
  So that I never tell an investor something the app does not show

  # investor_people. The records are built directly: every scenario is about what the lookup says of them, and to whom.

  Background:
    Given there is a user "first_name=Asha" for an entity "entity_type=Investment Fund;name=People FM;currency=INR"
    And the user has the company_admin role
    And the firm has the fund "Fund P" in INR
    And the people lookup has the contact "Nila Sen" at the committed investor "Nilgiri LP", with "approved=true;email_enabled=true"
    And the people lookup has the contact "Varun Das" at the committed investor "Vridhi LP", with "approved=false;email_enabled=true"
    And the people lookup has the contact "Mira Pal" at the committed investor "Malabar LP", with "approved=true;email_enabled=false"

  # Main answer, and a trap: access that is not approved is "waiting" only because there is a commitment
  Scenario: Whose access is waiting, and no address is ever given
    When I call the investor_people MCP tool with arguments '{"status": "waiting"}'
    Then the MCP payload should include "Varun Das"
    And the MCP payload should include "waiting for approval"
    And the MCP payload should not include "Nila Sen"
    And the MCP payload should not include "@"

  # Email off is a reason to be missed, though the access is approved
  Scenario: Who gets an email to a fund, and why the others do not
    When I call the investor_people MCP tool with arguments '{"view": "gets_email", "fund_id": {{fund:Fund P}}}'
    Then the people lookup should say that only "Nilgiri LP" is reached
    And the MCP payload should include "Mira Pal: email is turned off"
    And the MCP payload should include "Varun Das: access is waiting for approval"

  # Trap: the names mean nothing while the firm is in sandbox
  Scenario: Sandbox is said before who gets the email
    Given the people lookup's firm is in sandbox
    When I call the investor_people MCP tool with arguments '{"view": "gets_email", "fund_id": {{fund:Fund P}}}'
    Then the MCP payload should include "Sandbox is on"

  # Trap: marked sent is not proof, and notices of an old call have been deleted
  Scenario Outline: Who was told about a call marked as sent
    Given the people lookup has a call from <days> days ago marked as sent to "Nilgiri LP"
    When I ask the people lookup who was told about that call
    Then the MCP payload should include "<answer>"

    Examples:
      | days | answer                                                  |
      | 400  | too old to tell                                         |
      | 5    | marked sent, but there is no record that anyone was told |

  Scenario: Staff who are not company admins are refused
    Given the user can open only the fund "Fund P"
    When I call the investor_people MCP tool with arguments '{}'
    Then the MCP payload should include "company admins only"
    And the MCP payload should not include "Nila Sen"

  Scenario: Another firm's people are never shown
    Given the people lookup has another firm with the contact "Rival Contact"
    When I call the investor_people MCP tool with arguments '{}'
    Then the MCP payload should include "Nila Sen"
    And the MCP payload should not include "Rival Contact"
