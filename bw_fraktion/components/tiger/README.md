# Bundeswehr – Tiger UHT

Das Modell stammt aus der bereitgestellten Datei
`tiger_uht_pars_atgm__bundeswehr_warno_mod.glb` von rran81.
[Original und Lizenzangabe](https://sketchfab.com/3d-models/tiger-uht-pars-atgm-bundeswehr-warno-mod-863d7d7f703b459e8d0d857b65d03081)
laut GLB-Metadaten (Sketchfab Standard). Die Datei bleibt unverändert.

Der Tiger der Bundeswehr nutzt ausschließlich Hellfire-Lenkflugkörper und
ungelenkte Raketen. Zielerfassung, Munitionsvorräte und Nachschub übernimmt
Defilade. Das Modell trägt zwei Behälter mit je 19 Startrohren.

Gegenüber dem WEST-Apache hat der Tiger 90 % der maximalen Trefferpunkte,
15 % mehr Drehrate im Schwebeflug und Reiseflug sowie 10 % mehr horizontale
Beschleunigung. Die Höchstgeschwindigkeit bleibt gleich.

`werkzeug/tiger_icon.gd` rendert Kaufbild und Silhouette aus dem Modell.
`werkzeug/tigertest.gd` prüft die Fraktionsvariante mit dem echten GLB
und simulierten Defilade-Objekten getrennt vom alten Einzelmodul.
