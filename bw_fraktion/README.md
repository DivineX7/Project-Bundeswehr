# Bundeswehr 0.6.5

Für Defilade 0.1.261 mit DefiladeSE 1.1.3.

## Phase 3 · Installation

1. Das Spiel schließen. Den vollständigen Ordner `bw_fraktion` unter `Defilade/mods` ablegen. Die Datei `mod.json` liegt direkt in `mods/bw_fraktion`.
2. Der frühere Ordner `mods/bundeswehr` wird nicht mehr benötigt. Eine vorhandene Kopie kann außerhalb von `mods` aufbewahrt werden.
3. Das Spiel starten und in F9 **Bundeswehr** aktivieren. Call to Defilade und eine eventuell noch installierte alte Bundeswehr-Mod ausgeschaltet lassen.

Die Unterordner in `components` gehören zur Fraktionsmod. Sie enthalten die benötigten Modelle, Texturen, Sounds, Skripte und Quellenangaben. Die dortigen Hinweise und README-Dateien stammen aus den jeweiligen Originalmodulen. Für die Installation gilt ausschließlich die Anleitung hier.

## Multiplayer

1. Alle Teilnehmer brauchen dieselbe Spielversion, dieselbe DefiladeSE-Version und den vollständigen Ordner `mods/bw_fraktion` in derselben Version.
2. Vor dem Verbinden in F9 **Bundeswehr v0.6.5** aktivieren. Bei einer Bundeswehr-Partie wird die Mod-Version automatisch verglichen.
3. Bei einer direkten Verbindung wählt der Host **BUNDESWEHR** in der Fraktionswahl nach der Karte. Über **Enemy** folgt die Bundeswehr nach BLUFOR.
4. Zum Vergleich die erste Seite auf BUNDESWEHR und die zweite auf BLUFOR setzen. Der Client übernimmt die Einstellung beim Spielstart. Die Auswahl betrifft das ganze Team. Das andere Team behält bei WEST seine Originaleinheiten.
5. In der Steam-Lobby für **Skirmish RTS** klickt der Lobby-Besitzer unter **MATCH** auf **West** oder **East**. Die Reihenfolge ist BLUE → RED → REBELS → BUNDESWEHR → BLUE. Beide Seiten lassen sich unabhängig wählen. Bei **West RED** zweimal auf West klicken. Die Teamüberschrift bestätigt die Auswahl. **Your colour** regelt die Spielerfarbe.
6. In der MP-Sandbox öffnet der Lobby-Besitzer **SET UP THE BATTLE** und wählt die Bundeswehr über die Fraktionsauswahl der jeweiligen Armee. **DONE** übernimmt die Auswahl, **BACK** verwirft den Wechsel. Die RTS-Auswahl bleibt davon unabhängig.

Alle Teilnehmer sollten nach dem Update das Spiel neu starten und eine neue Partie anlegen.

### PzH 2000 in 0.6.5

Im RTS kostet die PzH 2000 vor Teamrabatten 1.200 Versorgungspunkte. Die M119 von BLUFOR bleibt bei 650.

Die PzH 2000 führt 60 Geschosse im Kaliber 155 mm mit. Die Ladeautomatik benötigt 6 Sekunden pro Schuss. Manuelle Feueraufträge reichen bei gleicher Mindestreichweite bis 975 Spieleinheiten. Gegenüber der M119 verursacht jeder Einschlag 50 % mehr Schaden. Der Explosionsradius steigt um 25 %, die Größe des sichtbaren Explosionseffekts um 50 %.

Der Host überträgt für eigene PzH 2000 die Stellung von Wanne, Turm und Rohr sowie Schusszähler und Ladezeit an die Clients des Teams. Die Sekundenanzeige zeigt die verbleibende Ladezeit. Ein Zielwechsel oder ein blockiertes Schussfeld kann den nächsten Schuss zusätzlich verzögern.

### MARS II in 0.6.3

Der MARS trägt zwei Behälter mit je sechs Raketen. Eine volle Salve dauert vom ersten bis zum letzten Start 55 Sekunden. Die ersten sechs Raketen starten im Abstand von drei Sekunden. Nach 25 Sekunden Pause folgen die übrigen sechs im gleichen Takt.

Der leere Werfer sucht automatisch Nachschub. Bei einer vollständigen Lieferung werden nach 15 Sekunden sechs und nach 30 Sekunden zwölf Raketen angezeigt. Der Munitionswagen gibt die Versorgung für beide Behälter in einer Buchung ab. Das sofortige Auffüllen in der Sandbox bleibt verfügbar.

Die MARS-Raketen haben gegenüber dem GRAD doppelten Schaden, 25 Prozent mehr Wirkungsradius und einen um 50 Prozent größeren Explosionseffekt. Ziel- und Streufehler sind um 25 Prozent reduziert. Preis und Reichweite bleiben unverändert. Im Multiplayer überträgt das Spiel den Munitionsstand im regulären Fahrzeugpaket.

### Weitere Fahrzeuge

In der Fahrzeugleiste stehen **Wiesel 1 MK20** und **Wiesel 1 TOW** neben dem Marder. Beide benötigen eine versorgte Fabrik und bei aktiver Personalwirtschaft zwei Personalpunkte. Der MK20 kostet 300 Ressourcen und trägt eine 20-mm-Kanone. Der TOW kostet 350 Ressourcen und trägt vier Lenkflugkörper. Beide haben 65 Trefferpunkte und keine Transportplätze. Die Modelle und ihre Quellen sind in [den Credits](components/wiesel/CREDITS.txt) dokumentiert.

Die **PzH 2000** lädt intern nach. Zum Feuern steigen keine Geschützbediener aus. Die Fahrhilfe unterstützt Fahrbefehle. Automatisches Direktfeuer ist auf den Einzelspieler beschränkt.

MK20 und TOW teilen sich die normale Warteschlange der Fabrik mit den anderen Fahrzeugen. Jeder Linksklick fügt einen Auftrag hinzu. Ein Rechtsklick auf die Karte storniert einen Auftrag dieser Variante. Beim Bestellen zieht die Fabrik Ressourcen und Personal ab. Beim Stornieren gibt sie die Ressourcen zurück und füllt den Personalvorrat bis zum aktuellen Limit auf. Ohne Versorgung pausiert der Bau.

In der Sandbox wählt der Host die Varianten in der Armeeaufstellung. Die beiden Wiesel teilen sich das Fahrzeuglimit mit dem Marder. Die Aufteilung gehört zur aktuellen Aufstellung. Für Partien mit diesen Fahrzeugen neue Spielstände verwenden. Das erneute Laden umgebauter Fahrzeuge ist nicht abgesichert.

### Versionsprüfung seit 0.6.1

Wenn der Host in RTS oder Sandbox mindestens einer Seite die Bundeswehr zuweist, enthält das Spielangebot die Version aus `mod.json`. Der Client vergleicht sie automatisch. Der Host prüft sie zusätzlich beim regulären Kartenabgleich vor der Spielfreigabe. Bei älteren oder deaktivierten Mods kann daher die Defilade-Meldung zum Kartenabgleich mit dem Zusatz „Bundeswehr 0.6.5 required“ erscheinen. In diesem Fall auf allen Rechnern dieselbe Mod-Version aktivieren und das Spiel neu starten. Die Prüfung gilt für den Beitritt zur Partie. Sie prüft keine einzelnen Dateien und greift bei Partien ohne Bundeswehr nicht.

Das Marder-MG3 zählt jeden abgegebenen Schuss einschließlich Fehlschüssen. Der Host berechnet Treffer, Feuerpausen und Nachladen. `mg3_sync.gd` übermittelt Gurt, Reserve und Nachladestatus an die Clients des eigenen Teams. Die erste Übertragung nach dem Beitritt spielt frühere Schüsse nicht nach. Die Mod nutzt dafür Nachricht 116 unter Defilade 0.1.256. Ist diese Nummer bereits belegt, bleibt der vorhandene Empfänger erhalten und die Mod protokolliert eine Warnung.

### Früherer Teststand 0.6.0

Getestet ohne den früheren Bundeswehr-Ordner und ohne sichtbares Spielfenster. Im Einzelspieler wurden die Kaufkarten und der Seitenwechsel in der Sandbox geprüft. Beim direkten RTS-Teststart mit ausgeblendeter Oberfläche erschien MARS erst nach einer im Test ausgelösten Aktualisierung der Karten. Im lokalen Multiplayer liefen Host und Client in getrennten Prozessen. Die RTS-Lobbydaten wurden simuliert. In der MP-Sandbox standen zwei MARS nur auf der Bundeswehr-Seite. Eine Partie über Steam mit anderen Spielern und eine Sichtprüfung der Modelle stehen aus.

## Einzelspieler · Sandbox

1. In F9 prüfen, ob „Bundeswehr“ aktiviert ist.
2. **Single Player → Sandbox** öffnen. Über jeder Armee steht **BUNDESWEHR** neben WEST, EAST und REBELS. Die Wahl gilt nur für die jeweilige Seite. Auch beide Seiten sind möglich.
3. Auf der Bundeswehr-Seite beispielsweise **TPZ FUCHS** und **MARS** hinzufügen. Mit WEST wechselt die Seite zu den ursprünglichen Karten zurück. Die gemeinsamen Einheiten behalten ihre Stückzahlen. Der zusätzliche MARS entfällt beim Wechsel zu WEST.
4. Beim Aufstellen findest du den einzelnen G36-Schützen unter **MEN**. Die Leiste kennzeichnet die gewählte Seite mit **BW**. Die normalen Regeln für Platzieren, Beobachten und Starten gelten weiter. Die Sandbox verwendet keine RTS-Preise.
5. Die Bundeswehr-Auswahl gilt für diese Partie. Bei erneutem Öffnen der Sandbox die gewünschte Seite wieder wählen.

## Einzelspieler · Skirmish RTS

1. In F9 prüfen, ob „Bundeswehr“ aktiviert ist.
2. Im Hauptmenü **Single Player → Skirmish RTS** wählen und eine Karte öffnen. Bei einem normalen Gefecht mit zwei Seiten erscheint **BUNDESWEHR** unter REBELS.
3. **BUNDESWEHR** wählen und für einen direkten Vergleich bei **Enemy** auf **BLUFOR** stellen. Alternativ als BLUFOR spielen und bei **Enemy** nach BLUFOR noch einmal klicken, um gegen BUNDESWEHR zu spielen.
4. Eine Kaserne und eine Fabrik errichten. **G36 SQUAD** ist die Standard-Schützengruppe. Die gesamte Bundeswehr-Infanterie trägt Flecktarn. Gewehrschützen tragen das G36, MG-Schützen das MG3. **MARDER 1A3** belegt den Platz des M2A3.
5. Mit einer neuen normalen BLUFOR-Partie lässt sich das Original vergleichen.

## Phase 2 · Fahrzeuge

Die Bundeswehr verwendet die vorhandenen Einheitenplätze und die Modelle aus `components`. Die Fahrzeugkarten erscheinen nur in den Modi, die den jeweiligen Platz anbieten. Im RTS bleibt der Marder bei 358 Ressourcen. Die Preise der anderen bisherigen Plätze bleiben auf dem Stand von Phase 1.

| WEST | Bundeswehr |
| --- | --- |
| Utility Vehicle | TPz Fuchs |
| M1130 | Patria 6x6 |
| MRAP | Dingo 2 |
| Supply Lorry | Zetros |
| M119 Howitzer | PzH 2000 |
| AH-64 Gunship | Tiger UHT |
| UH-60 | NH90 TTH |
| A-10 Strike | Tornado IDS |
| Zusätzlicher Raketenwerfer | MARS |

Die Modelle, Animationen und Bilder sind an die gewählte Seite gebunden. Der Zetros ersetzt geschlossene Versorgungslaster. Der Ammo Truck nutzt den Fuchs mit einem eigenen Bild und behält seine Versorgungsfunktion. Leopard 2A7V, Gepard und Digger erhalten ihre Bundeswehr-Tarnung. Die Luftunterstützung behält ihre Einsatzarten und nutzt bei konventionellen Einsätzen den Tornado. Der MARS nutzt den vorhandenen GRAD-Platz für Raketenartillerie und kostet im RTS 1.200 Ressourcen. Die Fabrik benötigt weiterhin die regulären Voraussetzungen.

Defilade deutet einen Raketenwerfer bei BLUE normalerweise als Haubitze. Während des unmittelbaren Aufbaus der Bundeswehr-Karten und beim Erzeugen des Raketenwerfers ergänzt die Mod die Zuordnung für BLUE kurzzeitig und stellt sie noch im selben Aufruf wieder her. Die ursprüngliche Liste bleibt erhalten.

Die Bundeswehr lässt den MARS für Spieler und KI zu. Die Kaufentscheidung trifft weiterhin die KI des Spiels.

## Phase 1 · Grundlage

Alle 18 Infanterieklassen tragen Flecktarn, auch in gemischten Gruppen. Beim tragbaren MG ersetzen das MG3-Modell und acht Schussaufnahmen das Standardmodell und den Originalton. Waffenwerte, Munition und Spezialausrüstung bleiben unverändert. Lafetten und Fahrzeugwaffen sind davon ausgenommen.

- `catalog.gd` enthält den einmalig übernommenen Stand von Defilade 0.1.256. Die Listen `SHOP` und `AI` regeln getrennt die Kaufkarten und die Bestellungen des RTS-Kommandeurs. Beide nutzen dieselben Bundeswehr-Grundpreise. Rabatte gelten je nach Team und Einheit wie bisher. Der Marder kostet fest 358 Ressourcen.
- `profiles.gd` enthält die Werte der 18 Infanterieklassen und des Marder-MG. Jedes Mitglied des Bundeswehr-Teams erhält ein eigenes Profil. Individuelle Ausrüstung und bereits verbrauchte Munition bleiben erhalten. Für Änderungen nur am G36 den Eintrag `SoldierClass.Kind.RIFLEMAN` in `ROLES` bearbeiten. `BASE` ist die gemeinsame Grundlage aller Profile.
- `marder.gd` regelt den Marder mit 300 Trefferpunkten, 420 Schuss einschließlich Gurt für die 20-mm-Kanone, MG3 und drei MILAN. Kanonenreichweite 103,68 und MILAN-Grenze 162 in Spielwerten. Das G36 behält 30 Schuss pro Magazin, 15 Schaden und 0,115 Sekunden Feuerintervall.

### Grenzen

Intern laufen die gewählten Seiten weiterhin über BLUE. Die Mod speichert keine eigene Engine-Fraktions-ID. Kartenbedingungen, Gebäudefreigaben, Truppzusammenstellung, Mannschaftsbedarf, Produktionszeiten, KI-Taktik und Nachschub kommen weiter aus dem Spiel. Die zugrunde liegenden Fahrzeugtypen bleiben erhalten. Gemeinsam genutzte Kartensymbole, Statistiken und einzelne Meldungen können weiterhin die ursprünglichen Bezeichnungen verwenden. Änderungen an solchen Spielregeln und Schnittstellen können die Mod nach einem Spielupdate betreffen.

Für neu gestartete Gefechte vorgesehen. Die Auswahl wird nicht als eigene Fraktion im Spielstand gespeichert. Keine Unterstützung für Kampagne oder das Fortsetzen eines Testgefechts nach einem Mod-Neuladen. Für einen Wechsel der Mods ins Hauptmenü zurückkehren.
