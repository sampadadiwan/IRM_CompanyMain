#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# TODO
# 1. Restore from specific full & specific incremental, ensure the incremental is after full and allow for nil incr backups (i.e restore from full only)
# 2. [DONE — handled outside this script] Backup retention is enforced by S3
#    lifecycle rules on the backup buckets (180d expiry default; note
#    aws:provision_s3_buckets never overwrites an existing lifecycle, so
#    already-provisioned buckets may still carry an older/absent rule) plus
#    the chain-safe rake xtrabackup:cleanup_old_backups task (MANUAL/cron —
#    nothing schedules it automatically yet), so no script-side S3 cleanup is needed.
# 3. Check if there is a way to do incr without downloading the full backup
# If not then no need to delete the full backup dir, during the day, reuse for every hourly incr

# This script is baked into the DB-Redis-ES AMI (see db_redis_es.ami.pkr.hcl)
# together with /etc/cron.d/irm-db-backup (nightly full at 23:00, incrementals
# every 30 min). The baked copy contains NO secrets — configuration is resolved
# at runtime (see below). The legacy path still works: rake
# xtrabackup:generate_backup_script substitutes the __PLACEHOLDER__ values for
# a manually installed copy.

# ---------------------------------------------------------------------------
# Configuration resolution, in order:
#   1. Values substituted into this file by generate_backup_script (legacy)
#   2. /etc/db_backup.env — non-secret settings baked by Packer (SSM_PREFIX)
#      and/or operator overrides (root-owned, 0600)
#   3. SSM Parameter Store under $SSM_PREFIX/* — secrets, read at runtime via
#      the EC2 instance role (no credentials on disk)
# AWS access for xbcloud/aws: if no keys are configured, both fall back to the
# default credential chain, i.e. the EC2 instance profile — the preferred mode.
# ---------------------------------------------------------------------------
# SINGLE quotes, deliberately: these values are substituted verbatim by
# generate_backup_script, and credentials can contain $ ` \ which double
# quotes would shell-expand at run time (silent auth failures mid-DR).
BUCKET='__BUCKET__'
AWS_REGION='__AWS_REGION__'
AWS_ACCESS_KEY_ID='__AWS_ACCESS_KEY_ID__'
AWS_SECRET_ACCESS_KEY='__AWS_SECRET_ACCESS_KEY__'
MYSQL_PASSWORD='__MYSQL_PASSWORD__'
MYSQL_USER='__MYSQL_USER__'
DATABASE_NAME='__DATABASE_NAME__'

# In the baked AMI the placeholders are unsubstituted — treat them as unset so
# the env-file/SSM lookups below take over.
for _v in BUCKET AWS_REGION AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY MYSQL_PASSWORD MYSQL_USER DATABASE_NAME; do
  if [[ "${!_v}" == __*__ ]]; then unset "$_v"; fi
done

# Non-secret baked config (SSM_PREFIX) and optional operator overrides.
if [[ -f /etc/db_backup.env ]]; then
  # shellcheck disable=SC1091
  source /etc/db_backup.env
fi

# The instance's own region via IMDSv2 — where the SSM parameters live. Note
# this can differ from AWS_REGION, which is the region of the S3 BACKUP BUCKET.
instance_region() {
  local token
  token=$(curl -sf -X PUT "http://169.254.169.254/latest/api/token" \
            -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
  curl -sf -H "X-aws-ec2-metadata-token: $token" \
    "http://169.254.169.254/latest/meta-data/placement/region"
}

# Read one parameter from SSM under $SSM_PREFIX (SecureStrings decrypted via
# the instance role). Returns empty on failure so callers can :?-check later.
ssm_get() {
  aws ssm get-parameter --name "${SSM_PREFIX}/$1" --with-decryption \
    --query 'Parameter.Value' --output text --region "$(instance_region)" 2>/dev/null
}

# Fill anything still missing from SSM (seeded by rake xtrabackup:seed_ssm_params).
if [[ -n "${SSM_PREFIX:-}" ]]; then
  : "${BUCKET:=$(ssm_get bucket || true)}"
  : "${AWS_REGION:=$(ssm_get bucket_region || true)}"
  : "${MYSQL_USER:=$(ssm_get mysql_user || true)}"
  : "${MYSQL_PASSWORD:=$(ssm_get mysql_password || true)}"
  : "${DATABASE_NAME:=$(ssm_get database_name || true)}"
  # Upload format switch (see "Upload format" below). Not a secret; absent in
  # SSM means "xbcloud", the original behaviour.
  : "${BACKUP_UPLOAD_FORMAT:=$(ssm_get upload_format || true)}"
fi

# ---------------------------------------------------------------------------
# Upload format — HOW a new backup is written to S3. Restores do not use this
# switch: they detect each backup's format on their own (backup_format_of), so
# a bucket holding a mix of both formats always restores.
#
#   xbcloud (default) — `xbcloud put`: every xbstream chunk becomes its own S3
#            object. A chunk never spans two files and every file ends with a
#            ~55-byte EOF chunk, so an incremental (a .delta + .meta per table)
#            is ~1,470 objects for ~10 MB. That is ~71,000 PUT requests a day
#            per environment, paid again in every replica bucket.
#   single — the xbstream file this script already stages locally is uploaded
#            as ONE object, <NAME>/backup.xbstream, with `aws s3 cp` (multipart,
#            atomic: the object exists only once the whole backup is up). It
#            sits inside the same <timestamp>-full/ or -incr/ folder, so every
#            tool that finds backups by folder (get_latest_full, get_all_incrs,
#            DbBackupFreshnessJob, cleanup_old_backups) works unchanged.
#
# Set per environment (rake tasks + rollout steps: end of lib/tasks/backup_db_xtra.rake):
#   EXECUTE=1 rake "xtrabackup:install_format_switch[staging.in]"  (puts this code on the DB boxes)
#   EXECUTE=1 rake "xtrabackup:upload_format[staging.in,single]"   (turns it on)
# Switch back the same way with "xbcloud". The next cron tick picks it up — no
# rebake, no restart. This script reads SSM; /etc/db_backup.env or the
# environment can override it. A live box's older /home/ubuntu/backup_db.sh gets
# the block below patched in and reads /etc/irm-backup-upload-format instead.
# ---------------------------------------------------------------------------
# The switch is validated in the "upload-format switch" block below.

# Explicit overrides — HIGHEST priority, applied after all other resolution.
# Lets a restore pull from a non-default bucket, e.g. the DR-region replica
# when the primary region's S3 is unreachable (true region loss):
#   sudo env BUCKET_OVERRIDE=docs.altx.com.staging-replica-backup-xtra \
#            AWS_REGION_OVERRIDE=ap-south-2 \
#        /usr/local/bin/db_backup_xtra.sh restore_primary
BUCKET="${BUCKET_OVERRIDE:-${BUCKET:-}}"
AWS_REGION="${AWS_REGION_OVERRIDE:-${AWS_REGION:-}}"

export BUCKET AWS_REGION MYSQL_PASSWORD MYSQL_USER DATABASE_NAME

# Required config — AWS keys are deliberately NOT required (instance role is
# the preferred auth); everything else must have resolved by now.
: "${AWS_REGION:?not resolved — set in /etc/db_backup.env or SSM ${SSM_PREFIX:-<SSM_PREFIX unset>}/bucket_region}"
: "${BUCKET:?not resolved — set in /etc/db_backup.env or SSM ${SSM_PREFIX:-<SSM_PREFIX unset>}/bucket}"
: "${DATABASE_NAME:?not resolved}"
: "${MYSQL_USER:?not resolved}"
: "${MYSQL_PASSWORD:?not resolved}"
: "${MYSQL_HOST:=localhost}"
: "${MYSQL_PORT:=3306}"

# Backups run only on the armed host — the real primary. The marker is created
# by a successful restore_primary (or manually: sudo touch). Replicas and the
# DbCheckInstance are never armed, so only one writer feeds the backup chain.
ARMED_MARKER="/etc/db_backup_enabled"
# The schedule that actually runs this script (baked by Packer, or installed by
# the DR restore). Arming without it means nothing will ever take a backup.
BACKUP_SCHEDULE="/etc/cron.d/irm-db-backup"

# Reports arming honestly: the marker only permits backups; the schedule is
# what runs them. Never claim "live" unless the schedule file is there.
# Forgets the local LSN checkpoints before a restore arms this host.
# Incrementals are taken against $LSNDIR (the last FULL's to_lsn). A DR box is a
# clone of the live box and inherits ITS checkpoint from snapshot time - up to a
# week old - and an in-place restore leaves the pre-restore one. An incremental
# against either does not match the newest full in S3, and xtrabackup refuses
# that pair at the next restore. With no checkpoint, incr_backup falls back to
# the newest full in S3 as its base (correct, slower) until the 23:00 full
# writes a fresh one.
reset_lsn_state() {
  if sudo test -e "$LSNDIR" || sudo test -e "$LSNDIR_INCR"; then
    sudo rm -rf "$LSNDIR" "$LSNDIR_INCR"
    echo "✓ Cleared stale LSN checkpoints ($LSNDIR, $LSNDIR_INCR) — next incremental bases on the newest full in S3."
  fi
}

# Arms this host as the backup writer - unless DB_BACKUP_NO_ARM=1, which a DR
# DRILL passes: the live box is still alive and writes the same bucket, so an
# armed drill box would be a second writer on the live chain.
arm_backups() {
  if [[ "${DB_BACKUP_NO_ARM:-}" == "1" ]]; then
    sudo rm -f "$ARMED_MARKER"
    echo "ℹ️  DB_BACKUP_NO_ARM=1 (DR drill) — NOT arming; $ARMED_MARKER absent, schedule will skip every run."
    return
  fi
  sudo touch "$ARMED_MARKER"
  report_armed
}

report_armed() {
  if [[ -f "$BACKUP_SCHEDULE" ]]; then
    echo "✓ Backups armed ($ARMED_MARKER created) — schedule $BACKUP_SCHEDULE is live."
  else
    echo "⚠️  WARNING: armed ($ARMED_MARKER created) but NO backup schedule at $BACKUP_SCHEDULE — nothing will run backups until it is installed."
  fi
}

MYSQL_TMPDIR="${MYSQL_TMPDIR:-/tmp}"

# Store LSN checkpoints outside /tmp so they survive a server reboot.
# /tmp is cleared on reboot, which would cause incr_backup to lose its starting
# LSN and fall back to downloading the full backup from S3 unnecessarily.
LSNDIR="/var/lib/xtrabackup/lsndir"
LSNDIR_INCR="/var/lib/xtrabackup/lsndir-incr"

export AWS_REGION MYSQL_PWD="$MYSQL_PASSWORD"

XB_ARGS=(--storage=S3
         --s3-bucket="${BUCKET}"
         --s3-region="${AWS_REGION}"
         --s3-endpoint="s3.${AWS_REGION}.amazonaws.com"
         --max-retries=5 --max-backoff=120000 --parallel=4)

# Pass explicit keys only when configured (legacy generated script); otherwise
# xbcloud uses the default AWS credential chain — i.e. the instance profile.
if [[ -n "${AWS_ACCESS_KEY_ID:-}" && -n "${AWS_SECRET_ACCESS_KEY:-}" ]]; then
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
  XB_ARGS+=(--s3-access-key="${AWS_ACCESS_KEY_ID}" --s3-secret-key="${AWS_SECRET_ACCESS_KEY}")
fi

TIMESTAMP="$(date +%F_%H%M%S)"
FULL_NAME="${TIMESTAMP}-full"
INCR_NAME="${TIMESTAMP}-incr"
TMPDIR="${MYSQL_TMPDIR}/xb_$$"
STAGING_FULL="${TMPDIR}/staging_full"
TEST_RESTORE="${TMPDIR}/test_restore"
PRIMARY_RESTORE="${TMPDIR}/primary_restore"
# $TMPDIR is created by start_work, once this run holds the lock

retry() {
  local max=$1; shift; local cmd=("$@"); local n=0
  until "${cmd[@]}"; do
    ((n++)) || :
    if (( n >= max )); then
      echo "ERROR: '${cmd[*]}' failed after $n attempts" >&2; return 1
    fi
    echo "WARN: '${cmd[*]}' failed – retry $n/$max" >&2
    sleep $((n * 5))
  done
}

# >>> upload-format switch >>>
# ONE copy of this block: rake xtrabackup:install_format_switch also patches it,
# verbatim, into a live box's older generated /home/ubuntu/backup_db.sh. Keep it
# self-contained: it may use only retry(), XB_ARGS, BUCKET, AWS_REGION and
# BACKUP_UPLOAD_FORMAT (resolved by whichever script it sits in).
SINGLE_OBJECT_NAME="backup.xbstream"
case "${BACKUP_UPLOAD_FORMAT:-}" in
  single) ;;
  ""|xbcloud) BACKUP_UPLOAD_FORMAT="xbcloud" ;;
  *)
    # A typo in the switch must never stop backups: fall back to the original path
    echo "WARN: unknown BACKUP_UPLOAD_FORMAT='${BACKUP_UPLOAD_FORMAT}' — using xbcloud" >&2
    BACKUP_UPLOAD_FORMAT="xbcloud"
    ;;
esac

# Uploads one staged .xbstream file as backup <name>, in the format chosen by
# BACKUP_UPLOAD_FORMAT (see "Upload format" at the top).
upload_backup() {
  local file=$1 name=$2
  if [[ "$BACKUP_UPLOAD_FORMAT" == "single" ]]; then
    # One object inside the backup's own folder; multipart + atomic. A retry
    # re-sends the whole file — nothing partial is ever visible in S3.
    echo "  - Upload format: single object s3://${BUCKET}/${name}/${SINGLE_OBJECT_NAME}"
    retry 3 aws s3 cp "$file" "s3://${BUCKET}/${name}/${SINGLE_OBJECT_NAME}" \
      --region "$AWS_REGION" --only-show-errors
  else
    # Original path, unchanged: one S3 object per xbstream chunk
    cat "$file" | xbcloud "${XB_ARGS[@]}" put "$name" 2>&1
  fi
}

# Prints how backup <key> is stored: "single" (one backup.xbstream object) or
# "xbcloud" (one object per chunk). Decided per backup, never from the switch,
# so a chain mixing both formats restores. Fails — rather than guessing — when
# S3 answers with anything but found / not found (e.g. no network, 403).
backup_format_of() {
  local key=$1 err
  # 1. One HEAD request on the single-object name
  if err=$(aws s3api head-object --bucket "$BUCKET" --key "${key}/${SINGLE_OBJECT_NAME}" \
             --region "$AWS_REGION" 2>&1 >/dev/null); then
    echo "single"
  # 2. A clean 404 means the backup predates the switch (or was taken with it off)
  elif [[ "$err" == *"(404)"* || "$err" == *"Not Found"* ]]; then
    echo "xbcloud"
  # 3. Anything else: we cannot tell — stop, do not restore the wrong thing
  else
    echo "ERROR: cannot tell how backup '$key' is stored: $err" >&2
    return 1
  fi
}

# One download + extract attempt for a single-object backup, into a CLEAN dir:
# a retry must never extract on top of a half-written earlier attempt.
fetch_single_attempt() {
  local key=$1 dir=$2
  rm -rf "$dir" && mkdir -p "$dir" &&
    aws s3 cp "s3://${BUCKET}/${key}/${SINGLE_OBJECT_NAME}" - --region "$AWS_REGION" --only-show-errors \
      | xbstream -x -C "$dir"
}

# Downloads backup <key> and extracts its xbstream into <dir>, whichever
# format it was written in.
fetch_backup() {
  local key=$1 dir=$2 format
  # || return: stop even where a caller has suspended set -e (if/||) — never guess
  format=$(backup_format_of "$key") || return 1
  if [[ "$format" == "single" ]]; then
    echo "  - '$key' is stored as one object (${SINGLE_OBJECT_NAME})"
    retry 3 fetch_single_attempt "$key" "$dir"
  else
    # Original path, unchanged
    retry 3 xbcloud "${XB_ARGS[@]}" get "$key" | xbstream -x -C "$dir"
  fi
}
# <<< upload-format switch <<<

# Notifies on any unhandled script error. Set NOTIFY_WEBHOOK_URL in the environment
# to receive alerts (Slack, PagerDuty, etc.) in addition to stderr logging.
notify_failure() {
  echo "ERROR: backup script failed at line $1 (command: $2)" >&2
  if [[ -n "${NOTIFY_WEBHOOK_URL:-}" ]]; then
    curl -s --max-time 10 -X POST "$NOTIFY_WEBHOOK_URL" \
      -H 'Content-Type: application/json' \
      -d "{\"text\": \"DB Backup FAILED on $(hostname) at line $1\"}" || true
  fi
}
trap 'notify_failure "$LINENO" "$BASH_COMMAND"' ERR

# 1. Stream & prepare the full backup
restore_full() {
  local key=$1 dir=$2
  echo "→ Restoring full backup '$key' to $dir"
  rm -rf "$dir" && mkdir -p "$dir"
  # Download and extract the full backup from S3.
  # Note: The user running this script needs permissions to run xbcloud
  # and write to the target directory. 'sudo' was removed to avoid
  # assuming root privileges are available or necessary.
  fetch_backup "$key" "$dir"

  # Decompress the backup files. This is required if the backup was compressed.
  # --remove-original: delete each .zst as it is decompressed. Without it the
  # compressed AND decompressed copies coexist for the whole staging step,
  # doubling the peak disk requirement — on production (24G compressed, 25G
  # decompressed) that alone is ~49G of staging, which is what put a 58G volume
  # at "No space left on device". The .zst files are useless once expanded and
  # re-downloadable from S3, so there is nothing to lose by dropping them.
  xtrabackup --decompress --remove-original --target-dir="$dir"

  # Prepare the full backup. --apply-log-only is used because
  # incremental backups will be applied on top of this.
  xtrabackup --prepare --apply-log-only --target-dir="$dir"
}

# 2. Stream & apply an incremental onto staging
apply_incremental() {
  local key=$1 dir=$2
  local incr_tmp_dir="${TMPDIR}/incr_stage_$$"
  echo "→ Applying incremental '$key' → $dir (using temp dir $incr_tmp_dir)"

  # Create a temporary directory for the incremental backup
  rm -rf "$incr_tmp_dir" && mkdir -p "$incr_tmp_dir"

  # Download and extract the incremental backup into its own temporary directory
  # to avoid file conflicts with the base backup.
  fetch_backup "$key" "$incr_tmp_dir"

  # Decompress the incremental backup files (see --remove-original note above).
  xtrabackup --decompress --remove-original --target-dir="$incr_tmp_dir"

  # Apply the incremental logs to the staging directory using --incremental-dir.
  # This is the correct way to merge the delta files.
  # --apply-log-only is crucial here as we might apply more incrementals.
  xtrabackup --prepare --apply-log-only --target-dir="$dir" --incremental-dir="$incr_tmp_dir"

  # Clean up the temporary incremental directory
  rm -rf "$incr_tmp_dir"
}




# 3. Final prepare (no apply-log-only)
final_prepare() {
  echo "→ Final prepare staging → $1"
  xtrabackup --prepare --target-dir="$1"
}

get_all_incrs() {
  aws s3api list-objects-v2 --bucket "$BUCKET" --delimiter '/' \
    --query "CommonPrefixes[?ends_with(Prefix,'-incr/')].Prefix | sort(@)" \
    --output text | tr '\t' '\n' | sed 's!/$!!'
}

get_all_incrs_since_full() {
  local full_key=$1
  get_all_incrs | while read -r incr_key; do
    # The sort in get_all_incrs is lexical, which is correct for the timestamp format YYYY-MM-DD_HHMMSS
    if [[ "$incr_key" > "$full_key" ]]; then
      echo "$incr_key"
    fi
  done
}

get_latest_full() {
  aws s3api list-objects-v2 \
    --bucket "$BUCKET" \
    --delimiter '/' \
    --query "CommonPrefixes[?ends_with(Prefix, '-full/')].Prefix" \
    --output text |
    tr '\t' '\n' |
    sed 's!/$!!' |
    sort -V |
    tail -n1
}

restore_latest_chain() {
  local full_key
  full_key=$(get_latest_full)
  if [[ -z "$full_key" ]]; then
    echo "ERROR: No full backup found." >&2
    return 1
  fi
  echo "Found latest full backup: $full_key"

  local all_incrs=()
  # Read all incremental backups since the full backup into the all_incrs array.
  # The `mapfile` command (an alias for `readarray`) reads lines from standard
  # input into an array variable. This is a robust way to handle command output.
  mapfile -t all_incrs < <(get_all_incrs_since_full "$full_key")

  local incr_chain=()
  if (( ${#all_incrs[@]} > 0 )); then
    # Use only the last incremental backup
    incr_chain+=("${all_incrs[-1]}")
    echo "Found latest incremental backup to apply:"
    printf "  - %s\n" "${incr_chain[@]}"
  else
    echo "No incremental backups found to apply."
  fi

  prepare_restore_from_keys "$full_key" "${incr_chain[@]}"
}

prepare_restore_from_keys() {
  local full_key=$1
  shift
  local incr_chain=("$@")

  echo "========================================================================"
  echo "              RESTORING FROM THE FOLLOWING BACKUPS"
  echo "========================================================================"
  echo
  printf "  %-15s %s\n" "TYPE" "KEY"
  printf "  %-15s %s\n" "---------------" "--------------------------------------------------"
  printf "  %-15s %s\n" "FULL" "$full_key"

  if (( ${#incr_chain[@]} > 0 )); then
    for incr in "${incr_chain[@]}"; do
      if [[ -n "$incr" ]]; then
        printf "  %-15s %s\n" "INCREMENTAL" "$incr"
      fi
    done
  else
    echo
    echo "  No incremental backups found to apply for this full backup."
  fi
  echo
  echo "========================================================================"

  # 1. Restore full backup directly into the staging directory.
  restore_full "$full_key" "$STAGING_FULL"

  # 2. Apply all incrementals in the chain
  if (( ${#incr_chain[@]} > 0 )); then
    for incr_key in "${incr_chain[@]}"; do
      if [[ -n "$incr_key" ]]; then
        apply_incremental "$incr_key" "$STAGING_FULL"
      fi
    done
  fi

  # 4. Final prepare on the staged backup
  final_prepare "$STAGING_FULL"

  # 5. Copy prepared backup to final restore directory
  echo "→ Copying prepared backup to final restore directory"
  local restore_to_primary="$PRIMARY_RESTORE"
  rm -rf "$restore_to_primary" && mv "$STAGING_FULL" "$restore_to_primary"
  echo "Restore chain complete. Data is in $restore_to_primary"
}

get_table_counts() {
  local db_name=$1
  local user=$2
  local sock_arg=""
  # Use a socket if provided (for test instances)
  if [[ -n "${3:-}" ]]; then
    sock_arg="--socket=$3"
  fi

  echo "→ Getting table counts for database '$db_name'..."

  # Get all table names from the specified database.
  local tables
  tables=$(mysql --user="$user" $sock_arg -sN -e "SELECT table_name FROM information_schema.tables WHERE table_schema = '${db_name}';")

  if [[ -z "$tables" ]]; then
    echo "WARN: No tables found for database '$db_name' or could not connect."
    return
  fi

  echo "----------------------------------------"
  printf "%-40s | %s\n" "Table" "Row Count"
  echo "----------------------------------------"
  while read -r table; do
    # Get the row count for each table.
    count=$(mysql --user="$user" $sock_arg -sN -e "SELECT COUNT(*) FROM \`${db_name}\`.\`${table}\`;")
    printf "%-40s | %s\n" "$table" "$count"
  done <<< "$tables"
  echo "----------------------------------------"
}

validate_restore() {
  local dir=$1
  echo "→ Validating restore in $dir"
  local sock="${dir}/mysql.sock"
  # Use a non-standard port to avoid conflicts with a running instance
  local port=3307
  local pidfile="${dir}/mysql.pid"

  # Start a temporary mysqld instance from the restored data.
  # --skip-networking=1 is a security measure to prevent outside connections.
  mysqld --no-defaults --datadir="$dir" --socket="$sock" --port="$port" --pid-file="$pidfile" --skip-networking=1 &
  local pid=$!

  # Wait for the server to start by pinging it.
  local n=0
  local max_wait=30
  echo "  - Waiting for test server to start (PID: $pid)..."
  # MYSQL_PWD is already exported above so mysqladmin picks it up without --password.
  until mysqladmin --socket="$sock" --user="$MYSQL_USER" ping &>/dev/null; do
    ((n++)) || :
    if (( n >= max_wait )); then
      echo "ERROR: Test MySQL server failed to start after $n seconds." >&2
      kill "$pid" &>/dev/null || :
      return 1
    fi
    sleep 1
  done
  echo "  ✓ Test server started successfully."

  get_table_counts "$DATABASE_NAME" "$MYSQL_USER" "$sock"

  # Shut down the test server by PID — $MYSQL_USER lacks the MySQL SHUTDOWN privilege.
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

stop_mysql_server() {
  echo "  - Stopping MySQL service..."
  if sudo systemctl is-active --quiet mysql; then
    sudo systemctl stop mysql
    echo "✓ MySQL service stopped."
  else
    echo "✓ MySQL service is not running."
  fi
}

# Resolves the MySQL data directory by asking the mysqld binary for its
# configuration — more robust than parsing my.cnf, and works with the server
# stopped (which it always is by the time a restore needs this).
mysql_datadir() {
  local datadir
  datadir=$(mysqld --verbose --help | grep '^datadir' | awk '{print $2}')
  if [[ -z "$datadir" ]]; then
    echo "ERROR: Could not determine MySQL datadir from 'mysqld --verbose --help'." >&2
    return 1
  fi
  echo "$datadir"
}

# Removes datadirs parked by EARLIER restore attempts. LEGACY CLEANUP ONLY.
#
# Restores used to park the pre-restore datadir as <datadir>.bak.<timestamp>
# for rollback safety, and nothing ever removed the old ones, so repeated
# restores — a DR drill re-run, or a real incident that takes a few attempts —
# accumulated one FULL datadir copy per attempt. Found live after ~5 restores
# on one box: 7.4G of parked copies filled a 20G volume, and the next attempt
# died with "No space left on device" during xtrabackup's decompress step (and,
# before that, with a confusingly-worded InnoDB "OS error 71" that was the same
# disk exhaustion).
#
# Nothing creates .bak.<ts> directories any more (restore_primary_datadir
# deletes instead of parking), so on a box that has only ever run the current
# script this loop finds nothing and costs a stat. It is kept for boxes carrying
# parked copies from the older script — which is every long-lived DB host that
# has not been rebuilt since — and can be deleted once none remain.
#
# It runs before restore_latest_chain rather than just before the datadir is
# replaced: by decompress time the disk is already full, which is exactly how
# the original fix (placed inside restore_primary_datadir) was still too late
# to help.
prune_parked_datadirs() {
  local datadir parent_dir base_name old_bak freed
  datadir=$(mysql_datadir) || return 1
  parent_dir=$(dirname "$datadir")
  base_name=$(basename "$datadir")

  shopt -s nullglob
  for old_bak in "${parent_dir}/${base_name}.bak."*; do
    freed=$(sudo du -sh "$old_bak" 2>/dev/null | awk '{print $1}')
    echo "→ Removing datadir parked by an earlier restore attempt: ${old_bak} (${freed:-unknown size})"
    sudo rm -rf "$old_bak"
  done
  shopt -u nullglob

  echo "→ Free space after pruning parked datadirs: $(df -h "$parent_dir" | tail -1 | awk '{print $4}')"
}

# Frees the CURRENT datadir before the restore stages anything.
#
# Restores never run in place, so this data is already destined for deletion by
# restore_primary_datadir — doing it up front means the download does not have
# to coexist with a full copy of the database being replaced. On production
# that is the difference between needing ~3x the database size on one
# filesystem and ~2x: a 25G database failed with "No space left on device" on a
# 58G volume because the old datadir (25G), the compressed download (24G) and
# the decompressed copy (25G) all had to fit at once.
#
# The trade-off, stated plainly: from here until restore_primary_datadir
# finishes, this box has no local copy of the database. That is acceptable only
# because restores run on new infrastructure or in DR, never against a box
# holding data worth keeping — the source of truth is the backup chain in S3.
purge_datadir() {
  local datadir
  datadir=$(mysql_datadir) || return 1
  [[ -d "$datadir" ]] || return 0

  echo "→ Freeing current datadir before staging: ${datadir} ($(sudo du -sh "$datadir" 2>/dev/null | awk '{print $1}'))"
  # ${datadir:?} — refuse to expand to bare `rm -rf /` if the lookup ever
  # returns empty despite the guard above
  sudo rm -rf "${datadir:?}"
  echo "→ Free space after freeing datadir: $(df -h "$(dirname "$datadir")" | tail -1 | awk '{print $4}')"
}

restore_primary_datadir() {
  local datadir
  datadir=$(mysql_datadir) || exit 1

  local backup_size
  backup_size=$(du -sh "$PRIMARY_RESTORE" | awk '{print $1}')

  echo "→ Restoring to primary data directory: $datadir"
  echo "  - Source:      $PRIMARY_RESTORE"
  echo "  - Backup size: $backup_size"
  echo "WARNING: This is a destructive operation and requires sudo."

  # Delete the existing datadir rather than parking it as <datadir>.bak.<ts>.
  #
  # Restores only ever run on NEW infra or in DR — never in place on a box
  # holding data worth keeping — so the old contents are by definition either a
  # virgin MySQL or a previous restore of this same backup chain. Parking them
  # bought no recoverability and left a full datadir behind per attempt: five
  # drill re-runs put 7.4G of parked copies on a 20G volume, after which the
  # next restore died with "No space left on device" during decompress (and,
  # once the disk hit 0 bytes, even the SCP of this script failed).
  #
  # NOTE: on the restore_primary / restore_from_primary paths this is normally a
  # no-op — purge_datadir already removed $datadir before restore_latest_chain
  # ran, because the download needs that space to fit at all. The datadir is
  # therefore gone from the moment staging starts, NOT from here; purge_datadir
  # is where that trade-off is made and explained. This line stays so the
  # function is correct on its own (a caller that skips purge_datadir, or a
  # datadir mysqld recreated in between) rather than as the point of no return.
  echo "  - Removing old datadir ${datadir} (restores never run in place — nothing to roll back to)"
  sudo rm -rf "$datadir"

  echo "  - Moving data from $PRIMARY_RESTORE..."
  # Recreate the original datadir for the new data and copy the contents.
  sudo mkdir -p "$datadir"

  shopt -s dotglob nullglob
  sudo mv "$PRIMARY_RESTORE"/* "$datadir"/
  shopt -u dotglob nullglob

  echo "  - Setting permissions..."
  sudo chown -R mysql:mysql "$datadir"

  echo "  - Starting MySQL service..."
  sudo systemctl start mysql

  # Poll until MySQL accepts connections (up to 60s) instead of sleeping a fixed interval.
  local n=0
  local max_wait=60
  until mysqladmin --user="$MYSQL_USER" ping &>/dev/null; do
    ((n++)) || :
    if (( n >= max_wait )); then
      echo "ERROR: MySQL failed to start within ${max_wait}s after restore." >&2
      # There is no local rollback copy by design (see restore_primary_datadir):
      # restores only run on new infra or in DR, so the replaced datadir held
      # nothing worth returning to.
      echo "       The restored data is still staged at ${PRIMARY_RESTORE} for inspection." >&2
      echo "       Recover by re-running the restore, or from an earlier backup in the S3 chain" >&2
      echo "       (restore_from_primary <full_key> [incr_key])." >&2
      exit 1
    fi
    sleep 1
  done
  echo "✓ Primary MySQL instance started successfully (waited ${n}s)."
  get_table_counts "$DATABASE_NAME" "$MYSQL_USER"

}

full_backup() {
    get_table_counts "$DATABASE_NAME" "$MYSQL_USER"
    echo "→ Performing full backup to S3: $FULL_NAME"
    # Stage the backup to a local file first to isolate issues.
    local backup_file="${TMPDIR}/${FULL_NAME}.xbstream"
    echo "  - Staging backup to local file: ${backup_file}"
    sudo mkdir -p "$LSNDIR"
    sudo xtrabackup --backup --compress --stream=xbstream --user="$MYSQL_USER" --password="$MYSQL_PASSWORD" --host="$MYSQL_HOST" --port="$MYSQL_PORT" --target-dir="$TMPDIR" --extra-lsndir="$LSNDIR" > "${backup_file}"

    echo "  - Uploading staged backup to S3..."
    upload_backup "${backup_file}" "$FULL_NAME"
}

incr_backup() {
    local last_lsn=""
    if sudo test -f "$LSNDIR/xtrabackup_checkpoints"; then
        last_lsn=$(sudo grep '^to_lsn' "$LSNDIR/xtrabackup_checkpoints" | awk '{print $3}')
    fi

    if [[ -n "$last_lsn" ]]; then
        echo "→ Performing incremental backup using LSN: $last_lsn"
        local incr_backup_file="${TMPDIR}/${INCR_NAME}.xbstream"
        echo "  - Staging incremental backup to local file: ${incr_backup_file}"
        sudo mkdir -p "$LSNDIR_INCR"
        sudo xtrabackup --backup --compress --stream=xbstream --user="$MYSQL_USER" --password="$MYSQL_PASSWORD" --host="$MYSQL_HOST" --port="$MYSQL_PORT" --target-dir="$TMPDIR/inc" \
          --incremental-lsn="$last_lsn" --extra-lsndir="$LSNDIR_INCR" > "${incr_backup_file}"

        echo "  - Uploading staged incremental backup to S3..."
        upload_backup "${incr_backup_file}" "$INCR_NAME"
    else
        echo "WARN: LSN not found or readable. Falling back to restoring full backup."
        local last_full_name
        last_full_name=$(get_latest_full)
        if [[ -z "$last_full_name" ]]; then
            echo "ERROR: Cannot perform incremental backup. No full backup found in S3." >&2
            return 1
        fi

        echo "→ Performing incremental backup to S3: $INCR_NAME (base: $last_full_name)"
        # The --incremental-basedir must point to the *data* of the last full backup.
        # For a standalone 'incr' command, we must first restore the base full backup.
        restore_full "$last_full_name" "$TMPDIR/base"

        local incr_backup_file="${TMPDIR}/${INCR_NAME}.xbstream"
        echo "  - Staging incremental backup to local file: ${incr_backup_file}"
        sudo xtrabackup --backup --compress --stream=xbstream --user="$MYSQL_USER" --password="$MYSQL_PASSWORD" --host="$MYSQL_HOST" --port="$MYSQL_PORT" --target-dir="$TMPDIR/inc" \
          --incremental-basedir="$TMPDIR/base" > "${incr_backup_file}"

        echo "  - Uploading staged incremental backup to S3..."
        upload_backup "${incr_backup_file}" "$INCR_NAME"
    fi
}

# Removes ALL staging folders, not just this run's - so call it only while holding
# the lock (start_work / the end of main), when no other run can be using one.
cleanup() {
  echo "→ Cleaning up temporary directory: $TMPDIR"
  rm -rf "$TMPDIR"
  sudo rm -rf /tmp/xb_*
}

usage() {
  cat <<EOF
Usage: $(basename "$0") <command>

Commands:
  full                  Perform a full backup.
  incr                  Perform an incremental backup. Requires a previous full backup.
  restore_test          Perform a full restore chain from latest backups and validate it.
  restore_primary       Perform a full restore chain from latest backups and promote it.
  restore_from_test <full_key> [incr_key]
                        Restore from a specific full and optional incremental backup and validate it.
                        Use "nil" for incr_key to restore from full backup only.
  restore_from_primary <full_key> [incr_key]
                        Restore from a specific full and optional incremental backup and promote it.
                        Use "nil" for incr_key to restore from full backup only.
EOF
  exit 1
}

# Serializes backup WRITERS on this host. The 23:00 full stages locally
# before uploading (~25G compressed on prod — can run past midnight) and only
# rewrites $LSNDIR at the end; without a lock the 00:00/00:30 incr crons read
# the PREVIOUS full's LSN and produce an incr that sorts after the new full
# but is based on the old one — a chain the S3 retention cleanup
# (rake xtrabackup:cleanup_old_backups) would later break by deleting the true
# base. Incrs skip when a writer is active (the next one fires in 30 min);
# fulls wait up to 30 min then fail loudly — a stuck lock must surface, not
# silently cost the nightly full.
# Restores take the same lock: a cron tick must not start beside one, and a
# restore must not start under a running backup. They wait up to 5 min, BEFORE
# MySQL is stopped or anything is deleted.
WRITER_LOCK="/var/lock/db_backup_xtra_writer.lock"
acquire_writer_lock() {
  exec 9>"$WRITER_LOCK"
  case "$1" in
    wait)
      flock -w 1800 9 || { echo "ERROR: backup writer lock not acquired within 30 min — another backup still running?" >&2; exit 1; }
      ;;
    restore)
      flock -w 300 9 || { echo "ERROR: a backup or another restore is running on this host (lock $WRITER_LOCK) — nothing was changed; retry when it finishes" >&2; exit 1; }
      ;;
    skip)
      flock -n 9 || { echo "ℹ️ Another backup writer is active — skipping this incremental."; exit 0; }
      ;;
  esac
}

# Exit quietly (status 0) when this host is not armed. Cron on every instance
# baked from the DB AMI fires this script; only the restored primary may write
# to the backup chain — a second writer would corrupt the restore lineage.
require_armed() {
  if [[ ! -f "$ARMED_MARKER" ]]; then
    echo "ℹ️ Backups not armed on this host (missing $ARMED_MARKER) — skipping."
    echo "   restore_primary arms automatically; manual arm: sudo touch $ARMED_MARKER"
    exit 0
  fi
}

# Takes the lock, THEN clears staging left by earlier failed runs. The order is
# the point: this used to clear first, so every cron tick - even on an unarmed
# host, even one about to skip - deleted the files of a running restore or full.
start_work() {
  acquire_writer_lock "$1"
  cleanup
  mkdir -p "$TMPDIR"
}

main() {
  case "${1:-}" in
    full)
      require_armed
      start_work wait
      full_backup
      ;;
    incr)
      require_armed
      start_work skip
      incr_backup
      ;;
    restore_test)
      start_work restore
      restore_latest_chain
      if validate_restore "$PRIMARY_RESTORE"; then
        echo "✅ Test restore succeeded."
      else
        echo "❌ Test restore failed."
        exit 1
      fi
      ;;
    restore_primary)
      start_work restore
      stop_mysql_server
      # Free space from earlier attempts BEFORE downloading/decompressing —
      # the download is what fills the disk, so this has to come first.
      prune_parked_datadirs
      purge_datadir # frees the database being replaced, before staging needs the space
      restore_latest_chain
      restore_primary_datadir
      # A successful primary restore means this host now holds the real dataset:
      # arm the baked cron so the full/incr schedule resumes automatically.
      reset_lsn_state
      arm_backups
      echo "✅ Promote complete."
      ;;
    restore_from_test)
      if [[ $# -lt 2 || $# -gt 3 ]]; then
        echo "Usage: $0 restore_from_test <full_key> [incr_key]" >&2
        exit 1
      fi
      local full_key=$2
      local incr_key=${3:-}
      if [[ "$incr_key" == "nil" ]]; then
          incr_key=""
      fi
      start_work restore
      prepare_restore_from_keys "$full_key" "$incr_key"
      if validate_restore "$PRIMARY_RESTORE"; then
        echo "✅ Test restore from specific backup succeeded."
      else
        echo "❌ Test restore from specific backup failed."
        exit 1
      fi
      ;;
    restore_from_primary)
      if [[ $# -lt 2 || $# -gt 3 ]]; then
        echo "Usage: $0 restore_from_primary <full_key> [incr_key]" >&2
        exit 1
      fi
      local full_key=$2
      local incr_key=${3:-}
      if [[ "$incr_key" == "nil" ]]; then
          incr_key=""
      fi
      start_work restore
      stop_mysql_server
      prune_parked_datadirs # same reason as restore_primary above
      purge_datadir
      prepare_restore_from_keys "$full_key" "$incr_key"
      restore_primary_datadir
      # Same as restore_primary: a promoted host is the real primary — arm it.
      reset_lsn_state
      arm_backups
      echo "✅ Promote from specific backup complete."
      ;;
    *)
      usage
      ;;
  esac

  cleanup
}

main "$@"

set +x
