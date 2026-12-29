# compliance/on-screen-help Specification

## Purpose
Explains every compliance screen on the screen itself, so that a person with no training can tell what they are looking at, what each word means and what a button will do before they press it.

## ADDED Requirements

### Requirement: Key concepts
Compliance home and the fund page's Compliance tab SHALL offer "Key concepts", which opens a popup of three slides showing how packs, checks, results and breaches fit together, with the detail of each idea behind its information icon. It SHALL never open by itself, and SHALL fit a phone. Pages SHALL NOT have a guide button of their own (it was "How this page works" until 2026-12-28, removed as not useful).

#### Scenario: Key concepts from a fund with no pack
- **WHEN** a user presses "Key concepts" on the Compliance tab of a fund
- **THEN** the first of three slides opens, and "Got it" on the last one closes the popup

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
