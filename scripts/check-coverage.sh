#!/usr/bin/env bash
# Fails when the package's line coverage (from `swift test --enable-code-coverage`) is under the minimum.
# Set MIN_LINE_COVERAGE a few points under the current value; raise it as tests are added, never lower it to pass.
set -euo pipefail
cd "$(dirname "$0")/.."

MIN_LINE_COVERAGE="${MIN_LINE_COVERAGE:-80}"
json="$(swift test --show-codecov-path)"
[ -f "$json" ] || { echo "coverage: no report at $json; run swift test --enable-code-coverage first" >&2; exit 2; }

python3 - "$json" "$MIN_LINE_COVERAGE" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
minimum = float(sys.argv[2])
covered = count = 0
for export in data["data"]:
    for entry in export["files"]:
        if "/Sources/" not in entry["filename"]:
            continue
        covered += entry["summary"]["lines"]["covered"]
        count += entry["summary"]["lines"]["count"]
percent = 100.0 * covered / count if count else 0.0
print("coverage: %.1f%% of %d lines (minimum %.1f%%)" % (percent, count, minimum))
sys.exit(0 if percent >= minimum else 1)
PY
