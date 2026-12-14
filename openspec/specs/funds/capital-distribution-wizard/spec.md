# funds/capital-distribution-wizard Specification

## Purpose

Defines the layout of the capital distribution new and edit forms: a four-step wizard with a
Classic Form fallback, read-only amounts on edit, and one card per distribution fee.

## Requirements

### Requirement: New and edit distribution use one four-step wizard
The new and edit Capital Distribution pages SHALL render the same form partial as a wizard with
the steps "1. What to Expect", "2. Distribution Details", "3. Amounts & Unit Prices" and
"4. Fees & Status". The last step SHALL save the distribution. There SHALL be no separate Review
step.

#### Scenario: Creating a distribution through the wizard
- **WHEN** a fund admin opens New Capital Distribution, starts the wizard, enters a title and date, goes to the next step, enters income and goes to the next step
- **THEN** the wizard shows step "4. Fees & Status"
- **AND** saving creates the distribution with that title, date and income

### Requirement: Classic Form shows every step at once
The wizard SHALL offer a Classic Form toggle that shows all steps on one page, and a Wizard toggle
that returns to the steps. Field names and ids SHALL be the same in both modes.

#### Scenario: Switching to Classic Form
- **WHEN** a user clicks Classic Form on the distribution wizard
- **THEN** every distribution field is visible on one page and can be saved from there

### Requirement: Payment-driving amounts are read-only on edit
When an existing distribution is edited, the distribution basis, sold investments, income, face
value for redemption and reinvestment fields SHALL be disabled and not submitted. Unit prices SHALL
stay editable. Step 1 SHALL tell the user that the amounts are shown for reference. A changed
distribution date SHALL ask for confirmation before saving, on edit only.

#### Scenario: Income locked on edit
- **WHEN** a user opens a saved distribution's edit wizard at the amounts step
- **THEN** the income field is read-only

#### Scenario: Date change confirmation only on edit
- **WHEN** a user changes the distribution date of a saved distribution and saves
- **THEN** a confirmation is shown before the change is submitted
- **AND** no such confirmation is wired on the new distribution form

### Requirement: Each fee is a numbered card
Each distribution fee row SHALL be a card headed "Fee N". N SHALL follow the visible rows, so
adding or deleting a fee renumbers them. The header SHALL hold the fee's Delete action. The
first fee's header SHALL also hold Copy To All, which copies that fee's details to every other fee;
the other fees SHALL NOT show it. A fee name too long for its field SHALL be truncated with an ellipsis, and a saved name
SHALL show in full on hover.

#### Scenario: Fees renumber after a delete
- **WHEN** a distribution has fees "Fee 1", "Fee 2" and "Fee 3" and the user deletes Fee 2
- **THEN** the remaining fees are headed "Fee 1" and "Fee 2"
