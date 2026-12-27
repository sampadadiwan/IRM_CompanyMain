#!/usr/bin/env bash
# The tests a change to the gold set needs, through pcuc. ONLY when the user asked for a test run. Run it in the background.
#
#   tools/tests.sh plan [set] [feature…]    prints what would run, runs nothing
#   tools/tests.sh run  [set] [feature…]    runs it
#
#   questions   question files or scoring only (default)
#   lookups     also when an ontology file, a lookup or Jarvis's instructions changed
# Add the feature files of any lookup you changed: grep -rl "<lookup name>" features --include='*.feature'
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
mode=${1:-plan}; shift || true
set_name=questions
case "${1:-}" in questions|lookups) set_name=$1; shift;; esac

files=(features/ai/jarvis/jarvis_gold_set.feature features/security/jarvis_slow_brain_isolation.feature)
if [ "$set_name" = lookups ]; then
  files+=(features/ai/mcp_server/mcp_ontology.feature features/security/jarvis_isolation.feature features/security/support_assistant_isolation.feature)
fi
files+=("$@")
mapfile -t files < <(printf '%s\n' "${files[@]}" | sort -u)
for file in "${files[@]}"; do [ -f "${file%%:*}" ] || { echo "no such feature: $file"; exit 1; }; done
echo "$set_name: ${#files[@]} feature files"; printf '  %s\n' "${files[@]}"
[ "$mode" = run ] || exit 0

# Two runs at once share test databases and both fail. Nothing is started, and nobody else's run is stopped
if pgrep -f "[p]arallel_cucumber|[b]in/cucumber" >/dev/null; then echo "BUSY: another test run is going. Wait for it, then start again."; exit 3; fi

# A worker's test database made before the last schema change fails every scenario. They hold no data between runs
want=$(grep -oE 'version: [0-9_]+' db/schema_test.rb | tr -dc 0-9)
for n in 1 2 3 4; do
  db=/dev/shm/test_$n.sqlite3
  [ -f "$db" ] || continue
  have=$(ruby -rsqlite3 -e 'puts SQLite3::Database.new(ARGV[0], readonly: true).get_first_value("select max(version) from schema_migrations")' "$db" 2>/dev/null)
  if [ "$have" != "$want" ]; then echo "rebuilding test database $n (schema ${have:-unknown}, now $want)"; rm -f "$db" "$db-shm" "$db-wal" "$db.template"; fi
done

out=tmp/jarvis_gold_tests.out; mkdir -p tmp
./bin/pcuc -n 4 "${files[@]}" > "$out" 2>&1; status=$?
# Exit 0 alone proves nothing: read how many scenarios really ran
echo "pcuc exit $status"; grep -aE '^[0-9]+ scenarios|^pcuc:|^cucumber features' "$out" | sort -u | head -60
echo "full output: $out"
