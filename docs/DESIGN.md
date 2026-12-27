# Game Design – OpenBerlin3D

## Identität
Originales Open-World-Actionspiel in einem wiedererkennbaren, künstlerisch
interpretierten Berlin. Kein Nachbau eines vorhandenen Spielprodukts.
Kamera Third Person, später frei steuerbare Person und Fahrzeuge.

## Spielschleife (geplant)
Erkunden → Personen treffen → Auftrag auswählen → ausführen → Belohnung /
Konsequenzen → Fortschritt. Legale Nebenjobs und eine fiktive kriminelle
Handlung mit animierten Fahrzeugdiebstahl-Interaktionen, einem erfundenen
Schwarzmarkt, abstrakten Waren-/Inventarsystemen und Polizeifahndung.
Keine mechanische Anleitung zu realen Straftaten. Alle Figuren, Geschäfte,
Gruppen, Missionen und illegalen Verkaufsorte sind fiktiv.

## Technisches Ziel
- Godot 4.x, zunächst Desktop GL Compatibility, später optional Vulkan.
- 1-km-Kacheln, Laden/Entladen, später asynchrone Importe.
- Reusable architekturbezogene Meshes, vereinfachte Kollisionen, LOD,
  gemeinsame Materialpaletten und Instanzierung.
- Spielsysteme getrennt von Kartengeometrie, Savedata unter OpenBerlin3D.
- PC zuerst, später Xbox-Controller, optional Android.
- Keine Zusage einer vollständigen oder fotorealistischen Simulation.
