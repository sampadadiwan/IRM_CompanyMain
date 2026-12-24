@rack_test @ops
Feature: A DR drill can never harm the live environment or its own restore
  A drill or rebuild refuses the stack that is serving users. A backup cron tick never deletes the
  files of a running restore. A drill server never becomes a backup writer. The readiness check
  sees every passed drill.

  The backup script is run for real here, with its paths moved into a temporary folder and the
  system commands stubbed. The AWS, Pulumi and SSH calls are proven by the next staging drill
  (openspec/changes/fix-dr-drill-safety/qa-checklist.md).

  # H1 — the normal drill: Hyderabad, while users are on Mumbai
  Scenario: A drill in the DR region is allowed
    When a "drill" of "staging-ap-south-2" is checked with home region "ap-south-1", DNS "live.elb.amazonaws.com" and load balancer "dr.elb.amazonaws.com"
    Then the live stack check allows it

  # X1 — a typo in the region argument
  # X2 — after a failover the DR region IS live, whatever .env says; Route 53 decorates the name
  # X3 — a drill does not guess
  Scenario Outline: A drill of a stack that is or may be live is refused
    When a "drill" of "production-<region>" is checked with home region "ap-south-1", DNS "<dns>" and load balancer "<alb>"
    Then the live stack check refuses it mentioning "<why>"

    Examples:
      | region     | dns                               | alb                  | why                      |
      | ap-south-1 | other.elb.amazonaws.com           | dr.elb.amazonaws.com | live region              |
      | ap-south-2 | dualstack.DR.elb.amazonaws.com.   | dr.elb.amazonaws.com | users are being sent     |
      | ap-south-2 | unknown                           | dr.elb.amazonaws.com | could not tell           |
      | ap-south-2 | none                              | unknown              | could not tell           |

  # X4 — a drill has no override
  Scenario: The override does not let a drill touch the live stack
    Given ALLOW_LIVE_STACK is "production-ap-south-1"
    When a "drill" of "production-ap-south-1" is checked with home region "ap-south-1", DNS "none" and load balancer "none"
    Then the live stack check refuses it mentioning "live region"

  # X5 — setup_infra's region defaults to the live one
  Scenario: A rebuild of the live stack is refused and names the override
    When a "recovery" of "production-us-east-1" is checked with home region "us-east-1", DNS "none" and load balancer "none"
    Then the live stack check refuses it mentioning "ALLOW_LIVE_STACK=production-us-east-1"

  # E1 — US has no DR region: rebuilding in place stays possible, deliberately
  Scenario: A rebuild of the live stack is allowed with the exact override
    Given ALLOW_LIVE_STACK is "production-us-east-1"
    When a "recovery" of "production-us-east-1" is checked with home region "us-east-1", DNS "none" and load balancer "none"
    Then the live stack check allows it

  # E2 — lookups fail in a real disaster; that must not block the recovery
  Scenario: A recovery continues when DNS cannot be read
    When a "recovery" of "production-ap-south-2" is checked with home region "ap-south-1", DNS "unknown" and load balancer "dr.elb.amazonaws.com"
    Then the live stack check allows it

  # X6 — the bug: the tick cleaned up before noticing it had nothing to do
  Scenario: A cron tick on an unarmed host leaves a running restore's files alone
    Given a DB host with another run's staging files
    When the backup script runs "incr"
    Then the backup script exits 0 saying "not armed"
    And the other run's staging files are still there

  # X7 — a nightly full still running at midnight
  Scenario: A cron tick beside a running backup leaves its files alone
    Given a DB host with another run's staging files
    And the DB host is armed
    And another run holds the backup lock
    When the backup script runs "incr"
    Then the backup script exits 0 saying "skipping this incremental"
    And the other run's staging files are still there

  # X8 — refused before MySQL is stopped or the database deleted
  Scenario: A restore beside a running backup is refused with nothing changed
    Given a DB host with another run's staging files
    And another run holds the backup lock
    When the backup script runs "restore_primary"
    Then the backup script exits 1 saying "nothing was changed"
    And the other run's staging files are still there
    And the DB host's database files are still there

  # E3 — the clean-up itself still works when nothing else is running
  Scenario: Staging left by a dead run is cleared by the next backup
    Given a DB host with another run's staging files
    And the DB host is armed
    When the backup script runs "incr"
    Then the other run's staging files are gone

  # X9 — a restore started by hand on a drill server has the mark but not the flag
  Scenario Outline: Backups stay off after a restore in a drill or on a drill server
    When a restore runs with DR_DRILL "<flag>" and DR_DRILL_STACK "<mark>"
    Then the restore leaves backups off: "<off>"

    Examples:
      | flag | mark       | off |
      | true |            | yes |
      |      | ap-south-2 | yes |
      |      |            | no  |

  # X10 — rows gained a Teardown cell on 2026-11-08 and stopped counting
  Scenario: The newest passed drill is found whether or not its row records a teardown
    Given a drill log:
      """
      | Date | Stack | Variant | Region | Result | Rebuild (min) | Branch | Teardown |
      |---|---|---|---|---|---|---|---|
      | 2026-08-29 18:52 | production | in | ap-south-2 | PASSED | 10.4 | b1 |
      | 2026-11-08 10:39 | staging | in | ap-south-2 | PASSED | 12.1 | b2 |
      | 2026-11-08 14:53 | staging | in | ap-south-2 | PASSED | 7.8 | b3 | services stopped |
      | 2026-11-08 15:14 | staging | in | ap-south-2 | FAILED | 13.4 | b4 | kept for diagnosis |
      """
    Then the last passed "staging" "in" drill was "2026-11-08 14:53"
    And the last passed "production" "in" drill was "2026-08-29 18:52"
    And there is no passed "production" "us" drill

  # H2, X11 — an update restarted SSH in the middle of the 2026-12-24 drill
  Scenario Outline: Automatic updates are paused, and a running update is left to finish
    Given a new server whose update service is "<service>" for <polls> checks
    When automatic updates are paused on it
    Then the pause says "PAUSED" after <polls> waits
    And its update timers are "stopped"
    When automatic updates are turned back on
    Then its update timers are "started"

    Examples:
      | service    | polls |
      | inactive   | 0     |
      | activating | 2     |

  # E4, X12 — a server left without updates is reported
  Scenario Outline: Verification reports a server whose updates stayed off
    Then an updates state of "<state>" is graded "<grade>"

    Examples:
      | state      | grade |
      | on         | ok    |
      | paused 12  | ok    |
      | paused 600 | warn  |
      | off        | warn  |
      |            | warn  |

  # H3, E5, E6, X13, X14 — the age of the restored data, from inside the backup (start: 04:00 UTC)
  Scenario Outline: Old restored data fails in production and only warns on staging
    Given a "<stack>" recovery started at "04:00" with a backup finished "<backup>" and a heartbeat at "<heartbeat>"
    Then the restored data is graded "<grade>" mentioning "<says>"

    Examples:
      | stack      | backup | heartbeat | grade | says         |
      | production | 03:31  | 03:28     | ok    | 32 min old   |
      | production | 02:50  | 02:49     | warn  | 71 min old   |
      | production | 02:25  | 02:24     | fail  | 96 min old   |
      | production | 03:31  | 01:00     | fail  | 180 min old  |
      | production | 03:31  | none      | fail  | no heartbeat |
      | staging    | 03:31  | none      | ok    | 29 min old   |
      | staging    | 01:00  | none      | warn  | 180 min old  |
      | staging    | 04:02  | none      | ok    | 0 min old    |
