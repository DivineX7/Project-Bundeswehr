# Bundeswehr faction 0.6.9

Play as the Bundeswehr on either side in **Skirmish RTS** or **Sandbox**, in single-player or multiplayer. This version targets Defilade 0.1.261 with DefiladeSE 1.1.3.

## Installation

1. Close Defilade. Copy the entire `bw_fraktion` folder into `Defilade/mods`. Check that the manifest is at `mods/bw_fraktion/mod.json`.
2. If you have the older `mods/bundeswehr` folder, you can move it outside `mods` for safekeeping.
3. Start Defilade, press **F9** and enable **Bundeswehr v0.6.9**. Keep the older Bundeswehr mod disabled.

See [Credits and sources](CREDITS.md) for model and audio credits, licenses and modifications. The component notes include details from earlier standalone versions. For installation and current gameplay values, use this guide.

## Multiplayer

All players need the same versions of Defilade and DefiladeSE, and the same complete `mods/bw_fraktion` folder. Enable **Bundeswehr v0.6.9** in **F9** before connecting. After an update, everyone should restart the game and start a new match.

### Direct connection

After selecting a map, the host chooses **BUNDESWEHR** in the faction selector. In the **Enemy** selector, BUNDESWEHR comes after BLUFOR.

To compare the factions, set the first side to **BUNDESWEHR** and the second to **BLUFOR**. Clients receive the selection when the match starts. Each choice applies to the whole team. A side left on WEST keeps its original units.

### Steam lobby

- **Skirmish RTS.** Under **MATCH**, the lobby owner clicks **West** or **East** to cycle through BLUE → RED → REBELS → BUNDESWEHR → BLUE. Set each side independently. If the label reads **West RED**, click **West** twice to reach BUNDESWEHR. Check the team heading to confirm the selection. **Your colour** controls the player's color.
- **Sandbox.** The lobby owner opens **SET UP THE BATTLE** and chooses the faction for each army. **DONE** applies the changes. **BACK** discards them. These choices are independent of the RTS settings.

### Version checks since 0.6.1

When the host assigns the Bundeswehr to at least one side in RTS or Sandbox, the match listing includes the version from `mod.json`. The client checks this version automatically. The host checks it again during the normal map check before the match starts.

If the map check reports **Bundeswehr 0.6.9 required**, enable the same mod version on every machine and restart the game. The check runs when players join a Bundeswehr match. It compares version numbers only. It skips individual file checks and matches without the Bundeswehr.

## Single-player

Enable **Bundeswehr** in **F9** before choosing a mode.

### Skirmish RTS

1. Open **Single Player → Skirmish RTS** and choose a map. In a standard two-sided match, **BUNDESWEHR** appears below REBELS.
2. Select **BUNDESWEHR** and set **Enemy** to **BLUFOR** for a direct comparison. To play as BLUFOR against the Bundeswehr, cycle **Enemy** one step past BLUFOR.
3. Build a barracks and a factory. **SCHÜTZENGRUPPE** is the standard rifle squad. **FALLSCHIRMJÄGER** is the Bundeswehr name for Special Forces. All Bundeswehr infantry wear Flecktarn. Riflemen carry the G36 and machine gunners carry the MG3. All Bundeswehr rocket operators use the Panzerfaust 3 model, including its spare rounds. Ammunition counts and weapon stats stay the same. **MARDER 1A3** takes the M2A3 slot.
4. To compare the original units, start a new standard BLUFOR match.

The infantry tab includes **ATGM TEAM**, **SUPPORT SQUAD** and **FALLSCHIRMJÄGER** in its last row. Scroll within the panel if it does not fit on screen. Training progress appears on the card you ordered. The three additional groups have distinct tactical symbols above their soldiers.

#### Panzergrenadiere

The **PANZERGRENADIERE** card appears beside **SICHERUNGSGRUPPE** in the infantry tab. A supplied barracks trains three G36 riflemen, one MG3 gunner and two Panzerfaust 3 operators with four rounds each. A squad costs a fixed 300 resources and reserves six personnel when manpower is enabled. It uses the same training cycle as the Sicherungsgruppe. Right-click its card to cancel the last matching order.

The squad fights on foot and can board a Marder. Buy the vehicle separately. Two squads occupy 12 of its 14 passenger seats.

### Sandbox

1. Open **Single Player → Sandbox**. Choose **BUNDESWEHR** alongside BLUE, RED and REBELS for either army or both.
2. Each newly selected Bundeswehr army starts with three **Sicherungsgruppen**, three **Panzergrenadiere** groups and three **Jägergruppen**, plus three each of **MARS**, **Wiesel MK20** and **Wiesel TOW**. Adjust each card with left and right clicks. **CLEAR** keeps the army empty until you add units. Switching back to BLUE removes the Bundeswehr additions.
3. During deployment, use the squad presets or select individual soldiers under **MEN**. The Marder and both Wiesel variants have separate placement cards. Select any of them first. Removing a vehicle returns it to its own card. Sandbox uses no RTS prices.
4. The selection applies to the current match. Choose the desired faction again when you reopen Sandbox.

The sandbox keeps complete groups together when auto-placing the armies, including the AI side. In multiplayer the host places both sides at the selected positions before combat starts. This keeps the original map intact during the transition from deployment to play.

## Vehicles and equipment

### Vehicle fire orders in 0.6.9

Select one Bundeswehr vehicle and press **F**. For the Leopard, Marder, Wiesel MK20, Wiesel TOW, Dingo, Patria and Gepard, aim with the mouse and left-click once per shot. Keep the vehicle selected while the weapon turns. Right-click still issues movement orders. Press **F** again or **Esc** to release the gun.

The Wiesel TOW needs time to aim its missile. The Marder uses its 20 mm cannon. The Gepard fires a ground round. The Leopard retains the game's standard tank controls. In multiplayer, the host checks ownership and fires using the vehicle's ammunition. All players need the updated faction.

For PzH 2000 and MARS, **F** opens the normal fire mission controls. For Tiger and NH90, click a valid enemy target to issue an attack order. Transports without weapons and engineering vehicles retain their standard controls.

### PzH 2000 in 0.6.5

The PzH 2000 costs **1,200 supply points** in RTS before team discounts. The BLUFOR M119 still costs 650.

| Specification | PzH 2000 |
| --- | --- |
| Ammunition | 60 rounds of 155 mm ammunition |
| Reload time | 6 seconds |
| Manual fire missions | Up to 350 game units, with the same minimum range as before |
| Damage per hit | 50% more than the M119 |
| Blast radius | 25% larger than the M119's |
| Explosion effect | 50% larger than the M119's |

The autoloader works inside the vehicle, so the crew stays aboard when firing. Driving assistance helps the vehicle follow movement orders. In single-player and multiplayer, a stationary PzH automatically engages enemies it can see. Movement orders, fire missions and direct control take priority.

The host sends the hull, turret and barrel orientation, shot count and reload time of each friendly PzH 2000 to clients on its team. The countdown shows the remaining reload time. A target change or an obstruction can delay the next shot after the reload finishes.

### MARS II

MARS carries two pods of six rockets. A full salvo takes 45 seconds from the first launch to the last. The first six rockets launch two seconds apart. After a 25-second pause, the remaining six launch at the same rate.

An empty launcher automatically seeks resupply. During a full resupply, the ammunition display shows six rockets after 15 seconds and twelve after 30 seconds. The ammunition truck supplies both pods in one transaction. Instant resupply remains available in Sandbox.

Compared with GRAD rockets, MARS rockets deal twice the damage, have a 25% larger blast radius and produce a 50% larger explosion effect. MARS has 75% of the GRAD aiming error and 50% of its dispersion. Its maximum range is 400 game units. Minimum range is unchanged. In multiplayer, ammunition counts travel in the standard vehicle update.

### Patria 6x6

The Patria costs 490 resources before team discounts and requires three personnel points. It has 375 hit points, a top speed of 6.3 game units per second and 16 passenger seats. Its machine gun has a range of 100 game units, deals 45 damage per shot and has a spread of 0.85. It fires at 600 rounds per minute within bursts and reloads a 200-round belt in 8.2 seconds. BLUFOR retains the M1130.

### Wiesel 1 MK20 and Wiesel 1 TOW

Both variants appear next to the Marder in the vehicle bar. Each requires a supplied factory and two personnel points when personnel management is enabled. Both have 65 hit points and no passenger seats.

| Vehicle | RTS cost | Armament |
| --- | ---: | --- |
| Wiesel 1 MK20 | 350 | 20 mm cannon |
| Wiesel 1 TOW | 500 | Four guided missiles |

The MK20 starts with 30 rounds in the belt and 370 in reserve. In multiplayer, the host sends exact belt and reserve counts and the reload status to the owning team. The card shows the belt first, followed by the reserve.

See the [Wiesel credits](CREDITS.md#wiesel-1-mk20) for model sources and attribution.

Both variants share the factory's regular vehicle queue. Each left-click adds one order. Right-click a card to cancel one order for that variant. The factory deducts resources and personnel when you place the order. Cancellation refunds resources and restores personnel up to the current limit. Production pauses if the factory loses supply.

In Sandbox, the host chooses the variants during army setup. The two Wiesel variants and the Marder share the vehicle limit. The current setup keeps the split. Use new saves for these matches because converted vehicles may fail to reload.

### Vehicle slots

The Bundeswehr uses existing vehicle slots and models from `components`. Each card appears only in modes that offer its slot. The Marder costs a fixed 750 resources in RTS.

| WEST slot | Bundeswehr |
| --- | --- |
| Utility Vehicle | TPz Fuchs |
| M1130 | Patria 6x6 |
| MRAP | Dingo 2 |
| Supply Lorry | Zetros |
| M119 Howitzer | PzH 2000 |
| AH-64 Gunship | Tiger UHT |
| UH-60 | NH90 TTH |
| Additional rocket launcher | MARS |

Models, animations and card images follow the selected side. The Zetros replaces enclosed supply trucks. The Ammo Truck uses the Fuchs model and its own card image while retaining its resupply role. The Leopard 2A7V, Gepard and Digger receive Bundeswehr camouflage. The Bundeswehr has no gun strike in RTS or Sandbox. Air Strike, Mine Drop and Napalm still use the Tornado.

MARS uses the existing GRAD rocket artillery slot and costs 1,000 resources in RTS. Standard factory prerequisites apply. Both players and the AI can order MARS. The game's AI decides when to buy it.

Defilade normally maps a BLUE rocket launcher request to a howitzer. When building Bundeswehr cards or spawning the launcher, the mod temporarily adds the rocket launcher to the BLUE roster and restores the original list within the same call.

The Bundeswehr Tiger UHT carries only Hellfire missiles and unguided rockets. It keeps the Apache's ammunition capacities, resupply rules and top speed. It has 90% of the Apache's maximum HP, 15% faster turns in hover and cruise, and 10% more horizontal acceleration.

## Infantry and weapon settings

All 18 infantry classes wear Flecktarn, including those in mixed squads. The handheld MG3 cycles through seven single-shot samples at 1,200 rounds per minute within bursts (variant B). The standard gunner deals 11.2 damage per shot every 0.05 seconds, preserving 224 damage per second while firing. Air damage and individual gunner bonuses scale proportionally. Burst counts, ammunition and reload times stay the same, so the gun finishes each burst sooner. Mounted guns and vehicle weapons keep their original settings.

All 15 infantry cards in the RTS purchase menu show their own unit portraits in Flecktarn. The sandbox army picker and deployment menu use the same uniform pattern for Bundeswehr troops. Switching back to WEST restores the original portraits.

The **Sicherungsgruppe** is a separate RTS barracks purchase next to the **Schützengruppe**. It costs a fixed 135 resources and fields six standard G36 riflemen. The regular nine-person Schützengruppe remains available. The shop composes the new portrait from Defilade's own infantry figures at runtime. Left-click to train and right-click to cancel.

The **Jägergruppe** costs 330 resources and uses the same nine-person training cycle as the Schützengruppe. Five riflemen, an MG3 gunner, a G28 marksman, a Panzerfaust 3 gunner and a medic deploy together. They carry no supply crate. The G28 uses the standard marksman profile with 58 damage per hit. Look for the oak leaf beside the infantry symbol. You can cancel each group's orders separately, even when both share a barracks queue.

- `catalog.gd` started from the Defilade 0.1.256 catalog. `SHOP` controls purchase cards and `AI` controls RTS commander orders. Both lists use the same Bundeswehr base prices. Discounts depend on the team and unit.
- `profiles.gd` defines the 18 infantry classes and the Marder's machine gun. Each Bundeswehr team member receives an individual profile that preserves equipment and ammunition already spent. To change only the G36, edit `SoldierClass.Kind.RIFLEMAN` in `ROLES`. All profiles share `BASE`.
- `marder.gd` gives the Marder 400 hit points, 420 rounds for the 20 mm cannon including the loaded belt, an MG3 and three MILAN missiles. Top speed is 5.8 game units per second. The cannon range is 110 game units and the MILAN limit is 180. The G36 retains a 30-round magazine, 15 damage and a 0.115-second firing interval.

Bundeswehr G36 riflemen alternate between two spatial single-shot recordings. The game still handles reload sounds, mounted weapons and other factions. Missing recordings fall back to the original rifle sound.

### Leopard 2A7V coaxial audio

The Bundeswehr Leopard plays two variant B sound impulses 50 ms apart for each local coaxial shot. It retains the game's 95 ms firing interval, one projectile per shot, ammunition consumption and damage. The main gun, other factions and remote vehicle replicas keep their original audio.

### Marder MG3 in multiplayer

The Marder's MG3 counts every shot, including misses. The host calculates hits, pauses between bursts and reloads. `mg3_sync.gd` sends belt ammunition, reserves and reload status to clients on the same team. The first update after joining skips earlier shots. In Defilade 0.1.256 this uses message 116. If another handler already uses that number, the mod keeps the existing handler and logs a warning.

## Limitations

Use a fresh match. The game still treats the selected sides as BLUE and saves no separate Bundeswehr faction ID. Campaign play and resuming a test match after reloading the mod are unsupported. Return to the main menu before switching mods.

Defilade continues to control map restrictions, building unlocks, squad composition, crew requirements, production times, AI tactics and resupply. Underlying vehicle types stay the same. Shared map icons, statistics and some messages may still use the original names. Game updates that change these rules or interfaces can affect the mod.

### Earlier test results for 0.6.0

These tests ran headlessly with the older Bundeswehr folder removed. Single-player checks covered purchase cards and switching sides in Sandbox. When starting an RTS test directly with the interface hidden, MARS appeared only after the test forced a card refresh.

Local multiplayer tests used separate host and client processes and simulated RTS lobby data. In multiplayer Sandbox, two MARS launchers appeared only on the Bundeswehr side. That test run did not cover a Steam match with other players or a visual inspection of the models.
