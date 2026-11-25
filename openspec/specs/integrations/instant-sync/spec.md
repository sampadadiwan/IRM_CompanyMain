# integrations/instant-sync Specification

## Purpose

Lets a CRM ask CapHive to fetch now through a private address, so a won deal reaches review within about a minute.

## Requirements

### Requirement: Instant sync
A CRM connection SHALL accept a push with its token and fetch within a minute; the push's body SHALL NOT be read; a wrong token, a removed token and an unknown connection SHALL be refused alike; a burst SHALL cause at most one fetch now and one a minute later.
