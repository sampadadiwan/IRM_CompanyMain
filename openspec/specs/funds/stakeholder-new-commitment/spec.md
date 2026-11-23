# funds/stakeholder-new-commitment Specification

## Purpose

Lets a user start a new capital commitment from a stakeholder's Commitments tab, where no fund is
in context.

## Requirements

### Requirement: New Commitment asks for the fund on a stakeholder's Commitments tab
On a stakeholder's Commitments tab, a non-investor user SHALL see a New Commitment menu. The menu
SHALL list, by name, the funds in their policy scope that they may update. Choosing a fund SHALL
open the new commitment form for that fund with the stakeholder preselected. When the entity has
more than one Capital Commitment form type, each fund SHALL be listed once per form type, as
"Fund - Tag". The menu SHALL NOT be shown when no fund qualifies.

#### Scenario: Choosing a fund from the menu
- **WHEN** a company admin with funds "Alpha Fund" and "Beta Fund" opens stakeholder "Acme LP"'s Commitments tab and chooses "Beta Fund" from New Commitment
- **THEN** the new commitment form is for "Beta Fund" with "Acme LP" selected

### Requirement: A fund's Commitments list keeps its own button
A fund's own Commitments list SHALL keep its single New Commitment button and SHALL NOT show the
fund menu.

#### Scenario: Fund Commitments list
- **WHEN** a company admin opens a fund's Commitments list
- **THEN** the New Commitment fund menu is not shown
