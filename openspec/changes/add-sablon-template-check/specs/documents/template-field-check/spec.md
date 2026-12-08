# Spec Delta

## Purpose

Checks every merge field of a Word document template against the merge engine's rules, so a template
whose fields would be ignored, misread or break the merge is refused on upload, flagged on its page,
named at generation time, and corrected only by rule-based fixes that never change the document's words.

## ADDED Requirements

### Requirement: Template Check rules
The system SHALL check a Word (.docx) template's main body, headers and footers and report one problem
per offending merge field, each with the field as written, the text just before it (up to 60
characters), the rule broken, the fix to make in Word, whether it stops generation, and whether it can
be fixed automatically. The rules SHALL be:
1. a block field (`:if`, `:elsif`, `:else`, `:endIf`, `:each(x)`, `:endEach`) that starts with `=`;
2. a field ending in an unknown or misspelt keyword (e.g. `:elseif`, `:elseIf`, `:unless`, `:endif`);
3. a field with no leading `=` and no keyword;
4. a merge field the engine cannot read (a space or quote in its name, or no `\* MERGEFORMAT` switch);
5. text typed as «…» that is not a real merge field;
6. a section start with no matching end;
7. a section end with no matching start;
8. sections that cross, or an end whose name differs from its start;
9. block fields of two different multi-line sections on one control line (paragraph or table row);
10. other text on the control line of a multi-line section.
Rules 6, 8 and 9 SHALL be marked as stopping generation; the rest as warnings. Rules 1, 2 (only
`:elseif`/`:elseIf` → `:elsif`, `:endif`/`:EndIf` → `:endIf`, `:endeach` → `:endEach`), 3, 4 (missing
switch only), 5, 9 and 10 SHALL be marked as automatically fixable. The check SHALL accept exactly the
keywords the merge engine accepts: `:if`, `:if(predicate)`, `:elsif`, `:elsIf`, `:else`, `:endIf`,
`:each(item)`, `:endEach`, `@name:start`/`@name:end`, `comment`/`endComment`.

#### Scenario: Equals sign on a condition
- **WHEN** a template contains the fields `=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if` and `=investor_kyc.custom_fields.compare_ubo_no_gteq_3:endIf`
- **THEN** the check reports two rule-1 problems, each a warning, automatically fixable, with the fix "Delete the = at the start"

#### Scenario: Two block fields on one line
- **WHEN** a paragraph reads "Date: Place: «a:endIf» «b:if»" and section a and section b each span several paragraphs
- **THEN** the check reports a rule-9 problem (stops generation, auto-fixable) and a rule-10 problem for the text "Date: Place:"

#### Scenario: Supported else-if spelling
- **WHEN** a template uses `x:if`, `x:elsif`, `x:else`, `x:endIf`
- **THEN** the check reports no problem

#### Scenario: Unsupported else-if spelling
- **WHEN** a template uses `x:elseIf`
- **THEN** the check reports a rule-2 problem with the fix "Use :elsif", automatically fixable

#### Scenario: Section with no end
- **WHEN** a template has `x:if` and no `x:endIf`
- **THEN** the check reports a rule-6 problem that stops generation and is not automatically fixable

#### Scenario: Field without format switch
- **WHEN** a merge field's code is `MERGEFIELD Qty_in_words` with no `\* MERGEFORMAT`
- **THEN** the check reports a rule-4 problem, automatically fixable

#### Scenario: Name with a space
- **WHEN** a merge field's code is `MERGEFIELD "=collected amount" \* MERGEFORMAT`
- **THEN** the check reports a rule-4 problem that is not automatically fixable

#### Scenario: Same-line section keeps its text
- **WHEN** a paragraph reads "Dear «x:if»Mr «x:endIf»Rao"
- **THEN** the check reports no problem

#### Scenario: Clean template
- **WHEN** every field is a value field starting with `=` or a correctly paired block field on its own line
- **THEN** the check reports no problems and counts the value fields, conditions and loops

### Requirement: Refuse a template upload with problems
The system SHALL run the Template Check when a Word document marked as a template is created, or when an
existing template's file is replaced, and SHALL refuse to save it when any problem is found, showing
"This template has N problems the merge engine cannot handle." and one row per problem (at most 50, then
"…and M more problems"). The system SHALL NOT check, or refuse, a save that does not change the file,
a non-template document, or a template that is not a Word file.

#### Scenario: Upload refused
- **WHEN** a user saves a new template whose file has 7 problems
- **THEN** the document is not saved and the form lists the 7 problems with where, field and fix

#### Scenario: Replace refused keeps the stored file
- **WHEN** a user replaces a clean template's file with a file that has a problem
- **THEN** the save is refused and the template keeps its previous file

#### Scenario: Rename a stored template with problems
- **WHEN** a user changes only the name of a template whose stored check lists problems
- **THEN** the save succeeds

#### Scenario: PDF template not checked
- **WHEN** a user saves a PDF document marked as a template
- **THEN** no check runs and the save succeeds

### Requirement: Template check card
The system SHALL show a "Template check" card on the page of every Word template, with the stored
result: "✓ No problems found" or "⚠ N problems found" and the problem rows, and the time it was
checked. A template never checked SHALL show "Not checked yet" and a "Check now" button that runs the
check in the background and updates the card without a page reload. The page SHALL NOT run the check
while loading.

#### Scenario: Card after a clean upload
- **WHEN** a user opens a template saved with no problems
- **THEN** the card shows "✓ No problems found" and the time it was checked

#### Scenario: Check now on a stored template
- **WHEN** a user clicks "Check now" on a template never checked
- **THEN** the check runs in the background and the card then shows its result without a page reload

### Requirement: Check stored templates once
The system SHALL provide an operator task that runs the Template Check over every stored Word template
of one firm or all firms and stores each result, without changing any template, sending any
notification or refusing anything. It SHALL report how many templates were checked and how many have
problems, per rule.

#### Scenario: One-off run
- **WHEN** an operator runs the stored-template check for a firm with 3 templates, one of which has a rule-1 problem
- **THEN** all 3 cards show a result, the report says 3 checked, 1 with problems, and no template file changes

### Requirement: Template problems at generation
Before merging, document generation SHALL read each template's stored check result, running and storing
the check first when the template has none. A template with a problem that stops generation SHALL be
skipped for every record in that run, with one message naming the template and its problems in the
run's notification and error email; other templates in the run SHALL still generate. A template with
only warning problems SHALL generate as before, and the run SHALL add one warning per template (not per
record): "Template '<name>' has N problems that can put wrong content in documents — open its Template
check." A template with no problems SHALL generate with no added message.

#### Scenario: Stop problem
- **WHEN** a capital commitment run uses a template whose stored check has a rule-6 problem
- **THEN** no document is generated from that template, the user is told "'<name>' was not generated: the section starting «x:if» has no end", and other templates in the run generate

#### Scenario: Warning problem
- **WHEN** a run for 10 commitments uses a template whose stored check has 4 rule-1 problems
- **THEN** 10 documents are generated and one warning names the template and its 4 problems

#### Scenario: Never checked
- **WHEN** a run uses a template with no stored check result
- **THEN** the check runs once, its result is stored on the template, and the run proceeds by that result

### Requirement: Automatic template fix
The system SHALL offer an automatic fix that applies only the fixes marked automatically fixable, to a
scratch copy of the file, and SHALL accept the result only when every paragraph and every word of the
document text is identical, in order, before and after, and the fixed file opens and can be checked.
An operation whose result would change the document's words SHALL be left undone and reported as "could not be fixed safely"; the other operations SHALL still apply. It SHALL report each change made and each problem left for a person. The fix SHALL be offered only
through the Support Assistant (capability `ai/support-assistant-template-help`).

#### Scenario: FATCA fix
- **WHEN** the automatic fix runs on a template with four rule-1 problems, one rule-9 problem and two rule-10 problems
- **THEN** it deletes the four leading "=", splits two lines so each block field is alone, reports 6 changes fixing 7 problems, the words are unchanged, and the re-check finds no problems

#### Scenario: Word change refused
- **WHEN** a line reads "Place:«a:endIf»Mumbai" with no spaces, so splitting it would change the words, and the template also has a rule-1 problem
- **THEN** the rule-1 problem is fixed, that line is left unsplit and reported as "could not be fixed safely", and the words are unchanged

### Requirement: AI template fixer follows the same rules
The "Fix Me" template fixer SHALL refuse to insert a block field starting with `=` or using a keyword the
merge engine does not accept (including `:elseIf`), SHALL describe `:elsif` as the else-if keyword, and
SHALL list the Template Check result of its draft in its result.

#### Scenario: Fixer refuses equals on a condition
- **WHEN** the fixer tries to insert the field `=investor_kyc.individual?:if`
- **THEN** the insert is refused with a message saying block fields never start with "="

#### Scenario: Fixer draft checked
- **WHEN** the fixer saves a draft
- **THEN** its result shows the draft's Template Check problems, or "No problems found"
