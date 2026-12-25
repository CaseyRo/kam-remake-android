# Siege weapons: catapult, ballista and siege workshop (COS-920)

Brings back what The Peasants Rebellion had and the Remake left out. Casey's choices, 25 Dec 2026: only in the original
missions; computer opponents use them fully; ships in one TestFlight build together with the upstream merge (COS-916).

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
- Ordered to attack a house closer than 4 tiles it steps back tile by tile. (Archers stand there and do nothing, as before.)
- Soldiers standing next to a house do not shield it from rocks and bolts, as they do from arrows. Shots can hit own men and houses, like arrows.
- The workshop takes orders like a weapon workshop (`WareOrder` 1 = catapult, 2 = ballista) and has a rally flag like the Town Hall.

## Where it is available

`htSiegeWorkshop` cannot be built unless one of these holds:
1. The Shattered Kingdom campaign (TSK), missions 11 to 20: normal unlock after the iron smithy, for every player in the mission, unless the
   mission blocks it (`!BLOCK_HOUSE 23`). The Remake's scripts of these missions block all 29 houses for the human player and allow them again in
   the original order, but never the workshop. Without more, no player could ever build one, so `HouseAllow(hand, 23, False)` is ignored there.
2. The mission or a script grants it by name (`!RELEASE_HOUSE 23`, `HouseUnlock(hand, 23)`, `PlayerHouseTypeLock` with `htSiegeWorkshop`).
   Granting all houses at once (`!RELEASE_ALL_HOUSES`, `PlayerHouseTypeLock` with `htAny`) does not count.
   In the bundled campaigns that is The Cruel King, missions 9, 13, 17 and 20, for the human player.

`TKMHandLocks.SiegeAllowed` is the one place with this rule. Everything that builds, orders or trains asks it.

The Peasants Rebellion mission 13: the player's group of 6 crossbowmen at 12,81 becomes 3 catapults and 3 ballistas. Version
1.60 of the original replaced the siege equipment there with crossbowmen; that it was this group is inferred from its odd size.
Mission files belong to the player's own game data, so both rules live in code.

Everywhere else the game must play tick for tick as before: same random numbers, same AI decisions.

## Constraints

- **No new or changed data files.** Players import the official r16397 game data. Sprites, sounds, unit.dat, interp.dat and texts must be used as
  they are: only text ids that already exist in it (names: 86 catapult, 87 ballista, siege workshop), only sprites that are in the .rxx files.
- The enum values go between `utVagabond` and `utWolf`. Every array, loop, file layout and set that runs over unit or warrior types must be checked,
  above all interp.dat, which is laid out per unit type.
- Town Hall ranges stop at `utVagabond` as before.
- Free Pascal 3.2.2 (no inline variables, no `System.` unit names) and Delphi 11 syntax both.
- Every random number that can change the game uses KaMRandom, and only when siege weapons are involved.
- Save format: machines, workshop orders and projectiles in flight are saved; `KM_Revision.inc` goes to 16466.

## Computer opponents

Classic AI (`KM_AIMayor`, `KM_AIGeneral`, used by the campaigns) and the newer AI (`src/ai/newAI`): where the workshop is available and the AI
builds its own town, it builds one workshop once it has an iron smithy and a barracks, orders both machines without starving its own building
and weapon production, keeps them behind its soldiers in defence, and brings them along in attacks, aimed at watchtowers and houses first.
A cap on machines per player keeps it playable; it is a named constant, listed here.

In the seven building missions of TSK 11 to 20 (11, 12, 14, 15, 16, 18, 20) 24 of the 25 computer players have `!SET_AI_NO_BUILD`: they own
finished towns, 15 of them with an iron smithy and a barracks, but never place a house. The exception is hand 4 in mission 15.

## Reference

cmowla's siege mod for Remake r15482 (AGPL like the Remake; the author invites forks). Ideas and numbers may be used, with credit; no wholesale copies:
it mixes in many unrelated changes.
