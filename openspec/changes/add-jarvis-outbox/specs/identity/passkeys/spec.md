# Spec Delta

## Purpose

Lets a user register passkeys (device-held keys unlocked by fingerprint, face or PIN) and use them to confirm sensitive actions such as approving outbox messages; passkeys are not a sign-in method in this capability.

## ADDED Requirements

### Requirement: Users add passkeys from My profile
The system SHALL let a signed-in user acting as themselves add a passkey from My profile with a nickname of 1 to 60 characters, requiring user verification by the device. The passkey SHALL be bound to the deployment's own site, so a passkey made in one region does not work in the other. The system SHALL email the user and record a security event when a passkey is added.

#### Scenario: Passkey added
- **WHEN** Meera adds a passkey named "MacBook Touch ID" and touches the sensor
- **THEN** the Passkeys list shows "MacBook Touch ID · added Dec 18, 2026", she receives "A passkey was added to your CapHive account", and a "Passkey added" security event is recorded

#### Scenario: Device without user verification
- **WHEN** the device's response does not confirm user verification
- **THEN** no passkey is stored and the screen reads "This device couldn't verify you. Try another passkey."

#### Scenario: Signed in as a client
- **WHEN** a support user signed in as Meera tries to add a passkey
- **THEN** it is refused with "Passkeys can't be changed while signed in as another user."

#### Scenario: Same authenticator twice
- **WHEN** Meera registers the same authenticator again
- **THEN** it is refused with "This passkey is already added."

### Requirement: Users remove passkeys
The system SHALL let a user remove their own passkeys, after a confirmation that names the passkey. The system SHALL email the user and record a security event on removal. A user SHALL NOT see or remove another user's passkeys.

#### Scenario: Removed
- **WHEN** Meera removes "Old laptop"
- **THEN** it disappears from the list, a "Passkey removed" security event is recorded and she is emailed

#### Scenario: Another user's passkey
- **WHEN** a request removes a passkey id belonging to another user
- **THEN** it is refused as not found

### Requirement: Passkeys confirm a specific server-issued challenge
The system SHALL accept a passkey confirmation only for a challenge it issued for that user and purpose, unused and less than 5 minutes old, with user verification, a valid signature from one of the user's registered passkeys and the site's own origin. On success the system SHALL record the passkey's last use.

#### Scenario: Valid confirmation
- **WHEN** Meera's passkey signs the challenge issued for her approval
- **THEN** the confirmation succeeds and "last used" shows today

#### Scenario: Replayed or foreign response
- **WHEN** a response is replayed, signed for another challenge, from another origin, or from a removed passkey
- **THEN** it is refused and nothing is confirmed
