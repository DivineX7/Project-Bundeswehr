# Bundeswehr for Defilade

This repository contains two DefiladeSE mods. Choose one and enable it in the **F9** menu.

| Mod | When to use it | Installation |
| --- | --- | --- |
| [Bundeswehr faction 0.6.10](bw_fraktion/README.md) | Choose the Bundeswehr for either side in Skirmish RTS or Sandbox, in single-player or multiplayer. | Copy the complete `bw_fraktion` folder to `Defilade/mods`. Disable the legacy mod. |
| [Bundeswehr 1.0.0](#install-bundeswehr-100) | Enable all 14 legacy components together. This package is designed for single-player. Each component retains its own multiplayer restrictions. | Extract `Bundeswehr-1.0.0.zip` beside `Defilade.exe`. |

**For multiplayer**, everyone needs the same version of the faction mod. Follow the [faction setup guide](bw_fraktion/README.md#multiplayer) to configure a direct connection or Steam lobby.

[Faction mod credits and sources](bw_fraktion/CREDITS.md)

### Adding Bundeswehr infantry

Append each new six- or nine-person squad definition to `bw_fraktion/components/infanterie/gruppen.gd`. Keep the order stable across peers. Define the roster, ID, title, description, price, portrait and map symbol. Each shared training slot requires distinct prices, including the native card. Bump the faction version when the network order changes.

For release verification, run `python werkzeug/tests.py --release --only fraktion_kaserne_test fraktion_sandbox_test fraktion_kaserne_mp_test fraktion_sandbox_mp_test` from the repository. The multiplayer tests each launch a local host and client in the isolated copy. Check both roles in the results. For a visual check, inspect prices, progress indicators and world symbols at your usual UI scale.

## Install Bundeswehr 1.0.0

1. Close Defilade. Move any older standalone `bundeswehr_*` folders out of `mods`.
2. Extract `Bundeswehr-1.0.0.zip` into the folder containing `Defilade.exe`. Check that the manifest is at `mods/bundeswehr/mod.json`. To build the ZIP from source, run `python werkzeug/paket.py` from the repository root.
3. Start Defilade and press **F9**. The **Bundeswehr** entry controls all 14 components. **Get latest version** opens the latest GitHub release. **Report a bug** opens the issue tracker.

### Included units and assets

- Marder, Leopard, Gepard, Fuchs and its ammunition carrier variant, Patria, Dingo, Zetros and Digger
- Infantry in Flecktarn camouflage with the G36, G28, MG3 and Panzerfaust 3
- Tiger, NH90 and Tornado
- Panzerhaubitze 2000, MARS and vehicle portraits

### Wiesel 1 MK20 and Wiesel 1 TOW

New legacy Sandbox saves store converted hulls as native vehicles and restore each Wiesel variant on load. Earlier saves that omitted the vehicle data cannot be repaired by this change.

The following prices and production rules apply to the legacy package. The [faction mod](bw_fraktion/README.md#wiesel-1-mk20-and-wiesel-1-tow) has its own prices and factory queue.

| Vehicle | Price relative to the current Bradley/Marder price | Armament |
| --- | ---: | --- |
| Wiesel 1 MK20 | 40% | 20 mm cannon, no TOW missiles |
| Wiesel 1 TOW | 55% | Four TOW anti-vehicle missiles, no cannon |

Both vehicles have 65 hit points, carry no passengers and cost two personnel points when personnel management is enabled. The MK20 uses the Bradley's tracked vehicle controls, the Marder's 20 mm projectile settings and a dedicated model. Its low durability and lack of ricochets make it especially vulnerable.

The MK20 model is by 42manako (CC BY-NC 4.0). See the [Wiesel credits](units/wiesel/CREDITS.txt) for both models, their licenses and changes to the TOW model.

**Single-player RTS.** The **WIESEL MK20** and **WIESEL TOW** cards appear immediately to the right of the Marder in the WEST vehicle menu. Complete a vehicle factory to unlock them.

- A selected factory you own takes priority. Otherwise, the mod looks for an idle factory with supply or displays an existing Wiesel order. Click the card again to cancel the order.
- Each factory can take one extra order. Regular orders take priority. Production pauses if the factory loses supply.
- The factory charges you on delivery after one production cycle. If you lack resources or personnel at that point, the purchase falls through.

**Single-player Sandbox.** Both Wiesel cards appear to the right of the Digger for either Bundeswehr army. The two variants and the Marder have separate counters and share the vehicle limit. Reopening the same armies during a session preserves the split. After a restart, the game counts the saved selection as Marders.

## Development

`main.gd` loads the components in their original order. Each component folder contains its code, assets and source information in `quelle.json`. Component versions refer to the original standalone mods. See the individual README and credits files for additional model attributions.

Register custom vehicles with `register_vehicle` in `units/main.gd`. Each definition specifies a unique ID, title, base type, purchase tool, price factor, personnel requirement and a function that converts a newly spawned vehicle. The instance keeps its `bw_unit_id`. Global vehicle tables stay unchanged. This version of the registry covers single-player RTS and Sandbox. AI production, network synchronization and other game modes are outside its scope.

To separate the launcher, pedestal and wheels in the supplied TOW model, run `python werkzeug/wiesel_tow.py <Original.glb> units/wiesel/wiesel_tow_warno.glb`. The script is specific to this export. To render the unit card, run `wiesel_icon.gd` in the `werkzeug` Godot project with the user argument `--tow`.

The packaging script requires Python 3 and verifies the finished archive. It excludes modeling tools and model source files. For Marder tests that take a directory argument, pass `marder_test`.

## Running the tests

Run the following commands from the repository root with Python 3 and the Godot 4.7 console executable. Make `godot` available on your `PATH`, pass its path with `--godot`, or set the `GODOT` environment variable.

```powershell
python werkzeug/tests.py --quick
python werkzeug/tests.py --only wiesel_hud_test wiesel_network_test
```

Development and pull requests use the quick suite by default. It checks the registry and runs 19 Godot tests without starting Defilade. Use `--only` to select individual tests.

When preparing a release, run all 45 tests with the first command below. The second command illustrates how to repeat individual game tests during release verification.

```powershell
python werkzeug/tests.py --release --game "C:\Program Files (x86)\Steam\steamapps\common\Defilade"
python werkzeug/tests.py --release --game "C:\Program Files (x86)\Steam\steamapps\common\Defilade" --only fraktion_wiesel_hud_test fraktion_wiesel_mp_test
```

### Automatic local checks before a push

Run this once per Windows clone from the repository root, using the paths to your Godot console and Defilade installation. Run it again after changing those paths or updating `werkzeug/pre_push.py`.

```powershell
py -3 werkzeug/pre_push.py --install --godot "D:\Tools\godot_console.exe" --game "C:\Program Files (x86)\Steam\steamapps\common\Defilade"
```

The installer adds a local Git hook shared by this clone's linked worktrees. It refuses to replace unrelated hooks. Git exports each distinct outgoing commit tip to a temporary directory, so uncommitted changes stay out of the run. A deletion-only push checks `HEAD`. The branch being pushed needs the current test runner.

Ordinary pushes run the 19 quick checks. Pushing a version tag such as `v0.6.9` or `0.6.9` also requires the 26 Defilade tests for that commit. If a branch and a version tag share a commit, the hook checks it once in release mode. Seven multiplayer cases each run a local host and client. Both processes must pass. Missing results, skipped required cases, failures and setup errors block the push. Only push code you trust, as the tests run locally. Keep Defilade closed during release tests and run one push at a time because multiplayer tests use fixed ports.

The hook saves progress under the full commit ID in Git's shared `bw-pre-push` directory. Release checks reuse the passed quick tests for the same commit and run the remaining cases. Only failed tests get one automatic retry with fresh profiles. A multiplayer retry always runs both peers. A second failure blocks pushes that require the failed case. An interrupted attempt counts towards the limit. The next push resumes outstanding work and reuses passed cases. Manual test runs never populate this cache.

For a new single-parent commit that changes only individual test scripts, the root README or the hook and its unit tests, the hook can reuse verified passes from its parent. It checks each result against the original summary and keeps its source commit in `reused_from`. Both peers must have passed in the same run on the same game build. Changed tests, their dependents and missing or failed cases run again. Changes to either mod, shared fixtures or the test runner invalidate all inherited results. Existing attempts on the target commit are never overwritten.

Reuse compares repository inputs. The hook reports the original game versions of inherited results. If Steam updates the game between runs, the inherited results still describe the earlier build. Use a manual release run to test every case on a specific game build.

Success prints the commit and a short total. For failures, the hook prints the affected checks and the directory under `Spieltest/results/`. Each summary points to the local logs for the case. A retry in the same run keeps the original logs in `first-attempt/`. Inspect only the failing cases.

Run `py -3 werkzeug/test_push_checks.py` to check retry limits, resuming after an interruption and multiplayer retries without starting the game. These simulations are separate from the 45 checks.

### Test environment and results

The runner looks for Defilade with DefiladeSE in the parent directory. Use `--game` to specify another installation. The runner copies the game and the mod from this checkout into a temporary directory, runs the tests sequentially with separate Windows profile folders for saves, then removes the copy. The drive needs about 10 GiB of free space in addition to the copy. Use `--scratch D:/` to choose another drive.

Each run writes individual logs and `summary.json` to `Spieltest/results/<timestamp>/`. A test must exit successfully and print its expected success message. Any failure gives the suite a nonzero exit code. The headless tests check card data and game state. They do not inspect rendered pixels.

### Wiesel coverage

- `wiesel_hud_test` simulates repeated Bradley updates and ammunition changes. `fraktion_wiesel_hud_test` checks the selected vehicle's name, portrait, weapon and card height across 36 late game updates per variant. It also checks double-click groups, supply crates, TOW firing and the card after a mod reload.
- `fraktion_wiesel_mp_test` starts a local host and client. The client buys both variants and checks their detail cards. The test covers a live MK20 shot, simulated reload and resupply states, the last partial belt, an empty store and a change from four TOW missiles to two.
- `sandbox_save` saves a battle with three MK20s, two TOWs and three Marders. Loading the save into a new game world must restore the same split for both teams and preserve Wiesel damage and remaining ammunition.

When adding a vehicle definition under `units/`, register its ID in `VEHICLES` in `werkzeug/tests.py` with checks for vehicle behavior, RTS purchases, Sandbox and loading. The native test compares registered IDs with this list. Add new scripts with `test` in their filename to `LOCAL` or `GAME`. Model replacements outside the registry retain their own tests.
