@ckyc-http @kyc
Feature: CKYC 1.0 key backup

  Scenario: Keystore backed up and restored
    Given a fund's CKYC 1.0 keystore from the host for "testbank"
    When the keys of "testbank" are backed up for "staging.in"
    Then the backup of "testbank" does not hold the keystore in the clear
    And restoring "testbank" gives back the same files, readable by the owner only

  Scenario: Backup refused without the keystore
    Given a fund's CKYC 1.0 keystore from the host for "testbank" without "ckyc-keys/private_key.jks"
    When the keys of "testbank" are backed up for "staging.in"
    Then the backup is refused with "missing ckyc-keys/private_key.jks"
