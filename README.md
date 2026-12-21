# Bundeswehr 1.0.0

Eine gemeinsame Mod für Defilade mit DefiladeSE. Im F9-Menü schaltet **Bundeswehr** alle 14 Komponenten zusammen ein oder aus. Über **Get latest version** öffnest du die neueste GitHub-Version, über **Report a bug** die Fehlerübersicht. Die bestehenden Multiplayer-Einschränkungen der Komponenten gelten weiterhin.

## Bundeswehr als wählbare Fraktion

Für die Fraktionswahl in Skirmish RTS und Sandbox gibt es den separaten [Fraktionstest 0.6.1](bw_fraktion/README.md) für Einzelspieler und Multiplayer. Kopiere dafür nur den Ordner `bw_fraktion` nach `Defilade/mods`. Lass die bisherige Bundeswehr-Mod und Call to Defilade in F9 ausgeschaltet. Im Multiplayer brauchen alle Teilnehmer dieselbe Version des Fraktionstests.

## Installation der Bundeswehr 1.0.0

1. Defilade schließen und ältere Einzelmods mit dem Ordnernamen `bundeswehr_*` aus `mods` herausnehmen.
2. Die mit `python werkzeug/paket.py` erstellte Datei `Bundeswehr-1.0.0.zip` neben `Defilade.exe` entpacken. Das Manifest liegt dann unter `mods/bundeswehr/mod.json`.
3. Defilade starten und im F9-Menü den Eintrag **Bundeswehr** prüfen.

## Inhalt

- Marder, Leopard und Gepard, Fuchs einschließlich Munitionstransporter, Patria, Dingo, Zetros und Digger
- Infanterie mit Flecktarn, G36, G28, MG3 und Panzerfaust 3
- Tiger, NH90 und Tornado
- Panzerhaubitze 2000, MARS und Fahrzeugporträts

## Wiesel 1 MK20 und Wiesel 1 TOW

**Spielstandwarnung für Defilade v0.1.256** – Spielstände mit umgebautem Wiesel oder Marder konnten im Test nicht geladen werden. Für Testpartien eigene Speicherplätze verwenden.

Im Einzelspieler-RTS stehen die Karten **WIESEL MK20** und **WIESEL TOW** im WEST-Fahrzeugmenü direkt rechts vom Marder. Ohne fertige Fabrik bleiben beide gesperrt. Eine ausgewählte eigene Fahrzeugfabrik hat Vorrang. Andernfalls sucht die Mod eine freie, versorgte Fabrik oder zeigt einen laufenden Zusatzauftrag an. Ein zweiter Klick bricht den Auftrag ab. Pro Fabrik ist ein Zusatzauftrag möglich. Reguläre Bestellungen haben Vorrang. Ohne Versorgung pausiert der Auftrag. Die Kosten werden erst nach einem Fabrikzyklus bei Auslieferung abgebucht. Fehlen dann Ressourcen oder Personal, entfällt der Kauf.

In der Einzelspieler-Sandbox erscheinen **WIESEL MK20** und **WIESEL TOW** bei der Bundeswehr rechts vom Digger auf beiden Seiten. Marder und beide Wiesel haben eigene Zähler und teilen sich das Fahrzeuglimit. Die Mod merkt sich die Aufteilung beim erneuten Öffnen derselben Armeen in der laufenden Sitzung. Nach einem Neustart zählt das Spiel die gespeicherte Vorauswahl als Marder.

Der Wiesel MK20 nutzt die Kettenfahrzeugsteuerung des Bradley, die 20-mm-Geschossanpassung des Marders und ein eigenes Modell. Er kostet 40 % des aktuellen Bradley-/Marder-Preises und bei aktiver Personalwirtschaft zwei Personalpunkte. Keine TOW, kein Transport. Die geringe Haltbarkeit und der Verzicht auf Abpraller machen ihn besonders verwundbar. Modell von 42manako, CC BY-NC 4.0, siehe [Nachweis](units/wiesel/CREDITS.txt).

Der Wiesel TOW kostet 55 % des Marder-Preises und bei aktiver Personalwirtschaft zwei Personalpunkte. Er tr�gt vier TOW-Lenkflugk�rper gegen Fahrzeuge. Er hat keine Bordkanone und keine Transportpl�tze. Beide Wiesel haben 65 Trefferpunkte. Modellnachweis und �nderungen am TOW stehen in den [Credits](units/wiesel/CREDITS.txt).

Eigene Fahrzeuge werden über `register_vehicle` in `units/main.gd` angemeldet. Jede Definition nennt eine eindeutige ID, Titel, Basistyp, Kaufwerkzeug, Preisfaktor, Personalbedarf und eine Funktion zum Umbau einer frisch erzeugten Instanz. Die Kennung `bw_unit_id` bleibt an dieser Instanz. Das System ändert keine globalen Fahrzeugtabellen. Weitere Spielmodi, KI-Produktion und Netzwerksynchronisation gehören nicht zu dieser Version.

## Entwicklung

Das Werkzeug `python werkzeug/wiesel_tow.py <Original.glb> units/wiesel/wiesel_tow_warno.glb` trennt Werfer, Sockel und R�der im gelieferten TOW-Modell. Es ist auf diesen Export zugeschnitten. F�r das Kartenbild `wiesel_icon.gd` im Godot-Projekt `werkzeug` mit dem Benutzerargument `--tow` starten.

`main.gd` lädt die Komponenten in der bisherigen Reihenfolge. Die Unterordner enthalten jeweils Code, Ressourcen und Herkunftsangaben in `quelle.json`. Weitere Modellnachweise stehen in den jeweiligen README- und Credits-Dateien. Die Komponentenversionen beziehen sich auf die ursprünglichen Einzelmods.

Das Packskript benötigt Python 3 und prüft das fertige Archiv. Die Werkzeuge und Quelldateien für den Modellbau bleiben außerhalb der ZIP. Für die Marder-Tests mit Verzeichnisargument den Unterordner `marder_test` übergeben.

## Gemeinsamer Testlauf

Im Mod-Verzeichnis mit Python 3 und der Godot-4.7-Konsole ausführen. Godot muss als `godot` im PATH stehen oder über `--godot` bzw. die Umgebungsvariable `GODOT` angegeben sein.

```powershell
python werkzeug/tests.py
python werkzeug/tests.py --quick
python werkzeug/tests.py --only wiesel_sandbox_test sandbox_save
python werkzeug/tests.py --game "C:\Program Files (x86)\Steam\steamapps\common\Defilade" --only wiesel_hud_test fraktion_wiesel_hud_test
```

Der erste Befehl startet die automatisierten Einzelprozesstests. `--quick` prüft die Zuordnung der Fahrzeuge und startet die Godot-Tests. Die ausgelassenen Spieltests erscheinen als `SKIP`. Mit `--only` lassen sich einzelne Prüfungen wiederholen.

Für beide Wiesel der Fraktionsmod simuliert `wiesel_hud_test` im Schnelllauf wiederholte Bradley-Aktualisierungen und wechselnde Munition. `fraktion_wiesel_hud_test` erzwingt im Spiel für jede Variante 36 Aktualisierungen der echten Auswahlkarte und prüft nach jedem Frame den Namen, genau eine passende Waffenzeile und eine konstante Kartenhöhe. Der Testläufer lädt die Fraktionsmod und die ältere Mod getrennt. Der Multiplayer-Test `fraktion_wiesel_mp_test` benötigt einen separaten Host und Client und erscheint im Einzelprozesslauf als `SKIP`.

Für die Spieltests erwartet der Läufer Defilade mit DefiladeSE im übergeordneten Ordner. Alternativ den Installationsordner über `--game` angeben. Der Läufer kopiert die Spieldateien und die Mod aus diesem Checkout einmal in ein temporäres Verzeichnis und startet die Tests nacheinander mit getrennten Windows-Profilordnern für die Spielstände. Er entfernt die Kopie am Ende. Auf dem Ziellaufwerk müssen neben der Kopie etwa 10 GiB frei bleiben. Mit `--scratch D:/` lässt sich ein anderes Arbeitslaufwerk wählen.

Jeder Lauf schreibt Einzelprotokolle und `summary.json` unter `Spieltest/results/<Zeitstempel>/`. Ein Fehler ergibt einen Exitcode ungleich null. Ein erfolgreicher Prozess ohne erwartete Erfolgsmeldung reicht nicht. Die Spieltests laufen ohne Bildausgabe. Sie prüfen Kartendaten und Spielzustand, keine gerenderten Pixel.

Bei einer neuen Fahrzeugdefinition in `units/` die ID in `VEHICLES` in `werkzeug/tests.py` mit Prüfungen für Fahrzeugverhalten, RTS-Kauf, Sandbox und Laden eintragen. Der native Test vergleicht die registrierten IDs mit dieser Liste. Neue Testskripte mit `test` im Dateinamen gehören in `LOCAL` oder `GAME`. Die bisherigen Modellwechsel außerhalb der Registry behalten ihre eigenen Tests.

`sandbox_save` speichert ein Gefecht mit drei MK20, zwei TOW und drei Mardern. Nach dem Laden muss eine neu erzeugte Spielwelt dieselbe Aufteilung für beide Teams aufweisen. Der bekannte Ladefehler zählt als Fehler des Gesamtlaufs.
