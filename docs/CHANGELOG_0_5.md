# OpenBerlin3D 0.5 (Entwicklungsstand) – Änderungen

Alle Figuren, Geschäfte, Gespräche und Missionen sind fiktiv.

## RC2 (1.0.0-rc2)
- **Xbox-Controller:** Alle Aktionen sind belegt. Stick bewegt, A interagiert, X Aktion, Y springt, B bremst, LB isst, RB raubt, Digitalkreuz für Handy, Karte, Waffe und Taschendiebstahl, Trigger für Kamera und Garage.
- **Versionsanzeige:** Das HUD zeigt jetzt 1.0 RC1 statt 0.4.

## RC1 (1.0.0-rc1)
- **Karte:** 52 Kacheln (+19): Tiergarten, Charlottenburg, Schmargendorf, Wilmersdorf, Schöneberg, Potsdamer Platz, Kreuzberg, Prenzlauer Berg Süd/Mitte/Nord.
- **Performance:** F8 zeigt FPS, Draw-Calls, geladene Kacheln und Grafikstufe. Sinkt die Bildrate dauerhaft unter 28 FPS, schaltet das Spiel die Grafikstufe automatisch eine Stufe herunter.
- **Gesprächskonsequenzen:** Am Schwarzmarkt zahlt der Händler mehr, wenn du Stammkunde bist (Ruf ≥ 50). Bei hoher Fahndung (≥ 3★) zahlt er weniger, und die Pistole kostet mehr.
- **Speichern:** Beim Speichern wird zuerst eine temporäre Datei geschrieben, dann umbenannt. Die vorherige Version bleibt als `.bak`. Ist der Hauptspielstand beschädigt, lädt das Spiel die Sicherung.
- **Test-Figuren:** Die Testnamen im Multiplayer-Test sind anonymisiert.
- **Offen für 1.0:** Windows-Start auf einem echten Windows-Rechner, Mehrstöckigkeit, Wirtschaft, Nebenmissionen.

## 1. Karte: Mitte-Korridor (33 Kacheln)
- `art/data/tiles.json`: 9 neue 1-km²-Kacheln von Moabit/Hauptbahnhof über
  Invalidenpark, Nordbahnhof, Friedrichstraße, Oranienburger Tor, Hackescher
  Markt, Brandenburger Tor bis Gendarmenmarkt. Quelle: OpenStreetMap (ODbL),
  geladen über `art/tools/fetch_osm.py`, gebaut mit `tools/night_build.sh`.
- Gebaute Kacheln (Stand Build): Gebäude zwischen 285 (Moabit) und 2704
  (Brandenburger Tor); Manifeste unter `art/generated/<tile>/manifest.json`.
- Stadtkarte (`Tab`) zeigt die neuen Grenzen (x −3600…5600, z −2600…6600).

## 2. Gespräche mit Menschen
- **Passanten** (`E` nah dran): Berliner Dialog mit Antwortwahl (Ortsfrage
  nach Bezirk, Uhrzeit, Abschied). Der Passant bleibt stehen, solange man spricht.
- **Missionskontakte** (`E`): Gespräch statt direktem Auftragsstart. Auftrag
  annehmen, Briefing nachlesen oder ablehnen.
- **Verkäufer im Laden** (`E` am Verkäufer): Reaktion auf Überfälle (Angst,
  Polizei gerufen) oder normaler Kundenkontakt. `E` außerhalb des Verkäufers
  verlässt weiterhin das Gebäude.
- **Sprechblasen**: Passanten in der Nähe sagen kurze Sätze; Tonfall abhängig
  von Nacht, Fahndungsstufe und Panik.
- Bedienung im Gespräch: Tasten `1`–`4` oder Maus, `E`/Leertaste = erste
  Antwort, `Esc` oder Gamepad `B` = Ende.

## 3. Gebäude
- Überblendung (kurz schwarz) beim Betreten und Verlassen von Läden.
- Banner mit dem Ladennamen beim Betreten.
- Hinweis über dem Kopf, wenn man mit jemandem reden kann (`[E] Mit … reden`).

## 4. Zeugen (GTA-artige Kommunikation)
- Passanten in Sichtweite rufen bei Taser-Einsatz, Angriff oder Unfall die 110.
  Höchstens einmal pro 20 Sekunden. Ist noch keine Fahndung aktiv, steigt sie
  auf 1★.

## 5. Mission
- Neue Mission „Mitte-Kurier: Hauptbahnhof bis Gendarmenmarkt“ (17 Missionen
  insgesamt) mit Kontakt „Kurier-Disponent Hauptbahnhof“.

## 6. Taschendiebstahl, Schwarzmarkt, Handy
- **Taschendiebstahl** (`O` bei einem Passanten in Reichweite): 62 % Erfolg, 12–95 €,
  manchmal ein Stück Diebesgut. Bei Misserfolg schreit der Passant, flieht und
  Zeugen rufen die 110. Pro Passant gibt es 25 Sekunden Sperre.
- **Schwarzmarkt** (fiktiv) am Leopoldplatz: Händler „Kiste“ kauft Diebesgut zum
  Tagespreis (120–220 €). Keine realen Bezugsquellen, nur Spielmechanik.
- **Handy (`P`), Tab „Anrufe“**: Missionskontakte anrufen (nur die Kontakte, die
  am Telefon erreichbar sind; der Händler nur vor Ort) und ein Taxi für 40 € rufen.
  Das Taxi erscheint vor dem Spieler.

## 7. Läden, Verkäuferin, Waffen
- **Ladenfront statt Glaskasten:** Der Eingang ist jetzt eine echte Fassade mit
  Pfeilern, Sturz, Schaufenstern und Glastür. Die Pfeiler haben Kollision, man
  läuft nicht mehr durch die Wand. Die Fassaden stehen axial (Tür zeigt in +z);
  Ausrichtung an der Straße folgt später.
- **Verkäuferin:** Im Laden sprichst du mit ihr (E). Erst dann öffnet sich das
  Kaufmenü über „Ich möchte etwas kaufen“. Die Bäckerei-Verkäuferin heißt
  Frau Krause (fiktiv), im Waffenladen Tobi, im Späti Yasemin.
- **Waffen** (Taste Y wechselt, F benutzt):
  - Fäuste, Baseballschläger (Waffenladen), Elektro-Taser (Waffenladen),
    **Kampfmesser** (Waffenladen, 85 €, Nahkampf),
  - **Pistole** (Schwarzmarkt, 1100 €, Fiktiv) mit Raycast bis 60 m. Jeder Schuss
    erhöht die Fahndung um 2★ und löst Zeugen-Anrufe aus.
  - **Munition** (Schwarzmarkt, 15 Schuss, 150 €).
- Besitz und Munition werden im Spielstand gespeichert.

## Tests
```bash
export XDG_DATA_HOME="$(mktemp -d)" XDG_CONFIG_HOME="$(mktemp -d)"
godot --headless --path . --editor --import --quit
godot --headless --path . --fixed-fps 60 --script tests/verify_gameplay.gd
godot --headless --path . --fixed-fps 60 --script tests/verify_dialogue.gd
godot --headless --path . --fixed-fps 60 --script tests/verify_multiplayer.gd
godot --headless --path . --script tests/verify_preview.gd
```
Stand: alle vier Tests laufen mit Exit-Code 0 (Godot 4.6.3, Linux, headless).

## Noch offen (Roadmap für GTA-artige Funktionen)
- Gesprächsbaum mit Konsequenzen (Ruf, Preise, Bestechung der Polizei).
- Mehrstöckige Gebäude und Treppen; Innenräume für Wohnungen und Büros.
- Alle Berliner Stadtteile als Kacheln (Kreuzberg, Charlottenburg, Neukölln …): noch nicht gebaut.
- Visuelle Abnahme der neuen Kacheln im Godot-Editor (nicht headless möglich).
