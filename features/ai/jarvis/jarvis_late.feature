# "Late" is worked out by CapHive: approved call, past its due date, money still owed, whatever the row's status. Before this,
# Jarvis asked for status Pending: it missed Overdue rows and listed calls not yet due under "late".
@jarvis @ai @rack_test
Feature: Jarvis late payments

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has late, not yet due and unapproved remittances in "Fund II"
    And Meera has started Jarvis

  Scenario: Late means past due on an approved call, whatever the status
    When Meera forwards tool call "list_capital_remittances" as "fc_1" for turn 1 with:
      """
      {"fund_ids": [{fund2}], "scope": "late"}
      """
    Then the late lookup names "Anil Kulkarni, Bhavna Shah" and counts 2 investors on 3 rows
    When Meera forwards tool call "show_table" as "fc_2" for turn 1 with:
      """
      {"call_ref": "fc_1", "columns": ["investor", "capital_call", "outstanding"]}
      """
    Then the screen has 3 table rows
    And the screen does not show "Chetan Rao"

  # "You can see the details on screen" with no table: the lookup itself now draws one
  Scenario: A list is on screen even when Jarvis does not ask for a table
    When Meera forwards tool call "list_capital_remittances" as "fc_1" for turn 1 with:
      """
      {"fund_ids": [{fund2}], "scope": "late"}
      """
    Then the screen has 3 table rows
