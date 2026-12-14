# Spec Delta

## MODIFIED Requirements

### Requirement: Configure Grids shows the same list
The Configure Grids page (reached from the Form Types list and page, the report page and the report card, at its
existing address) SHALL show the same column list, add controls and Save as the columns panel, for that form type
or report, starting from its saved columns or, when none, the record type's standard columns. Each saved column
SHALL also offer Show, Edit and Delete as before; Delete SHALL ask for confirmation and remove the column at once.
Users not allowed to save columns SHALL be refused as before.

Report Builder reports manage their columns in the builder, not on this page. For a Report Builder report the
report page SHALL offer **Edit columns** instead of Configure Grids, shown only to users who may edit the report,
opening the builder on its Columns tab; and opening the Configure Grids address for a Report Builder report of the
user's firm SHALL take the user to the same place instead of refusing them.

#### Scenario: From a form type page
- **WHEN** the admin clicks Configure Grids on the Investor form type page
- **THEN** the page shows the Investor columns in the same list as the panel, each saved column with Show, Edit and Delete

#### Scenario: Delete a column on the full page
- **WHEN** the admin clicks Delete on a saved column and confirms
- **THEN** the column is removed at once and the list shows the rest

#### Scenario: A second form type of the same record type
- **WHEN** the admin clicks Configure Grids on the "Feeder" Capital Commitment form type
- **THEN** the panel edits the Feeder form type's columns

#### Scenario: From a report page
- **WHEN** the admin clicks Configure Grids on a report with no columns of its own
- **THEN** the panel edits that report's columns, starting from the standard columns

#### Scenario: Save on the full page
- **WHEN** the admin reorders columns on the Configure Grids page and saves
- **THEN** the page refreshes in place showing the new order

#### Scenario: Another firm's Configure Grids
- **WHEN** an admin opens the Configure Grids page for another firm's form type
- **THEN** the request is refused

#### Scenario: Report Builder report page offers Edit columns
- **WHEN** a user who may edit a Report Builder report opens that report's page
- **THEN** the page shows Edit columns and no Configure Grids, and Edit columns opens the builder on its Columns tab

#### Scenario: Old Configure Grids address for a Report Builder report
- **WHEN** a user opens the Configure Grids address for a Report Builder report of their firm
- **THEN** they land on the builder's Columns tab for that report, not "Access Denied"

#### Scenario: Another firm's Report Builder report
- **WHEN** a user opens the Configure Grids address for another firm's Report Builder report
- **THEN** the request is refused

#### Scenario: Edit columns enforced at the builder
- **WHEN** a user pastes the builder Columns-tab address that Edit columns opens, for another firm's Report Builder report
- **THEN** the request is refused
