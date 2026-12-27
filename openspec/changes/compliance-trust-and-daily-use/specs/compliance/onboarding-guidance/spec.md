# compliance/onboarding-guidance Specification

## MODIFIED Requirements

### Requirement: Terms and pages explained in place
Every compliance page SHALL open with a one- or two-line description of what it is for. Every compliance term in a column heading, label or status SHALL carry a tooltip. Tooltip wording SHALL come from one glossary, matching the design's Key concepts. Each page's "How this page works" button SHALL open that page's guide, which links to the compliance user guide at that page's own section.

#### Scenario: Terms explained in place
- **WHEN** Meera hovers the information icon beside the status "Explained"
- **THEN** the tooltip reads "An approver accepted this breach with a reason. It is not fixed. It reopens if a new name fails, an accepted one gets worse, or the review date arrives."

#### Scenario: Guide opens at the page's section
- **WHEN** Meera opens the register's page guide and presses its user guide link
- **THEN** the compliance user guide opens at its register section

### Requirement: Section bar on every page
Every compliance page SHALL show one section bar: Home, Register, Approvals, Duties, Facts to confirm, Packs, Setup. Approvals SHALL be shown to editors and approvers. The current section SHALL be active. The bar SHALL show counts of items that need action, requests waiting for the user's decision, due duties and waiting facts.

#### Scenario: Section bar on every page
- **WHEN** there are 3 open items, 2 requests to decide, 1 duty due and 6 facts waiting
- **THEN** the bar reads "Home · Register (3) · Approvals (2) · Duties (1) · Facts to confirm (6) · Packs · Setup"

#### Scenario: Section bar loads sections in place
- **WHEN** Meera opens Compliance with the Register tab selected (or clicks Register on the Compliance hub)
- **THEN** the Register pill is active and its pane loads lazily into the page from the register's own URL, without a full page visit; on other compliance pages the same pill returns to the hub with that tab open

#### Scenario: Step popups
- **WHEN** Meera clicks the "Map inputs" circle in the Getting started rail
- **THEN** a popup, like every other journey's step popup, shows what to do, each input with mapped or not mapped and the checks a missing one blocks, the Map inputs button, what the step is and why it matters; an investor is refused and an unknown step is not found

#### Scenario: Minimise Getting started
- **WHEN** Meera minimises Getting started and later reopens Compliance
- **THEN** only its header (title and "n of 8 done") shows until she expands it again
