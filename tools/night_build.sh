#!/usr/bin/env bash
# One process at a time; restartable, cached OSM; no system changes.
set -euo pipefail
cd "$(dirname "$0")/.."
BLENDER="${BLENDER:-blender}"
THREADS="${THREADS:-2}"
mkdir -p logs art/generated assets/tiles
[[ "$THREADS" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid THREADS"; exit 2; }
# flock prevents two jobs writing the same project files.
exec 9>logs/night.lock
flock -n 9 || { echo "Night build already running"; exit 1; }
log="logs/night-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$log") 2>&1
echo "START $(date -Is) — $PWD"
"$BLENDER" -b -t "$THREADS" --python-exit-code 1 -P art/tools/build_kit.py
if [[ "${1:-}" == "--fixture" ]]; then
    "$BLENDER" -b -t "$THREADS" --python-exit-code 1 -P art/tools/build_tile.py -- --tile tegel --fixture
    echo "SYNTHETIC SMOKE COMPLETE — no real Berlin data"
    exit 0
fi
if [[ "$#" -gt 0 ]]; then
    tiles=("$@")
else
    mapfile -t tiles < <(python3 -c 'import json;print("\n".join(x["id"] for x in json.load(open("art/data/tiles.json"))["tiles"]))')
fi
failed=0
for tile in "${tiles[@]}"; do
    [[ "$tile" =~ ^[a-z_]+$ ]] || { echo "Invalid tile $tile"; failed=1; continue; }
    echo "BEGIN $tile $(date -Is)"
    if ! python3 art/tools/fetch_osm.py --tile "$tile"; then echo "FAILED download $tile"; failed=1; continue; fi
    if ! "$BLENDER" -b -t "$THREADS" --python-exit-code 1 -P art/tools/build_tile.py -- --tile "$tile"; then echo "FAILED Blender $tile"; failed=1; continue; fi
    if [[ ! -s "assets/tiles/$tile.glb" || ! -s "art/generated/$tile/manifest.json" ]]; then echo "FAILED output $tile"; failed=1; continue; fi
    echo "FINISHED $tile $(date -Is)"
    sleep 5
done
echo "END $(date -Is) status=$failed"
exit "$failed"
