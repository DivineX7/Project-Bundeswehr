# Bundeswehr · Infantry

See the [faction guide](../../README.md) for squad compositions, prices and equipment in Skirmish RTS and Sandbox.

## Uniforms and weapons

The infantry module activates with the Bundeswehr mod. All 18 WEST roles, including vehicle crews, wear Flecktarn and German flags on models `mc_1` through `mc_5` and `mc_crew`. Team markings remain visible on helmets and thighs.

Riflemen carry the G36. Snipers and the light infantry squad's marksman use the G28. Machine gunners use the MG3. Only riflemen receive the G36 model and its two alternating firing sounds.

- `G36.dxt1` contains the compressed color atlas with mipmaps (1,536 × 1,024).
- `West.dxt1` contains the pattern for all six WEST variants (1,024 × 1,280).
- `Flecktarn.dxt1` contains the Swat camouflage pattern with sleeve insignia and markings for the boots and back (1,024 × 1,024).

The insignia follow the uniform's texture coordinates. Other teams and incompatible models keep their appearance. Disabling the module restores the original materials and rifle.

## Panzerfaust 3

WEST rocket operators receive the Panzerfaust 3 (`PzF3.glb`). Two compact spare rounds with short brass-colored tails and dark longitudinal struts replace the three visible RPG rounds on the soldier's back. They follow the first two reserve slots. The third slot remains functional but hidden. The projectile in flight and weapon stats stay the same.

## MG3 audio and infantry cards

The handheld MG3 uses variant B with a 50 ms firing interval and 11.2 damage per hit for a regular gunner. The seven single-shot samples (`MG3-B-2` through `MG3-B-8`) omit the second impulse. Each shot produces one positional sound. Emplaced weapons, vehicles and other factions retain their settings. The original audio plays if the sound bank is missing or the mixer is incompatible.

The faction infantry cards in the RTS sidebar use Flecktarn from `West.dxt1`. Disabling the mod restores the original images.

[Model credits](../../CREDITS.md#infantry-and-equipment) · [Audio credits](../../CREDITS.md#audio)
