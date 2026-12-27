#!/usr/bin/env bash
# read.sh <dev|staging|prod_in|user@host> <fund id or part of its name> <output.json> [email of the person whose view to take]
# Reads one debt fund from an environment's database and saves it as JSON here. Writes nothing on the other side: the script
# is piped into rails runner. For user@host set WALKTHROUGH_KEY (ssh key file) and WALKTHROUGH_RAILS_ENV.
set -euo pipefail
[ $# -ge 3 ] || { sed -n 2,4p "$0"; exit 2; }
env=$1; fund=$2; out=$3; email=${4:-}
here=$(cd "$(dirname "$0")" && pwd); repo=$(cd "$here/../../../.." && pwd)

# `runner -`, never `runner /dev/stdin`: Bootsnap caches the latter as one file, so a run can answer for another run's fund
# The arguments travel encoded, so a quote in a fund's name can't become code
script() {
  printf 'require "base64"\nFUND_ARG = Base64.decode64("%s").force_encoding("UTF-8").strip\nEMAIL_ARG = Base64.decode64("%s").force_encoding("UTF-8").strip\n' \
    "$(printf %s "$fund" | base64 | tr -d '\n')" "$(printf %s "$email" | base64 | tr -d '\n')"
  cat "$here/read_fund.rb"
}
remote() { # key, user@host, rails env
  script | ssh -i "$1" -o ConnectTimeout=15 -o BatchMode=yes "$2" \
    "bash -lc 'source ~/.rvm/scripts/rvm; cd /home/ubuntu/IRM/current && RAILS_ENV=$3 bundle exec rails runner -'"
}

raw=$(mktemp); trap 'rm -f "$raw"' EXIT
case $env in
  dev)     (cd "$repo" && script | RAILS_ENV=development bin/rails runner -) >"$raw" 2>"$raw.err" || true ;;
  staging) remote ~/.ssh/altxdev.pem ubuntu@52.66.163.132 staging >"$raw" 2>"$raw.err" || true ;;
  prod_in) remote ~/.ssh/caphive2.pem ubuntu@15.206.165.118 production >"$raw" 2>"$raw.err" || true ;;
  *@*)     remote "${WALKTHROUGH_KEY:?set WALKTHROUGH_KEY}" "$env" "${WALKTHROUGH_RAILS_ENV:?set WALKTHROUGH_RAILS_ENV}" >"$raw" 2>"$raw.err" || true ;;
  *)       echo "Unknown environment: $env" >&2; exit 2 ;;
esac
trap 'rm -f "$raw" "$raw.err"' EXIT

if grep -aq '^WALKTHROUGH_JSON' "$raw"; then
  mkdir -p "$(dirname "$out")"; grep -a '^WALKTHROUGH_JSON' "$raw" | tail -1 | sed 's/^WALKTHROUGH_JSON//' >"$out"; echo "Saved $out"
elif grep -aq '^WALKTHROUGH_ERROR' "$raw"; then grep -a '^WALKTHROUGH_ERROR' "$raw" | sed 's/^WALKTHROUGH_ERROR//' >&2; exit 1
else echo "Nothing came back. Last lines:" >&2; tail -5 "$raw.err" >&2; exit 1; fi
