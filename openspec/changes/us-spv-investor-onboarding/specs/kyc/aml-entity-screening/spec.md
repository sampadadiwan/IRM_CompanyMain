# Spec Delta

## Purpose

Screens investing companies as companies, and never presents a company screened as a person as cleared.

## ADDED Requirements

### Requirement: Screening uses the entity type
When the vendor's company type is configured, a non-individual US SPV member SHALL be screened with it. Individuals and named owners SHALL be screened as individuals.

#### Scenario: Company type configured
- **WHEN** a company member is screened with the company type configured
- **THEN** the request names the company type

#### Scenario: Indian screening unchanged
- **WHEN** an Indian fund's company KYC is screened
- **THEN** the request is the same as before

### Requirement: Unconfirmed company screening needs review
While a company member of a US SPV was screened as a person, the member SHALL be Needs review until an approver records the screening result.

#### Scenario: Company needs review
- **WHEN** a company member was screened as a person
- **THEN** its status is Needs review and documents cannot be sent

#### Scenario: Result recorded
- **WHEN** an approver records the AML result with a reason
- **THEN** that reason no longer closes the gate
