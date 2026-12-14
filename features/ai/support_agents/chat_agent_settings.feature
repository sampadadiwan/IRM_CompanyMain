@ai
Feature: Chat-only support agents
  LP Assistant, Portfolio Assistant and Customer Support are chat windows: they have no service class
  to run. Their agent page used to offer Run Now, which raised, and unticking "Enable Chat Assistant"
  on the Edit page saved nothing (an unticked checkbox posts no value), so the chat could not be
  switched off from its own setting.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a support agent "agent_type=PortfolioAssistantAgent;name=Portfolio Assistant;enabled=true"
    And the support agent's chat is switched on

  # CHAT-E1 — Edge case: a chat-only agent's page offers no Run Now
  Scenario: CHAT-E1 A chat-only agent has no Run Now button
    When I visit the support agent page
    Then I should see "Portfolio Assistant"
    And I should not see a "Run Now" button

  # CHAT-E2 — Edge case: unticking Enable Chat Assistant switches the chat off
  Scenario: CHAT-E2 Unticking Enable Chat Assistant switches the chat off
    When I untick "Enable Chat Assistant" on the support agent's Edit page and save
    Then the support agent's chat is switched off
