# Bundeswehr · Panzerhaubitze 2000

The PzH 2000 has a base price of 1,200 supply points in RTS. The same team discounts apply as for the M119.

The PzH carries 60 rounds of 155 mm ammunition and reloads in 6 seconds. Manual fire missions reach up to 350 game units. Minimum range, sight range and automatic direct-fire range remain unchanged. Compared with the M119, the PzH deals 50% more damage, has 25% larger blast radii and produces a 50% larger explosion effect.

## Automatic direct fire

In single-player and multiplayer, the PzH automatically engages targets while stationary. In multiplayer, the host selects targets and fires for every Bundeswehr team, including those controlled by clients. Movement orders, active artillery missions and direct player control take priority. Afterward, the PzH resumes searching for targets without pursuing them.

The PzH needs its own line of sight. It checks for smoke and obstacles and cannot rely on other troops spotting the target. Ground vehicles take priority over infantry. The minimum distance is 25 game units. Maximum distance is the shorter of sight range and gun range. The PzH holds fire if friendly units are within 20 game units of the target or in the line of fire. It checks their positions at the time of firing without predicting subsequent movement.

Direct fire shares the artillery ammunition and reload timer. There is no separate switch. DefiladeSE logs activation as `direct fire enabled` and individual shots as `PzH direct fire … target=…`.

## Model and operation

The overhead marker and unit roster use a side view with the barrel raised. The purchase card and vehicle details use a separate color image. Both come from the same GLB.

The turret and barrel move simultaneously while aiming and returning to travel position. Turret traverse reaches 45°/s and barrel elevation or depression reaches 22°/s. The two axes accelerate and brake independently. The autoloader can operate during movement.

The internal autoloader lets the two operators of the original towed howitzer stay aboard while reloading. The vehicle crew remains separate. Defilade manages ammunition and fire missions. For each vehicle's first two shots after activation, the DefiladeSE log records the number of external crew members.

Standard movement and fire orders remain available. Driving assistance accelerates an already moving vehicle up to 8 game units per second. It can start the vehicle from rest on a movement order if the gun is in travel position and the vehicle faces a clear, straight path. All 18 wheels rotate. The tracks remain static.

[Model credits](../../CREDITS.md#pzh-2000)
