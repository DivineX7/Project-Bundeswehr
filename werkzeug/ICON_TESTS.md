# Unit icon checks

The group selection test uses four native-style AH-64 rows, rebuilds them and checks every field against the expected Tiger UHT rows. It then reverses a mixed selection, checks the Wiesel name and returns to a single selection. Add each new vehicle to the expected group names in `dossier()` and cover any variant that shares a stock class.

The infantry tests check both texture slots, original pixels, a refresh, a faction switch, and camouflage on the ten army cards and twelve simulated sidebar tools. Set `BW_CARD_FIXTURES` to the directory of exported WEST card PNGs to check the real silhouettes and sample sand-colored pixels. The runner detects the sibling `Bundeswehr-Sandbox-Test` directory automatically. Set `BW_CARD_PREVIEW` to an output PNG path to save a contact sheet. Without exports the suite uses synthetic sand and blue tape. Keep game exports out of the release.

Run `python werkzeug/icon_tests.py` from the repository root with Godot 4.6.2 on PATH as godot or godot4. On Windows set `$env:GODOT` to the full path of the console executable if needed. The same checks run before `werkzeug/paket.py` writes a ZIP.

For every new or changed unit, update the relevant cases in `icon_test.gd` and the sidebar tests. Include the native tool ID, the visible name, both the card and its image child, and the selected unit portrait. Check a refresh with the original texture and a switch away from the unit. Register additional PNG files in ART or EXTRA_ART. New modules and unknown PNG files fail the suite. A new variant reusing an existing module and image still needs an explicit test.

The fixtures simulate Defilade controls. The Gepard and Digger tests use a generated image in place of the packaged game textures. Before releasing, check the WEST army picker, deployment, RTS sidebar and selected unit in a match, then switch factions. Confirm the picture matches the model, the camouflage is visible and the crop is correct. The offline checks cannot judge those visual details.
