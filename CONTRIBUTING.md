# Contributing to Bundeswehr for Defilade

Choose an unchecked task in the [open issues](https://github.com/DivineX7/Defilade-Bundeswehr/issues) and comment there before you start. You can contribute a single model, texture, animation, sound or playtest.

For new assets, include a preview, editable source files and a brief note on how you created them. AI-generated models and sounds are welcome. Only submit work you have permission to share under the [project license](LICENSE.md).

When you open a pull request, link the issue, describe your changes and list the checks you ran. For playtest reports, include the game mode, what you expected and what happened.

## Development

The [tools](tools/) directory contains the Godot test project, model utilities, installer and Git hook. Run commands from the repository root in PowerShell.

### Local installation

Close Defilade and make sure DefiladeSE is installed. Only `bw_fraktion/` goes in the game's mods folder. The manifest belongs at `Defilade/mods/bw_fraktion/mod.json`. Keep the older `bundeswehr` mod disabled. All multiplayer participants need the same game, DefiladeSE and faction files.

The first command previews differences. The second installs the working copy, saves the previous folder under `Defilade/Bundeswehr-Backups/` and verifies the new copy with SHA-256. The third compares files without installing anything.

```powershell
./tools/install-faction.ps1 -WhatIf
./tools/install-faction.ps1
./tools/install-faction.ps1 -CheckOnly
```

Use `-GameDir` for a different Steam library. Review local changes before installing and keep the game closed during installation.

### Quick checks

Use Python 3 and the Godot 4 console executable. Set `GODOT` to its full path or pass `--godot`. The default suite checks the faction registries and runs 20 local Godot tests without starting Defilade. The last two commands run selected checks and the Git hook tests.

```powershell
$env:GODOT = "D:\Tools\godot_console.exe"
python tools/tests.py --quick
python tools/tests.py --only wiesel_hud_test wiesel_network_test
python tools/test_push_checks.py
```

Find the logs and `summary.json` in `test-results/<timestamp>/`. See the [icon testing guide](tools/ICON_TESTS.md) for visual checks.

### Git hook

Install the hook once per clone. Repeat after changing the paths or updating `tools/pre_push.py`.

```powershell
py -3 tools/pre_push.py --install --godot "D:\Tools\godot_console.exe" --game "C:\Program Files (x86)\Steam\steamapps\common\Defilade"
```

Linked worktrees share this hook. The installer refuses to overwrite unrelated hooks. The hook exports each outgoing commit to a temporary directory, so uncommitted changes stay out of the run. A deletion-only push checks `HEAD`. Only push code you trust.

Ordinary pushes run the quick checks. The hook stores progress by commit ID under Git's shared `bw-pre-push` directory. It reuses passed checks, resumes unfinished cases and retries each failure once with a fresh profile. An interruption counts as an attempt. A second failure blocks pushes that require the case. Manual runs leave the cache unchanged.

For a single-parent commit that changes only individual tests, the root README or the hook and its unit tests, the hook can reuse verified results from its parent. It checks the original summary and records the source commit in `reused_from`. Changes to the mod, shared fixtures or runner invalidate inherited results.

On failure, inspect the affected logs under `test-results/`. A retry preserves the first attempt in `first-attempt/`.

### Adding units

- Add squad definitions to [squads.gd](bw_fraktion/components/infantry/squads.gd). Keep the network order stable and update the faction version if it changes. Give each squad a roster, ID, title, description, price, portrait and map symbol. Training options that share a slot need distinct prices, including the native card.
- The [Wiesel registry](bw_fraktion/components/wiesel/registry.gd) uses mod-local IDs. Register new variants in [main.gd](bw_fraktion/components/wiesel/main.gd) and map them to registry, RTS, Sandbox and multiplayer checks in `tools/tests.py`.
- Register new test scripts in `LOCAL` or `GAME` in [tests.py](tools/tests.py). Keep gameplay checks for both sides and both network roles.

### Model tools

Keep source models and generated previews outside the mod. The commands below rebuild existing assets from the sources listed in [the credits](bw_fraktion/CREDITS.md). Model preparation scripts write to the faction assets, so inspect the changes before committing.

- To rebuild the Marder from the original download, install NumPy and run `python tools/prepare_marder.py path/to/original.glb`. Generate the lower detail levels and wreck with `node tools/marder_models.cjs` and `meshoptimizer@0.25.0`.
- To build the offline Marder viewer, install `three@0.146.0` under `tools/` and run `node tools/preview.cjs`. Open `tools/Marder-3D.html`. The browser-based icon tools also use Playwright and Edge.
- To separate the supplied Wiesel TOW model, run `python tools/wiesel_tow.py path/to/original.glb bw_fraktion/components/wiesel/wiesel_tow_warno.glb`. Run `wiesel_icon.gd` in the Godot project under `tools/` with the user argument `--tow` to regenerate its card.
