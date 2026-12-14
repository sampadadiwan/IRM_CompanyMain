# Support Console — with "Hide personal data from the AI" on, no personal value reaches Claude: how a lookup
# may use a personal field, the stand-ins it gets instead, and the last check. The rules live on the support
# machine and are proven by its node tests (support_console/machine/test/no_pii.test.js), run here by ID.
# Worked examples: openspec/changes/support-console-no-pii/business-rules.md
@rack_test @support_console @sync-http @ai
Feature: Support Console hidden personal data in lookups

  # H3 — Happy path: grouping by PAN finds duplicates
  Scenario: Grouping by PAN finds duplicates
    When the support machine tests matching "no-pii H3 —" run
    Then they pass

  # H4 — Happy path: counting blanks is allowed
  Scenario: Counting blanks is allowed
    When the support machine tests matching "no-pii H4 —" run
    Then they pass

  # H5 — Happy path: two personal fields can be compared
  Scenario: Two personal fields can be compared
    When the support machine tests matching "no-pii H5 —" run
    Then they pass

  # H6 — Happy path: a personal field can be matched against a list of another
  Scenario: A personal field can be matched against a list of another
    When the support machine tests matching "no-pii H6 —" run
    Then they pass

  # E7 — Edge case: LIKE on a personal field is refused
  Scenario: LIKE on a personal field is refused
    When the support machine tests matching "no-pii E7 —" run
    Then they pass

  # E8 — Edge case: REGEXP on a personal field is refused
  Scenario: REGEXP on a personal field is refused
    When the support machine tests matching "no-pii E8 —" run
    Then they pass

  # E9 — Edge case: a range on a personal field is refused
  Scenario: A range on a personal field is refused
    When the support machine tests matching "no-pii E9 —" run
    Then they pass

  # E10 — Edge case: a typed value on a personal field is refused
  Scenario: A typed value on a personal field is refused
    When the support machine tests matching "no-pii E10 —" run
    Then they pass

  # E11 — Edge case: a typed list on a personal field is refused
  Scenario: A typed list on a personal field is refused
    When the support machine tests matching "no-pii E11 —" run
    Then they pass

  # E12 — Edge case: part of a value is refused
  Scenario: Part of a value is refused
    When the support machine tests matching "no-pii E12 —" run
    Then they pass

  # E13 — Edge case: first and last names joined come back as one stand-in
  Scenario: First and last names joined come back as one stand-in
    When the support machine tests matching "no-pii E13 —" run
    Then they pass

  # E14 — Edge case: a value's length is refused
  Scenario: A value's length is refused
    When the support machine tests matching "no-pii E14 —" run
    Then they pass

  # E15 — Edge case: converting a value is refused
  Scenario: Converting a value is refused
    When the support machine tests matching "no-pii E15 —" run
    Then they pass

  # E16 — Edge case: many values in one cell are refused
  Scenario: Many values in one cell are refused
    When the support machine tests matching "no-pii E16 —" run
    Then they pass

  # E17 — Edge case: sorting by a personal field is refused, by name, position or alias
  Scenario: Sorting by a personal field is refused, by name, position or alias
    When the support machine tests matching "no-pii E17 —" run
    Then they pass

  # E18 — Edge case: a column renamed in a sub-query is still a stand-in
  Scenario: A column renamed in a sub-query is still a stand-in
    When the support machine tests matching "no-pii E18 —" run
    Then they pass

  # E19 — Edge case: a column renamed in a WITH is still a stand-in
  Scenario: A column renamed in a WITH is still a stand-in
    When the support machine tests matching "no-pii E19 —" run
    Then they pass

  # E20 — Edge case: a UNION cannot put a personal field beside anything else
  Scenario: A UNION cannot put a personal field beside anything else
    When the support machine tests matching "no-pii E20 —" run
    Then they pass

  # E21 — Edge case: * on a table of figures comes back as stored
  Scenario: * on a table of figures comes back as stored
    When the support machine tests matching "no-pii E21 —" run
    Then they pass

  # E22 — Edge case: the data tool refuses on its own, without the hook
  Scenario: The data tool refuses on its own, without the hook
    When the support machine tests matching "no-pii E22 —" run
    Then they pass

  # E23 — Edge case: MIN and MAX of a personal field are refused, ANY_VALUE is not
  Scenario: MIN and MAX of a personal field are refused
    When the support machine tests matching "no-pii E23 —" run
    Then they pass

  # E63 — Edge case: a typed value dressed as a column cannot be compared
  Scenario: A typed value dressed as a column cannot be compared
    When the support machine tests matching "no-pii E63 —" run
    Then they pass

  # E64 — Edge case: sorting inside a window function is refused
  Scenario: Sorting inside a window function is refused
    When the support machine tests matching "no-pii E64 —" run
    Then they pass

  # E65 — Edge case: emails can be compared ignoring case
  Scenario: Emails can be compared ignoring case
    When the support machine tests matching "no-pii E65 —" run
    Then they pass

  # X4 — Error case: * on a table with personal fields hides them, and what cannot be read
  Scenario: * on a table with personal fields hides them, and what cannot be read
    When the support machine tests matching "no-pii X4 —" run
    Then they pass

  # X5 — Error case: a column whose source cannot be traced is refused
  Scenario: A column whose source cannot be traced is refused
    When the support machine tests matching "no-pii X5 —" run
    Then they pass

  # H7 — Happy path: a PAN reaches Claude only as a stand-in
  Scenario: A PAN reaches Claude only as a stand-in
    When the support machine tests matching "no-pii H7 —" run
    Then they pass

  # H8 — Happy path: the same PAN gets the same stand-in
  Scenario: The same PAN gets the same stand-in
    When the support machine tests matching "no-pii H8 —" run
    Then they pass

  # H9 — Happy path: values differing only by spaces and case share the first part of the code
  Scenario: Values differing only by spaces and case share the first part of the code
    When the support machine tests matching "no-pii H9 —" run
    Then they pass

  # H10 — Happy path: an import's error text keeps its meaning, not its people
  Scenario: An import's error text keeps its meaning, not its people
    When the support machine tests matching "no-pii H10 —" run
    Then they pass

  # H11 — Happy path: the status in a provider reply is readable
  Scenario: The status in a provider reply is readable
    When the support machine tests matching "no-pii H11 —" run
    Then they pass

  # H12 — Happy path: figures and statuses are exactly as stored
  Scenario: Figures and statuses are exactly as stored
    When the support machine tests matching "no-pii H12 —" run
    Then they pass

  # E24 — Edge case: another conversation gets other codes
  Scenario: Another conversation gets other codes
    When the support machine tests matching "no-pii E24 —" run
    Then they pass

  # E25 — Edge case: blank and NULL stay blank and NULL
  Scenario: Blank and NULL stay blank and NULL
    When the support machine tests matching "no-pii E25 —" run
    Then they pass

  # E26 — Edge case: a malformed IFSC says so
  Scenario: A malformed IFSC says so
    When the support machine tests matching "no-pii E26 —" run
    Then they pass

  # E27 — Edge case: a harmless custom field is readable
  Scenario: A harmless custom field is readable
    When the support machine tests matching "no-pii E27 —" run
    Then they pass

  # E28 — Edge case: a column name two tables share takes the stricter treatment
  Scenario: A column name two tables share takes the stricter treatment
    When the support machine tests matching "no-pii E28 —" run
    Then they pass

  # E29 — Edge case: describe_tables says how each column is shown
  Scenario: Describe_tables says how each column is shown
    When the support machine tests matching "no-pii E29 —" run
    Then they pass

  # E30 — Edge case: a ledger explanation keeps its figures
  Scenario: A ledger explanation keeps its figures
    When the support machine tests matching "no-pii E30 —" run
    Then they pass

  # E31 — Edge case: the key behind the codes reaches the data tool, never Claude
  Scenario: The key behind the codes reaches the data tool, never Claude
    When the support machine tests matching "no-pii E31 —" run
    Then they pass

  # E32 — Edge case: an LP firm's PAN is a stand-in, and its name a marker when it is an investor's
  Scenario: An LP firm's PAN is a stand-in, and its name a marker when it is an investor's
    When the support machine tests matching "no-pii E32 —" run
    Then they pass

  # E66 — Edge case: a custom field called bank_name is not personal
  Scenario: A custom field called bank_name is not personal
    When the support machine tests matching "no-pii E66 —" run
    Then they pass

  # X6 — Error case: a raw provider reply is refused
  Scenario: A raw provider reply is refused
    When the support machine tests matching "no-pii X6 —" run
    Then they pass

  # X7 — Error case: a personal custom field is refused
  Scenario: A personal custom field is refused
    When the support machine tests matching "no-pii X7 —" run
    Then they pass

  # X8 — Error case: a reply key that is not listed is refused
  Scenario: A reply key that is not listed is refused
    When the support machine tests matching "no-pii X8 —" run
    Then they pass

  # H13 — Happy path: a phone number in a note is blanked, and nobody is alerted
  Scenario: A phone number in a note is blanked, and nobody is alerted
    When the support machine tests matching "no-pii H13 —" run
    Then they pass

  # H14 — Happy path: a known name in a document's name is blanked
  Scenario: A known name in a document's name is blanked
    When the support machine tests matching "no-pii H14 —" run
    Then they pass

  # E33 — Edge case: a name that is not one of the client's people is left alone
  Scenario: A name that is not one of the client's people is left alone
    When the support machine tests matching "no-pii E33 —" run
    Then they pass

  # E34 — Edge case: a number is never taken for a phone
  Scenario: A number is never taken for a phone
    When the support machine tests matching "no-pii E34 —" run
    Then they pass

  # E35 — Edge case: a one-word name is not matched
  Scenario: A one-word name is not matched
    When the support machine tests matching "no-pii E35 —" run
    Then they pass

  # E67 — Edge case: amounts and payment references are kept
  Scenario: Amounts and payment references are kept
    When the support machine tests matching "no-pii E67 —" run
    Then they pass

  # E68 — Edge case: the client's own name is kept, though it is also an investor
  Scenario: The client's own name is kept, though it is also an investor
    When the support machine tests matching "no-pii E68 —" run
    Then they pass

  # X9 — Error case: an email in a column outside the list is blanked and flagged
  Scenario: An email in a column outside the list is blanked and flagged
    When the support machine tests matching "no-pii X9 —" run
    Then they pass

  # X10 — Error case: a value quoted in a database error is blanked
  Scenario: A value quoted in a database error is blanked
    When the support machine tests matching "no-pii X10 —" run
    Then they pass

  # X11 — Error case: without the client's names nothing is returned
  Scenario: Without the client's names nothing is returned
    When the support machine tests matching "no-pii X11 —" run
    Then they pass

  # E75 — Edge case: text that starts like a stand-in is still checked
  Scenario: Text that starts like a stand-in is still checked
    When the support machine tests matching "no-pii E75 —" run
    Then they pass

  # E76 — Edge case: text returned as bytes is still checked
  Scenario: Text returned as bytes is still checked
    When the support machine tests matching "no-pii E76 —" run
    Then they pass

  # E77 — Edge case: text cut up or converted is refused
  Scenario: Text cut up or converted is refused
    When the support machine tests matching "no-pii E77 —" run
    Then they pass

  # E78 — Edge case: LEFT of a text is cut after the last check has read all of it
  Scenario: LEFT of a text is cut after the last check has read all of it
    When the support machine tests matching "no-pii E78 —" run
    Then they pass

  # E79 — Edge case: sorting inside a UNION's arms, or all of it, is refused
  Scenario: Sorting inside a UNION's arms, or all of it, is refused
    When the support machine tests matching "no-pii E79 —" run
    Then they pass

  # E80 — Edge case: a personal field is not a yes or no
  Scenario: A personal field is not a yes or no
    When the support machine tests matching "no-pii E80 —" run
    Then they pass

  # E83 — Edge case: text is only joined to a separator
  Scenario: Text is only joined to a separator
    When the support machine tests matching "no-pii E83 —" run
    Then they pass

  # E59 — Edge case: a turn that does not say is hidden
  Scenario: A turn that does not say is hidden
    When the support machine tests matching "no-pii E59 —" run
    Then they pass

  # E61 — Edge case: with personal data visible, searching by name runs as before
  Scenario: With personal data visible, searching by name runs as before
    When the support machine tests matching "no-pii E61 —" run
    Then they pass

  # E62 — Edge case: with personal data visible, nothing is blanked or flagged
  Scenario: With personal data visible, nothing is blanked or flagged
    When the support machine tests matching "no-pii E62 —" run
    Then they pass

  # X16 — Error case: an unreadable choice is hidden
  Scenario: An unreadable choice is hidden
    When the support machine tests matching "no-pii X16 —" run
    Then they pass

  # E72 — Edge case: the steps say what Claude reads, thinks and remarks, and not the answer twice
  Scenario: The steps say what Claude is doing
    When the support machine tests matching "no-pii E72 —" run
    Then they pass

  # E73 — Edge case: reasoning is asked for only where Claude Code can give it
  Scenario: An older Claude Code
    When the support machine tests matching "no-pii E73 —" run
    Then they pass
