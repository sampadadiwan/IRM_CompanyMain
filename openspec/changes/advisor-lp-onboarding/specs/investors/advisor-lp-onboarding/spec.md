# Spec Delta

## Purpose
Lets a fund give an advisor a narrow per-fund right to onboard LPs, through the onboarding wizard or the onboarding import, with the advisor becoming the investor advisor of what they onboard and seeing nothing else of the fund.

## ADDED Requirements

### Requirement: R1 Grant Onboard on a fund
The system SHALL let a user who may update a fund give another user an Onboard permission on that fund, separate from Create, Read, Update and Destroy. A grant of "Onboarding only" SHALL carry Onboard and no Read.

#### Scenario: Onboarding only
- **WHEN** a fund admin grants Onboarding only on Alpha AIF I
- **THEN** the access right has Onboard set and Read, Create, Update and Destroy unset

#### Scenario: Removal
- **WHEN** the fund admin removes Onboard
- **THEN** the advisor can no longer onboard into the fund and LPs already onboarded stay with the advisor

### Requirement: R2 Entry for advisors
The system SHALL show an Onboard LPs entry only to a user holding Onboard on at least one fund, listing those funds grouped by fund company.

#### Scenario: Funds listed
- **WHEN** an advisor holding Onboard on Alpha AIF I opens Onboard LPs
- **THEN** only Alpha AIF I is listed

#### Scenario: No grant
- **WHEN** a user with no Onboard opens the entry or the wizard for a fund
- **THEN** it is refused

### Requirement: R3 Wizard for advisors
The system SHALL let an advisor run the Onboard Stakeholder wizard for a fund where they hold Onboard, creating the records in the fund's company, all or nothing, and SHALL refuse any other fund, company or tampered field. The commitment step SHALL be required.

#### Scenario: Onboard one LP
- **WHEN** the advisor submits the wizard for a fund they hold Onboard on
- **THEN** the stakeholder, KYC and commitment exist in the fund's company and the records name the advisor as the acting user

#### Scenario: Other fund
- **WHEN** the advisor posts the form for a fund without Onboard
- **THEN** it is refused and nothing is created

### Requirement: R4 Import for advisors
The system SHALL let an advisor upload only the onboarding import, and SHALL accept each row only for a fund where they hold Onboard.

#### Scenario: Mixed sheet
- **WHEN** a sheet has rows for a granted fund and an ungranted fund
- **THEN** the granted rows import and the others fail with a message

#### Scenario: Other import type
- **WHEN** the advisor opens or posts any other import type
- **THEN** it is refused

### Requirement: R5 Default advisor
The system SHALL make the onboarding advisor the investor advisor of each commitment onboarded, unless another advisor is chosen or the advisor step is turned off.

#### Scenario: Default
- **WHEN** the advisor submits without changing the advisor step, or a sheet row has no advisor
- **THEN** the advisor is the investor advisor of the commitment

#### Scenario: Another advisor
- **WHEN** the advisor chooses a colleague
- **THEN** the colleague is the investor advisor

### Requirement: R6 Visibility
The system SHALL show an advisor holding only Onboard nothing of the fund, and after onboarding only the LPs and commitments they advise.

#### Scenario: Nothing else
- **WHEN** the advisor opens fund, commitment and KYC lists
- **THEN** only the LPs they advise appear
