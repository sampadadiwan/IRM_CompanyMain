#!/usr/bin/env bash
# Builds caphive_data_model.pdf: a static, full-colour print of caphive_data_model.html.
# Drops the "Will my data fit?" tab, expands the core tables in the Schema tab, and lays out
# every engine and every API resource in sequence. Print CSS/JS lives in print_overrides.html.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
python3 - "$tmp/print.html" <<'PY'
import sys
src=open('caphive_data_model.html').read(); inj=open('print_overrides.html').read()
i=src.rindex('</body>'); open(sys.argv[1],'w').write(src[:i]+inj+src[i:])
PY
google-chrome --headless=new --disable-gpu --window-size=1400,1980 --no-pdf-header-footer \
  --virtual-time-budget=15000 --run-all-compositor-stages-before-draw \
  --print-to-pdf="$PWD/caphive_data_model.pdf" "$tmp/print.html"
rm -rf "$tmp"
