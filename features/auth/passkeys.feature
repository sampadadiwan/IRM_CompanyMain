# add-jarvis-outbox — Phase 3: passkeys (design card ⑥). Business rules: openspec/changes/add-jarvis-outbox/business-rules.md § 3.
# The browser's authenticator is the webauthn gem's FakeClient: the real WebAuthn ceremony is verified server side, no device is needed.
@outbox @auth @rack_test
Feature: Passkeys on My profile

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And "Meera Iyer" is signed in to the outbox

  Scenario: H214 Adding a passkey
    When Meera adds a passkey named "MacBook Touch ID"
    Then the passkeys page shows "Passkey added."
    And the passkeys page shows "MacBook Touch ID"
    And the passkeys list shows the passkey as added today
    And an email "A passkey was added to your CapHive account" went to Meera
    And Meera has a "passkey.added" security event

  Scenario: H215 Removing a passkey
    Given Meera has a passkey "Old laptop"
    When Meera removes the passkey "Old laptop"
    Then the passkeys page shows "Passkey removed."
    And Meera has no passkeys
    And an email "A passkey was removed from your CapHive account" went to Meera
    And Meera has a "passkey.removed" security event

  Scenario: E248 The list shows when a passkey was last used
    Given Meera has a passkey "MacBook Touch ID"
    And Meera used the passkey "MacBook Touch ID" to confirm an approval
    When Meera opens her passkeys page
    Then the passkeys page shows "last used"

  Scenario: E249 The dev scrubber blanks notes and empties passkeys
    Given Meera has a passkey "MacBook Touch ID"
    And Demo Capital's Call 4 with 7 unpaid remittances
    When Meera drafts capital call reminders for Call 4 with the note "Reminder"
    When the development PII scrub runs
    Then the outbox note of "Arora Holdings" is blank
    And no passkeys exist

  Scenario: X220 A device that cannot verify the person is refused
    When Meera adds a passkey named "Weak key" without user verification
    Then the passkeys page shows "This device couldn't verify you. Try another passkey."
    And Meera has no passkeys

  Scenario: X232 The same authenticator cannot be added twice
    Given Meera has a passkey "MacBook Touch ID"
    When Meera adds the same authenticator again as "Duplicate"
    Then the passkeys page shows "This passkey is already added."
    And Meera has 1 passkey

  Scenario: A passkey cannot be added (the add side of X222) while signed in as another user
    When support is signed in as Meera and adds a passkey named "Sneaky"
    Then the passkeys page shows "Passkeys can't be changed while signed in as another user."
    And Meera has no passkeys

  # E287 — the passkey handle fits its column. The test database (sqlite) ignores varchar limits, so on MySQL the first set-up failed
  # with "Data too long for column 'webauthn_id'" (owner on dev, 2026-12-18): this compares the generated length with the declared limit
  Scenario: E287 The passkey handle fits its column
    Then a generated passkey handle fits the users.webauthn_id column

  # E288 — opening the options URL in a browser shows the Passkeys page, not raw JSON (owner, 2026-12-18: a link led there)
  Scenario: E288 The options URL in a browser goes to the Passkeys page
    When Meera opens the passkey options address in the browser
    Then she is on the Passkeys page
