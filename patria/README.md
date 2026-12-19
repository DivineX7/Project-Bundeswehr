# Bundeswehr Patria

The offline DefiladeSE mod replaces the WEST M1130 with a Patria 6×6. It includes three model detail levels, six animated wheels, a rear ramp, a moving weapon station, a deployment photo and a three-axle HUD silhouette.

The MG fires at 600 rpm within bursts, with pauses of 0.45–0.95 seconds. It keeps the base damage, belt size and reload time. The mod uses the game's own .50 audio at the muzzle when available and falls back to HULL_HMG. No game audio files are distributed.

## Install

Copy this directory into the game's `mods` directory as `bundeswehr_patria`. Check that `mods/bundeswehr_patria/mod.json` exists.

## Call to Defilade 2.5.1

The optional integration patch routes Patria shots through the mod's sound callback and uses active Bundeswehr vehicle names in group selections. The name lookup supports mods with a `bundeswehr_` ID, a `TITLE` constant and a `rigs` dictionary keyed by vehicle instance ID. It also handles the combined Marder and Leopard display script.

Back up the two affected files in `features/vehicles`. From the installed `mods/call_to_defilade` directory, run the following with the absolute path to the patch in this repository.

```sh
git apply --check /path/to/werkzeug/patria-ctd-2.5.1.patch
git apply /path/to/werkzeug/patria-ctd-2.5.1.patch
```

Skip this step if the patch is already installed. Check compatibility again after a Call to Defilade update. Use `git apply -R` with the same patch to revert both integrations. Disable the Patria mod to restore the stock vehicle.

## Test

Run `godot --headless --path werkzeug --quit-after 20 --script patriatest.gd` from the repository root with Godot 4.6.2. The test loads the model files and uses simulated game objects. Look for `PATRIA_MOD_OK`. Actual audio playback and the group panel require an in-game check.
