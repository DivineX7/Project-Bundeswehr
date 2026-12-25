# Bundeswehr for Defilade

Play as the Bundeswehr on either side in Skirmish RTS or Sandbox, in single-player or multiplayer.

## Installation

1. Close Defilade and make sure DefiladeSE is installed.
2. Copy the complete [`bw_fraktion`](bw_fraktion/) folder to `Defilade/mods/`. When upgrading, move your previous copy outside `mods` first. The manifest should be at `Defilade/mods/bw_fraktion/mod.json`.
3. Start the game, press **F9** and enable **Bundeswehr**. Keep the older `bundeswehr` mod disabled.

Only `bw_fraktion/` goes in the game's mods folder. All multiplayer participants need the same game, DefiladeSE and faction files.

Browse the [unit catalog](bw_fraktion/README.md) for vehicle specifications, infantry squads and weapons.

## License

The [Bundeswehr Mod License](LICENSE.md) allows free play, private modifications and monetized videos and streams.
**Reuploads and reuse of our original models in other projects require prior permission.**
Third-party assets, including Sketchfab models, follow [their own licenses](bw_fraktion/CREDITS.md).

## Development

The [tools](tools/) directory contains the Godot test project, model utilities, installer and Git hook. Run commands from the repository root in PowerShell.

### Local installation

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

### Release checks

For a release, close Defilade and run all 40 cases. The additional 20 cases use an isolated copy of the game with DefiladeSE and the faction from this checkout. Seven of them require both a local host and a client to pass. Use `--only` to select individual cases.

```powershell
$game = "C:\Program Files (x86)\Steam\steamapps\common\Defilade"
python tools/tests.py --release --game $game
python tools/tests.py --release --game $game --only faction_barracks_test faction_barracks_mp_test
```

The runner uses separate profiles and removes the temporary game copy when it finishes. Allow 10 GiB of free space in addition to the copy. Use `--scratch D:/` to select another drive. Logs and `summary.json` go to `test-results/<timestamp>/`. Each test must exit successfully and print its success message. Check the [icon testing guide](tools/ICON_TESTS.md) for visual review.

### Git hook

Install the hook once per clone. Repeat after changing the paths or updating `tools/pre_push.py`.

```powershell
py -3 tools/pre_push.py --install --godot "D:\Tools\godot_console.exe" --game "C:\Program Files (x86)\Steam\steamapps\common\Defilade"
```

Linked worktrees share this hook. The installer refuses to overwrite unrelated hooks. The hook exports each outgoing commit to a temporary directory, so uncommitted changes stay out of the run. A deletion-only push checks `HEAD`. Only push code you trust.

Ordinary pushes run the quick checks. A version tag such as `v0.6.10` triggers the release suite. If a branch and version tag point to the same commit, the hook runs the release suite once. Run one push at a time because multiplayer cases use fixed ports.

The hook stores progress by commit ID under Git's shared `bw-pre-push` directory. It reuses passed checks, resumes unfinished cases and retries each failure once with a fresh profile. Multiplayer retries run both roles together. An interruption counts as an attempt. A second failure blocks pushes that require the case. Manual runs leave the cache unchanged.

For a single-parent commit that changes only individual tests, the root README or the hook and its unit tests, the hook can reuse verified results from its parent. It checks the original summary and records the source commit in `reused_from`. Both peers must have passed in the same run on the same game build. Changes to the mod, shared fixtures or runner invalidate inherited results. After a game update, inherited checks still describe the earlier build.

On failure, inspect the affected logs under `test-results/`. A retry preserves the first attempt in `first-attempt/`.

### Adding units

- Add squad definitions to [squads.gd](bw_fraktion/components/infantry/squads.gd). Keep the network order stable and update the faction version if it changes. Give each squad a roster, ID, title, description, price, portrait and map symbol. Training options that share a slot need distinct prices, including the native card.
- The [Wiesel registry](bw_fraktion/components/wiesel/registry.gd) uses mod-local IDs. Register new variants in `components/wiesel/main.gd` and map them to registry, RTS, Sandbox and multiplayer checks in `tools/tests.py`.
- Register new test scripts in `LOCAL` or `GAME` in [tests.py](tools/tests.py). Keep gameplay checks for both sides and both network roles.

### Model tools

Source models and generated previews stay outside the mod. Use the models listed in [the credits](bw_fraktion/CREDITS.md). Model preparation scripts write to the faction assets, so inspect the changes before committing.

- To rebuild the Marder from the original download, install NumPy and run `python tools/prepare_marder.py path/to/original.glb`. Generate the lower detail levels and wreck with `node tools/marder_models.cjs` and `meshoptimizer@0.25.0`.
- To build the offline Marder viewer, install `three@0.146.0` under `tools/` and run `node tools/preview.cjs`. Open `tools/Marder-3D.html`. The browser-based icon tools also use Playwright and Edge.
- To separate the supplied Wiesel TOW model, run `python tools/wiesel_tow.py path/to/original.glb bw_fraktion/components/wiesel/wiesel_tow_warno.glb`. Run `wiesel_icon.gd` in the Godot project under `tools/` with the user argument `--tow` to regenerate its card.
