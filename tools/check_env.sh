#!/usr/bin/env bash
# Prüft lokale Laptop-Tools (Blender, Godot 4, Python 3) und nennt fehlende Pakete.
set -euo pipefail
echo "=== OpenBerlin3D Laptop-Umgebungsprüfung ==="

find_godot4() {
  for cand in godot4 godot godot-4 /usr/bin/godot4 /usr/local/bin/godot4 /snap/bin/godot4; do
    if command -v "$cand" >/dev/null 2>&1; then
      ver=$("$cand" --version 2>/dev/null | head -n 1 || true)
      if [[ "$ver" == 4.* ]]; then
        echo "$cand"
        return 0
      fi
    fi
  done
  return 1
}

if command -v blender >/dev/null 2>&1; then
  echo "[OK] Blender: $(blender --version | head -n 1)"
  if blender -b --python-expr "import numpy" >/dev/null 2>&1; then
    echo "[OK] Blender glTF-Exporter (numpy vorhanden)"
  else
    echo "[FEHLT] python3-numpy für Blenders glTF-2.0-Exporter!"
    echo "        Installieren mit: sudo apt update && sudo apt install -y python3-numpy"
  fi
else
  echo "[FEHLT] blender – installieren mit: sudo apt update && sudo apt install -y blender python3-numpy"
fi

if G4="$(find_godot4)"; then
  echo "[OK] Godot 4: $G4 ($($G4 --version | head -n 1))"
else
  echo "[FEHLT] Godot 4 (Version 4.3+ benötigt; Godot 3 ist nicht kompatibel)."
  echo "        Hinweis: Falls Godot 4 als AppImage/Binary vorliegt, mit GODOT4=/pfad/zu/godot4 starten."
fi

if command -v python3 >/dev/null 2>&1; then
  echo "[OK] Python 3: $(python3 --version)"
else
  echo "[FEHLT] python3"
fi

echo "[INFO] Freier Speicher im Projektordner:"
df -h "$(dirname "$0")/.." | tail -n 1
