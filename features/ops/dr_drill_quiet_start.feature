@rack_test @ops
Feature: A drill's servers are quiet from their first second, and its documents open
  A drill's servers are copies of live ones. Until the drill's own version is installed, their app,
  background jobs and scheduler are held back (IRM-Infra drill_quiet.py). The drill proves that on
  every server before it goes on (Dr::QuietStart). Real recoveries have no hold.

  # H1, X1, X2, X3
  Scenario Outline: The drill goes on only when nothing has run since the server was built
    Given a new drill server where the hold is "<hold>" and "<started>" had already started
    Then the quiet check says "<says>"

    Examples:
      | hold    | started              | says                                  |
      | present | nothing              | QUIET 3                               |
      | present | puma_IRM_production  | already started: puma_IRM_production  |
      | present | cron                 | already started: cron                 |
      | missing | nothing              | no hold on this server                |

  # H2 — the scheduler's boot entries start Redis and search
  Scenario: A database server is released once its old backup job is gone
    Given a new drill server where the hold is "present" and "nothing" had already started
    And its scheduled jobs are "@reboot /usr/local/bin/start_data_containers.sh"
    When the database server is released
    Then the release says "RELEASED"
    And its scheduler was started, with backups disarmed

  # X4 — the old job writes into the live backup bucket
  Scenario: A database server with an old backup job is not released
    Given a new drill server where the hold is "present" and "nothing" had already started
    And its scheduled jobs are "0,30 0-22 * * * /home/ubuntu/backup_db.sh incr"
    When the database server is released
    Then the release says "an old backup job is still there"
    And its scheduler was not started

  # H3, E1, X5, X6, E2 — a document named in the restored database opens
  Scenario Outline: A real document is downloaded in full
    Given the newest documents in the restored database are "<documents>"
    Then the document check is "<grade>" mentioning "<says>"

    Examples:
      | documents               | grade | says                                    |
      | whole                   | ok    | document 9 downloaded in full, 40 bytes |
      | missing, whole          | ok    | 1 newer could not be read               |
      | short                   | fail  | document 9: 10 of 40 bytes              |
      | missing, denied, short  | fail  | none of the 3 newest documents          |
      | none                    | warn  | no document to try                      |
