# The Template Check's rules, one scenario per rule case
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md#2-rules--phase-1
Feature: Template Check rules
  Each rule matches what the merge engine (Sablon 0.4.3) does with a field, so the problems listed on
  upload are exactly the ones that would print placeholder text, keep a hidden section or break generation

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Golden Angels;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Alpha AIF I" for the entity

# H3 — Happy path: the FATCA template's 7 problems, in document order, with their fixes
Scenario: FATCA rules
  When I upload "fatca_broken" as a new template "FATCA check" for the fund
  Then the template check lists these problems:
    | Field                                                                                                     | Problem                                  | Fix                              |
    | =investor_kyc.custom_fields.compare_ubo_no_gteq_2:if                                                      | Equals sign on a block field             | Delete the "=" at the start      |
    | =investor_kyc.custom_fields.compare_ubo_no_gteq_2:if                                                      | Text on a line the merge engine removes  | to a line of its own             |
    | =investor_kyc.custom_fields.compare_ubo_no_gteq_2:endIf                                                   | Equals sign on a block field             | Delete the "=" at the start      |
    | =investor_kyc.custom_fields.compare_ubo_no_gteq_2:endIf =investor_kyc.custom_fields.compare_ubo_no_gteq_3:if | Two block fields on one line             | on a line of its own             |
    | =investor_kyc.custom_fields.compare_ubo_no_gteq_2:endIf =investor_kyc.custom_fields.compare_ubo_no_gteq_3:if | Text on a line the merge engine removes  | to a line of its own             |
    | =investor_kyc.custom_fields.compare_ubo_no_gteq_3:if                                                      | Equals sign on a block field             | Delete the "=" at the start      |
    | =investor_kyc.custom_fields.compare_ubo_no_gteq_3:endIf                                                   | Equals sign on a block field             | Delete the "=" at the start      |

# E9 — Edge case: :elsif and :elsIf are both accepted
Scenario: Supported else-if spellings
  When I upload "elsif" as a new template "Else if" for the fund
  Then the template "Else if" is saved

# E10 — Edge case: :elseIf is not a keyword the engine accepts; the fix is :elsif
Scenario: Unsupported else-if spelling
  When I upload "else_if" as a new template "Else if typo" for the fund
  Then the template check lists these problems:
    | Field      | Problem                     | Fix        |
    | x:elseIf   | Unknown or misspelt keyword | Use :elsif |

# E11 — Edge case: there is no :unless; it needs a person
Scenario: Unless
  When I upload "unless" as a new template "Unless" for the fund
  Then the template check lists these problems:
    | Field         | Problem                     | Fix                                 |
    | x:unless      | Unknown or misspelt keyword | Use the opposite condition with :if |
    | x:endUnless   | Unknown or misspelt keyword | Use one of                          |

# E12 — Edge case: :endif (lower case) is misspelt; pairing uses the corrected keyword, so no "no end" problem
Scenario: Lower-case endif
  When I upload "endif_lowercase" as a new template "Endif" for the fund
  Then the template check lists these problems:
    | Field   | Problem                     | Fix        |
    | x:endif | Unknown or misspelt keyword | Use :endIf |

# E13 — Edge case: a field with no "=" and no keyword prints its «…» text
Scenario: Bare field
  When I upload "bare" as a new template "Bare" for the fund
  Then the template check lists these problems:
    | Field            | Problem                        | Fix                   |
    | investor_kyc.PAN | Field with no = and no keyword | Add "=" at the start |

# E14 — Edge case: a merge field without the \* MERGEFORMAT switch is ignored by the engine
Scenario: Field without the format switch
  When I upload "no_switch" as a new template "No switch" for the fund
  Then the template check lists these problems:
    | Field        | Problem                           | Fix                        |
    | Qty_in_words | Field the merge engine cannot read | Insert it again as a merge field |

# E15 — Edge case: a space and quotes in the name: the engine cannot read it and it needs a person
Scenario: Name with a space
  When I upload "space_name" as a new template "Space name" for the fund
  Then the template check lists these problems:
    | Problem                            | Fix                                       |
    | Field the merge engine cannot read | Remove the spaces and quotes from the name |

# E16 — Edge case: «…» typed as text is not a field
Scenario: Typed field text
  When I upload "typed" as a new template "Typed" for the fund
  Then the template check lists these problems:
    | Field      | Problem                           | Fix                                  |
    | =fund.name | Typed «…» text, not a merge field | insert a real merge field            |

# E17 — Edge case: a section with no end stops generation
Scenario: Section with no end
  When I upload "no_end" as a new template "No end" for the fund
  Then the template check lists these problems:
    | Field                       | Problem             | Fix                                                      |
    | investor_kyc.individual?:if | Section with no end | Add «investor_kyc.individual?:endIf» where the section should end |

# E18 — Edge case: an end with no start prints as text
Scenario: Stray end
  When I upload "stray_end" as a new template "Stray end" for the fund
  Then the template check lists these problems:
    | Field     | Problem                  |
    | x:endIf   | Section end with no start |

# E19 — Edge case: crossed sections stop generation
Scenario: Crossed sections
  When I upload "crossed" as a new template "Crossed" for the fund
  Then the template check lists these problems:
    | Field   | Problem                                             | Fix                          |
    | a:endIf | Sections cross, or an end does not match its start | Close «b:if» before «a:endIf» |

# E20 — Edge case: an end whose name differs from its start is one problem
Scenario: End name differs
  When I upload "end_name_differs" as a new template "End differs" for the fund
  Then the template check lists these problems:
    | Field   | Problem                                             | Fix                                                |
    | y:endIf | Sections cross, or an end does not match its start | «y:endIf» does not match the open section «x:if» |

# E21 — Edge case: a section on one line keeps the text around it
Scenario: Same-line section
  When I upload "inline" as a new template "Inline" for the fund
  Then the template "Inline" is saved

# E22 — Edge case: every keyword the engine accepts, used correctly
Scenario: Every keyword
  When I upload "clean" as a new template "Every keyword" for the fund
  Then the template "Every keyword" is saved

# E23 — Edge case: a field in the page header is checked and says where it is
Scenario: Header field
  When I upload "header" as a new template "Header" for the fund
  Then the template check lists these problems:
    | Where               | Field                        | Problem                                 |
    | Header: Header text | =investor_kyc.individual?:if | Equals sign on a block field            |
    | Header text         | =investor_kyc.individual?:if | Text on a line the merge engine removes |
    | Header: Header text | =investor_kyc.individual?:endIf | Equals sign on a block field         |

# E24 — Edge case: a loop's table row holding other text loses it; a row needs a person
Scenario: Table row control line
  When I upload "table_row" as a new template "Table row" for the fund
  Then the template check lists these problems:
    | Field         | Problem                                 | Fix                            |
    | rows:each(r)  | Text on a line the merge engine removes | table row: fix it in Word      |

# E62 — Edge case: a branch of a condition whose name has "?" is never seen by the engine (it builds the
# branch's regex from the name, unescaped), so the problem is listed under the keyword rule
Scenario: Else of a condition with a question mark
  When I upload "else_question" as a new template "Else question" for the fund
  Then the template check lists these problems:
    | Field                           | Problem                     | Fix                                          |
    | investor_kyc.individual?:else   | Unknown or misspelt keyword | the condition name contains "?"              |

# E64 — Edge case: a misspelt end is one keyword problem, and it stops generation (the engine never finds «x:endIf»)
Scenario: Misspelt end stops generation
  When I upload "endif_lowercase" as a new template "Endif stops" for the fund
  Then the template check lists these problems:
    | Field   | Problem                     | Fix                         |
    | x:endif | Unknown or misspelt keyword | Use :endIf Stops generation |

# E70 — Edge case: one section ends and the next starts in the same table row: listed (the row cannot be split
# automatically), never a crash
Scenario: Two sections in one table row
  When I upload "row_two_sections" as a new template "Row sections" for the fund
  Then I should see "This template has 3 problems the merge engine cannot handle."
  And the template check lists 3 problems
