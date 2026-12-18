#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/ToDoAnything.app/Contents/MacOS/ToDoAnything
"$app" --measure | tee dist/ToDoAnything-memory.txt
awk '/peak_bytes/ {split($3,p,"="); if(p[2]>peak) peak=p[2]} END {
 if(!peak) exit 1
 printf "Peak %.2f MiB (%d bytes)\n",peak/1048576,peak
 if(peak>10000000) print "::warning::Above the requested 10 MB budget"
}' dist/ToDoAnything-memory.txt
"$app" --measure --snapshot
if [[ "${STRICT_MEMORY:-0}" == 1 ]]; then
  awk '/peak_bytes/ {split($3,p,"="); if(p[2]>10000000) exit 1}' dist/ToDoAnything-memory.txt
fi

# Advisory only. Runs after the existing checks and only on the pilot branch.
if [[ "${GITHUB_REF:-}" == "refs/heads/quality/report-only" ]]; then
  if ! python3 quality/test_qa.py || ! python3 quality/pilot.py --fresh-measure; then
    echo "::warning::Quality report unavailable. Treat all unreported checks as unknown."
  fi
fi
