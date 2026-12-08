# Prod MySQL restarted by unattended-upgrades: blacklist fix

## What happened

- **12 Nov 2026:** Ubuntu's automatic security updates (unattended-upgrades) upgraded `mysql-server-8.0` from 22.04.4 to 22.04.5 on both IN prod DB hosts. The upgrade restarts mysqld. The master was down about 11s, at 06:49 UTC.
- **8 Dec 2026:** the same thing happened with 22.04.5 → 22.04.6. The master was down **about 10s**, from about 06:35:18 to 06:35:28 UTC (8s for certain, going by the MySQL error log). The replica reconnected at 06:36:16 and caught up with no errors.
- Each restart sets off these alerts together:
  - `ActiveRecord::DatabaseConnectionError` ("issue connecting with your hostname: 10.0.3.182")
  - `ReplicationHealthJob` "Lagging"
  - `health_check#replication_check` "Lagging"
- No data was lost either time. Requests made during the gap failed.

## Root cause

- The prod DB hosts run Ubuntu's own `mysql-server-8.0`. That package comes from the Ubuntu security archive, so unattended-upgrades installs every new release of it.
- The "Package-Blacklist" in `/etc/apt/apt.conf.d/50unattended-upgrades` is empty, so MySQL isn't excluded.
- The result: every MySQL point release restarts prod mysqld at a random morning time, with no warning.

## Fix: keep MySQL out of unattended-upgrades

**Status (8 Dec 2026):** the blacklist file is on all four prod DB hosts below, and `apt-config dump` confirms it on each.

This change is on the **prod DB servers**. Do it on each host, **replica first, then master**:

| Host | IP |
|---|---|
| IN replica | 10.0.4.78 |
| IN master | 10.0.3.182 |
| US replica | 10.0.4.28 |
| US primary | 10.0.3.214 |

The US primary runs Oracle's MySQL 8.4 from `repo.mysql.com`. unattended-upgrades never installs from that source, so that host was already safe, and the blacklist there is just extra protection. Check the US replica with `dpkg -l | grep mysql-server`. If the versions contain `0ubuntu`, it has the same problem as the IN hosts.

Only the automatic upgrades stop. Security updates for every other package keep installing as before. A manual `apt upgrade` still upgrades MySQL.

1. **See the current setting.** No output means the blacklist is empty, which is the state that needs fixing:
   ```bash
   apt-config dump | grep -A3 Package-Blacklist
   ```
2. **Add a separate config file.** Don't edit `50unattended-upgrades`, because a future package update can ask to replace that file:
   ```bash
   printf '%s\n' 'Unattended-Upgrade::Package-Blacklist {' '    "mysql-";' '};' \
     | sudo tee /etc/apt/apt.conf.d/51irm-unattended-blacklist
   ```
   Entries are regular expressions matched from the start of the package name, so `"mysql-"` covers `mysql-server-8.0`, `mysql-server-core-8.0`, `mysql-client-8.0` and the rest.
3. **Check that it worked:**
   ```bash
   apt-config dump | grep -A3 Package-Blacklist          # should list "mysql-"
   ```
   After the next daily run (around 06:00 UTC), confirm unattended-upgrades picked it up:
   ```bash
   grep "Initial blacklist" /var/log/unattended-upgrades/unattended-upgrades.log | tail -1   # "Initial blacklist: mysql-"
   ```
   Don't use `unattended-upgrade --dry-run` to check this on prod. It still downloads every pending package into `/var/cache/apt/archives`, and with `--debug` it runs for minutes.

No restart is needed. unattended-upgrades reads the config each time it runs.

**Alternative:** `sudo apt-mark hold mysql-server mysql-server-8.0 mysql-server-core-8.0 mysql-client-8.0 mysql-client-core-8.0`. This also blocks manual upgrades until someone runs `apt-mark unhold`, which is easy to forget. The blacklist is the better choice.

## Upgrading MySQL on purpose from now on

MySQL security releases still matter. With the blacklist in place, someone has to apply them on purpose:

- Check each month: `apt list --upgradable 2>/dev/null | grep mysql`
- When there's an update, upgrade in a low-traffic window:
  1. Upgrade the replica first and confirm `SHOW REPLICA STATUS` is healthy.
  2. Then upgrade the master. Expect a gap of about 10–20s while mysqld restarts.
- After an upgrade, check whether `/var/run/reboot-required` exists. The 12 Nov run also installed a new kernel.

## New DB servers (Packer AMI)

- `config/deploy/templates/packer/db_redis_es.ami.pkr.hcl` installs Oracle's MySQL 8.4.6 from `repo.mysql.com`, pinned to that version. That source isn't in unattended-upgrades' allowed list, so new hosts built from the AMI don't have this problem.
- The AMI now also bakes in the same blacklist (`mysql-`, plus `percona-` for the Percona fallback). That way a later change to the allowed sources can't bring the problem back.
- Today's prod hosts run Ubuntu's MySQL 8.0, not the AMI's 8.4, so they were not built from the current AMI. They need the manual fix above.
