# Bundeswehr · Marder 0.3.10

Diese Notizen beschreiben die frühere Einzelmod. Die aktuellen Spielwerte stehen in der [Fraktionsanleitung](../../README.md).

Version 0.3.10 applies the default Marder balance automatically. The mod no longer registers F9 controls or reads saved overrides.

Version 0.3.9 preserves the native CRATES row below the three weapons.

Version 0.3.7 updates the selected vehicle card after the native HUD each frame. Menu updates remain throttled.

Der Bradley-Platz im Kaufmenü erhält den Namen Marder 1A3, ein eigenes Bild und eine Beschreibung. Die Änderung gilt für beide Teams, soweit sie Bradleys einsetzen.

## Sandbox deployment

Version 0.3.5 shows Bundeswehr as the western faction in the sandbox deployment tray and side selector. The M2A3 placement card uses the Marder 1A3 name and preview image. The original placement identifiers and team assignments stay intact. Version 0.3.6 also updates both sides of the offline Sandbox army picker before deployment. Other units and online lobbies remain unchanged.

## Bedienung

Bei Einzelauswahl zeigt die Fahrzeugkarte für 20 mm und MG3 die geladene Munition plus Reserve. Drei Plätze zeigen den MILAN-Vorrat. Beim Nachladen steht die Restzeit in Sekunden neben MILAN und über dem eigenen Marder. Die 20-mm-Kanone kann währenddessen weiterfeuern. Wenn die Karte fehlt, erscheint eine kompakte Ersatzanzeige. Die Ketten und Rollen bewegen sich je Seite abhängig von Weg und Drehung. Die Heckklappe reagiert auf Ein- und Aussteigen und schließt bei Fahrt.

## Fahrgeräusche

Ab 0.3.1 nutzt jeder Marder drei räumliche Mono-Schleifen mit 48 kHz. Beim Anfahren blendet der Leerlauf in den Fahrmotor über. In Variante A beträgt der Kettenpegel relativ zum Fahrmotor rund −12 dB. Bei Kurven steigt er abhängig von der Drehgeschwindigkeit um bis zu 3 dB an. Auch das Drehen auf der Stelle bewegt die Ketten. Die Schleifen werden mit dem Fahrzeug entfernt.

## Heckklappe

Ab 0.3.4 spielt die Heckklappe Variante B mit getrennten Aufnahmen für Öffnen und Schließen. Der Anschlag liegt bei 0,55 Sekunden. Die 140 ms Stille vor den Hörproben entfallen. Wechselt die Klappe während der Bewegung die Richtung, startet das neue Geräusch an der zur Position passenden Stelle. Bei offener oder geschlossener Klappe klingt der Ton aus.

## Schussgeräusche

Ab 0.3.3 erklingt beim Start einer MILAN die freigegebene Variante C am Austritt des Werfers. Der Ton bleibt am Startort und klingt drei Sekunden lang aus. Die 200 ms Stille vor dem Start in der Hörprobe entfallen.

Ab 0.3.2 nutzt der Marder die Hörproben B für Kanone und MG3. Fünf Kanonensounds und acht MG3-Sounds wechseln pro Fahrzeug in fester Reihenfolge. Der zweite MG3-Impuls nach 47,5 ms ist Teil der Aufnahme und erzeugt kein weiteres Projektil. Die Spielwerte bleiben gleich. Die räumlichen Schussgeräusche ergänzen die Ausgabe des Grundspiels. Dessen globale Audiobibliothek bleibt unverändert. Der Hörtest in Defilade steht aus.

## Standardwerte

| Merkmal | Bradley | Marder |
|---|---:|---:|
| Grundpreis im getesteten Modus | 421 | 358 |
| Maschinenkanone | 30 + 270 | 30 + 390 |
| Zeit zwischen Schüssen innerhalb einer Salve | 0,26 s | 0,208 s |
| Reichweite Kanone | 115,2 | 103,68 |
| Schaden gegen Infanterie | 100 % | 85 % |
| Schaden gegen Fahrzeuge | 15 | 10,5 |
| Lenkflugkörper | 4 | 3 |
| Reichweite Lenkflugkörper | 216 | 162 |
| Nachladezeit | 45 s | 56,25 s |
| Fahrzeugschaden Lenkflugkörper | 200 | 170 |

Die Reichweiten skalieren mit den Spieleinstellungen. Die Mod begrenzt die tatsächliche Schussabgabe. Anzeigen des Grundspiels können weiterhin Bradley-Werte verwenden. Die Lenkung bleibt unverändert. Als Annäherung an die geringere Durchschlagskraft haben direkte Treffer auf Kampf- und Schützenpanzer bei der Kanone 35 % und bei MILAN 20 % zusätzliche Chance auf reduzierten Schaden mit dem Streiftrefferfaktor des Spiels. Das ist eine Spielregel und keine Messung der Panzerungsdurchdringung.

Das koaxiale MG nutzt die MG-Funktion des Spiels mit eigenem Gurt von 200 und 800 Schuss Reserve. Das MG folgt der Kanone in Richtung und Höhe. Es übernimmt ausschließlich ihr aktuelles Infanterieziel und kann während ihrer Salve mitfeuern. Bei einem neuen Ziel wartet es auf den ersten Kanonenschuss, sofern die Kanone geladen ist. Beim Nachladen oder ohne Kanonenmunition kann das MG allein feuern. Sichtlinie, Ausrichtung, eigene Reichweite und eigener Feuertakt bleiben Voraussetzung. Bei einem Fahrzeugziel pausiert es. Eine Erhöhung des Hauptmunitionsvorrats beim Nachschub füllt die MG-Reserve. Die Mündung der Kanone bleibt beim MG- und MILAN-Einsatz unverändert.

## Kompatibilität und Tests

Die Vorversion lief in Defilade 0.1.250 mit DefiladeSE 1.1.3. Der Marder übernimmt das Fahrzeugskript nur bei unverändertem Vehicle-Grundskript. Wenn eine andere Mod bereits ein eigenes Fahrzeugskript verwendet, bleiben deren Waffenwerte erhalten. Modell und der für den Bradley geltende Preis können trotzdem wechseln. Für das vollständige Balancing das Grundspiel mit DefiladeSE verwenden.

Bei der Vorversion in der Sandbox wurden Preis und Rückwechsel, Vorräte, Kanonenintervall, Sperre für Schüsse außerhalb der Reichweite, Projektilwerte, MILAN-Start und Nachladezeit geprüft. Die gemeinsame Salve wurde in der Sandbox beobachtet. Das anschließende Warten auf den ersten Kanonenschuss wurde lokal in Godot mit einer nachgebildeten Fahrzeugsteuerung geprüft. Die Änderungen in 0.3.0 wurden mit lokalem Godot und Nachbildungen der Spielschnittstellen geprüft. Der gemeinsame Test in Defilade steht aus. Die Verteilung der Trefferwirkung über viele Gefechte und der Nachschub im Gefecht sind offen.

[Modell und Lizenz](../../CREDITS.md#marder-1a3) · [Tonquellen](../../CREDITS.md#audio)
