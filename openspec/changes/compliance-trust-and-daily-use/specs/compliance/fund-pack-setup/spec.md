# compliance/fund-pack-setup Specification

## ADDED Requirements

### Requirement: Classification from the pack's list
A request to change a fund's classification SHALL accept only a classification of the attached pack's version, and the form SHALL offer that list.

#### Scenario: Classification from the list
- **WHEN** a direct request asks for "Category 9" on a SEBI pack
- **THEN** it is refused with "Choose a classification from this pack"
