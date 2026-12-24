# Post-deploy steps — fix-dr-drill-safety

A backup script already installed on a database server keeps the old clean-up order until it is replaced.

## all

### update-backup-script — Install the fixed backup script on the database servers
```
rake "xtrabackup:install_format_switch[<env>]"
EXECUTE=1 rake "xtrabackup:install_format_switch[<env>]"
```
Run from an operator machine. Done when it prints "already the repo version", or the box has no baked script.
