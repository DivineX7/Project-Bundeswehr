# Bundeswehr · Panzerhaubitze 2000 – Test 0.3.3

Der RTS-Grundpreis der PzH 2000 in der Fraktionsmod beträgt 1.200 Versorgungspunkte. Teamrabatte gelten wie bei der M119.

In der Fraktionsmod trägt die PzH 60 Schuss im Kaliber 155 mm und lädt in 6 Sekunden nach. Die maximale Reichweite manueller Artillerieaufträge beträgt 975 Spieleinheiten. Mindestreichweite, Sichtweite und Reichweite des automatischen Direktfeuers bleiben unverändert. Im Vergleich zur M119 steigen der Schaden um 50 %, die Explosionsradien um 25 % und die Größe des Explosionseffekts um 50 %.

Im Einzelspieler ist automatisches Direktfeuer bei Stillstand voreingestellt. Ein eigener Fahrbefehl, ein laufender Artillerieauftrag und die direkte Spielersteuerung haben Vorrang. Danach sucht die PzH selbstständig wieder Ziele. Sie fährt keinem Gegner hinterher.

Die Automatik prüft die eigene Sicht der PzH, Rauch und Hindernisse. Eine Meldung durch andere Truppen reicht nicht. Bei der Suche haben Bodenfahrzeuge Vorrang vor Infanterie. Die Mindestentfernung beträgt 25 Spieleinheiten. Die Obergrenze ist die kleinere von eigener Sichtweite und Geschützreichweite. Bei eigenen Einheiten innerhalb von 20 Spieleinheiten um das Ziel oder im Schusskorridor unterbleibt der Schuss. Die Prüfung gilt für den Zeitpunkt des Schusses. Bewegungen danach werden nicht vorausberechnet.

Direktfeuer nutzt denselben Munitionsvorrat und dieselbe Nachladezeit wie die Artillerie. Es gibt keinen zusätzlichen Schalter. In DefiladeSE wird die Aktivierung als „Direktfeuer aktiv“ und ein ausgelöster Schuss als „PzH Direktfeuer … Ziel=…“ protokolliert.

Das Symbol über dem Fahrzeug und in der Einheitenleiste verwendet eine aus der GLB erzeugte Seitenansicht mit angehobenem Rohr. Kaufkarten und Fahrzeugdetails verwenden ein eigenes farbiges Bild aus derselben GLB.

Turm und Rohr bewegen sich beim Zielen und beim Wechsel in Fahrstellung gleichzeitig. Der Turm dreht mit maximal 45°/s, das Rohr hebt und senkt sich mit maximal 22°/s. Beide Achsen beschleunigen und bremsen separat. Die Ladeautomatik kann währenddessen arbeiten.

Die PzH verwendet eine interne Ladeautomatik. Die zwei Bediener der gezogenen Haubitze müssen zum Laden nicht aussteigen. Die Fahrzeugbesatzung bleibt separat. Das Spiel verwaltet weiterhin Munition und Feueraufträge. Die ersten beiden Schüsse je Fahrzeug nach Aktivierung werden mit der Zahl externer Bediener im DefiladeSE-Protokoll vermerkt.

## Historische Hinweise zur eigenständigen Testmod

Eigenständige Einzelspieler-Mod für DefiladeSE. Nach Spielstart unter F9 als „Bundeswehr · Panzerhaubitze 2000 (Test)“ zu finden. Im Einzelspieler heißt die westliche M119 auf den Kaufkarten „PzH 2000“.

Die normalen Bewegungs- und Feuerbefehle bleiben erhalten. Die Fahrhilfe beschleunigt vorhandene Fahrbewegungen auf bis zu 8 Spieleinheiten pro Sekunde. Sie kann bei Fahrbefehl aus dem Stand anfahren, wenn die Haubitze in Transportstellung auf einen freien, geraden Weg ausgerichtet ist. Lenkung, Wegfindung, Besatzung, Wechsel der Feuerstellung, Kollisionsform, Schutz und Geschosswerte stammen von der M119. Die 18 Räder drehen sich, die Kettenbänder sind statisch. Die D-30 mit ctd_d30-Markierung bleibt ausgenommen.

Die Test-Mod lässt sich über F9 deaktivieren. Bei einem Wechsel auf die Originalversion am besten eine neue Runde beginnen.

## Modell

[PANZERHAUBITZE 2000 ARTILLERY (PzH-2000)](https://sketchfab.com/3d-models/panzerhaubitze-2000-artillery-pzh-2000-da078be6bc66461e87034f29600a4982) von [Muhamad Mirza Arrafi](https://sketchfab.com/nazidefenseforceofficial), laut GLB-Metadaten [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Die GLB ist unverändert. Ausrichtung, Drehpunkte, Gruppierung und Animation entstehen zur Laufzeit.
