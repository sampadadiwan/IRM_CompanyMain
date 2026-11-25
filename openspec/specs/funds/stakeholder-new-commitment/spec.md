# funds/stakeholder-new-commitment Specification

## Purpose

Lets a user start a new capital commitment from a stakeholder's Commitments tab, where no fund is
in context, and choose the fund on the commitment form.

## Requirements

### Requirement: New Commitment on a stakeholder's Commitments tab lists the form types
On a stakeholder's Commitments tab, a non-investor user who may create a commitment in at least one
fund SHALL see New Commitment. When the entity has more than one Capital Commitment form type, it
SHALL be a menu listing them by tag, like New KYC; otherwise a single button. Choosing one SHALL open
the new commitment form of that form type, with the stakeholder preselected, on the first fund (by
name) the user may create a commitment in.

#### Scenario: Single form type
- **WHEN** a company admin opens stakeholder "Acme LP"'s Commitments tab and clicks New Commitment
- **THEN** the new commitment form opens for the first fund, "Alpha Fund", with "Acme LP" selected

#### Scenario: Several form types
- **WHEN** the entity has commitment form types "Default", "Domestic" and "Offshore"
- **THEN** New Commitment on the stakeholder's Commitments tab lists "Default", "Domestic" and "Offshore"
- **AND** choosing "Offshore" opens the new commitment form of type "Offshore" for the first fund

### Requirement: The new commitment form has a Fund select
The new commitment form SHALL have a Fund select listing, by name, the funds of the entity the user
may create a commitment in, and SHALL always have one selected: the fund it was opened from, or else
the first in the list. Choosing another fund SHALL reload the form for it, keeping the stakeholder
and form type, because fund closes, unit types, currency and custom fields come from the fund. An existing commitment's fund SHALL NOT be changeable on edit.

#### Scenario: Choosing the fund
- **WHEN** a user opens New Commitment from stakeholder "Acme LP" and chooses "Beta Fund" in the Fund select
- **THEN** the form is for "Beta Fund" with "Acme LP" selected

#### Scenario: Opened from a fund
- **WHEN** a company admin clicks New Commitment on "Alpha Fund"'s Commitments list
- **THEN** the new commitment form is for "Alpha Fund", selected in the Fund select

#### Scenario: Submitted without a fund
- **WHEN** a new commitment is submitted with no fund
- **THEN** the user is sent back to the new commitment form, on the first fund, asked to select a fund
