#!/usr/bin/env bash
# Builds a self-contained Debian/Ubuntu .deb package for OpenBerlin3D 1.0.0 RC2 (amd64)
# including all 52 Berlin OSM tiles, 9 vehicles (incl. U6 SEV bus), 11 street/Baustellen props,
# enterable buildings, procedural audio, GTA IV graphics & LAN/Online Multiplayer!
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$(cd "$PROJECT_DIR/.." && pwd)"
VERSION="1.0.0~rc2+berlin.1"
PKG_NAME="openberlin3d_${VERSION}_amd64.deb"
BASE_DEB="$OUT_DIR/openberlin3d_0.1.0+berlin.1_amd64.deb"
WORK="$(mktemp -d /tmp/openberlin3d-deb.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

echo "=== Building $PKG_NAME ==="
mkdir -p \
  "$WORK/DEBIAN" \
  "$WORK/usr/games" \
  "$WORK/usr/lib/openberlin3d" \
  "$WORK/usr/share/applications" \
  "$WORK/usr/share/doc/openberlin3d" \
  "$WORK/usr/share/icons/hicolor/256x256/apps"

# 1. Reuse standalone Godot release runtime + license docs + icon from base package
if [[ ! -f "$BASE_DEB" ]]; then
  echo "ERROR: Base runtime package not found at $BASE_DEB"
  exit 1
fi
dpkg-deb --fsys-tarfile "$BASE_DEB" | tar -x -C "$WORK" \
  ./usr/lib/openberlin3d/openberlin3d-engine \
  ./usr/share/doc/openberlin3d/godot-AUTHORS \
  ./usr/share/doc/openberlin3d/godot-COPYRIGHT \
  ./usr/share/doc/openberlin3d/godot-LICENSE \
  ./usr/share/icons/hicolor/256x256/apps/org.openberlin3d.Game.png

chmod 0755 "$WORK/usr/lib/openberlin3d/openberlin3d-engine"

# 2. Pack OpenBerlin3D 0.3.1 into native standalone openberlin3d-engine.pck
godot --headless --path "$PROJECT_DIR" --script tools/pack_pck.gd -- "$WORK/usr/lib/openberlin3d/openberlin3d-engine.pck"
chmod 0644 "$WORK/usr/lib/openberlin3d/openberlin3d-engine.pck"

# 3. Launcher script (/usr/games/openberlin3d)
cat > "$WORK/usr/games/openberlin3d" <<'EOF'
#!/bin/sh
set -eu

launcher=$(readlink -f "$0")
engine="$(dirname "$launcher")/../lib/openberlin3d/openberlin3d-engine"

if [ "${1:-}" = "--city-preview" ]; then
    shift
    exec "$engine" "$@" -- --city-preview
fi

exec "$engine" "$@"
EOF
chmod 0755 "$WORK/usr/games/openberlin3d"

# 4. Desktop menu entry
cat > "$WORK/usr/share/applications/org.openberlin3d.Game.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=OpenBerlin3D
Comment=Berlin-inspired open-world action game (52 Berlin tiles, U6 SEV, Multiplayer)
Comment[de]=Open-World-Actionspiel in Berlin (52 Kacheln, U6 SEV, Ampeln, Baustellen & Multiplayer)
Exec=/usr/games/openberlin3d
TryExec=/usr/games/openberlin3d
Icon=org.openberlin3d.Game
Terminal=false
Categories=Game;ActionGame;
Actions=CityPreview;

[Desktop Action CityPreview]
Name=Open 33-Tile Berlin City Preview
Name[de]=33-Kacheln Stadtvorschau öffnen
Exec=/usr/games/openberlin3d --city-preview
EOF
chmod 0644 "$WORK/usr/share/applications/org.openberlin3d.Game.desktop"

# 5. Copyright & changelog
cat > "$WORK/usr/share/doc/openberlin3d/copyright" <<'EOF'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: OpenBerlin3D

Files: *
Copyright: 2026 OpenBerlin3D Project
License: Custom-Original
 Original code, vehicles, characters, procedural audio and props created for OpenBerlin3D.

Files: art/data/osm/* assets/tiles/*
Copyright: OpenStreetMap contributors
License: ODbL-1.0
 Map geometry derived from OpenStreetMap (https://www.openstreetmap.org/copyright).

Files: usr/lib/openberlin3d/openberlin3d-engine
Copyright: Godot Engine contributors
License: MIT
 See /usr/share/doc/openberlin3d/godot-LICENSE and godot-COPYRIGHT.
EOF
chmod 0644 "$WORK/usr/share/doc/openberlin3d/copyright"

cat <<'EOF' | gzip -9n > "$WORK/usr/share/doc/openberlin3d/changelog.gz"
openberlin3d (1.0.0~rc2+berlin.1) unstable; urgency=medium

  * RC2: Xbox controller covers all actions (D-pad phone/map/weapon/pickpocket, LB eat, RB rob, triggers camera/garage).
  * RC1: F8 performance overlay, auto graphics step-down under 28 FPS, atomic saves with backup.
  * Black market prices depend on reputation and police heat.
  * Bakery entrance is a real storefront; clerk sells goods via talk menu.
  * Weapons: knife (shop), pistol & ammo (black market), Y to switch weapons.
  * 52 real Berlin OSM tiles (incl. Tiergarten, Charlottenburg, Schöneberg, Kreuzberg, Prenzlauer Berg): Mitte-Korridor (Hauptbahnhof, Friedrichstraße,
    Brandenburger Tor, Gendarmenmarkt, Hackescher Markt) added.
  * NPC dialogue: passants, mission contacts and shop clerks (keys 1-4 / mouse).
  * Speech bubbles, witnesses who call the police, pickpocketing (key O),
    fictional black-market fence at Leopoldplatz, phone calls and taxi order.
  * Door fade transition and shop banners.

  * Added 6 enterable Berlin building types (30+ stores across 24 tiles):
    Kiez-Bäckerei (Brötchen/Brot/Kaffee + Proviant on key B), Berlin Elektronik
    (steal 4K Smart-TVs & fence for 550 €, buy Police Scanner), Kiez-Waffenladen
    (Kevlar, Arcade Baseball Bat & 18m Electric Taser on key F, or heist!),
    Auto-Center Berlin (3D showroom vehicles inside — buy, tune, OR steal & smash out!),
    Späti 24/7 & Altbau-Wohnung Safehouses.
  * Added illuminated 3D storefront signs on all shops & garages plus fictional
    Berlin facade advertising billboards across all 24 districts.
  * Includes full LAN/Online Multiplayer (UDP 24565), U6 SEV bus, Ampeln & Baustellen.

 -- OpenBerlin3D Project <openberlin3d@localhost>  Sun, 27 Dec 2026 10:45:00 +0100
EOF
chmod 0644 "$WORK/usr/share/doc/openberlin3d/changelog.gz"

# 6. Debian control metadata
INSTALLED_KB=$(du -sk "$WORK/usr" | awk '{print $1}')
cat > "$WORK/DEBIAN/control" <<EOF
Package: openberlin3d
Version: ${VERSION}
Section: games
Priority: optional
Architecture: amd64
Maintainer: OpenBerlin3D Project <openberlin3d@localhost>
Installed-Size: ${INSTALLED_KB}
Depends: libc6 (>= 2.34), libgl1, libegl1, libx11-6, libxext6, libxcursor1, libxinerama1, libxi6, libxrandr2, libxrender1, libxfixes3, libxkbcommon0, libwayland-client0, libasound2t64 | libasound2, libfontconfig1, libudev1
Recommends: libgl1-mesa-dri, libpulse0
Description: Berlin-inspired open-world action game with LAN/Online Multiplayer
 Explore 52 contiguous real OpenStreetMap Berlin tiles from Alt-Tegel through
 Wedding and Leopoldplatz to Hauptbahnhof and Mitte. Drive 9 detailed Berlin
 vehicles including the yellow U6 SEV double-decker bus, obey German traffic
 signals, navigate Berlin Baustellen, enter Spätis, Autohaus & Safehouse,
 complete 17 missions, talk to passants, pickpocket and phone contacts, and meet friends in LAN/Online Multiplayer (UDP 24565).
 Includes the standalone Godot runtime and desktop menu launcher.
EOF
chmod 0644 "$WORK/DEBIAN/control"

# 7. Fix Debian directory permissions (0755) and build .deb
chmod 0755 "$WORK" "$WORK/DEBIAN"
find "$WORK/usr" -type d -exec chmod 0755 {} +
dpkg-deb --build --root-owner-group "$WORK" "$OUT_DIR/$PKG_NAME"
ls -lh "$OUT_DIR/$PKG_NAME"
dpkg-deb -I "$OUT_DIR/$PKG_NAME"
echo "=== DEB_BUILD_OK: $OUT_DIR/$PKG_NAME ==="
