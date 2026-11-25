# Spec Delta

## ADDED Requirements

### Requirement: Instant sync
A CRM connection SHALL accept a push with its token and fetch within a minute; the push's body SHALL NOT be read; a wrong token, a removed token and an unknown connection SHALL be refused alike; a burst SHALL cause at most one fetch now and one a minute later.
