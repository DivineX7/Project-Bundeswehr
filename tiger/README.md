# Bundeswehr – Tiger UHT 0.1.1

Eigenständige Einzelspieler-Mod für DefiladeSE. Der Ordner `tiger` wird als
`mods/bundeswehr_tiger` installiert. Die anderen Bundeswehr-Module sind optional.

Das Modell stammt aus der bereitgestellten Datei
`tiger_uht_pars_atgm__bundeswehr_warno_mod.glb` von rran81.
[Original und Lizenzangabe](https://sketchfab.com/3d-models/tiger-uht-pars-atgm-bundeswehr-warno-mod-863d7d7f703b459e8d0d857b65d03081)
laut GLB-Metadaten (Sketchfab Standard). Die Datei bleibt unverändert.
Das Skript richtet den Rumpf aus, animiert die Rotoren und ergänzt zwei
19er-Behälter sowie ein fiktives schwenkbares 12,7-mm-MG.

Die beiden Apache-Raketensysteme behalten ihre Flug- und Zielmechanik.
Kapazitäten sind 8 PARS 3 LR und 38 ungelenkte Raketen. Das MG benutzt
die MaxxPro-Waffenklasse mit 42 Schaden, 500 Schuss/min und 800 Schuss.
Ohne erkennbaren nativen MG-Zähler zählt die Mod selbst und füllt beim
Raketennachschub oder bei abgeschlossener Rückkehr am Boden nach.
Der Schuss fordert den Spielsound `HULL_HMG` an. Ein separat ausgelöster
Kanonenton des Grundspiels kann zusätzlich hörbar sein.
Die Auswahlkarte übernimmt das Tiger-Bild aus `Tiger.png` und wird nach
den Aktualisierungen des Spiels in jedem Frame geprüft.

Erster Balance-Stand gegenüber dem Apache

- Gleiche Höchstgeschwindigkeit, +15 % Schwebedrehrate, +10 % Beschleunigung.
- 90 % der ursprünglichen HP als Obergrenze. Die originale HP-Anzeige kann
  deshalb auch bei voller Reparatur 90 % anzeigen.
- 85 % des ursprünglichen Werkzeugpreises, auf ganze Punkte gerundet.

Der Offline-Test in `werkzeug/tigertest.gd` verwendet das echte GLB und
simulierte Defilade-Objekte. Im Spiel noch zu prüfen sind insbesondere
Karten und Kaufpreis, Nachversorgung, Schussrichtung, Ton und Direktsteuerung
mit Call to Defilade. Das DefiladeSE-Protokoll meldet beim Anbringen
die erkannten Felder und die ursprünglichen Werte.
