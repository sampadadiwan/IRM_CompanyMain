# Parked CKYC 2.0 scenarios (restore-ckyc-1-0): uncomment to run them with CKYC_VERSION=2
# @ckyc-v2
# @ckyc-http
# Feature: CKYC key backup
#   Each fund's CKYC private keys exist only on the CKYC host. ckyc:keys:backup keeps an encrypted copy in the
#   repo with the environment's credentials key, and ckyc:keys:restore puts it back (task 9.9).
#
#   # H30 — Happy path: a fund's keys are saved encrypted and come back unchanged
#   Scenario: Keys backed up and restored
#     Given a fund's CKYC files from the host for "testbank"
#     When the keys of "testbank" are backed up for "staging.in"
#     Then the backup file of "testbank" is encrypted
#     And restoring "testbank" gives back the same files, readable by the owner only
#
#   # X43 — Error: a backup without the fund's private keys is refused
#   Scenario: Backup refused without a private key
#     Given a fund's CKYC files from the host for "testbank" without "ckyc2-keys/mtls_private_key.pem"
#     When the keys of "testbank" are backed up for "staging.in"
#     Then the backup is refused with "missing ckyc2-keys/mtls_private_key.pem"
#
#   # X44 — Error: only the fund's keys and Digio's settings file are kept
#   Scenario: Backup refused for an unexpected file
#     Given a fund's CKYC files from the host for "testbank" plus "postgresql/dump.sql"
#     When the keys of "testbank" are backed up for "staging.in"
#     Then the backup is refused with "unexpected file postgresql/dump.sql"
#
#   # X45 — Error: the backup can't be read with another environment's key
#   Scenario: Backup unreadable with the wrong key
#     Given a fund's CKYC files from the host for "testbank"
#     And the keys of "testbank" are backed up for "staging.in"
#     When the staging.in key is replaced by another key
#     Then showing the backup of "testbank" fails
