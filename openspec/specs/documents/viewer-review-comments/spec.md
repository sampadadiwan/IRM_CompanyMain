# documents/viewer-review-comments Specification

## Purpose
Lets staff of the firm that owns a document highlight, annotate and discuss it inside the document viewer, while keeping every comment invisible to LPs, advisors, other firms and emailed-link readers.

## Requirements

### Requirement: Fund-side users can comment on a document
The system SHALL give a fund-side user (a user of the firm that owns the document, acting in an employee role, who can open the document) highlight and note tools and a comments panel in the document viewer, and SHALL save each highlight, note and reply against the document with its author and time.

#### Scenario: Fund-side user adds a note
- **WHEN** a fund-side user highlights text on page 4 and enters "Should be 2%"
- **THEN** the comment is saved under that user's name and shows on page 4 and in the comments panel without a separate save action

#### Scenario: Colleague sees a saved comment
- **WHEN** another fund-side user of the same firm opens the document later
- **THEN** the highlight and note are shown on page 4 with the author's full name and time

#### Scenario: Reply threads under a comment
- **WHEN** a fund-side user replies "Fixed in v2" to an existing note
- **THEN** the reply is saved and shown threaded under that note for every fund-side user

### Requirement: Only the author can change or delete a comment
The system SHALL allow a comment to be edited or deleted only by its author, and SHALL refuse any other user's attempt.

#### Scenario: Author deletes own note
- **WHEN** the author deletes their note
- **THEN** the note and its highlight disappear for every fund-side user on their next open

#### Scenario: Colleague cannot edit another's note
- **WHEN** a fund-side user who is not the author tries to edit or delete the note
- **THEN** the viewer offers no edit or delete for it, and a direct request to change it is refused

### Requirement: Outside readers never see comments
The system SHALL NOT show comment tools or load comments for any reader who is not fund-side for the document - LPs, investor advisors, users of another firm and emailed-link readers - and SHALL refuse their direct requests for a document's comments.

#### Scenario: LP opens a commented document
- **WHEN** an LP opens a document that has fund-side comments
- **THEN** the viewer shows no highlights, notes, comment tools or comments button

#### Scenario: Emailed-link reader opens a commented document
- **WHEN** a reader opens the document through an emailed view-only link
- **THEN** no comments or comment tools are shown

#### Scenario: Another firm's staff opens the document
- **WHEN** an employee of a different firm who can open the document opens it
- **THEN** they are treated as an outside reader and see no comments

#### Scenario: Direct request refused
- **WHEN** a user who is not fund-side for the document requests its comments directly
- **THEN** the request is refused and no comment content is returned

### Requirement: Comments never leave the viewer
The system SHALL exclude comments from every downloaded or printed copy of a document, for every user.

#### Scenario: Fund-side user downloads a commented document
- **WHEN** a fund-side user downloads or prints a document that has comments
- **THEN** the downloaded or printed copy contains no highlights or notes

### Requirement: Commenting is notified in-app
The system SHALL send an in-app notification, when a comment or reply is added, to the document's uploader and to every earlier commenter on the document, excluding the comment's author, naming the commenter, the document and the page; it SHALL NOT send email or notify outside readers.

#### Scenario: Uploader notified of a new comment
- **WHEN** Arjun adds a note on page 4 of a document Meera uploaded
- **THEN** Meera receives an in-app notification "Arjun commented on <document> (page 4)" that opens the document

#### Scenario: Author not notified of own comment
- **WHEN** Meera replies to Arjun's note on a document she uploaded
- **THEN** Arjun is notified and Meera is not

### Requirement: Comment limits
The system SHALL reject a comment longer than 5,000 characters and SHALL reject new comments once a document has 1,000 comments, with a message to the user.

#### Scenario: Comment too long
- **WHEN** a fund-side user saves a note of 5,001 characters
- **THEN** the note is not saved and the user sees "Comments can be at most 5,000 characters."
