# Bundeswehr 1.0.0

Eine gemeinsame Mod für Defilade mit DefiladeSE. Im F9-Menü schaltet **Bundeswehr** alle 13 Komponenten zusammen ein oder aus. Über **Get latest version** öffnest du die neueste GitHub-Version, über **Report a bug** die Fehlerübersicht. Die bestehenden Multiplayer-Einschränkungen der Komponenten gelten weiterhin.

## Installation

1. Defilade schließen und ältere Einzelmods mit dem Ordnernamen `bundeswehr_*` aus `mods` herausnehmen.
2. Die mit `python werkzeug/paket.py` erstellte Datei `Bundeswehr-1.0.0.zip` neben `Defilade.exe` entpacken. Das Manifest liegt dann unter `mods/bundeswehr/mod.json`.
3. Defilade starten und im F9-Menü den Eintrag **Bundeswehr** prüfen.

## Inhalt

- Marder, Leopard und Gepard, Fuchs einschließlich Munitionstransporter, Patria, Dingo, Zetros und Digger
- Infanterie mit Flecktarn, G36, G28, MG3 und Panzerfaust 3
- Tiger, NH90 und Tornado
- Panzerhaubitze 2000, MARS und Fahrzeugporträts

## Entwicklung

`main.gd` lädt die Komponenten in der bisherigen Reihenfolge. Die Unterordner enthalten jeweils Code, Ressourcen und Herkunftsangaben in `quelle.json`. Weitere Modellnachweise stehen in den jeweiligen README- und Credits-Dateien. Die Komponentenversionen beziehen sich auf die ursprünglichen Einzelmods.

Das Packskript benötigt Python 3 und prüft das fertige Archiv. Die Werkzeuge und Quelldateien für den Modellbau bleiben außerhalb der ZIP. Für die Marder-Tests mit Verzeichnisargument den Unterordner `marder_test` übergeben.
