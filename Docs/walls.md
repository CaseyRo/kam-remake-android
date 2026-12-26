# Walls and gates (COS-921)

Walls and gates that the player builds. Casey's choices, 25 Dec 2026: only where siege weapons are; some enemy towns start with a wall; the castle
walls on the maps stay landscape that nobody can break; the gate shuts by itself, with a switch.

This describes the foundation (26 Dec 2026): building, gates, saving. What is not built yet is at the end.

## Rules

- **Planned like a road, stands like a house.** Every piece is one tile. A labourer walks to it, digs, and serfs bring him 2 stones, off the road too.
  Then it is a house of the type `htWall` with 150 health: it can be selected, demolished, shot at and repaired like any other.
- **A piece on a road is a gate.** Nobody has to choose: where a line of wall crosses the own road, the road stays and goes through the gate.
- **Where:** on every tile where somebody can walk, also beside rocks and water where no road can be. Not on a corn field or vineyard, on a tree or
  another thing that cannot be cleared away, or in front of the entrance of a house, a planned one included. Houses may stand right beside a wall, but
  not with their entrance in front of it. The ground is not flattened.
- **At most 300 per player**, plans and building sites included.
- The labourer steps off to the side where he has the shortest way to a store, so a ring around the town does not lock him out. The wall appears when
  nobody is on its tile. A gate may appear around somebody.
- **The gate shuts when an enemy soldier or siege machine is within 5 tiles**, but never on somebody: it waits until he is through. It opens 30 ticks
  after the last enemy was seen. While it is shut the own people do not pass either. Allies and enemy citizens leave it open.
- **The switch** is the delivery mode of the house: automatic (`dmDelivery`), kept shut (`dmClosed`), held open (`dmTakeOut`).
- What is left of a wall is a heap of stones, on which one can walk and build again. A gate leaves its road.
- **Corners leak:** two pieces that only touch at a corner let everybody through between them, as houses do. A tight line goes by the sides of the tiles.

## Constants

First values, to be tuned after playing.

| Constant | Value | File |
|---|---|---|
| `WALL_STONE_COST` | 2 stones, a road tile costs 1 | `res/KM_ResHouses.pas` |
| `WALL_HEALTH` | 150, a watchtower has 250 | `res/KM_ResHouses.pas` |
| `WALL_SIGHT` | 7 tiles | `res/KM_ResHouses.pas` |
| `WALLS_MAX` | 300 pieces per player | `houses/KM_HouseWall.pas` |
| `GATE_GUARD_RADIUS` | 5 tiles | `houses/KM_HouseWall.pas` |
| `GATE_OPEN_DELAY` | 30 ticks | `houses/KM_HouseWall.pas` |
| `GATE_CHECK_PACE` | every 5 ticks | `houses/KM_HouseWall.pas` |

## Where it is available

In The Shattered Kingdom, missions 11 to 20, for every player and from the start: the same missions as the siege weapons
(`TKMHandLocks.IsSiegeMission`). No mission file and no script can grant or block walls. The house types that they know end before `htWall`, whose id
is 30: a script gets it from `States.HouseType`, but cannot place one.

Everywhere else the game must play tick for tick as before.

## In the code

| What | Where |
|---|---|
| The piece of wall, the gate, the switch | `TKMHouseWall` (`houses/KM_HouseWall.pas`) |
| Tile locks `tlWall` (wall, shut gate) and `tlGate` (open gate), `SetWallLock`, `TileHasWall`, `TileIsClear`, `WallCount` | `terrain/KM_Terrain.pas` |
| Which tiles: `CanPlaceWall`, asked through `CanAddField(X, Y, ftWall)` | `terrain/KM_Terrain.pas` |
| Plans `ftWall`, the limit, planned houses: `CanAddFieldPlan`, `GetWallCount` | `hands/KM_Hand.pas` |
| Building: `TKMTaskBuildWall` | `units/tasks/KM_UnitTaskBuild.pas` |

## Constraints

- `htWall` is behind `HOUSE_MAX`, so no loop over all houses sees it: statistics, victory, build lists, target lists of the computer players.
  `FindHouse(htAny)` and loops over the houses of a player do see it. An array over `HOUSE_MIN..HOUSE_MAX` must not be asked for `htWall`.
- No further house type fits behind it: a set of 33 types is 5 bytes long, and scripts pass such sets with 4.
- Every new check in shared code asks `gTerrain.WallCount` or `TileHasWall` first, so that a game without walls does exactly what it did.
- A unit that stands on a tile where nobody can walk gets killed or stuck. So a tile is only closed after `TileIsClear`.
- The terrain can tell 255 separate areas apart and stops the game with an assertion at the next one. The limit of 300 pieces keeps players away from that.
- While a labourer works on a piece its tile is locked with `tlFieldWork`. `tlRoadWork` would tell the road planning of the AI that a road comes there.
- The gate only sees enemies on tiles that its owner sees, therefore `WALL_SIGHT` is larger than `GATE_GUARD_RADIUS`.
- No new data files and no random numbers. The game's text files have no word for a wall, so "Wall" and "Building a wall" are in the code.
- Saved: the pieces with the state of the gate, the plans, the building tasks. `WallCount` is counted again after loading. `KM_Revision.inc` stays at
  16466: walls and siege weapons come in the same version.

## Checks

`ios/selftest_mac.sh <out dir> walls` plays small games on an empty map in the place of TSK 11 (`android/pascal/KM_AndroidWallTests.pas`): twelve pieces
with exactly the stones they cost, a gate on the road and deliveries through it, an enemy before the gate, the switch, a closed ring, somebody on the
tile, the limit, where walls can be, saves in every phase of the building task, a replay. After every tick it checks that nobody is inside a wall and
that the terrain and the houses agree about the walls. The usual test (194 items) fails when a player can build walls in the wrong mission, or when a
mission no longer ends like before.

To see them: `ios/play_mac.sh <dir> start "scene walls"`.

## Not built yet

Sprites and flags (the picture is a stand-in made of ground tiles), the buttons for drawing and removing, damage and repair values, computer opponents
who break walls or come out of their gates, enemy towns with a wall.
