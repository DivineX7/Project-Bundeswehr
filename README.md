# Bundeswehr · Marder 0.3.0

Für den Einzelspieler von Defilade mit DefiladeSE. Im Spielordner neben Defilade.exe entpacken. Im F9-Menü lässt sich „Marder 1A3 aktivieren“ abschalten. Der Schalter betrifft auch die Spielwerte. Der Bradley-Platz im Kaufmenü erhält den Namen Marder 1A3, ein eigenes Bild und eine Beschreibung. Die Änderung gilt für beide Teams, soweit sie Bradleys einsetzen.

## Bedienung

Bei Einzelauswahl zeigt die Fahrzeugkarte für 20 mm und MG3 die geladene Munition plus Reserve. Bei MILAN steht der Restbestand vor dem Schrägstrich und die Kapazität dahinter. Wenn die Karte fehlt, erscheint eine kompakte Ersatzanzeige. Die Ketten und Rollen bewegen sich je Seite abhängig von Weg und Drehung. Die Heckklappe reagiert auf Ein- und Aussteigen und schließt bei Fahrt.

Unter F9 im Eintrag Bundeswehr · Marder stehen elf Regler. Prozentwerte beziehen sich auf das Grundspiel. Die Feuerrate betrifft die Schussfolge innerhalb der Salve. Reichweiten sind auf 100 % begrenzt. Änderungen gelten beim nächsten Schuss bzw. Nachladevorgang. Preis und Vorräte werden im nächsten Prüfzyklus nach höchstens einer halben Sekunde Spielzeit aktualisiert. Der geladene 30er-Gurt bleibt beim Ändern der Kapazität erhalten. Verbrauchte Munition wird angerechnet. Der Preis gilt für neue Käufe.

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

Die Vorversion lief in Defilade 0.1.250 mit DefiladeSE 1.1.3, ohne Call to Defilade. Der Marder übernimmt das Fahrzeugskript nur bei unverändertem Vehicle-Grundskript. Wenn eine andere Mod bereits ein eigenes Fahrzeugskript verwendet, bleiben deren Waffenwerte erhalten. Modell und der für den Bradley geltende Preis können trotzdem wechseln. Für das vollständige Balancing das Grundspiel mit DefiladeSE verwenden.

Bei der Vorversion in der Sandbox wurden Preis und Rückwechsel, Vorräte, Kanonenintervall, Sperre für Schüsse außerhalb der Reichweite, Projektilwerte, MILAN-Start und Nachladezeit geprüft. Die gemeinsame Salve wurde in der Sandbox beobachtet. Das anschließende Warten auf den ersten Kanonenschuss wurde lokal in Godot mit einer nachgebildeten Fahrzeugsteuerung geprüft. Die Änderungen in 0.3.0 wurden mit lokalem Godot und Nachbildungen der Spielschnittstellen geprüft. Der gemeinsame Test in Defilade steht aus. Die Verteilung der Trefferwirkung über viele Gefechte und der Nachschub im Gefecht sind offen.

## Modell und Lizenz

„MARDER IFV“ von [LM3D (lm9241221)](https://sketchfab.com/lm9241221) auf [Sketchfab](https://sketchfab.com/3d-models/marder-ifv-d741ad4cac3c4798b1a78f7b835bbb51), Lizenz [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). Die Lizenzangabe steht in der GLB und im [Modelleintrag der Sketchfab-API](https://api.sketchfab.com/v3/models/d741ad4cac3c4798b1a78f7b835bbb51). Dateiquelle ist die [Objaverse-Kopie](https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-123/d741ad4cac3c4798b1a78f7b835bbb51.glb).

Bearbeitung für diesen Prototyp unter CC BY 4.0. Der Präsentationsboden und zwei unsichtbare Flächen wurden entfernt. Identische Texturen wurden zusammengeführt, Materialien vereinfacht, Achsen und Ursprung ausgerichtet. Die Geometrie wurde in Wanne, Laufrollen, Ketten, Heckklappe, Turm, Kanone und MILAN mit eigenen Drehpunkten gegliedert. Das Icon ist eine gerenderte Ansicht des bearbeiteten Modells. Eine genaue Ausführung wie 1A3 ist in der Quelle nicht belegt. Vor einer öffentlichen Veröffentlichung sollte die Herkunft aller Bestandteile gesondert geprüft werden.
