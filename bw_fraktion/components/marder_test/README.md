# Bundeswehr · Marder 0.3.10

These notes describe the earlier standalone mod. See the [faction guide](../../README.md) for current stats.

Version 0.3.10 applies the default Marder balance automatically. The mod no longer registers F9 controls or reads saved overrides.

Version 0.3.9 preserves the native CRATES row below the three weapons.

Version 0.3.7 updates the selected vehicle card after the native HUD each frame. Menu updates remain throttled.

The Bradley slot in the purchase menu displays the Marder 1A3 name, a custom image and a description. This applies to both teams when they use Bradleys.

## Sandbox deployment

Version 0.3.5 shows Bundeswehr as the western faction in the sandbox deployment tray and side selector. The M2A3 placement card uses the Marder 1A3 name and preview image. The original placement identifiers and team assignments stay intact. Version 0.3.6 also updates both sides of the offline Sandbox army picker before deployment. Other units and online lobbies remain unchanged.

## Vehicle controls

Select a single Marder to see loaded and reserve ammunition for the 20 mm cannon and MG3. Three slots show the MILAN missiles. During a reload, the remaining seconds appear beside MILAN and above your Marder. The 20 mm cannon can keep firing. A compact display appears if the vehicle card is unavailable.

The tracks and road wheels on each side follow the vehicle's movement and turning. The rear ramp responds to passengers boarding and leaving. It closes when the vehicle moves.

## Engine and tracks

Since 0.3.1, each Marder uses three positional mono loops at 48 kHz. The idle loop fades into the driving engine sound as the vehicle moves off. In variant A, the tracks play about 12 dB below the driving engine. Turning raises the track level by up to 3 dB depending on turn rate. The tracks also move when the vehicle pivots in place. The loops stop when the vehicle is removed.

## Rear ramp

Since 0.3.4, the ramp uses variant B with separate recordings for opening and closing. The end stop occurs at 0.55 seconds. The 140 ms of silence at the start of the previews has been trimmed. When the ramp reverses, the new sound starts at the point that matches the ramp position. It fades out when the ramp is fully open or closed.

## Weapon sounds

Since 0.3.3, a MILAN launch plays variant C at the launcher outlet. The sound stays at the launch point and fades over three seconds. The 200 ms of silence before launch in the preview has been trimmed.

Since 0.3.2, the cannon and MG3 use variant B. Each vehicle cycles through five cannon and eight MG3 sounds in a fixed order. The second MG3 impulse at 47.5 ms is part of the recording and produces no additional projectile. Weapon stats remain unchanged. The positional sounds supplement the game's audio without changing its global sound library. An in-game listening test was still pending for this version.

## Standalone defaults

| Attribute | Bradley | Marder |
|---|---:|---:|
| Base price in the tested mode | 421 | 358 |
| Cannon ammunition | 30 + 270 | 30 + 390 |
| Time between shots in a burst | 0.26 s | 0.208 s |
| Cannon range | 115.2 | 103.68 |
| Damage against infantry | 100% | 85% |
| Damage against vehicles | 15 | 10.5 |
| Guided missiles | 4 | 3 |
| Missile range | 216 | 162 |
| Reload time | 45 s | 56.25 s |
| Missile damage against vehicles | 200 | 170 |

Ranges scale with game settings. The mod enforces the firing limits even when the native display still shows Bradley values. Guidance remains unchanged. To approximate lower penetration, direct hits on tanks and infantry fighting vehicles have an additional chance of using the game's reduced damage multiplier for glancing hits. This chance is 35% for the cannon and 20% for MILAN. These percentages are game rules and do not measure armor penetration.

The coaxial machine gun uses the game's machine gun system with its own 200-round belt and 800 rounds in reserve. It follows the cannon's aim and elevation, engages only the cannon's current infantry target and can fire alongside the cannon during a burst. On a new target, it waits for the cannon's first shot if the cannon is loaded. It can fire alone while the cannon reloads or has no ammunition. It still requires line of sight, alignment, range and its own firing interval. It pauses against vehicles. Replenishing the main ammunition also fills the machine gun reserve. Firing the MG3 or MILAN leaves the cannon muzzle in place.

## Compatibility and tests

The previous version ran on Defilade 0.1.250 with DefiladeSE 1.1.3. The Marder replaces the vehicle script only when the original Vehicle script is intact. If another mod already uses a custom vehicle script, its weapon stats remain in effect. The model and Bradley price can still change. Use the base game with DefiladeSE to apply all balance adjustments.

Sandbox checks of the previous version covered price changes and restoration, ammunition, cannon timing, out-of-range firing limits, projectile stats, MILAN launch and reload time. The cannon and machine gun fired together in Sandbox. A local Godot test with a simulated vehicle controller checked that the MG waited for the cannon's first shot. The changes in 0.3.0 were tested in Godot with simulated game interfaces. Combined in-game testing, damage distribution across many battles and resupply in combat were still pending.

[Model credits](../../CREDITS.md#marder-1a3) · [Audio credits](../../CREDITS.md#audio)
