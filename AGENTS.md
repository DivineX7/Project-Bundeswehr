# Bundeswehr für Defilade

- Bei jedem Prompt zuerst den gesamten Projektcode für einen Überblick prüfen. Bei `CreateProcessAsUserW failed: 1312` sofort aufhören und dem Nutzer Bescheid geben.
- Auf Deutsch kommunizieren. Pull Requests und Issues auf Englisch schreiben. Für reine Fragen und Analysen keine Änderungen vornehmen.
- Die aktive Fraktionsmod liegt in `bw_fraktion/`. Die ältere Mod im Repository-Stamm ist separat. Änderungen am Spielverhalten und an anderen Mods nur im vereinbarten Umfang vornehmen.
- Für jede neue Entwicklungsaufgabe zuerst Arbeitsbaum, Branch und Remote prüfen, `origin/main` aktualisieren und einen eigenen lokalen Branch davon erstellen. Bei Fortsetzung einer Aufgabe im zugehörigen Branch bleiben. Offene Arbeit erhalten und bei Bedarf einen separaten Git-Worktree nutzen.
- Nur im Git-Arbeitsordner entwickeln. Vor dem Installieren mit `./werkzeug/install-fraktion.ps1 -WhatIf` die Unterschiede prüfen. Unbekannte lokale Änderungen im Spielordner zuerst abgleichen.
- Zum Testen Defilade geschlossen lassen und aus dem Repository mit PowerShell `./werkzeug/install-fraktion.ps1` ausführen. Das Skript prüft alle Dateien per SHA-256 und bewahrt die vorherige Installation unter `Bundeswehr-Backups` im Spielordner auf. Ein reiner Vergleich ist mit `./werkzeug/install-fraktion.ps1 -CheckOnly` möglich.
- Standard-Spielordner ist `C:\Program Files (x86)\Steam\steamapps\common\Defilade`. Für andere Installationen `-GameDir` verwenden. Originalspieldateien unverändert lassen. Spieltests und Dateiprüfungen getrennt ausweisen.
- Commit, Push, Pull Request, Merge, Veröffentlichung und ZIP jeweils nur auf ausdrückliche Anweisung.
- Pro neuem Commit prüft der lokale Git-Hook alle 44 Tests. Den Hook pro Klon wie in der README beschrieben einrichten. Beim selben Commit bestandene Ergebnisse wiederverwenden, offene Tests fortsetzen und nur fehlgeschlagene Tests einmal wiederholen. Bei Multiplayer immer beide Rollen gemeinsam prüfen. Bei Erfolg nur die Zusammenfassung verwenden. Nur bei Fehlern die betroffenen Logs lesen. Ohne vollständiges Bestehen keinen Push durchführen.
