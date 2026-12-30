# Spec Delta

## Purpose

Lets each firm set the wording, statements, validity and reuse of the US eligibility declaration for its SPVs, while the system keeps fixed meanings to decide who qualifies.

## ADDED Requirements

### Requirement: Firm sets the declaration
Company admins of a firm SHALL be able to set, on an SPV template and on each US SPV, the statement, the wording of every question and choice, the statements to tick, the validity of 1 to 60 months and whether an earlier declaration is taken. A new SPV SHALL start with a copy of its template's settings. Settings SHALL exist only for US SPVs of a firm with the SPV feature on, on every deployment.

#### Scenario: Copied to a new SPV
- **GIVEN** template statement 'Template words'
- **WHEN** SPV made, then the template changed
- **THEN** SPV keeps 'Template words'

#### Scenario: Every deployment
- **GIVEN** US SPV on the India site, SPV feature on
- **WHEN** SPV opened
- **THEN** declaration settings are offered

#### Scenario: Switch off
- **GIVEN** the firm's SPV feature is off
- **WHEN** SPV opened
- **THEN** no declaration settings

#### Scenario: Months out of range
- **WHEN** settings posted
- **THEN** refused

#### Scenario: Only company admins
- **GIVEN** employee, investor, other firm
- **WHEN** open and post the settings
- **THEN** refused

### Requirement: Meanings decide
Every choice SHALL carry a fixed meaning, and only the meaning SHALL decide whether the investor may pass. A "none of these" choice MUST always be offered. A firm SHALL be able to hide other choices and add choices with one of the fixed meanings.

#### Scenario: Own wording
- **GIVEN** SPV with a statement, own words for Income, 24 months
- **WHEN** Maya answers, Priya accepts
- **THEN** meaning income, valid 24 months, exact words kept

#### Scenario: Hidden and added choices
- **GIVEN** Income hidden, own choice meaning None
- **WHEN** Maya picks it, Priya accepts
- **THEN** Income never shown; Blocked

#### Scenario: Choices refused
- **WHEN** every choice hidden; None left out
- **THEN** refused

#### Scenario: Hidden choice refused
- **GIVEN** Income hidden
- **WHEN** forged request
- **THEN** refused

### Requirement: Wording is kept and compared
Each declaration SHALL keep the exact wording the investor read. A declaration SHALL count for an SPV only when that wording is identical to the SPV's, the SPV takes earlier declarations or it was given for that SPV, and the SPV's validity has not passed. With unchanged settings, existing declarations MUST remain valid.

#### Scenario: Identical wording reused
- **GIVEN** two SPVs, identical own words and one checkbox
- **WHEN** Maya ticks in the first
- **THEN** second asks only for the tick

#### Scenario: Existing declarations stay valid
- **GIVEN** accepted before words were kept
- **WHEN** members opened; settings saved unchanged
- **THEN** Eligible both times

#### Scenario: Different wording
- **GIVEN** Maya accepted, in two SPVs
- **WHEN** one SPV's words changed
- **THEN** Blocked there, Eligible in the other

#### Scenario: Validity per SPV
- **GIVEN** accepted 7 months ago
- **WHEN** SPV set to 6, then 8 months
- **THEN** expired, then valid; one alert for that SPV

#### Scenario: Event disclosed elsewhere
- **GIVEN** event in a newer declaration on another SPV's words
- **WHEN** members opened; then accepted
- **THEN** Needs review, then Blocked

#### Scenario: Limits use this SPV's declaration
- **GIVEN** 5 owners here, 1 on another SPV's words
- **WHEN** members opened
- **THEN** counts 5

#### Scenario: Before a commitment
- **GIVEN** every SPV has its own words
- **WHEN** KYC opened
- **THEN** no declaration offered until there is a commitment

#### Scenario: Wording changed while answering
- **GIVEN** form open
- **WHEN** words change, Maya saves
- **THEN** nothing saved; new words shown

#### Scenario: Reuse off
- **GIVEN** accepted, identical words
- **WHEN** reuse switched off
- **THEN** own declaration needed

### Requirement: Statements are ticked once per SPV
Statements SHALL be answered once per SPV and investing entity by the investor's side, keeping the exact text, who and when. A required statement not ticked SHALL block signing and capital calls.

#### Scenario: Required statement
- **GIVEN** 1 required, 1 optional added
- **WHEN** Maya ticks the required one
- **THEN** Blocked before, ready after; words, who and when kept

#### Scenario: Required statement holds money
- **GIVEN** required statement not ticked
- **WHEN** payment recorded
- **THEN** refused with the reason

#### Scenario: Changed statement
- **GIVEN** ticked, then reworded
- **WHEN** members opened
- **THEN** asked again; old answer kept

#### Scenario: Required statement missing
- **GIVEN** required statement
- **WHEN** sent unticked
- **THEN** refused by the server

#### Scenario: SPV of somebody else
- **GIVEN** Maya is not in it
- **WHEN** opens its declaration and statements
- **THEN** refused

#### Scenario: Only the investor ticks
- **GIVEN** Priya
- **WHEN** posts the statement ticked
- **THEN** refused
