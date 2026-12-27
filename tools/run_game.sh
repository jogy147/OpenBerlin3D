#!/usr/bin/env bash
# Importiert neue GLB/Texturen sauber in Godot 4, führt den Selbsttest aus und startet OpenBerlin3D.
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT4:-}"
if [[ -z "$GODOT" ]]; then
  for cand in godot4 godot godot-4 /usr/bin/godot4 /usr/local/bin/godot4 /snap/bin/godot4; do
    if command -v "$cand" >/dev/null 2>&1; then
      ver=$("$cand" --version 2>/dev/null | head -n 1 || true)
      if [[ "$ver" == 4.* ]]; then
        GODOT="$cand"
        break
      fi
    fi
  done
fi

if [[ -z "$GODOT" ]]; then
  echo "FEHLER: Godot 4 nicht gefunden. Bitte mit GODOT4=/pfad/zu/godot4 bash tools/run_game.sh starten."
  exit 1
fi

echo "Verwende Godot: $GODOT ($("$GODOT" --version | head -n 1))"
if [[ "${1:-}" == "--test" ]]; then
  "$GODOT" --headless --path . --editor --import --quit || true
  "$GODOT" --headless --path . --fixed-fps 60 --script tests/verify_gameplay.gd
  "$GODOT" --headless --path . --fixed-fps 60 --script tests/verify_multiplayer.gd
  "$GODOT" --headless --path . --script tests/verify_preview.gd
  exit 0
fi

if [[ "${1:-}" == "--editor" ]]; then
  exec "$GODOT" --path . --editor
fi

echo "Importiere Assets & starte OpenBerlin3D ..."
"$GODOT" --headless --path . --editor --import --quit >/dev/null 2>&1 || true
exec "$GODOT" --path .
