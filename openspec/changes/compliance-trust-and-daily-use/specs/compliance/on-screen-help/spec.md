# compliance/on-screen-help Specification

## Purpose
Explains every compliance screen on the screen itself, so that a person with no training can tell what they are looking at, what each word means and what a button will do before they press it.

## ADDED Requirements

### Requirement: Page guides
Every compliance page, hub section and the fund page's Compliance tab SHALL offer "How this page works", which opens a popup saying what the page is for, what to do there, an example and what its words mean. It SHALL never open by itself, and SHALL fit a phone.

#### Scenario: Every page has a guide
- **WHEN** a user presses "How this page works" on any compliance page
- **THEN** that page's guide opens; an unknown page name is not found

#### Scenario: Guide fits the role
- **WHEN** a viewer opens a guide
- **THEN** it says who can make changes

### Requirement: Terms and results explained
Every column heading, card and field label on a compliance page SHALL have a tooltip. Lists with results or statuses SHALL offer a popup giving each one's meaning and what to do.

#### Scenario: Every column is explained
- **WHEN** the column headings, cards and labels of any compliance page are checked
- **THEN** each has a tooltip

#### Scenario: Results are explained
- **WHEN** a user presses "What do these mean?"
- **THEN** each result is listed with its meaning and what to do

### Requirement: Actions explained before they run
Approve, Reject, Run now, turning monitoring, AI drafting or AI reading on or off, Confirm facts, Save check and Publish SHALL first show what will change, what is kept and whether it can be undone. Cancel SHALL change nothing.

#### Scenario: Actions say what happens
- **WHEN** Meera turns monitoring off
- **THEN** a popup says what stops and what is kept, and Cancel leaves monitoring on

### Requirement: Help for everyone who may see the page
Tooltips and popups SHALL work by keyboard and return focus when closed. Help SHALL be refused to anyone who may not see compliance.

#### Scenario: Help works by keyboard
- **WHEN** a user without a mouse tabs to a tooltip and a guide
- **THEN** both open, and focus returns to the button when the guide closes

#### Scenario: Help is for compliance users
- **WHEN** an investor requests a guide directly
- **THEN** the request is refused
