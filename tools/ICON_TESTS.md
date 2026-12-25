# Unit icon checks

Run `python tools/icon_tests.py` from the repository root. Set `GODOT` to the Godot 4 console executable or put `godot` or `godot4` on your PATH. All four checks also run in the quick suite.

- `icon_test.gd` loads the faction's PNG files, checks the fleet card paths and verifies that group names follow the selected hulls. Add standalone card and marker filenames to `ART`.
- `rts_cards_test.gd` checks passenger descriptions, both texture slots, repeated refreshes and restoration of the original cards.
- `infantry_test.gd` checks camouflage on twelve simulated sidebar tools, including reused textures, native HUD materials and a team switch.
- `tornado_test.gd` checks the three Tornado actions and verifies that other air actions retain their original artwork.

To inspect ten exported WEST infantry cards, set `BW_CARD_FIXTURES` to their PNG directory. The icon runner also detects a sibling `Bundeswehr-Sandbox-Test` directory. Without exports the test uses generated samples. Set `BW_CARD_PREVIEW` to a PNG path for a contact sheet. Keep exports outside the mod.

For an optional visual check, inspect the army picker, deployment tray, RTS sidebar and unit details in a match. Switch factions and check that the original images return. The offline checks cannot judge crop quality or readability at different UI scales.
