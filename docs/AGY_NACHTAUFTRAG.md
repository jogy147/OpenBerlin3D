# AGY – OpenBerlin3D, Nachtauftrag

Arbeite ausschließlich in einem separaten Projekt OpenBerlin3D. Das
laufende OpenFootball3D-Projekt nicht verändern. Das bereitgestellte
Startpaket enthält einen funktionsgeprüften Blender-5-Generator und
Godot-Importtest. Keine systemweiten Änderungen, kein sudo. Nutze eine
eigene Arbeitskopie, überprüfe freien Speicher und RAM und schreibe Logs.

## Pflichtaufgaben (in dieser Reihenfolge)

1. Lies README.md und prüfe Blender/Python. Führe
   `THREADS=2 bash tools/night_build.sh --fixture` aus. Der synthetische
   Testblock darf nie als echte Berlin-Karte bezeichnet werden.
2. Lade die OSM-Kachel Tegel mit `bash tools/night_build.sh tegel`. Prüfe
   Manifest, .blend und .glb; bei fehlendem Internet Fehler dokumentieren
   und mit dem modularen Asset-Kit weiterarbeiten. Keine erfundenen
   Ersatz-Geodaten als Berlin deklarieren.
3. Produziere den Korridor mit `THREADS=2 bash tools/night_build.sh`.
   Die Konfiguration definiert 12 angrenzende 1-km-Kacheln von Alt-Tegel
   über Borsigwerke, Scharnweberstraße, Kurt-Schumacher-Platz, Wedding bis
   Leopoldplatz und Richtung Mitte. Tatsächliche OSM-Straßen und
   Gebäudegrundrisse übernehmen. Maßstab 1 m/Einheit, korrekte Nordrichtung.
4. Qualitätskontrolle: Lücken und Kachelnähte, keine doppelten Häuser,
   plausible Straßenbreite, Straßenmarkierungen, Fassaden, Gebäudehöhen,
   nachvollziehbare OSM-Quellen. Prüfe Kachelübergänge im Godot-Viewer.
5. Wenn Ressourcen bleiben: verfeinere eigene wiederverwendbare Modelle –
   Berliner Altbau-Fassaden, Gründerzeit-Ecken, modernere Wohnblöcke,
   U-Bahn-Eingang, Schilderhalter, Lampen, Bänke, Bäume, Ampeln,
   generische Autos, Bus, Straßenbahn. Keine Markenlogos, fremden
   Spieldateien oder übernommenen GTA-Assets.
6. Für spätere Gameplay-Entwicklung: Fahrzeug- und Figur-Skalierung,
   klare Objekt-/Mesh-Namen, Fußgänger- und Fahrbahn-Kollisionen als
   getrennte Meshes, LOD0/LOD1/LOD2 und gemeinsame Materialpaletten
   vorbereiten. Exportiere künstlerische Modelle über nativen GLTF-Export
   wenn verfügbar; der mitgelieferte statische Exporter ist für
   UV-/Animations-freie prozedurale Meshes vorgesehen.
7. Keine realen Kriminalitätsdaten, keine tatsächlichen Verkaufsorte,
   keine realen Personen oder verdächtigten Betriebe. Fiktive Krimi-
   Innenräume (Lagerhaus, Werkstatt, Hinterzimmer) als generische Assets
   bauen, später unabhängig von echten Adressen im Spiel platzieren.
8. Am Ende `godot --headless --path . --script tests/verify_preview.gd`
   ausführen (falls Godot vorhanden). Erstelle docs/PRODUCTION_REPORT.md
   mit fertigen, geprüften und fehlgeschlagenen Tiles, Asset-Anzahl,
   Quellen, Laufzeit, Dateigrößen, bekannten Fehlern und Empfehlung.

Stoppe bei fehlenden Daten oder Ressourcen nicht mit erfundenen
Erfolgsmeldungen. Die Priorität ist eine nutzbare, nachweisbar reale
Kartengrundlage plus modulare Assets, nicht fotorealistische Vollstadt.
