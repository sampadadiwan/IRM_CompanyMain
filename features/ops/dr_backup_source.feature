Feature: A recovery restores the newest complete backup it can read
  Before any database is deleted, the restore compares the primary region's backups with the
  recovery region's copy and picks the newest complete one (Dr::BackupSource). Times are UTC.

  Background:
    Given a full backup "2026-12-23_230001-full" in both regions
    And an incremental "2026-12-24_093001-incr" on it in both regions

  # A — both regions hold the same newest backup
  Scenario: A tie uses the primary region
    When a "production" recovery chooses its backup
    Then it restores "2026-12-24_093001-incr" on "2026-12-23_230001-full" from the "primary" region

  # B — the newest backup is still uploading
  Scenario Outline: A half-uploaded backup is passed over
    Given an incremental "2026-12-24_100001-incr" on it in the primary region that <problem>
    When a "production" recovery chooses its backup
    Then it restores "2026-12-24_093001-incr" on "2026-12-23_230001-full" from the "primary" region
    And it explains "2026-12-24_100001-incr passed over in the primary region: still uploading"

    Examples:
      | problem                     |
      | has not sent its last files |
      | has a piece missing         |
      | has a file cut short        |

  # C, D — the primary region is down
  Scenario: The primary region is down and the copy is complete
    Given an incremental "2026-12-24_100001-incr" on it in both regions
    And the primary region does not answer
    When a "production" recovery chooses its backup
    Then it restores "2026-12-24_100001-incr" on "2026-12-23_230001-full" from the "recovery" region
    And it explains "primary region (ap-south-1) could not be read"

  Scenario: The primary region is down and the newest copy is only partly there
    Given an incremental "2026-12-24_100001-incr" on it in the recovery region that has a piece missing
    And the primary region does not answer
    When a "production" recovery chooses its backup
    Then it restores "2026-12-24_093001-incr" on "2026-12-23_230001-full" from the "recovery" region

  # E — nothing usable: the restore must not start
  Scenario: Neither region answers
    Given the primary region does not answer
    And the recovery region does not answer
    When a "production" recovery chooses its backup
    Then it stops, saying "nothing was deleted"

  Scenario: Neither region has a complete full backup
    Given the full "2026-12-23_230001-full" has a piece missing in both regions
    When a "production" recovery chooses its backup
    Then it stops, saying "has no complete full backup"

  # The primary region has lost backups that the copy still holds
  Scenario: The copy is newer than the primary region
    Given an incremental "2026-12-24_100001-incr" on it in the recovery region
    When a "production" recovery chooses its backup
    Then it restores "2026-12-24_100001-incr" on "2026-12-23_230001-full" from the "recovery" region

  # A nightly full that failed or was never copied leaves incrementals that fit nothing older
  Scenario Outline: An incremental is never paired with the wrong full
    Given a later full "2026-12-24_230001-full" that <state>
    And an incremental "2026-12-25_000001-incr" on the later full in both regions
    When a "production" recovery chooses its backup
    Then it restores "2026-12-24_093001-incr" on "2026-12-23_230001-full" from the "primary" region
    And it explains "2026-12-25_000001-incr passed over"

    Examples:
      | state                    |
      | has a piece missing      |
      | is missing altogether    |

  # Which regions each kind of run may read
  Scenario Outline: Each kind of run reads the right regions
    Given SOURCE is "<source>"
    Then a "<stack>" <run> reads "<regions>"

    Examples:
      | stack      | run      | source   | regions          |
      | production | recovery |          | primary,recovery |
      | production | drill    |          | recovery         |
      | production | drill    | auto     | primary,recovery |
      | production | recovery | recovery | recovery         |
      | production | recovery | primary  | primary          |
      | staging    | drill    |          | primary          |

  # The emergency steps point the documents at the recovery region before the restore
  Scenario: The backup copy is still found when documents already point at the recovery region
    Given the documents already point at the recovery region
    Then a "production" recovery reads "primary,recovery"

  # A dead region costs one wait, not one per backup compared
  Scenario: A region that does not answer is asked only once
    Given the primary region does not answer
    When a "production" recovery chooses its backup
    Then the primary region was asked 1 time

  Scenario: A mistyped SOURCE is refused
    Given SOURCE is "hyderabad"
    Then a "production" recovery is refused, saying "SOURCE must be one of"

  Scenario: Staging cannot be told to use a copy it does not have
    Given SOURCE is "recovery"
    Then a "staging" drill is refused, saying "no backup copy in another region"

  # Staging stores each backup as one object
  Scenario: A backup stored as one object
    Given the backups are stored as one object each
    When a "staging" drill chooses its backup
    Then it restores "2026-12-24_093001-incr" on "2026-12-23_230001-full" from the "primary" region
