# Spec Delta

## MODIFIED Requirements

### Requirement: Only a Connected connection is used for lookups
A fund's KRA lookups SHALL run only while the fund has a KRA connection whose status is "Connected", which has a
Server IP, and whose environment is Live (or UAT where UAT is explicitly allowed outside production), in the India
region. In every other case no lookup SHALL be made, at CVL or through Digio.

#### Scenario: Connected fund
- **WHEN** a lookup runs for a fund with a Connected Live connection
- **THEN** CVL is called and Digio is not

#### Scenario: Untested or failed connection
- **WHEN** a lookup runs for a fund whose connection is "Not tested" or "Failed"
- **THEN** neither CVL nor Digio is called

#### Scenario: UAT connection in production
- **WHEN** a lookup runs in production for a fund whose Connected connection is UAT
- **THEN** neither CVL nor Digio is called

#### Scenario: Connection without a server
- **WHEN** a lookup runs for a fund whose Connected connection has no Server IP
- **THEN** neither CVL nor Digio is called
