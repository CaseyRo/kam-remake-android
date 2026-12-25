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

- Group type is ranged. A machine moves at its own slow speed (about half of a foot soldier).
- Machines have no crew and never get hungry: no food orders, no hunger icon, no death by hunger.
- They cannot fight hand to hand. An enemy next to a machine destroys it like any other soldier.
- Range and reload time: named constants, chosen from the original animation length and the reference mod, and listed here.
  Now in `KM_UnitWarrior.pas`: range 4 to 10.99 tiles like the archers; one shot every 59 to 64 ticks (29 to 34 to aim, 30 for the animation).
  The shot leaves on the frame where the picture loses it: 19 for the catapult, 9 for the ballista.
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

Classic AI (`KM_AIMayor`, `KM_AIGeneral`, used by the campaigns) and the newer AI (`src/ai/newAI`), only where the workshop is available:

- **Workshop** (`TKMHandAI.NeedsSiegeWorkshop`): an AI that builds its own town builds one, after an iron smithy, a barracks and 50 weapons
  (`FIRST_WEAPONS`), so that it does not slow down the first soldiers. A town that does not build uses the workshop its mission gives it.
- **Orders** (`TKMHandAI.OrderSiegeMachine`): one machine at a time, up to 2 catapults and 2 ballistas alive (`AI_SIEGE_MACHINES_MAX`), because
  one machine takes as much iron as 5 weapons.
- **Defence**: all machines of a town stand in one row behind soldiers that hold a position, in the front line if there is one, since the back
  line leaves for attacks. The newer AI puts them in the closest position behind its first line. They never run after an attacker.
- **Attack**: machines never start an attack and never go alone. The classic AI takes them along when it attacks a house; attacks on soldiers go
  without them. They leave first and the soldiers follow, 2 minutes later at most (`HEAD_START_MAX`), so that both arrive together. In the newer AI
  they leave together and the army does not wait for them.
- **Targets**: a watchtower within 20 tiles of the attacked house, then the closest house. When no soldiers attack any more, they go home.

In the seven building missions of TSK 11 to 20 (11, 12, 14, 15, 16, 18, 20) 24 of the 25 computer players have `!SET_AI_NO_BUILD`: they own
finished towns, 15 of them with an iron smithy and a barracks, but never place a house. The exception is hand 4 in mission 15. So in the original
missions only this town builds machines. It keeps them for its defence: in a test of 3 hours without a human player it did not attack anyone.

## Reference

cmowla's siege mod for Remake r15482 (AGPL like the Remake; the author invites forks). Ideas and numbers may be used, with credit; no wholesale copies:
it mixes in many unrelated changes.
