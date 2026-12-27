#!/usr/bin/env bash
# Baut alle 3D-Assets (6 detaillierte Fahrzeuge, 3 geriggte Charaktere, Straßen-Props)
# sowie alle 16 zusammenhängenden Berlin-Kacheln (4x4 km²) inklusive OSM-Straßengraph lokal mit Blender.
#
# Verwendung:
#   bash tools/build_all.sh --quick       # Baut Assets + erst 1 echte Kachel (Alt-Tegel) zum schnellen Test (~2 Min)
#   bash tools/build_all.sh --assets      # Baut nur Fahrzeuge, Charaktere, Texturen & Props (~1 Min)
#   bash tools/build_all.sh               # Baut ALLE Assets + alle 16 Berlin-Kacheln (4x4 km²)
#   THREADS=4 bash tools/build_all.sh     # Mit 4 CPU-Threads
set -euo pipefail
cd "$(dirname "$0")/.."

BLENDER="${BLENDER:-blender}"
THREADS="${THREADS:-4}"
mkdir -p logs art/generated assets/tiles assets/vehicles assets/characters assets/kit

if ! command -v "$BLENDER" >/dev/null 2>&1; then
  echo "FEHLER: '$BLENDER' nicht gefunden. Bitte Blender 4/5 installieren oder BLENDER=/pfad setzen."
  exit 1
fi

log="logs/build-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$log") 2>&1
echo "=== START OpenBerlin3D 0.2 Build ($(date -Is)) ==="
echo "Blender: $("$BLENDER" --version | head -n 1) | Threads: $THREADS"

echo "--- [1/4] Texturen prüfen/erzeugen ---"
if [[ ! -s assets/textures/berlin_altbau_facade.png ]]; then
  python3 art/tools/generate_textures.py
fi

echo "--- [2/4] 6 detaillierte Berlin-Fahrzeuge bauen ---"
"$BLENDER" -b -t "$THREADS" --python-exit-code 1 -P art/tools/build_vehicles.py

echo "--- [3/4] 3 geriggte & animierte Charaktere + Straßen-Props bauen ---"
"$BLENDER" -b -t "$THREADS" --python-exit-code 1 -P art/tools/build_characters.py
"$BLENDER" -b -t "$THREADS" --python-exit-code 1 -P art/tools/build_kit.py

if [[ "${1:-}" == "--assets" ]]; then
  echo "=== Assets fertig! Starte das Spiel mit: bash tools/run_game.sh ==="
  exit 0
fi

echo "--- [4/4] Echte Berlin-Kacheln (OSM -> Blender -> GLB + Straßengraph) ---"
if [[ "${1:-}" == "--quick" ]]; then
  tiles=("tegel" "tegel_sued" "borsig" "tegel_ost")
  echo "Schnellmodus: baue 4 zusammenhängende Kacheln rund um Alt-Tegel & Borsigwerke (2x2 km²)."
elif [[ "${1:-}" == "--fixture" ]]; then
  "$BLENDER" -b -t "$THREADS" --python-exit-code 1 -P art/tools/build_tile.py -- --tile tegel --fixture
  echo "Offline-Fixture fertig."
  exit 0
elif [[ "$#" -gt 0 ]]; then
  tiles=("$@")
else
  mapfile -t tiles < <(python3 -c 'import json;print("\n".join(x["id"] for x in json.load(open("art/data/tiles.json"))["tiles"]))')
  echo "Vollmodus: baue alle ${#tiles[@]} zusammenhängenden Berlin-Kacheln (4x4 km²)."
fi

failed=0
done_count=0
for tile in "${tiles[@]}"; do
  done_count=$((done_count + 1))
  echo "[$done_count/${#tiles[@]}] Kachel: $tile"
  if ! python3 art/tools/fetch_osm.py --tile "$tile"; then
    echo "WARNUNG: OSM-Download für $tile fehlgeschlagen – überspringe."
    failed=$((failed + 1))
    continue
  fi
  if ! "$BLENDER" -b -t "$THREADS" --python-exit-code 1 -P art/tools/build_tile.py -- --tile "$tile"; then
    echo "WARNUNG: Blender-Build für $tile fehlgeschlagen."
    failed=$((failed + 1))
    continue
  fi
  sleep 3
done

echo "=== FERTIG ($(date -Is)) | Fehler: $failed | Log: $log ==="
echo "Starte OpenBerlin3D jetzt mit: bash tools/run_game.sh"
exit "$failed"
