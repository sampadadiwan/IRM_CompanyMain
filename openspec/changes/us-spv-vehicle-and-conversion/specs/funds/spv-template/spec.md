# Spec Delta

## Purpose

Lets a firm choose once everything that is the same from SPV to SPV, and create each new SPV from that choice.

## ADDED Requirements

### Requirement: Firm manages SPV templates
The system SHALL let a company admin create and edit SPV templates holding market, structure, state, exemptions, investor cap, unit class, fees, carry, account number prefix, first close name and a source fund for document templates.

#### Scenario: Template saved
- **WHEN** an admin saves a valid template
- **THEN** it is listed and can be chosen for a new SPV

#### Scenario: Invalid template
- **WHEN** an admin saves a template with a missing name or unit class, a duplicate name, or a percentage outside 0 to 100
- **THEN** it is not saved and the errors are shown

#### Scenario: Source fund of another firm
- **WHEN** a template names a source fund the firm does not own
- **THEN** it is not saved

### Requirement: An SPV is created from a template
The system SHALL create, in one step, an SPV fund with its SPV facts, default unit class, fee terms, account numbering and copies of the source fund's investor document templates.

#### Scenario: New SPV from template
- **WHEN** an admin creates a new SPV from a template
- **THEN** an SPV with no commitments exists with all of the above

#### Scenario: Template edited later
- **WHEN** a template is changed after an SPV was made from it
- **THEN** that SPV does not change

#### Scenario: Name already used
- **WHEN** the SPV name matches an existing fund of the firm
- **THEN** nothing is created and the message names the fund

#### Scenario: No source fund
- **WHEN** the template has no source fund
- **THEN** the SPV is created with no document templates
