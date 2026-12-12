# Spec Delta

## ADDED Requirements

### Requirement: A new KYC's lookup needs an investor
Submitting the lookup form of a new KYC without an investor SHALL be refused before anything is saved, for
both Next and Continue without CKYC/KRA. A screen user SHALL see the lookup form again with "Investor must be
chosen"; an API caller SHALL receive an unprocessable-entity answer naming the investor. No KYC SHALL be
created.

#### Scenario: Continue without and no investor
- **WHEN** a fund user opens the new KYC lookup form, chooses no investor and clicks Continue without CKYC/KRA
- **THEN** the lookup form is shown again with "Investor must be chosen" and no KYC is created

#### Scenario: API call without an investor
- **WHEN** an API caller posts the lookup of a new KYC with no investor
- **THEN** the answer is unprocessable entity naming the investor, and no KYC is created
