# funds/portfolio-holdings-income-column Specification

## Purpose
Lets a firm show each holding's Portfolio Income (the cash actually received from it) as an optional, sortable
column of a fund's holdings table, next to its cost, FMV and gains.

## Requirements

### Requirement: Portfolio Income is offered as a holdings table column
The columns a firm may add to a fund's holdings table (one row per company and instrument) SHALL include
"Portfolio Income", listed among the holding's own columns, in the columns panel's "Add a column" list and in
Configure Grids for the holding record type.

#### Scenario: Offered in the columns panel
- **WHEN** a company admin opens the columns panel of a fund's holdings table and the firm has not added Portfolio Income
- **THEN** "Add a column" SHALL offer "Portfolio Income" in the holding's own group

#### Scenario: Offered in Configure Grids
- **WHEN** a company admin opens Configure Grids for the firm's holding record type
- **THEN** "Portfolio Income" SHALL be among the columns offered

#### Scenario: Not offered again once listed
- **WHEN** Portfolio Income is already one of the listed columns in the panel
- **THEN** "Add a column" SHALL NOT offer it again

### Requirement: Portfolio Income cell value
Once the column is saved, each row of the holdings table SHALL show, under the heading "Portfolio Income", the sum
of the holding's portfolio cashflows tagged Actual, in the fund's currency and formatted as the table's other
amount columns are. Cashflows not tagged Actual SHALL NOT be counted. A holding with no Actual cashflows SHALL show
zero.

#### Scenario: Actual cashflows summed
- **WHEN** a holding has Actual cashflows of 12,50,000 and 2,50,000 and a non-Actual cashflow of 5,00,000, and the firm's holdings columns include Portfolio Income
- **THEN** that holding's Portfolio Income cell SHALL show 15,00,000 in the fund's currency

#### Scenario: No Actual cashflows
- **WHEN** a holding has no Actual cashflows and the firm's holdings columns include Portfolio Income
- **THEN** that holding's Portfolio Income cell SHALL show zero

#### Scenario: Added from the panel
- **WHEN** a company admin adds Portfolio Income in the columns panel and saves
- **THEN** the holdings table SHALL reload with a "Portfolio Income" heading and each holding's income value

### Requirement: Sort by Portfolio Income
The "Portfolio Income" heading of the holdings table SHALL be a sort link that orders the holdings by their
Portfolio Income amount, ascending then descending, as the other amount columns do.

#### Scenario: Sort highest first
- **WHEN** the holdings table shows Portfolio Income and the user sorts by it descending
- **THEN** the holding with the highest Portfolio Income SHALL be the first row and the one with the lowest the last

#### Scenario: Sort lowest first
- **WHEN** the user sorts the holdings table by Portfolio Income ascending
- **THEN** the holding with the lowest Portfolio Income SHALL be the first row

### Requirement: Defaults and other grids unchanged
Making Portfolio Income available SHALL NOT change the holdings table's default columns for a firm with no saved
columns, and SHALL NOT add Portfolio Income to the columns offered for the fund's per-transaction grid (one row
per buy or sell), whose rows would otherwise repeat the holding's income.

#### Scenario: Default columns unchanged
- **WHEN** a firm with no saved holdings columns opens a fund's holdings table
- **THEN** the table headings SHALL be the same as before this change, without "Portfolio Income"

#### Scenario: Not offered on the per-transaction grid
- **WHEN** a company admin opens the columns panel of the fund's per-transaction grid
- **THEN** "Add a column" SHALL NOT offer Portfolio Income, under the transaction's own columns or under its related holding
