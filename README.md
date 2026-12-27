# OpenBerlin3D – 0.1 / Nachtproduktion

Eigenständiges, originales Open-World-Actionspiel mit einer an Berlin
orientierten Kulisse. Dieses Projekt ist **getrennt von OpenFootball3D**.
Das Paket ist ein technischer Startpunkt, kein fertiges Spiel.

## Erste Ausbaustufe: Berlin-Nord Richtung Mitte

12 aneinandergrenzende 1-km²-Kacheln im Korridor Alt-Tegel, Borsigwerke/
Holzhauser Straße, Scharnweberstraße, Kurt-Schumacher-Platz, Wedding,
Leopoldplatz und ein Rand Richtung Mitte. Die Namen sind Orientierung,
keine amtlichen Stadtteilgrenzen; die Auswahl ist ein erster Streifen,
nicht der vollständige Norden Berlins. Koordinaten werden metrisch
projiziert, 1 Blender-Einheit = 1 m, Blender +Y Norden / Godot -Z Norden.

OpenStreetMap liefert tatsächliche Straßenlinien, Gebäudegrundrisse,
verfügbare Höhen/Stockwerke, ausgewählte Parks, Gewässer und Tram-Linien.
Bei fehlenden Höhen werden plausible Werte geschätzt; generierte Fassaden
sind **keine exakten Abbilder**. Brücken, Höhenmodell, U-Bahn, komplexe
Multipolygone mit Innenhöfen und exakte Landmarken sind Folgearbeiten.
Die Pilotkarten werden nicht mit realen Kriminalitätsdaten kombiniert.

## Nachtauftrag – auf Blender-Server oder Laptop

Entpacke dieses Paket in einen neuen Ordner (nicht in OpenFootball3D).
Benötigt: Python 3, Bash, flock, Blender 5.x (auch 5.0.1 getestet).
Keine Pakete, Treiber oder systemweite Änderungen nötig. Der Rechner
benötigt **Internet-Zugriff auf Overpass** oder vorbereitete OSM-Tile-JSONs
in `art/data/osm/`. Der Code lädt keine Karten von Google.

```bash
cd OpenBerlin3D
# Schneller Offline-Test, baut sechs Props und synthetischen Testblock
THREADS=2 bash tools/night_build.sh --fixture

# Erst eine echte Kachel testen (Tegel); zeigt Fehler offen an
THREADS=2 bash tools/night_build.sh tegel

# Alle zwölf echten Kacheln in einem Hintergrundauftrag:
nohup env THREADS=2 bash tools/night_build.sh > night-console.log 2>&1 &
echo $!
# Fortschritt:
tail -f night-console.log
```

Der Nachtlauf arbeitet sequentiell, um RAM und CPU nicht zu überlasten,
nutzt gecachte valide OSM-Daten und protokolliert jeden Teilauftrag.
Bereits heruntergeladene Daten bleiben erhalten; Blender-Outputs werden
bei einem Wiederholungslauf neu erzeugt. Fehlgeschlagene Downloads
werden nicht mit erfundenen Daten ersetzt. Ausgabedateien:

- `art/data/osm/<tile>.json`: ursprüngliche OSM-Geodaten.
- `art/generated/<tile>/<tile>.blend`: editierbare Meshes.
- `assets/tiles/<tile>.glb`: statische Godot-Modelle.
- `art/generated/<tile>/manifest.json`: Quellen, Straßen, Objektzahlen.
- `art/generated/kit/` + `assets/kit/`: modulare Props.
- `logs/night-*.log`: Status, Fehlermeldungen und Zeitpunkt.

Sobald echte Tiles verfügbar sind, lädt die Vorschau sie an ihren
geografisch passenden Offsets und hält nur die nähere Umgebung geladen.
Wenn keine realen Daten vorliegen, nutzt sie klar markierte Testgeometrie.

```bash
godot --path . --editor
# oder direkt (nach dem Import):
godot --path .
# automatisierter Test:
godot --headless --path . --script tests/verify_preview.gd
```

WASD/Pfeile bewegen, Q/E Höhe, V Bodenansicht/Flug, rechte Maustaste
Kamera drehen. Die Figur ist ein visueller Platzhalter. Noch keine
Gebäudekollision, fahrbaren Fahrzeuge, Fußgänger-KI, Spielmissionen,
Fahndung oder Controller-Steuerung. Die sechs Props sind importierbare
Blockout-Modelle, nicht fotorealistische Produktionsassets. Bei der
Godot-Vorschau wird GLB verwendet, nicht der native Blender-Importer.

## Quellen und Lizenz

OpenStreetMap contributors – Open Database License (ODbL).
https://www.openstreetmap.org/copyright
https://opendatacommons.org/licenses/odbl/1-0/
Die Vorschau enthält den Quellenvermerk; bei späterer Veröffentlichung
müssen die jeweiligen ODbL-Pflichten für verwendete/abgeleitete Daten
und die produzierte Spielwelt geprüft werden. Rohdaten getrennt halten;
eigene künstlerische Assets nicht mit fremden Assets vermischen.

## Nächste Schritte

1. Echte OSM-Kachel Tegel prüfen: Straßengeometrie, Gebäude, Maßstab.
2. Zusammenhängende Berlin-Korridor-Kacheln prüfen und Lücken markieren.
3. Detailmodelle aus eigener Erstellung: erkennbare Altbau-Fassaden,
   U-Bahn-Eingänge, Berliner Straßenmobiliar, Straßenbahn, Wahrzeichen.
4. Steuerbare Figur, Kollision, Auto-Interaktion und Fahrzeugphysik.
5. Verkehr, Fußgänger, Missionen, Spielökonomie und fiktives Fahndungssystem.
6. Performance/LOD, Grafikprofile, Controller und später Smartphone-Export.

Die fiktive Handlung kann im Gebiet Wedding/Leopoldplatz beginnen. Dealer,
Waffenhandel und Banden werden vollständig erfunden: fiktive Innenräume,
NPCs, Namen und Missionen, keine Verbindung zu realen Personen, Adressen,
Geschäften oder tatsächlichen illegalen Bezugsquellen.
