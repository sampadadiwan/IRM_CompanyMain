#!/usr/bin/env bash
# ==============================================================================
# MySQL Fast Same-Server Schema Clone / Rename
# ==============================================================================
#
# Purpose
# -------
# Fast "rename" / clone of a MySQL schema on the same server using atomic
# RENAME TABLE, followed by recreation of metadata objects and repair of any
# cross-schema foreign keys that still reference the old schema.
#
# Why this version is safer
# -------------------------
# - Keeps logic modular and readable
# - Uses a single MySQL command wrapper
# - Restores globals reliably on exit
# - Rebuilds foreign keys using full metadata, including:
#   - multi-column foreign keys
#   - correct column order
#   - ON UPDATE / ON DELETE rules
# - Avoids the lossy one-column FK recreation bug
# - When <new_db> ends in _development: turns WhatsApp off for all users and
#   sandbox on for all entities, so a restored copy can't message real people
#
# Usage
# -----
#   script/rename_db.sh <old_db> <new_db> [mysql_user] [mysql_host] [mysql_port]
#
# Example
# -------
#   script/rename_db.sh IRM_production IRM_development root 127.0.0.1 3306
#
# Notes
# -----
# - This script assumes same-server schema move/clone semantics.
# - This is still an operational script, so run it carefully in maintenance windows.
# - MySQL does not support true RENAME DATABASE; this uses RENAME TABLE across schemas.
# ==============================================================================

set -euo pipefail

readonly SCRIPT_NAME="$(basename "$0")"
readonly DEFAULT_MYSQL_USER="root"
readonly DEFAULT_MYSQL_HOST="localhost"
readonly DEFAULT_MYSQL_PORT="3306"
readonly DEFAULT_CHUNK_SIZE="200"

OLD_DB="${1:-}"
NEW_DB="${2:-}"
MYSQL_USER="${3:-$DEFAULT_MYSQL_USER}"
MYSQL_HOST="${4:-$DEFAULT_MYSQL_HOST}"
MYSQL_PORT="${5:-$DEFAULT_MYSQL_PORT}"
CHUNK_SIZE="${CHUNK_SIZE:-$DEFAULT_CHUNK_SIZE}"

if [[ -z "${OLD_DB}" || -z "${NEW_DB}" ]]; then
  echo "Usage: ${SCRIPT_NAME} <old_db> <new_db> [mysql_user] [mysql_host] [mysql_port]" >&2
  exit 1
fi

if [[ "${OLD_DB}" == "${NEW_DB}" ]]; then
  echo "ERROR: old_db and new_db must be different." >&2
  exit 1
fi

# ------------------------------------------------------------------------------
# Logging
# ------------------------------------------------------------------------------

log() {
  printf '[*] %s\n' "$*"
}

warn() {
  printf '[!] %s\n' "$*" >&2
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

# ------------------------------------------------------------------------------
# Credentials / mysql helpers
# ------------------------------------------------------------------------------

read -r -s -p "MySQL password for ${MYSQL_USER}@${MYSQL_HOST}:${MYSQL_PORT}: " MYSQL_PWD
echo
export MYSQL_PWD

MYSQL_BASE_CMD=(mysql -h "$MYSQL_HOST" -P "$MYSQL_PORT" -u "$MYSQL_USER")
MYSQL_BATCH_CMD=(mysql -h "$MYSQL_HOST" -P "$MYSQL_PORT" -u "$MYSQL_USER" -NBe)

mysql_query() {
  local sql="$1"
  "${MYSQL_BATCH_CMD[@]}" "$sql"
}

mysql_exec() {
  local sql="$1"
  "${MYSQL_BASE_CMD[@]}" -e "$sql"
}

mysql_exec_file() {
  local file="$1"
  "${MYSQL_BASE_CMD[@]}" < "$file"
}

mysql_exec_stdin() {
  "${MYSQL_BASE_CMD[@]}"
}

# ------------------------------------------------------------------------------
# Globals restored on exit
# ------------------------------------------------------------------------------

ORIG_READ_ONLY=""
ORIG_EVENT_SCHED=""
ORIG_FK_CHECKS=""
WORKDIR=""
DDL_FILE=""
DROP_TRIG_FILE=""
DISABLE_OLD_EVENTS_FILE=""
FK_REBUILD_FILE=""
CLEANUP_DONE="false"

cleanup() {
  local exit_code=$?

  if [[ "${CLEANUP_DONE}" != "true" ]]; then
    CLEANUP_DONE="true"

    if [[ -n "${ORIG_FK_CHECKS}" ]]; then
      log "Restoring GLOBAL foreign_key_checks=${ORIG_FK_CHECKS}..."
      mysql_exec "SET GLOBAL foreign_key_checks=${ORIG_FK_CHECKS};" || true
    fi

    if [[ -n "${ORIG_EVENT_SCHED}" ]]; then
      log "Restoring GLOBAL event_scheduler='${ORIG_EVENT_SCHED}'..."
      mysql_exec "SET GLOBAL event_scheduler='${ORIG_EVENT_SCHED}';" || true
    fi

    if [[ -n "${ORIG_READ_ONLY}" ]]; then
      log "Restoring GLOBAL read_only=${ORIG_READ_ONLY}..."
      mysql_exec "SET GLOBAL read_only=${ORIG_READ_ONLY};" || true
    fi

    if [[ -n "${WORKDIR}" && -d "${WORKDIR}" ]]; then
      rm -rf "${WORKDIR}" || true
    fi
  fi

  exit "${exit_code}"
}

trap cleanup EXIT

# ------------------------------------------------------------------------------
# Validation helpers
# ------------------------------------------------------------------------------

require_mysql_connectivity() {
  log "Checking MySQL connectivity..."
  mysql_query "SELECT 1;" >/dev/null
}

schema_exists() {
  local schema_name="$1"
  mysql_query "SELECT SCHEMA_NAME
               FROM INFORMATION_SCHEMA.SCHEMATA
               WHERE SCHEMA_NAME='${schema_name}';" | grep -qx "${schema_name}"
}

capture_original_globals() {
  log "Capturing original global settings..."
  ORIG_READ_ONLY="$(mysql_query "SELECT @@GLOBAL.read_only;")"
  ORIG_EVENT_SCHED="$(mysql_query "SELECT @@GLOBAL.event_scheduler;")"
  ORIG_FK_CHECKS="$(mysql_query "SELECT @@GLOBAL.foreign_key_checks;")"
}

preflight_checks() {
  require_mysql_connectivity

  schema_exists "${OLD_DB}" || die "Old database '${OLD_DB}' does not exist."

  if schema_exists "${NEW_DB}"; then
    die "New database '${NEW_DB}' already exists."
  fi

  capture_original_globals
}

# ------------------------------------------------------------------------------
# Environment preparation
# ------------------------------------------------------------------------------

prepare_workdir() {
  WORKDIR="$(mktemp -d)"
  DDL_FILE="${WORKDIR}/recreate_meta_in_${NEW_DB}.sql"
  DROP_TRIG_FILE="${WORKDIR}/drop_triggers_${OLD_DB}.sql"
  DISABLE_OLD_EVENTS_FILE="${WORKDIR}/disable_events_${OLD_DB}.sql"
  FK_REBUILD_FILE="${WORKDIR}/rebuild_foreign_keys_${NEW_DB}.sql"

  touch "${DDL_FILE}" "${DROP_TRIG_FILE}" "${DISABLE_OLD_EVENTS_FILE}" "${FK_REBUILD_FILE}"
}

create_target_database() {
  log "Creating database \`${NEW_DB}\`..."
  mysql_exec "CREATE DATABASE \`${NEW_DB}\`
              CHARACTER SET utf8mb4
              COLLATE utf8mb4_0900_ai_ci;"
}

quiesce_server_activity() {
  log "Setting GLOBAL read_only=ON..."
  mysql_exec "SET GLOBAL read_only=ON;"

  log "Setting GLOBAL event_scheduler='OFF'..."
  mysql_exec "SET GLOBAL event_scheduler='OFF';"
}

# ------------------------------------------------------------------------------
# Metadata capture
# ------------------------------------------------------------------------------

capture_views() {
  log "Capturing VIEW DDL..."

  while IFS=$'\t' read -r view_name; do
    [[ -z "${view_name}" ]] && continue

    local create_sql=""
    create_sql="$("${MYSQL_BASE_CMD[@]}" --skip-column-names \
      -e "SHOW CREATE VIEW \`${OLD_DB}\`.\`${view_name}\`" \
      | awk -F'\t' 'NR==1 {print $2}')"

    [[ -n "${create_sql}" ]] && printf '%s;\n' "${create_sql}" >> "${DDL_FILE}"
  done < <(
    mysql_query "
      SELECT TABLE_NAME
      FROM INFORMATION_SCHEMA.VIEWS
      WHERE TABLE_SCHEMA='${OLD_DB}'
      ORDER BY TABLE_NAME;
    "
  )
}

capture_routines() {
  log "Capturing PROCEDURE/FUNCTION DDL..."

  while IFS=$'\t' read -r routine_name routine_type; do
    [[ -z "${routine_name}" ]] && continue

    local create_sql=""
    create_sql="$("${MYSQL_BASE_CMD[@]}" --skip-column-names \
      -e "SHOW CREATE ${routine_type} \`${OLD_DB}\`.\`${routine_name}\`" \
      | awk -F'\t' 'NR==1 {print $3}')"

    [[ -n "${create_sql}" ]] && printf '%s;\n' "${create_sql}" >> "${DDL_FILE}"
  done < <(
    mysql_query "
      SELECT ROUTINE_NAME, ROUTINE_TYPE
      FROM INFORMATION_SCHEMA.ROUTINES
      WHERE ROUTINE_SCHEMA='${OLD_DB}'
      ORDER BY ROUTINE_TYPE, ROUTINE_NAME;
    "
  )
}

capture_events() {
  log "Capturing EVENT DDL..."

  while IFS=$'\t' read -r event_name; do
    [[ -z "${event_name}" ]] && continue

    local create_sql=""
    create_sql="$("${MYSQL_BASE_CMD[@]}" --skip-column-names \
      -e "SHOW CREATE EVENT \`${OLD_DB}\`.\`${event_name}\`" \
      | awk -F'\t' 'NR==1 {print $3}')"

    [[ -n "${create_sql}" ]] && printf '%s;\n' "${create_sql}" >> "${DDL_FILE}"
    printf 'ALTER EVENT `%s`.`%s` DISABLE;\n' "${OLD_DB}" "${event_name}" >> "${DISABLE_OLD_EVENTS_FILE}"
  done < <(
    mysql_query "
      SELECT EVENT_NAME
      FROM INFORMATION_SCHEMA.EVENTS
      WHERE EVENT_SCHEMA='${OLD_DB}'
      ORDER BY EVENT_NAME;
    "
  )
}

capture_triggers() {
  log "Capturing TRIGGER DDL..."

  while IFS=$'\t' read -r trigger_name; do
    [[ -z "${trigger_name}" ]] && continue

    local create_sql=""
    create_sql="$("${MYSQL_BASE_CMD[@]}" --skip-column-names \
      -e "SHOW CREATE TRIGGER \`${OLD_DB}\`.\`${trigger_name}\`" \
      | awk -F'\t' 'NR==1 {print $3}')"

    [[ -n "${create_sql}" ]] && printf '%s;\n' "${create_sql}" >> "${DDL_FILE}"
    printf 'DROP TRIGGER `%s`.`%s`;\n' "${OLD_DB}" "${trigger_name}" >> "${DROP_TRIG_FILE}"
  done < <(
    mysql_query "
      SELECT TRIGGER_NAME
      FROM INFORMATION_SCHEMA.TRIGGERS
      WHERE TRIGGER_SCHEMA='${OLD_DB}'
      ORDER BY TRIGGER_NAME;
    "
  )
}

rewrite_captured_ddl() {
  log "Rewriting captured DDL for new schema and neutralized DEFINER..."

  sed -E -i \
    -e 's/DEFINER=`[^`]*`@`[^`]*`/DEFINER=CURRENT_USER/g' \
    -e "s/\`${OLD_DB}\`\./\`${NEW_DB}\`\./g" \
    "${DDL_FILE}"
}

capture_metadata_ddls() {
  capture_views
  capture_routines
  capture_events
  capture_triggers
  rewrite_captured_ddl
}

# ------------------------------------------------------------------------------
# Trigger drop prior to cross-schema table rename
# ------------------------------------------------------------------------------

drop_old_triggers() {
  if [[ -s "${DROP_TRIG_FILE}" ]]; then
    log "Dropping triggers in \`${OLD_DB}\` before cross-schema RENAME TABLE..."
    mysql_exec_file "${DROP_TRIG_FILE}"
  fi
}

# ------------------------------------------------------------------------------
# Table rename
# ------------------------------------------------------------------------------

rename_base_tables() {
  log "Collecting base tables from \`${OLD_DB}\`..."

  mapfile -t tables < <(
    mysql_query "
      SELECT TABLE_NAME
      FROM INFORMATION_SCHEMA.TABLES
      WHERE TABLE_SCHEMA='${OLD_DB}'
        AND TABLE_TYPE='BASE TABLE'
      ORDER BY TABLE_NAME;
    "
  )

  if [[ "${#tables[@]}" -eq 0 ]]; then
    warn "No base tables found in ${OLD_DB}."
    return
  fi

  log "Temporarily disabling GLOBAL foreign_key_checks..."
  mysql_exec "SET GLOBAL foreign_key_checks=0;"

  log "Renaming ${#tables[@]} base tables from \`${OLD_DB}\` to \`${NEW_DB}\` in chunks of ${CHUNK_SIZE}..."

  local total="${#tables[@]}"
  local start=0

  while [[ "${start}" -lt "${total}" ]]; do
    local end=$(( start + CHUNK_SIZE ))
    (( end > total )) && end="${total}"

    local pairs=()
    local idx
    for (( idx=start; idx<end; idx++ )); do
      local table_name="${tables[idx]}"
      pairs+=("\`${OLD_DB}\`.\`${table_name}\` TO \`${NEW_DB}\`.\`${table_name}\`")
    done

    local sql="RENAME TABLE $(IFS=,; echo "${pairs[*]}");"
    mysql_exec "${sql}"

    start="${end}"
  done
}

# ------------------------------------------------------------------------------
# Development copy: stop messages reaching real people
# ------------------------------------------------------------------------------

# Switches WhatsApp off for every user and sandbox on for every entity.
# EntitySetting.disable_all (docs/operations/prod_restore.md) also does this, but
# only once someone runs it; this covers the time before that.
silence_outgoing_messages() {
  # 1. Only a development copy: renaming any other database must not change its data
  if [[ "${NEW_DB}" != *_development ]]; then
    log "\`${NEW_DB}\` is not a *_development database: WhatsApp and sandbox settings left as they are."
    return
  fi

  # 2. Entity settings (sandbox included) live in entity_settings, one row per entity.
  #    IS NOT TRUE also catches NULL, which most rows hold.
  log "Turning WhatsApp off for all users and sandbox on for all entities in \`${NEW_DB}\`..."
  mysql_exec "
    UPDATE \`${NEW_DB}\`.users SET whatsapp_enabled = 0 WHERE whatsapp_enabled IS NOT FALSE;
    UPDATE \`${NEW_DB}\`.entity_settings SET sandbox = 1 WHERE sandbox IS NOT TRUE;
  "
}

# ------------------------------------------------------------------------------
# Foreign key repair
# ------------------------------------------------------------------------------

generate_fk_rebuild_sql() {
  # IMPORTANT: We deliberately avoid INFORMATION_SCHEMA.KEY_COLUMN_USAGE here.
  # After a cross-schema RENAME TABLE, MySQL updates information_schema dynamically
  # to follow the renamed table, so REFERENCED_TABLE_SCHEMA appears correct even
  # though the actual InnoDB data dictionary entry still names the old schema.
  #
  # mysqldump --no-data always emits real FK definitions from the InnoDB data
  # dictionary, one CONSTRAINT clause per line, with no formatting issues.
  log "Generating FK rebuild SQL via mysqldump --no-data (reads real InnoDB data dictionary)..."

  local dump=""
  dump="$(mysqldump -h "$MYSQL_HOST" -P "$MYSQL_PORT" -u "$MYSQL_USER" \
    --no-data --skip-triggers --skip-routines --skip-events \
    "${NEW_DB}" 2>/dev/null)"

  local current_table=""
  local found=0

  while IFS= read -r line; do
    # Track which table we are inside
    if [[ "$line" =~ ^CREATE\ TABLE\ \`([^\`]+)\` ]]; then
      current_table="${BASH_REMATCH[1]}"
    fi

    # Skip lines that don't reference OLD_DB
    echo "$line" | grep -qi "REFERENCES \`${OLD_DB}\`" || continue
    [[ -z "$current_table" ]] && continue

    local constraint_name=""
    constraint_name="$(echo "$line" | sed "s/.*CONSTRAINT \`\([^\`]*\)\`.*/\1/")"
    [[ -z "$constraint_name" || "$constraint_name" == "$line" ]] && continue

    local fixed_line=""
    fixed_line="$(echo "$line" \
      | sed "s/REFERENCES \`${OLD_DB}\`\./REFERENCES \`${NEW_DB}\`./g" \
      | sed 's/^[[:space:]]*//' \
      | sed 's/,$//')"

    printf 'ALTER TABLE `%s`.`%s` DROP FOREIGN KEY `%s`;\n' \
      "${NEW_DB}" "${current_table}" "${constraint_name}" >> "${FK_REBUILD_FILE}"
    printf 'ALTER TABLE `%s`.`%s` ADD %s;\n' \
      "${NEW_DB}" "${current_table}" "${fixed_line}" >> "${FK_REBUILD_FILE}"

    log "  Queued FK fix: ${current_table}.${constraint_name}"
    (( found++ )) || true
  done <<< "$dump"

  if [[ "${found}" -eq 0 ]]; then
    log "No foreign keys in \`${NEW_DB}\` reference \`${OLD_DB}\` (per mysqldump)."
  else
    log "Queued ${found} FK(s) for rebuild."
  fi
}

rebuild_foreign_keys() {
  generate_fk_rebuild_sql

  if [[ -s "${FK_REBUILD_FILE}" ]]; then
    log "Rebuilding foreign keys to point at \`${NEW_DB}\`..."
    mysql_exec_file "${FK_REBUILD_FILE}"
  fi

  log "Restoring GLOBAL foreign_key_checks=1..."
  mysql_exec "SET GLOBAL foreign_key_checks=1;"
}

# ------------------------------------------------------------------------------
# Metadata recreation and old event disable
# ------------------------------------------------------------------------------

recreate_metadata_in_new_schema() {
  if [[ -s "${DDL_FILE}" ]]; then
    log "Recreating views, routines, events, and triggers in \`${NEW_DB}\`..."
    {
      printf 'USE `%s`;\n' "${NEW_DB}"
      cat "${DDL_FILE}"
    } | mysql_exec_stdin
  fi
}

disable_old_events() {
  if [[ -s "${DISABLE_OLD_EVENTS_FILE}" ]]; then
    log "Disabling events remaining in \`${OLD_DB}\`..."
    mysql_exec_file "${DISABLE_OLD_EVENTS_FILE}"
  fi
}

# ------------------------------------------------------------------------------
# Grant replication
# ------------------------------------------------------------------------------

replicate_grants() {
  log "Replicating grants from \`${OLD_DB}\`.* to \`${NEW_DB}\`.* ..."

  local users=""
  users="$(mysql_query "
    SELECT DISTINCT CONCAT(\"'\", user, \"'@'\", host, \"'\")
    FROM mysql.db
    WHERE db='${OLD_DB}'

    UNION

    SELECT DISTINCT CONCAT(\"'\", user, \"'@'\", host, \"'\")
    FROM mysql.tables_priv
    WHERE db='${OLD_DB}'

    UNION

    SELECT DISTINCT CONCAT(\"'\", user, \"'@'\", host, \"'\")
    FROM mysql.procs_priv
    WHERE db='${OLD_DB}';
  ")"

  if [[ -z "${users}" ]]; then
    log "(No db-specific user privileges found.)"
    return
  fi

  while read -r user_spec; do
    [[ -z "${user_spec}" ]] && continue

    "${MYSQL_BASE_CMD[@]}" --skip-column-names -e "SHOW GRANTS FOR ${user_spec}" \
      | sed -E \
          -e "s/ ON \`${OLD_DB}\`\./ ON \`${NEW_DB}\`\./g" \
          -e "s/ ON ${OLD_DB}\./ ON ${NEW_DB}\./g" \
      | awk 'NF' \
      | while read -r grant_sql; do
          if grep -q " ON \`${NEW_DB}\`\." <<< "${grant_sql}"; then
            "${MYSQL_BASE_CMD[@]}" -e "${grant_sql}"
          fi
        done
  done <<< "${users}"
}

# ------------------------------------------------------------------------------
# Post-checks
# ------------------------------------------------------------------------------

verify_no_cross_schema_foreign_keys() {
  # Use mysqldump (same source as generate_fk_rebuild_sql) so verify and rebuild
  # read the same data dictionary — information_schema is not used here.
  log "Verifying no cross-schema FKs remain (via mysqldump --no-data)..."

  local leftovers=""
  leftovers="$(mysqldump -h "$MYSQL_HOST" -P "$MYSQL_PORT" -u "$MYSQL_USER" \
    --no-data --skip-triggers --skip-routines --skip-events \
    "${NEW_DB}" 2>/dev/null \
    | grep -i "REFERENCES \`[^\`]*\`\." \
    | grep -iv "REFERENCES \`${NEW_DB}\`\." || true)"

  if [[ -n "${leftovers}" ]]; then
    warn "Some foreign keys still reference other schemas:"
    printf '%s\n' "${leftovers}" >&2
    die "FK repair incomplete — cloned schema is not safe to use."
  else
    log "All foreign keys in \`${NEW_DB}\` now reference \`${NEW_DB}\` (verified via mysqldump)."
  fi
}

# ------------------------------------------------------------------------------
# Main
# ------------------------------------------------------------------------------

main() {
  preflight_checks
  prepare_workdir
  create_target_database
  quiesce_server_activity
  capture_metadata_ddls
  drop_old_triggers
  rename_base_tables
  # Straight after the move: a later step failing must not leave real users reachable
  silence_outgoing_messages
  rebuild_foreign_keys
  recreate_metadata_in_new_schema
  disable_old_events
  replicate_grants
  verify_no_cross_schema_foreign_keys

  echo
  echo "[✓] Rename / clone complete."
  echo "    - Base tables moved from \`${OLD_DB}\` to \`${NEW_DB}\`."
  echo "    - Views / triggers / routines / events recreated in \`${NEW_DB}\`."
  echo "    - Foreign keys repaired to reference \`${NEW_DB}\`."
  echo "    - Events in \`${OLD_DB}\` disabled."
  echo
  echo "Next steps:"
  echo "  1) Point the application to \`${NEW_DB}\` and verify core workflows."
  echo "  2) Run: SHOW CREATE TABLE on critical tables to spot-check constraints."
  echo "  3) When satisfied, DROP DATABASE \`${OLD_DB}\`."
  echo "  4) If needed, recreate DEFINERs explicitly instead of CURRENT_USER."

  CLEANUP_DONE="false"
}

main "$@"
