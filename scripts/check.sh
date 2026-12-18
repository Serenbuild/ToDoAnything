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
"$app" --measure --profile >build/profile.log &
pid=$!
sleep 2
vmmap -summary "$pid" | tail -85 || true
wait "$pid"
