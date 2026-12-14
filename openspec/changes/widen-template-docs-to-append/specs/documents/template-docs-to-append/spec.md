# Spec Delta

## Purpose

A template's "Docs to append" list names the investor KYC documents that are added to the end of every document generated from that template. This capability sets how long that list may be and what happens when it is too long.

## ADDED Requirements

### Requirement: Docs to append holds up to 2000 characters
The system SHALL save a template's Docs to append list of up to 2000 characters, counting letters, spaces and commas, and SHALL show the saved list in full on the template's page.

#### Scenario: A list longer than 255 characters is saved and shown
- **WHEN** a user saves a template whose Docs to append list is 310 characters long
- **THEN** the template is saved
- **AND** the template's page shows the whole 310-character list under "Documents to Append"

#### Scenario: A list of exactly 2000 characters is saved
- **WHEN** a user saves a template whose Docs to append list is exactly 2000 characters long
- **THEN** the template is saved with the whole list

#### Scenario: A blank list is still allowed
- **WHEN** a user saves a template with a blank Docs to append list
- **THEN** the template is saved and nothing is appended to generated documents

### Requirement: Docs to append longer than 2000 characters is refused with a message
The system SHALL refuse to save a Docs to append list longer than 2000 characters, SHALL leave the stored list unchanged, and SHALL show the message "Template docs to append is too long (maximum is 2000 characters)" on the document form. The form's Docs to append input SHALL NOT accept more than 2000 characters.

#### Scenario: A list of 2001 characters is refused
- **WHEN** a user saves a template whose Docs to append list is 2001 characters long
- **THEN** the template is not saved
- **AND** the user sees "Template docs to append is too long (maximum is 2000 characters)"
- **AND** the template's previous Docs to append list is unchanged

#### Scenario: The form input is limited to 2000 characters
- **WHEN** a user opens the document form with Template ticked
- **THEN** the Docs to append input accepts at most 2000 characters
