# OpenBerlin3D 0.3 – Nachtproduktions- & Feature-Bericht

Stand: **OpenBerlin3D 0.3.1** — erfolgreich gebaut, als eigenständiges Debian-Paket (`openberlin3d_0.3.1+berlin.1_amd64.deb`) verpackt und vollständig automatisiert verifiziert.

## 1. Karte: 24 echte Berlin-Kacheln (24 km², OSM ODbL)
Erweitert von 16 auf **24 zusammenhängende 1-km²-Kacheln** (`art/data/tiles.json`) — vom gesamten Norden über den **U6-Schienenersatzverkehr-Korridor** bis nach **Leopoldplatz / Wedding**:
- Nord/Reinickendorf: Alt-Tegel (U6), Tegel-Ost/Borsigwalde, Wittenau, Wittenau-Ost/Wilhelmsruh, Tegel Süd/Hafen, Borsigwerke/Holzhauser Str. (U6), Eichborndamm, Alt-Reinickendorf, Tegel-Kanal, Holzhauser Süd/Otisstraße (U6), Scharnweberstraße (U6), Residenzstraße/Schäfersee, Jungfernheide-Nord, Tegel Süd/Urban Tech, Scharnweber Süd, Kurt-Schumacher-Platz (U6).
- **Neu (8 Wedding/U6-Kacheln):** Afrikanische Str./Rehberge (U6), Saatwinkler Damm/Plötzensee, Volkspark Rehberge/Seestraße-West, Müllerstraße/U6 Seestraße, Osloer Straße/Wedding-Nord, Virchow-Klinikum/Nordufer, Leopoldplatz/Müllerstraße (U6), Wedding/Reinickendorfer Str. (U6).

## 2. Neue & ausgebaute Features (GTA IV Atmosphäre × GTA VI Features)
- **Online / LAN Multiplayer (`F6` oder Smartphone `P` → Online):**
  - Echter Godot-4-`ENetMultiplayerPeer` (UDP Port `24565`, bis zu 16 Spieler).
  - **Hosten oder per IP beitreten** (LAN-IP wird automatisch angezeigt; über Internet via UDP-Portfreigabe `24565` oder Tailscale/ZeroTier).
  - **20-Hz-Live-Synchronisation** von Spielern zu Fuß **und** in allen 9 Fahrzeugen (inkl. U6-SEV-Bus, Sirene, Scheinwerfer, Lackfarbe) mit 3D-Namensschild über dem Kopf/Dach.
  - **In-Game-Chat (`T`)**, automatischer Tag/Nacht- & Wetter-Sync vom Host, leuchtende Freunde-Icons auf Minimap & Stadtkarte, sowie **1-Klick „GPS zum Freund“ & „Zum Freund porten“**!
- **U6 Schienenersatzverkehr (SEV) & 9 Fahrzeugklassen (`art/tools/build_vehicles.py`):**
  - Gelber Berliner Doppeldecker-Bus **`U6 SEV Linienbus`** mit leuchtender LED-Anzeige (`U6 SEV · ALT-TEGEL <-> LEOPOLDPLATZ`), hält an Haltestellen und ist komplett selbst fahrbar!
  - Neu dazu: **`Grunewald X5 SUV`** und **`Berliner Bau-LKW`** (oranger Kipper mit blinkenden gelben Rundumleuchten).
- **Funktionierende Berliner Ampeln (`traffic_signal.glb`):**
  - Echte deutsche Ampelphasen (**Rot → Rot+Gelb → Grün → Gelb → Rot**) an OSM-Kreuzungen; KI-Verkehr und U6-SEV-Busse halten vor roten Ampeln an!
- **Berliner Baustellen (`build_kit.py` + `world_manager.gd`):**
  - Absperrschranken mit blinkenden Warnleuchten, Leitkegel, Baucontainer, gelber Bagger und **„BAUSTELLE U6 · SCHIENENERSATZVERKEHR“**-Schilder inkl. echter Kollisionen.
- **Echte Kollisionen für Bäume, Laternen, Ampeln & Baustellen:**
  - Kein Durchfahren durch Bäume oder Laternen mehr — jeder Baumstamm, Mast, Busunterstand und jede Baustelle hat echte `StaticBody3D`-Kollider mit Unfallschaden & Feedback!
- **Begehbare Gebäude (`scripts/gameplay/interior_manager.gd`):**
  - **Kiez-Spätis** (cyan Portal, `E`): drinnen einkaufen (Döner & Mate, Erste-Hilfe-Set, Kevlar-Schutzweste, Werkzeug-Set) **ODER** mit **`R` die Kasse überfallen** (fiktiver Arcade-Raub: Kassierer flüchtet, Alarm schrillt, +290–560 € Beute, +2★ Fahndung!).
  - **Kiez-Autohaus & Tuning** (oranges Portal, `E`): Autos bestellen, **Turbo-Tuning (+22% Topspeed)**, **Panzerung (50% Crash-Schutz)** & Neulackierung.
  - **Altbau-Wohnung / Versteck** (violettes Portal, `E`): 100% Heilung, Spiel speichern, Tag/Nacht umschalten.
- **Grafik-Upgrade (GTA IV Stimmung) & dynamisches Wetter (`F2` / `F3`):**
  - `ProceduralSkyMaterial`, ACES-Filmic-Tonemapping, subtiler Bloom/Glow, 4 Grafikprofile (`F3`: Laptop-Schnell, Mittel, **GTA-IV Hoch**, GTA-Ultra mit SSAO).
  - **Leuchtende Berliner Nachtfenster & Laternen** über alle 24 Kacheln + Normal-Maps für Asphalt, Gehweg, Altbau & Klinker.
  - **4 Wettermodi (`F2`):** Klar, GTA-IV Bewölkt, **Berliner Regen** (3D-Regenstreifen + nasser reflektierender Asphalt + Regen-Audio!), Abend-Nebel.
- **Prozedurale Sound-Engine & Kiez-Autoradio (`scripts/gameplay/audio_manager.gd`, `Q` Radio, `F4` Stumm):**
  - 100 % lizenzfrei in GDScript synthetisiert: dynamischer Motor-RPM-Sound, Drift-Reifenquietschen, Unfälle, Auto-/Bus-Hupe (`H`), deutsches Polizei-Martinshorn (Tatü-Tata), Schritte, Türen, Kasse, Raub-Alarm, Regen, Missions-Sounds **und 3 Berliner Radiosender im Auto (`Q`: BERLIN TECHNO FM, SPREE LO-FI CHILL, KIEZ SYNTHWAVE)**.
- **GTA-Polish & Wahrzeichen:**
  - **Berliner Fernsehturm** als Skyline-Wahrzeichen am südöstlichen Horizont mit blinkendem Warnlicht.
  - **GTA-Bildschirm-Banner** bei Bezirkswechsel, Missionsabschluss, Kiez-Überfall, Festnahme & Virchow-Klinikum.
  - **Fahrzeug-Nitro-Boost (`Shift` im Auto)** mit wiederaufladbarer Boost-Anzeige!
- **OSM-Straßennetz A*-GPS, Polizei-Routing, Vollbild-Stadtkarte (`Tab`) & Kiez-Smartphone (`P`):**
  - Lila A*-GPS-Route über echte Straßen auf Minimap & klickbarer 24-Kacheln-Stadtkarte (`Tab`), intelligente Straßen-Verfolgung der Polizei, HP- & Panzerungsbalken, **Virchow-Klinikum**-Respawn, **16 Missionen** (inkl. U6-SEV-Schicht & Wedding-Finale) und NPC-Auftraggeber in der Spielwelt.

## 3. Verifizierte Testergebnisse
- `tests/verify_gameplay.gd`: **PASS** (`24 tiles, 16 missions, 19 cars (U6 SEV ready), 24 peds, 40 Ampeln, 11 Baustellen, 10 shops, 7 garages, A*=20 pts`)
- `tests/verify_multiplayer.gd`: **PASS** (`Host(Host-Spieler in U6 SEV Bus) <-> Client(Gast-Spieler in Pankow RS) synced + Chat verified!`)
- `tests/verify_preview.gd`: **PASS** (`available=24 loaded=4`, all kit GLBs + tile unloading verified)

## 4. Spiel starten
```bash
cd OpenBerlin3D
bash tools/run_game.sh
```
Für einen 2-Spieler-Test direkt am selben PC: einfach ein zweites Fenster starten, im ersten `F6` → **Server hosten**, im zweiten `F6` → `127.0.0.1` → **Mit Freund verbinden**!
