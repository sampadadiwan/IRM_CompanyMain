#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

# Description: Restore MySQL XtraBackup from S3 into a Docker container.
# This script handles version mismatches by allowing you to specify the MySQL version.
#
# Every setting comes from the environment; nothing needs editing in this file.
# IRM_ENV picks the right bucket, region, database and image versions:
#   IRM_ENV=staging.in AWS_ACCESS_KEY_ID=... AWS_SECRET_ACCESS_KEY=... \
#   CONTAINER_NAME=mysql-staging-restored PORT=33067 \
#     script/db_restore_docker.sh restore_primary
# FROM_REPLICA=1 restores from the env's DR-region replica bucket instead.
# It never replaces an existing container (or one holding PORT) unless
# REPLACE_CONTAINER=1 — the default name/port are those of the local prod copy.

# Per-environment presets (checked 2026-12-11 against S3 and each env's newest
# full backup's xtrabackup_info). A value set explicitly in the environment
# still wins over the preset. The envs differ: IN runs MySQL 8.0, US and
# staging 8.4 — and the xtrabackup image must match the server's version.
#              primary bucket (region)                                 DR replica bucket (region)                               db             mysql
case "${IRM_ENV:-}" in
  production.in) preset=(docs.caphive.com.production-backup-xtra ap-south-1 docs.caphive.com.production-backup-xtra-ap-south2 ap-south-2 IRM_production 8.0) ;;
  production.us) preset=(docs.caphive.us.production.us-east-1-backup-xtra us-east-1 docs.caphive.us.production.us-east-2-backup-xtra us-east-2 IRM_production 8.4) ;;
  staging.in)    preset=(docs.altx.com.staging-backup-xtra ap-south-1 docs.altx.com.staging-replica-backup-xtra ap-south-2 IRM_staging 8.4) ;;
  "") preset=() ;;
  *) echo "ERROR: unknown IRM_ENV='${IRM_ENV}' (production.in, production.us, staging.in)" >&2; exit 1 ;;
esac
if (( ${#preset[@]} )); then
  # 1. Bucket + region: the primary, or the DR-region replica with FROM_REPLICA=1
  if [[ "${FROM_REPLICA:-}" == "1" ]]; then
    : "${BUCKET:=${preset[2]}}" "${AWS_REGION:=${preset[3]}}"
  else
    : "${BUCKET:=${preset[0]}}" "${AWS_REGION:=${preset[1]}}"
  fi
  # 2. Database name, and matching MySQL + xtrabackup images
  : "${DATABASE_NAME:=${preset[4]}}" "${MYSQL_VERSION:=${preset[5]}}"
  : "${XB_IMAGE:=percona/percona-xtrabackup:${preset[5]}}"
  echo "→ IRM_ENV=${IRM_ENV}: s3://${BUCKET} (${AWS_REGION}), ${DATABASE_NAME}, MySQL ${MYSQL_VERSION}, ${XB_IMAGE}"
fi

# Configuration (inherited from the environment / IRM_ENV preset, else these defaults)
: "${BUCKET:=docs.caphive.com.production-backup-xtra}"
: "${AWS_REGION:=ap-south-1}"
: "${AWS_ACCESS_KEY_ID:?AWS_ACCESS_KEY_ID is required}"
: "${AWS_SECRET_ACCESS_KEY:?AWS_SECRET_ACCESS_KEY is required}"
: "${MYSQL_PASSWORD:=Root1234$}"
: "${MYSQL_USER:=root}"
: "${DATABASE_NAME:=IRM_production}"
: "${MYSQL_VERSION:=8.4}" # Default to 8.4 as per the backup version found
: "${CONTAINER_NAME:=mysql-restored}"
: "${PORT:=33066}"
: "${XB_IMAGE:=percona/percona-xtrabackup:8.0}"
: "${PARALLEL:=4}"       # parallel threads for xbstream extract + xtrabackup decompress/prepare
: "${XB_MEMORY:=2G}"     # InnoDB buffer pool for prepare (default is ~100MB — very slow)



# Internal paths
MYSQL_TMPDIR="${MYSQL_TMPDIR:-/home/thimmaiah/work/xtrabackup_restore}"
TMPDIR="${MYSQL_TMPDIR}/xb_docker_$$"
STAGING_DIR="${TMPDIR}/staging"
RESTORE_DIR="${TMPDIR}/restore"

mkdir -p "$STAGING_DIR" "$RESTORE_DIR"

export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_REGION MYSQL_PWD="$MYSQL_PASSWORD"

# Long-lived worker container — started once in main(), reused for all
# xtrabackup/xbstream calls via docker exec (avoids per-operation cold-starts).
XB_CONTAINER="xb_worker_$$"

start_xb_container() {
  echo "→ Pre-pulling $XB_IMAGE..."
  docker pull -q "$XB_IMAGE"
  echo "→ Starting xtrabackup worker container..."
  docker run -d \
    --name "$XB_CONTAINER" \
    --user "$(id -u):$(id -g)" \
    -v "$TMPDIR:$TMPDIR" \
    --entrypoint sleep \
    "$XB_IMAGE" infinity
}

stop_xb_container() {
  docker rm -f "$XB_CONTAINER" 2>/dev/null || true
}

# Run a command inside the worker container.
xb_run() {
  docker exec "$XB_CONTAINER" "$@"
}

# Deletes everything inside <dir>, keeping <dir> itself. Runs as root in a
# throwaway container: an earlier restore leaves files owned by mysql (uid 999).
empty_dir() {
  local dir root
  dir=$(realpath -m "$1") && root=$(realpath -m "$TMPDIR") || return 1
  # Only ever inside this run's work area — a wrong path must not be wiped
  if [[ "$dir" != "$root"/?* ]]; then
    echo "ERROR: refusing to empty '$dir': it is not inside '$root'" >&2
    return 1
  fi
  mkdir -p "$dir" &&
    docker run --rm --user 0 --entrypoint find -v "$dir":/d "$XB_IMAGE" /d -mindepth 1 -delete
}

# One attempt at the xbcloud format. Emptying first matters: xbstream will not
# overwrite, so a retry over a partial attempt fails with "File exists".
xbcloud_download_attempt() {
  local key=$1 dir=$2 xb_args_str
  xb_args_str=$(printf '%q ' "${XB_ARGS[@]}")
  empty_dir "$dir" &&
    docker exec "$XB_CONTAINER" bash -c \
      "xbcloud ${xb_args_str} get $(printf '%q' "$key") | xbstream -x --decompress --parallel=${PARALLEL} -C $(printf '%q' "$dir")"
}

# Download a backup key from S3 and extract it — all inside the worker container
# so xbcloud and xbstream share a single process namespace (no inter-container pipe).
# --decompress handles .zst inline, eliminating a separate decompress pass.
download_and_extract() {
  local key=$1 dir=$2
  local format
  # Backups come in two formats (see "Upload format" in lib/tasks/db_backup_xtra.sh);
  # decided per backup, so a chain mixing both restores.
  # || return: stop even where a caller has suspended set -e (if/||) — never guess
  format=$(backup_format_of "$key") || return 1
  if [[ "$format" == "single" ]]; then
    echo "  - '$key' is stored as one object (backup.xbstream)"
    retry 3 single_download_attempt "$key" "$dir"
    return
  fi
  retry 3 xbcloud_download_attempt "$key" "$dir"
}

# "single" when <key>/backup.xbstream exists, "xbcloud" on a clean 404, error otherwise.
backup_format_of() {
  local key=$1 err
  if err=$(aws s3api head-object --bucket "$BUCKET" --key "${key}/backup.xbstream" --region "$AWS_REGION" 2>&1 >/dev/null); then
    echo "single"
  elif [[ "$err" == *"(404)"* || "$err" == *"Not Found"* ]]; then
    echo "xbcloud"
  else
    echo "ERROR: cannot tell how backup '$key' is stored: $err" >&2
    return 1
  fi
}

# One attempt: the host's aws CLI streams the object into xbstream in the worker
# container. Empties <dir> first so a retry never extracts over a partial attempt.
single_download_attempt() {
  local key=$1 dir=$2
  empty_dir "$dir" &&
    aws s3 cp "s3://${BUCKET}/${key}/backup.xbstream" - --region "$AWS_REGION" --only-show-errors \
      | docker exec -i "$XB_CONTAINER" xbstream -x --decompress --parallel="${PARALLEL}" -C "$dir"
}

XB_ARGS=(--storage=S3
         --s3-bucket="${BUCKET}"
         --s3-access-key="${AWS_ACCESS_KEY_ID}"
         --s3-secret-key="${AWS_SECRET_ACCESS_KEY}"
         --s3-region="${AWS_REGION}"
         --s3-endpoint="s3.${AWS_REGION}.amazonaws.com"
         --max-retries=5 --max-backoff=120000 --parallel=4)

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

cleanup() {
  echo "→ Cleaning up temporary directory: $TMPDIR"
  rm -rf "$STAGING_DIR"
  stop_xb_container
}

get_latest_full() {
  aws s3api list-objects-v2 \
    --bucket "$BUCKET" \
    --delimiter '/' \
    --query "CommonPrefixes[?ends_with(Prefix, '-full/')].Prefix" \
    --output text | tr '\t' '\n' | sed 's!/$!!' | sort -V | tail -n1
}

get_all_incrs() {
  aws s3api list-objects-v2 --bucket "$BUCKET" --delimiter '/' \
    --query "CommonPrefixes[?ends_with(Prefix,'-incr/')].Prefix | sort(@)" \
    --output text | tr '\t' '\n' | sed 's!/$!!'
}

get_all_incrs_since_full() {
  local full_key=$1
  get_all_incrs | while read -r incr_key; do
    if [[ "$incr_key" > "$full_key" ]]; then
      echo "$incr_key"
    fi
  done
}

restore_full() {
  local key=$1 dir=$2
  echo "→ Downloading and extracting full backup '$key'..."
  download_and_extract "$key" "$dir"
  echo "→ Preparing (apply-log-only)..."
  xb_run xtrabackup --prepare --apply-log-only --use-memory="${XB_MEMORY}" --target-dir="$dir"
}

apply_incremental() {
  local key=$1 base_dir=$2
  local incr_tmp_dir="${TMPDIR}/incr_stage"
  rm -rf "$incr_tmp_dir" && mkdir -p "$incr_tmp_dir"

  echo "→ Downloading and extracting incremental '$key'..."
  download_and_extract "$key" "$incr_tmp_dir"
  echo "→ Applying incremental to base..."
  xb_run xtrabackup --prepare --apply-log-only --use-memory="${XB_MEMORY}" \
    --target-dir="$base_dir" --incremental-dir="$incr_tmp_dir"
  rm -rf "$incr_tmp_dir"
}

final_prepare() {
  local dir=$1
  echo "→ Final prepare..."
  xb_run xtrabackup --prepare --use-memory="${XB_MEMORY}" --target-dir="$dir"
}

run_docker_mysql() {
  local data_dir=$1
  echo "→ Starting MySQL $MYSQL_VERSION in Docker container '$CONTAINER_NAME'..."

  # 1. Replace the old container only now, with the new data ready. Its own data
  #    is in an earlier run's folder; stop first so MySQL shuts down cleanly.
  if docker container inspect "$CONTAINER_NAME" &>/dev/null; then
    echo "→ Removing the old '$CONTAINER_NAME' container (its data folder is kept)"
    docker stop "$CONTAINER_NAME" >/dev/null || true
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
  fi

  # 2. Start MySQL on the restored data
  docker run -d \
    --name "$CONTAINER_NAME" \
    -e MYSQL_ROOT_PASSWORD="$MYSQL_PASSWORD" \
    -v "$(realpath "$data_dir")":/var/lib/mysql \
    -p "${PORT}":3306 \
    "mysql:${MYSQL_VERSION}" \
    --mysql-native-password=ON

  echo "→ Waiting for MySQL to start..."
  local max_wait=60
  local n=0
  until docker exec "$CONTAINER_NAME" mysqladmin -u root -p"$MYSQL_PASSWORD" ping &>/dev/null; do
    ((n++)) || :
    if (( n >= max_wait )); then
      echo "ERROR: MySQL container failed to start. Logs:"
      docker logs "$CONTAINER_NAME"
      exit 1
    fi
    sleep 2
  done

  echo "✅ MySQL is up and running on port ${PORT}."
  echo "   Connect using: mysql -h 127.0.0.1 -P ${PORT} -u root -p'$MYSQL_PASSWORD'"

  echo "→ Table counts for $DATABASE_NAME:"
  docker exec "$CONTAINER_NAME" mysql -u root -p"$MYSQL_PASSWORD" -e "SELECT table_name, table_rows FROM information_schema.tables WHERE table_schema = '${DATABASE_NAME}';"
}

# Stops unless REPLACE_CONTAINER=1 when CONTAINER_NAME exists or another
# container already publishes PORT.
guard_existing_container() {
  # Only allows the replacement; run_docker_mysql removes the old container once
  # the new data is ready, so a failed restore leaves the old one running.
  [[ "${REPLACE_CONTAINER:-}" == "1" ]] && return 0
  if docker container inspect "$CONTAINER_NAME" &>/dev/null; then
    echo "ERROR: container '$CONTAINER_NAME' already exists — this restore would delete it." >&2
    echo "       Use another CONTAINER_NAME/PORT, or REPLACE_CONTAINER=1 to replace it." >&2
    exit 1
  fi
  local holder
  holder=$(docker ps --filter "publish=${PORT}" --format '{{.Names}}' | head -1)
  if [[ -n "$holder" ]]; then
    echo "ERROR: port ${PORT} is already published by container '$holder'. Choose another PORT." >&2
    exit 1
  fi
}

usage() {
  cat <<EOF
Usage: $(basename "$0") <command> [full_key] [incr_key]

Commands:
  restore_primary       Perform a full restore chain from latest backups and promote it to Docker.
  restore_from_primary <full_key> [incr_key]
                        Restore from a specific full and optional incremental backup and promote it to Docker.
                        Use "nil" for incr_key to restore from full backup only.

Environment variables:
  MYSQL_VERSION   Default: 8.4 (Set to 8.0 for older backups)
  CONTAINER_NAME  Default: mysql-restored
  MYSQL_PASSWORD  Default: Root1234$
  PORT            Default: 33066
  IRM_ENV         production.in | production.us | staging.in — sets the five below
  FROM_REPLICA=1  With IRM_ENV: restore from the DR-region replica bucket
  BUCKET          Default: docs.caphive.com.production-backup-xtra (AWS_REGION ap-south-1)
  DATABASE_NAME   Default: IRM_production
  XB_IMAGE        Default: percona/percona-xtrabackup:8.0 (must match the backup's MySQL)
  AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY   Required
  REPLACE_CONTAINER=1   Allow replacing an existing CONTAINER_NAME
EOF
  exit 1
}

main() {
  local cmd=${1:-}
  local full_key=${2:-}
  local incr_key=${3:-}

  # Refuse BEFORE downloading anything: run_docker_mysql would `docker rm -f`
  # CONTAINER_NAME, and the defaults are the local prod copy's name and port.
  guard_existing_container

  start_xb_container
  trap stop_xb_container EXIT

  case "$cmd" in
    restore_primary)
      full_key=$(get_latest_full)
      if [[ -z "$full_key" ]]; then
        echo "ERROR: No full backup found." >&2
        exit 1
      fi
      echo "Using latest full backup: $full_key"
      restore_full "$full_key" "$RESTORE_DIR"

      local latest_incr
      latest_incr=$(get_all_incrs_since_full "$full_key" | tail -n1)
      if [[ -n "$latest_incr" ]]; then
        echo "Using latest incremental backup: $latest_incr"
        apply_incremental "$latest_incr" "$RESTORE_DIR"
      fi
      ;;
    restore_from_primary)
      if [[ -z "$full_key" ]]; then
        echo "Usage: $0 restore_from_primary <full_key> [incr_key]" >&2
        exit 1
      fi
      echo "Using full backup: $full_key"
      restore_full "$full_key" "$RESTORE_DIR"

      if [[ -n "$incr_key" && "$incr_key" != "nil" ]]; then
        echo "Using incremental backup: $incr_key"
        apply_incremental "$incr_key" "$RESTORE_DIR"
      fi
      ;;
    *)
      usage
      ;;
  esac

  final_prepare "$RESTORE_DIR"
  echo "→ Adjusting permissions for Docker..."
  # The mysql image runs as uid 999; chown via docker so no sudo password is needed
  docker run --rm --entrypoint chown -v "$(realpath "$RESTORE_DIR")":/d "mysql:${MYSQL_VERSION}" -R 999:999 /d
  run_docker_mysql "$RESTORE_DIR"
  cleanup
}

main "$@"
