# integrations/usability Specification

## Purpose

Lets admins retry failed deliveries, filter Activity and read clearer connection pages.

## Requirements

### Requirement: Retry failed deliveries
A company admin SHALL be able to send a failed event delivery again, one or all of the last 7 days, while the connection can receive; a webhook retry SHALL keep the original delivery id.

#### Scenario: Retry one
- **WHEN** a failed delivery is retried and the receiver now accepts it
- **THEN** a new entry marked Retry is Delivered with the same delivery id

### Requirement: Activity filter
Activity SHALL be filterable by result.

#### Scenario: Failed only
- **WHEN** the Failed filter is chosen
- **THEN** only failed entries are listed
