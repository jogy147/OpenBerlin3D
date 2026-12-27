#!/usr/bin/env bash
# Lädt den Quellcode nach GitHub und hängt optional .deb / Windows-ZIP als Release-Dateien an.
#
# Voraussetzungen (einmalig):
#   sudo apt install gh          # GitHub CLI
#   gh auth login                # im Browser anmelden
#
# Aufruf (im Ordner OpenBerlin3D/):
#   bash tools/upload_github.sh                       # Repo "openberlin3d", privat
#   REPO=meinname/openberlin3d VISIBILITY=public bash tools/upload_github.sh
#   TAG=v0.5.0 bash tools/upload_github.sh            # zusätzlich Release mit Dateien
#
# Hinweis: .gitignore schließt Tile-GLBs, Blender-Ausgaben und OSM-Rohdaten aus.
# Die vollständige Spielwelt kommt deshalb über das .deb- bzw. Windows-Paket,
# nicht über das Git-Repo.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="${REPO:-openberlin3d}"
VISIBILITY="${VISIBILITY:-private}"   # private | public
TAG="${TAG:-}"
BRANCH="${BRANCH:-main}"
OUT_DIR="$(cd .. && pwd)"            # Pakete liegen eine Ebene darüber (wie bei build_deb.sh)

command -v git >/dev/null || { echo "FEHLER: git fehlt."; exit 1; }
command -v gh >/dev/null || { echo "FEHLER: GitHub CLI (gh) fehlt. Siehe Kopfzeile dieses Skripts."; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "FEHLER: Nicht bei GitHub angemeldet. Bitte 'gh auth login' ausführen."; exit 1; }

if [[ ! -d .git ]]; then
  git init -q -b "$BRANCH"
fi
git add -A
if git diff --cached --quiet && git rev-parse HEAD >/dev/null 2>&1; then
  echo "Keine Änderungen zum Committen."
else
  git commit -q -m "OpenBerlin3D 0.5.0: Mitte-Karte, Gespräche, Taschendiebstahl, Schwarzmarkt, Telefon"
  echo "Commit erstellt."
fi

OWNER="$(gh api user -q .login)"
FULL="$REPO"
[[ "$REPO" == */* ]] || FULL="$OWNER/$REPO"

if ! gh repo view "$FULL" >/dev/null 2>&1; then
  gh repo create "$FULL" "--$VISIBILITY" --source=. --remote=origin --push
  echo "Repo $FULL angelegt und gepusht."
else
  if ! git remote get-url origin >/dev/null 2>&1; then
    git remote add origin "https://github.com/$FULL.git"
  fi
  git push -u origin "$BRANCH"
  echo "Gepusht nach $FULL."
fi

if [[ -n "$TAG" ]]; then
  assets=()
  for f in "$OUT_DIR"/openberlin3d_*.deb "$OUT_DIR"/OpenBerlin3D_*windows*.zip dist/*.zip; do
    [[ -f "$f" ]] && assets+=("$f")
  done
  if (( ${#assets[@]} == 0 )); then
    echo "Keine Paketdateien gefunden – Release ohne Anhänge."
    gh release create "$TAG" -R "$FULL" --title "OpenBerlin3D $TAG" --generate-notes
  else
    gh release create "$TAG" -R "$FULL" --title "OpenBerlin3D $TAG" --generate-notes "${assets[@]}"
  fi
  echo "Release $TAG erstellt."
fi
echo "=== UPLOAD_OK: https://github.com/$FULL ==="
