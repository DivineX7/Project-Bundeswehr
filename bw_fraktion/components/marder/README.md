# Bundeswehr Marder 1A3

See the [faction guide](../../README.md) for the current vehicle stats, controls and multiplayer behavior.

## Vehicle controls

Select a single Marder to see loaded and reserve ammunition for the 20 mm cannon and MG3. Three slots show the MILAN missiles. During a reload, the remaining seconds appear beside MILAN and above your Marder. The 20 mm cannon can keep firing. A compact display appears if the vehicle card is unavailable.

The tracks and road wheels on each side follow the vehicle's movement and turning. The rear ramp responds to passengers boarding and leaving. It closes when the vehicle moves.

## Engine and tracks

Each Marder uses three positional mono loops at 48 kHz. The idle loop fades into the driving engine sound as the vehicle moves off. In variant A, the tracks play about 12 dB below the driving engine. Turning raises the track level by up to 3 dB depending on turn rate. The tracks also move when the vehicle pivots in place. The loops stop when the vehicle is removed.

## Rear ramp

The ramp uses variant B with separate recordings for opening and closing. The end stop occurs at 0.55 seconds. The 140 ms of silence at the start of the previews has been trimmed. When the ramp reverses, the new sound starts at the point that matches the ramp position. It fades out when the ramp is fully open or closed.

## Weapon sounds

A MILAN launch plays variant C at the launcher outlet. The sound stays at the launch point and fades over three seconds. The 200 ms of silence before launch in the preview has been trimmed.

The cannon and MG3 use variant B. Each vehicle cycles through five cannon and eight MG3 sounds in a fixed order. The second MG3 impulse at 47.5 ms is part of the recording and produces no additional projectile. Weapon stats remain unchanged. The positional sounds supplement the game's audio without changing its global sound library.

[Model credits](../../CREDITS.md#marder-1a3) · [Audio credits](../../CREDITS.md#audio)
