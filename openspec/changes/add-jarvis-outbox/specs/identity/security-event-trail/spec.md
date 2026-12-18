# Spec Delta

## ADDED Requirements

### Requirement: Passkey changes are recorded
The system SHALL record a security event when a user adds a passkey and when a user removes one, naming the passkey's nickname, in the credential category, shown on the Security Events list with what is normal and what to do.

#### Scenario: Passkey added event
- **WHEN** Meera adds the passkey "MacBook Touch ID"
- **THEN** a "Passkey added" event for Meera naming "MacBook Touch ID" appears on Security Events

#### Scenario: Passkey removed event
- **WHEN** Meera removes the passkey "Old laptop"
- **THEN** a "Passkey removed" event naming "Old laptop" appears on Security Events
