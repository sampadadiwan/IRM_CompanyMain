# Spec Delta

## Purpose

Lets the Support Assistant look inside a document template the user may open, explain which merge
fields are wrong and why a section printed or not for a given record, and — when the user asks and
confirms an overwrite warning — fix the template's automatically fixable problems in place.

## ADDED Requirements

### Requirement: Check a document template from the Support Assistant
The Support Assistant SHALL have a read-only lookup "check document template" that takes a template
(by id or name) and optionally one record (a capital commitment, an investor KYC or a fund) and returns
the Template Check result for the template. The lookup SHALL return results only for a template the
asking user may open and a record the user may open; otherwise it SHALL return "not found or no
access". The same lookup SHALL be available to the firm's external AI clients, under the same access
rules.

#### Scenario: Check a template
- **WHEN** Meera asks about the template "FATCA check" which she may open
- **THEN** the lookup returns its problems, each with field, where, rule, fix, stops-generation and auto-fixable

#### Scenario: Template the user may not open
- **WHEN** a user asks about a template they may not open
- **THEN** the lookup returns "not found or no access" and the assistant gives its fixed access reply

### Requirement: Record check
When given a record, the lookup SHALL additionally evaluate, for that record and without writing any
data, every condition in the template (its value: Yes or No) and every value field (whether it exists
on that record), and SHALL list fields that do not exist on the record and loops whose list is not a
list. Record checks SHALL be available for capital commitment, investor KYC and fund templates; for
any other template the lookup SHALL say "a record check is not available for this kind of template"
and still return the template problems.

#### Scenario: Condition value for Delta LLP
- **WHEN** the lookup checks "FATCA check" for commitment D1234 whose KYC has `ubo_no` 2
- **THEN** it reports the condition `compare_ubo_no_gteq_3` as No and `compare_ubo_no_gteq_2` as Yes

#### Scenario: Field missing on the record
- **WHEN** a template uses `=investor_kyc.custom_fields.ubo_nmbr` and the record's KYC has no such field
- **THEN** the lookup lists that field as "does not exist on this record — prints blank"

#### Scenario: Record check never writes
- **WHEN** a template field names a method that would write data
- **THEN** the record check reports it as an error for that field and no data changes

### Requirement: Document templates guide
The Support Assistant SHALL be able to load a "Document templates" guide on demand, which explains the
merge field kinds, the control-line rule, each Template Check rule with its Word fix, and when to offer
the automatic fix. The guide SHALL NOT be part of the assistant's standing instructions.

#### Scenario: Template question loads the guide
- **WHEN** a user asks why a page printed in a generated document
- **THEN** the assistant loads the Document templates guide before answering

#### Scenario: Other question does not load it
- **WHEN** a user asks why a capital call amount is what it is
- **THEN** the guide is not loaded

### Requirement: Quote checked field names in answers
The assistant's answer SHALL keep merge field names exactly as returned by the template lookup or the
fix in the same answer, and SHALL still remove any other code, file path or internal name.

#### Scenario: Field name kept
- **WHEN** the lookup returned `=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if` and the answer quotes it
- **THEN** the field name appears in the answer shown to the user

#### Scenario: Other identifier still removed
- **WHEN** the answer also contains an internal name the lookup did not return, such as `capital_commitment_doc_generator`
- **THEN** that name is removed from the answer

### Requirement: Overwrite warning before a fix
The Support Assistant SHALL have a "fix document template" action that is available only in its chat,
not to external AI clients, and only for a template the asking user may edit. Its first step SHALL be a
preview that saves nothing and returns an overwrite warning written by the system, naming the template
and its folder, the fixes it would make, the document word count before and after, how many documents
were generated from the template and how many of those are out for e-signature or signed (stating they
will not change), the name of the copy that will keep the old file, and ending with: Reply "yes,
overwrite" to go ahead. The assistant SHALL show the warning unchanged and SHALL NOT fix without being
asked by the user.

#### Scenario: Preview shows the warning
- **WHEN** Meera, who may edit "FATCA check", asks the assistant to fix it
- **THEN** the template is not changed and the answer shows the overwrite warning with 6 changes, 55 words before and after, 12 documents generated from it, 2 out for e-signature or signed, and the copy name "FATCA check (before fix <date time>)"

#### Scenario: View-only user
- **WHEN** a user who may open but not edit a template asks to fix it
- **THEN** the template is not changed and the assistant gives its fixed access reply

#### Scenario: Nothing to fix automatically
- **WHEN** a template's only problem is a section with no end
- **THEN** no warning is shown, nothing changes, and the assistant explains how to add the end in Word

### Requirement: Apply a confirmed fix
The fix SHALL be applied only with a preview made in the same chat, by the same user, for the same
template, whose file has not changed since the preview, no more than 15 minutes old and not used
before; otherwise it SHALL be refused and a fresh preview shown. On apply the system SHALL re-check
that the user may edit the template, run the automatic fix, and only if it is accepted (words
unchanged): save the old file as a separate, non-template document named "<name> (before fix <date
time>)" in the same folder, replace the template's file, store the new check result, record the change
in the template's history, and notify the template's uploader if that is another user. The answer SHALL
list the changes, the problems left for a person, and link the template and the copy, and remind the
user that documents already generated are unchanged.

#### Scenario: Confirmed fix
- **WHEN** Meera replies "yes, overwrite" 2 minutes after the preview
- **THEN** "FATCA check" has the fixed file, "FATCA check (before fix <date time>)" holds the old file and is not a template, the card shows "✓ No problems found", and the answer lists the 6 changes

#### Scenario: Expired preview
- **WHEN** Meera replies "yes, overwrite" 20 minutes after the preview
- **THEN** nothing changes and a fresh overwrite warning is shown

#### Scenario: File changed since preview
- **WHEN** another user replaces the template's file between the preview and "yes, overwrite"
- **THEN** nothing changes and a fresh overwrite warning for the new file is shown

#### Scenario: User declines
- **WHEN** Meera replies "no" to the overwrite warning
- **THEN** nothing changes and the assistant says it left the template as it is

#### Scenario: Partly fixable
- **WHEN** a template has two rule-1 problems and one rule-6 problem and Meera confirms the overwrite
- **THEN** the two rule-1 problems are fixed and saved, and the answer says the section with no end still needs a person

#### Scenario: Uploader notified
- **WHEN** Meera fixes a template that Priya uploaded
- **THEN** Priya gets a notification saying Meera fixed it through the Support Assistant, with a link to the before-fix copy

#### Scenario: Before-fix copy never used for generation
- **WHEN** documents are generated for the fund after a fix
- **THEN** the before-fix copy is not used as a template
