# Spec Delta

## Purpose

Turns a written description of any loan into structured terms that a person can correct and check before approval.

## ADDED Requirements

### Requirement: AI drafts terms from a description
The system SHALL turn a description into structured terms, link each term to its source sentence, and list anything it could not model.

#### Scenario: Description drafted
- **WHEN** a description is submitted and AI is on
- **THEN** terms, open questions, assumptions and unmodelled sentences are shown

#### Scenario: Sentence not modelled
- **WHEN** a sentence fits no known term
- **THEN** it is quoted as not modelled and, if it affects cash, the loan is marked partly modelled

### Requirement: AI never decides or calculates
The system SHALL calculate every amount in its own code and SHALL NOT let AI save, submit or approve terms.

#### Scenario: Unknown terms refused
- **WHEN** the AI returns something outside the known terms or without a source
- **THEN** it is dropped and listed for the user

#### Scenario: Instructions in the text are ignored
- **WHEN** the description contains instructions to the AI
- **THEN** they are treated as text and nothing else happens

### Requirement: The user can correct the draft
The system SHALL accept answers, nudges in words, direct edits, known figures and an uploaded schedule, and SHALL show each proposed change with its effect on payments before applying it.

#### Scenario: Question answered
- **WHEN** an open question is answered
- **THEN** the term is filled and the schedule updates

#### Scenario: Nudge in words
- **WHEN** the user describes a correction
- **THEN** only the affected terms are proposed, before and after, and nothing changes until accepted

#### Scenario: Known figure matched
- **WHEN** the user gives a payment they know
- **THEN** readings of the terms that give it are offered and the system checks the figure itself

#### Scenario: Known figure cannot be matched
- **WHEN** no reading gives the figure
- **THEN** the system says so and changes nothing

#### Scenario: Edited term is locked
- **WHEN** the user edits a term directly
- **THEN** later AI proposals cannot change it without asking

#### Scenario: Change undone
- **WHEN** the user undoes a round
- **THEN** the terms and schedule return to the previous round

### Requirement: Only a complete definition can be submitted
The system SHALL block submission until questions are answered, assumptions confirmed, sentences accounted for and known figures matched.

#### Scenario: Incomplete definition blocked
- **WHEN** something is still open
- **THEN** Submit is disabled and says what remains

### Requirement: AI use is controlled
The system SHALL keep AI drafting off until the firm switches it on, limit its use, and record what was sent.

#### Scenario: AI switched off
- **WHEN** AI is off for the firm
- **THEN** typing terms still works and AI drafting is refused

#### Scenario: Drafted from a term sheet
- **WHEN** a term sheet is uploaded instead of typed text
- **THEN** terms are drafted the same way and each names the page it came from

#### Scenario: Too many requests
- **WHEN** a user or firm passes the hourly or daily limit
- **THEN** the request is refused with when to try again, and typing terms still works

#### Scenario: AI unavailable
- **WHEN** the AI fails or takes too long
- **THEN** the description is kept and the user can retry or type the terms

#### Scenario: Examples stay within the firm
- **WHEN** a firm's approved terms are used as examples
- **THEN** no other firm's terms are ever included
