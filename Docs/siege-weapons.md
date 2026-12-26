# Siege weapons: catapult, ballista and siege workshop (COS-920)

Brings back what The Peasants Rebellion had and the Remake left out. Casey's choices, 25 Dec 2026: only in the original
missions; computer opponents use them fully; ships in one TestFlight build together with the upstream merge (COS-916).

This describes what is built (26 Dec 2026).

## Rules

| | Catapult | Ballista |
|---|---|---|
| Unit type / original id | `utCatapult` / 28 | `utBallista` / 29 |
| Cost, made in the siege workshop by its worker | 5 timber + 5 iron | 5 timber + 5 iron |
| Shot | 3 rocks per shot (`ptCatapultRock`), spread around the target | 1 bolt (`ptBallistaBolt`) |
| Hit on a soldier or citizen | like other projectiles: chance = attack / defence, 1 hit point | kills whatever it hits |
| Hit on a house | 4 damage per rock | 6 damage |
| From unit.dat (hit points, attack, extra vs horse, defence, speed, sight) | 2, 180, 55, 2, 12, 9 | 2, 180, 80, 2, 12, 9 |
| Range (`RANGE_CATAPULT_*`, `RANGE_BALLISTA_*`) | 4 to 10 tiles, like the archers and as in the original | same |
| Time from shot to shot (`SIEGE_RELOAD_TIME`, `SIEGE_AIMING_DELAY_ADD`) | 59 to 64 ticks, about 6 seconds, 30 ticks of it are the animation | same |
| The shot leaves on frame (byte `x10` in unit.dat) | 19 of 30 | 9 of 30 |
| Spread at a target that stands still (`PROJECTILE_JITTER`) | up to 0.6 tile both ways, each rock on its own | none |
| Speed | 0.5 tiles per second, soldiers walk 1 | same |

- Group type is ranged, so machines and archers can be joined by hand. A new machine only links itself to other machines, because it is half as fast.
- Machines have no crew and never get hungry: no food orders, no hunger icon, no death by hunger. `SetCondition` keeps their condition full.
- They cannot fight hand to hand. An enemy next to a machine destroys it like any other soldier; it goes on shooting at others from 4 tiles on.
- A machine that has stood idle for the reload time is loaded: it only aims (0 to 5 ticks) before the first shot.
- Ordered to attack a house closer than 4 tiles it steps back tile by tile. In a gap between houses, where no step leads farther away, it goes to the
  closest free tile that is far enough. (Archers stand there and do nothing, as before.)
- Soldiers standing next to a house do not shield it from rocks and bolts, as they do from arrows. Shots can hit own men and houses, like arrows.
- The workshop takes orders like a weapon workshop (`WareOrder` 1 = catapult, 2 = ballista) and has a rally flag like the Town Hall.
  One machine is 84 seconds of work for the carpenter (`houses.dat`: 80 seconds here, 31 to 40 in the weapon workshops and smithies).
  Nothing is started while the wares are being taken out of the house. With the wares in the house a machine comes out 85 seconds after the order.
- While it has orders, the workshop competes for scarce timber and iron like an empty house, however much it already has
  (`IsCollectingForMachine` in `KM_HandLogistics.pas`). Otherwise busy smithies get all the iron and no machine is ever finished.

## What they do

Measured on 26 Dec 2026 in the merged game, on an empty map. Houses: 126 times one shooter, 9 or 10 tiles away. Soldiers: 40 fights of 6 shooters
against 20 standing men, 10 minutes at most.

| | Catapult | Ballista | For comparison |
|---|---|---|---|
| Storehouse (550 health) | 52 shots, 5 min 14 s | 92 shots, 9 min 21 s | bowman 616 shots, 28 min 13 s; militia at the wall 5 min 29 s |
| Watchtower (250) | 25 shots, 2 min 31 s | 42 shots, 4 min 13 s | bowman 297 shots, 13 min 36 s; militia 2 min 29 s |
| Barracks (600) | 55 shots, 5 min 33 s | 100 shots, 10 min 10 s | bowman 653 shots, 29 min 53 s; militia 5 min 59 s |
| Hits that kill (militia / sword fighter / pikeman / knight) | 28 / 9 / 14 / 6% of the rocks | 100% | crossbowman 29 / 5 / 7 / 1% |
| 6 shooters need for 20 of them | 56 / 148 / 99 / 225 s | 29 / 29 / 29 / 28 s | crossbowmen 65 / 377 / 270 / over 600 s |

- One catapult is about as fast as one militia man with an axe, but does it from 10 tiles away, and a watchtower shoots less than 7 tiles far. Machines
  add up: 3 catapults need a third of the time. Doubling the damage would only take the two numbers in `PROJECTILE_HOUSE_DAMAGE`.
- Alone they are lost: 3 machines against 9 militia men coming from 14 tiles away lost 20 of 20 fights (catapults killed 0.6 men, ballistas 3.8).
  One militia man next to a machine destroys it in 16 seconds on average.
- Behind own soldiers in a melee 22 of 1,617 rocks and 1 of 294 bolts hit an own man.

## Constants

| Constant | Value | File |
|---|---|---|
| `SIEGE_MACHINE_COST` | 5 timber and 5 iron | `houses/KM_HouseSiegeWorkshop.pas` |
| Work plan of the carpenter in `htSiegeWorkshop` | 840 ticks | `units/KM_UnitWorkPlan.pas` |
| `PROJECTILE_COUNT`, `PROJECTILE_HOUSE_DAMAGE` | 3 rocks of 4, 1 bolt of 6 | `KM_Projectiles.pas` |
| `PROJECTILE_JITTER`, `PROJECTILE_JITTER_HOUSE` | rocks 0.6 tile, bolt 0 | `KM_Projectiles.pas` |
| `SIEGE_RELOAD_TIME`, `SIEGE_AIMING_DELAY_ADD` | 59 ticks, plus 0 to 5 | `units/KM_UnitWarrior.pas` |
| `CATAPULT_FIRING_DELAY`, `BALLISTA_FIRING_DELAY` | frame 19, frame 9 | `units/KM_UnitWarrior.pas` |
| `RANGE_CATAPULT_MIN`, `_MAX`, `RANGE_BALLISTA_MIN`, `_MAX` | 4, 10.99 tiles | `units/KM_UnitWarrior.pas` |
| `FIRST_WEAPONS` | 50 weapons before an AI builds a workshop | `ai/KM_AI.pas` |
| `AI_SIEGE_MACHINES_MAX` | 2 of each type per AI | `ai/KM_AI.pas` |
| `HEAD_START_MAX` | 2400 ticks | `ai/KM_AIGeneral.pas` |
| `ENEMY_RADIUS` | 20 tiles, from this far enemies come out to meet an attack | `ai/KM_AIGeneral.pas` |
| `TOWER_RADIUS`, `REACH` | 20 tiles | `ai/KM_AIGeneral.pas`, `ai/newAI/KM_Supervisor.pas` |
| `TSK_SIEGE_MISSION_FIRST`, `_LAST` | 11, 20 | `hands/KM_HandLocks.pas` |
| `TOWNS` | the six enemy towns that start with a workshop | `game/KM_Game.pas` |

## Different from the original game and the reference mod

- Rocks spread 0.6 tile, 1 in the mod. With 1 a catapult was no better than a crossbowman against people and needed 38 shots for a watchtower.
- The shot leaves on frame 19 and 9, later in the mod, which plays the original frames in another order.
- 84 seconds of work per machine, 80 in the original, because the work consists of whole rounds of the animation.
- Added here: machines step back from a house that is too close, soldiers at a house do not shield it, a workshop with orders gets its share of scarce
  iron, a machine that stood idle does not wait before its first shot (this one as in the mod).
- The game data has no voices for machines and no small pictures. Sound 76, nameless in the Remake, is the ratchet of the ballista.

## Where it is available

Only in The Shattered Kingdom campaign (TSK), missions 11 to 20: normal unlock after the iron smithy, for every player in the mission, unless the
mission blocks it (`!BLOCK_HOUSE 23`). The Remake's scripts of these missions block all 29 houses for the human player and allow them again in
the original order, but never the workshop. Without more, no player could ever build one, so `HouseAllow(hand, 23, False)` is ignored there.

Permissions in other missions and scripts do not count (decided 25 Dec 2026, other campaigns stay as they are): The Cruel King 9, 13, 17 and 20
grant the workshop to the player. And 12 missions and maps already have workshops standing, where they do nothing: The Cruel King 7, 10, 11, 15, 17,
City of the Scorching Sun, Immortals, Krolm's Anvil, Race Against the Clock, The Day of Reckoning, The Evil King, Trespassers (two more, The Cruel
King 12 and Intermediary, only have ruins). They belong to computer players, except in Race Against the Clock. They stay idle, and these missions must
play exactly as before.

`TKMHandLocks.SiegeAllowed` is the one place with this rule. Everything that builds a workshop, orders machines or sets the flag asks it.

The Peasants Rebellion mission 13: the player's group of 6 crossbowmen at 12,81 becomes 3 catapults and 3 ballistas. Version
1.60 of the original replaced the siege equipment there with crossbowmen; that it was this group is inferred from its odd size.
Mission files belong to the player's own game data, so both rules live in code.

Everywhere else the game must play tick for tick as before: same random numbers, same AI decisions.

## Constraints

- **No new or changed data files.** Players import the official r16397 game data. Sprites, sounds, unit.dat, interp.dat and texts must be used as
  they are: only text ids that already exist in it (names: 86 catapult, 87 ballista, siege workshop), only sprites that are in the .rxx files.
- The enum values go between `utVagabond` and `utWolf`. Every array, loop, file layout and set that runs over unit or warrior types must be checked,
  above all interp.dat, which is laid out per unit type.
- In scripts they come last, after the animals. Four multiplayer maps (CiW 1x1, 2x2 and 4x4, Chlyssich in the Desert) give animals by number, so
  every number has to mean the same unit as before. A script function or event with a `TKMUnitType` translates it with `UnitTypeFromScript` and
  `UnitTypeToScript` (`KM_ScriptingTypes.pas`).
- Town Hall ranges stop at `utVagabond` as before.
- Free Pascal 3.2.2 (no inline variables, no `System.` unit names) and Delphi 11 syntax both.
- Every random number that can change the game uses KaMRandom, and only when siege weapons are involved.
- Save format: machines, workshop orders and projectiles in flight are saved; `KM_Revision.inc` goes to 16466.

## Interface

- The button in the build menu is only there where the workshop is available; elsewhere the menu looks as before. The statistics also show the
  workshop to a player who owns one without being allowed to build it, because some missions have one on the map.
- The page of such a workshop stays as it was: wares, no orders, and a right click sets no flag.
- The map editor always offers the workshop and both machines. It can block or grant the house and block each machine; a grant only counts in TSK 11
  to 20. Machines that a map places work in every map.
- The workshop and both machines share one small picture, the wheel (gui 324). The game data has no others.

## Computer opponents

Classic AI (`KM_AIMayor`, `KM_AIGeneral`, used by the campaigns) and the newer AI (`src/ai/newAI`), only where the workshop is available:

- **Workshop** (`TKMHandAI.NeedsSiegeWorkshop`): an AI that builds its own town builds one, after an iron smithy, a barracks and 50 weapons
  (`FIRST_WEAPONS`), so that it does not slow down the first soldiers. A town that does not build uses the workshop its mission gives it.
- **Orders** (`TKMHandAI.OrderSiegeMachine`): one machine at a time, up to 2 catapults and 2 ballistas alive (`AI_SIEGE_MACHINES_MAX`), because
  one machine takes as much iron as 5 weapons.
- **Defence**: all machines of a town stand in one row behind soldiers that hold a position, in the front line if there is one, since the back
  line leaves for attacks. The newer AI puts them in the closest position behind its first line. They never run after an attacker.
- **Attack**: machines never start an attack and never go alone. The classic AI takes them along when it attacks a house; attacks on soldiers go
  without them. They leave first and the soldiers follow, 4 minutes later at most (`HEAD_START_MAX`), so that both are there when the first enemies
  are close to the way (`ENEMY_RADIUS`). These can live in another town, like the allied village in TSK 14. It is worked out from the way they have
  to walk, which can be twice the distance. If their target is gone before the soldiers leave, they get the next one. If all machines are lost,
  the soldiers leave at once. In the newer AI they leave together and the army does not wait for them.
- **Targets**: in the classic AI soldiers in range first, or these would destroy the machines on their way to the house. Nobody goes after them when
  they walk away. Then a watchtower within 20 tiles of the attacked house, then the closest house. After a fight they go on with the attack, as long as
  they are closer to it than to their post. They go home when no soldiers attack or fight any more.

In the seven building missions of TSK 11 to 20 (11, 12, 14, 15, 16, 18, 20) 24 of the 25 computer players have `!SET_AI_NO_BUILD`: they own
finished towns, 15 of them with an iron smithy and a barracks, but never place a house. The exception is hand 4 in mission 15: its workshop stands
after about half an hour, one machine of each type after 40 minutes. It keeps them for its defence: in a test of 3 hours without a human player it
did not attack anyone. Of the others, six start with a finished workshop.

## Enemy towns that start with a workshop

The towns that make both timber and iron themselves (Casey's choice). In TSK 14 hand 3 is the player's ally and gets none.

| Mission, hand | Entrance | New road | Where |
|---|---|---|---|
| TSK 12, 3 | 122:48 | 2 tiles | east of the sawmill, behind its watchtower |
| TSK 14, 1 | 93:38 | 1 tile | beside the southern store, which has 200 iron and 100 timber |
| TSK 14, 2 | 119:95 | 2 tiles | in the east, below the coal mines |
| TSK 15, 1 | 22:19 | none | beside the northern store |
| TSK 15, 2 | 125:13 | none | on the main road, between the smithies and the store |
| TSK 18, 1 | 98:29 | 4 tiles | in the stronghold, between two armor smithies |

`TKMGame.AddSiegeWorkshops` places them when a new campaign game starts, directly after `gHands.AfterMissionInit`: before the random seed is set, before
the base save, so that saves and replays contain them and never get a second one, and before the mission script starts. The place has to pass the
rule for houses that computer players build themselves (`CanAddHousePlanAI`), and nobody may stand there (`CanPlaceHouseFromScript`). If it does not,
this town gets no workshop and a line goes to the log. The way to the roads of the closest store is found like for any house of a computer player.

All six are inside the town and behind the guard posts of the front line, no road, field or guard post is touched, and the walls with which some towns
start (`Docs/walls.md`) are at least 19 tiles away.

Measured with 6 random seeds, 3 hours of game time each, against a player who gets back his 32 houses, 4 watchtowers and 48 soldiers about every
5 minutes. His soldiers stand and wait. In brackets the same without the workshop:

| Mission, hand | First machine, all four | Attacks (first one) | machines went along, fired | Machines lost | Weapons made | Soldiers trained | Houses destroyed |
|---|---|---|---|---|---|---|---|
| TSK 12, 3 | 3 min, 16 to 22 min | 7.2 (84 min) | 5.8, 5.8 | 1.7 | 1324 (1360) | 150 (150) | 18 (11) |
| TSK 14, 1 | 3 min, 8 min | 3.0 (114 min) | 2.8, 2.7 | 2.7 | 1207 (1222) | 90 (91) | 8 (2) |
| TSK 14, 2 | 3 min, 11 min | 12.2 (68 min) | 11.8, 11.5 | 4.5 | 1142 (1159) | 120 (120) | 12 (7) |
| TSK 15, 1 | 5 to 12 min, 36 to 67 min | 7.8 (31 min) | 6.8, 6.7 | 4.3 | 767 (797) | 169 (169) | 52 (61) |
| TSK 15, 2 | 4 min, 11 to 13 min | 3.8 (105 min) | 3.8, 3.7 | 1.5 | 1634 (1658) | 170 (170) | 15 (11) |
| TSK 18, 1 | 5 to 7 min, 20 to 22 min | 2.3 (60 min) | 2.3, 2.3 | 7.5 | 1744 (1804) | 116 (116) | 92 (83) |

- They also fire when the player's soldiers come out to meet them. In 36 more games of 3 hours his 48 soldiers wait, or go for enemies within 16 or
  26 tiles: machines fired in 266 of 279 attacks, and of the 312 that were lost there 21 never had.
- The town trains one more carpenter, who is at work after 190 ticks. Weapon production falls by 1 to 4%, the number of soldiers stays the same.
- Machines that are lost get replaced as long as there is iron. The ore of TSK 12 hand 3 and of both towns in TSK 15 is used up after 1.5 to 2 hours.
- Until an attack all four stand in one row behind a group of the front line.
- **Scripts** of the four missions: `SetupAI` looks at stores only, `OnHouseBuilt` is not called for a house that is placed and only reacts to the
  player's houses.
- **Goals** ask for stores, schools, barracks and town halls, so the workshop may stay. Machines count as soldiers: to win, the last one has to go, too.
- **Machines go on after a fight.** This came after the table was measured, first for missions with walls and on 26 Dec 2026 for all. A group that has
  fought gets the order to stand still, and `TKMGeneral.CheckMachines` only looked for groups without any order. So machines that had shot at soldiers on
  the way went home, although the attack went on: in 9 of 12 test games. Averages of 3 hours, before and now; the player as above, but with 16 houses:

  | 6 random seeds each | Attacks with machines, fired in | Shots | Machines lost | Soldiers lost by the player | His houses lost |
  |---|---|---|---|---|---|
  | TSK 14, his soldiers wait | 11.5, 11.2; now 10.8, 10.2 | 480; now 772 | 10.7; now 11.8 | 396; now 386 | 23; now 31 |
  | TSK 14, they go for enemies within 26 tiles | 5.0, 4.7; now 5.2, 5.0 | 126; now 184 | 11.8; now 15.5 | 291; now 319 | 0.7; now 0.5 |
  | TSK 16, every computer player got two machines of each type | 5.7, 5.5; now 5.0, 5.0 | 109; now 100 | 8.2; now 10.2 | 310; now 312 | 6.8; now 6.3 |

  TSK 15 has a wall, so nothing changed there: 2 games were the same to the last tick.
- **TSK 14** is lost when the allied village falls. If the player does nothing at all, that happens after 91 minutes instead of 94 (average of 16
  games, single ones from 80 to 104 minutes), 13 minutes after its first house, instead of 15.

## Checks

`ios/selftest_mac.sh <out dir> siege` plays the rules above in small games, most of them on an empty map in the place of TSK 11, and prints what it
measured: production and cost, the way to the flag, damage over time, a machine next to the house it attacks, a soldier next to a machine, hunger, a
save in the middle of everything, a replay, where siege weapons are available, unit types in scripts, the map editor, TPR 13, an attack that is met by
soldiers and goes on after the fight, the computer player of TSK 15, and the six towns with a workshop of their own: that it is there, at work and only placed in a new game, that
the mission can be won while it stands, and that the machines arrive in time for an attack. The usual test (194 items) also fails when a player has
siege weapons in the wrong mission, and when a mission without them no longer ends like before this change, after 200 ticks or, with `long`, after 6000.
It does not play the multiplayer maps. All 215 of them were compared once with both kinds of computer players, 6000 ticks each: the same as before.

To see them: `ios/play_mac.sh <dir> start scene` begins with a workshop at work and three machines of each type in front of an enemy tower.

## Reference

cmowla's siege mod for Remake r15482 (AGPL like the Remake; the author invites forks). Ideas and numbers may be used, with credit; no wholesale copies:
it mixes in many unrelated changes.
