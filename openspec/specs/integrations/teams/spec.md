# integrations/teams Specification

## Purpose

Posts chosen CapHive events to a Microsoft Teams channel through a Workflows address.

## Requirements

### Requirement: Teams channels
A company admin SHALL be able to add a Microsoft Teams channel by its Workflows address and have subscribed events posted to it as Adaptive Cards; the address SHALL be kept secret and only its host shown.

#### Scenario: Call approved
- **WHEN** a capital call is approved and a Teams channel is subscribed
- **THEN** the channel receives a card naming the call and the fund in bold with an Open in CapHive button

#### Scenario: Workflow gone
- **WHEN** Teams answers 404
- **THEN** the connection needs reconnecting and the admins get one alert
