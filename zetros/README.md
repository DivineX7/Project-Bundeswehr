# Bundeswehr – Zetros

Lokale DefiladeSE-Mod für Einzelspieler. Der geschlossene westliche Supply Lorry erhält das Zetros-Modell. Die vier Räder rollen entsprechend der zurückgelegten Strecke, die Vorderachse lenkt in Kurven. Fahrzeugwerte und Versorgungslogik bleiben beim Spiel.

Modell „Bundeswehr Mercedes-Benz Zetros“ von [42manako](https://sketchfab.com/42manako), [Original auf Sketchfab](https://sketchfab.com/3d-models/bundeswehr-mercedes-benz-zetros-2681991b1fee41d292191cb07a2b6b44), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Bearbeitung für Defilade mit neuer Ausrichtung, Skalierung, getrennten Rädern, Drehpunkten und gerenderten Icons.

## Installation und Werkzeuge

Den Ordner `zetros` als `mods/bundeswehr_zetros` neben Defilade.exe installieren.

- `python werkzeug/zetros.py <Original-GLB>` erzeugt das Modell mit NumPy aus der oben verlinkten Quelle.
- `node werkzeug/zetros-icon.cjs` rendert die beiden Icons mit Playwright und Edge.
- `werkzeug/zetrostest.gd` ist der Einstiegspunkt einer separaten Testmod mit Priorität 999. Nur in einer isolierten Testinstanz mit `--headless -- --zetros-test` verwenden. Der Test beendet die Instanz nach der Ausgabe von `TEST_DONE`.
