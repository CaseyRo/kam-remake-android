# Walls and gates (COS-921)

Walls and gates that the player builds. Casey's choices, 25 Dec 2026: only where siege weapons are; some enemy towns start with a wall; the castle
walls on the maps stay landscape that nobody can break; the gate shuts by itself, with a switch.

This describes the foundation (26 Dec 2026): building, gates, saving. What is not built yet is at the end.

## Rules

- **Planned like a road, stands like a house.** Every piece is one tile. A labourer walks to it, digs, and serfs bring him 2 stones, off the road too.
  Then it is a house of the type `htWall` with 150 health: it can be selected, demolished and attacked like any other. As on a road, a labourer waits
  on his tile for the stones, however long they take.
- **A piece on a road is a gate.** Nobody has to choose: where a line of wall crosses a finished road, the road stays and goes through the gate. On a
  planned road there can be no wall yet.
- **Where:** on every tile where somebody can walk, also beside rocks and water where no road can be. Not on a corn field or vineyard, on a tree or
  another thing that cannot be cleared away, or in front of the entrance of a house, a planned one included. Houses may stand right beside a wall, but
  not with their entrance in front of it. The ground is not flattened.
- **At most 300 per player**, plans and building sites included.
- The labourer steps off to the tile nearest to a store that he can reach from there, so a ring around the town does not lock him out. The wall appears
  when nobody is on its tile. A gate may appear around somebody.
- **The gate shuts when an enemy soldier or siege machine is within 5 tiles**, but never on somebody: it waits until he is through. It opens 30 ticks
  after the last enemy was seen. While it is shut nobody passes, the people of its owner neither. Allies and enemy citizens leave it open.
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
| Cursor for drawing walls: `cmWall`, drawn in `RenderForegroundUI` | `common/KM_Defaults.pas`, `render/KM_RenderPool.pas` |

## Constraints

- `htWall` is behind `HOUSE_MAX`, so no loop over all house types sees it: statistics, victory, build lists, target lists of the computer players.
  `FindHouse(htAny)` and loops over the houses of a player do see it. An array over `HOUSE_MIN..HOUSE_MAX` must not be asked for `htWall`.
- A wall can be where no other house can: at the edge of the map, and with a wall right below it. `PointBelowEntrance` of a wall says nothing, and the
  navigation of the computer players may have no polygon there.
- No further house type fits behind it: a set of 33 types is 5 bytes long, and scripts pass such sets with 4.
- Every new check in shared code asks `gTerrain.WallCount` or `TileHasWall` first, so that a game without walls does exactly what it did.
- A unit that stands on a tile where nobody can walk gets killed or stuck. So a tile is only closed after `TileIsClear`.
- The terrain can tell 255 separate areas apart and stops the game with an assertion at the next one. The limit of 300 pieces keeps players away from that.
- While a labourer works on a piece its tile is locked with `tlFieldWork`. `tlRoadWork` would tell the road planning of the AI that a road comes there.
- The gate only sees enemies on tiles that its owner sees, therefore `WALL_SIGHT` is larger than `GATE_GUARD_RADIUS`.
- No new data files and no random numbers. The game's text files have no word for a wall, so the words are in the code (`res/KM_ResWallTexts.pas`).
- Saved: the pieces with the state of the gate, the plans, the building tasks. `WallCount` is counted again after loading. `KM_Revision.inc` stays at
  16466: walls and siege weapons come in the same version.

## Pictures

The game data has no walls to build, but everything they are made of. The pictures are put together when the game starts, so a mod that changes these
tiles also changes the walls.

| Picture | Made of |
|---|---|
| 16 pieces by their neighbours, the same broken (below half health) | the tiles of the castles on the maps: 215 walkway, 207 and 223 battlements, 206 face, 24 rocks where stones are missing |
| Shut gate in both directions, the same broken | planks of the bridges (tile 246), a door with iron bands in an arch of tile 206 |
| Open gate | tile 246 on the road |
| Flags | the flag of the quarry in the colour of the owner |
| Building site | the dug ground of a road, and from the first stone on the house sprite 130: the frame of a wall that the original game was going to have |
| What is left of a piece | one of the heaps of stones that also houses leave (map object 69) |
| Plan | a line of stones (GUI 461), on a road a wooden one (GUI 462), because it becomes a gate |
| Button, house panel | GUI 338, the original game's own picture for walls, never used in it. The one next to it, 339, is a wooden gate and stands for "held open" on the panel of a gate |

- **A piece lies on the ground like a tile**, on the four corner heights of its tile, but 21/32 tile higher. So the pieces join without steps on every
  slope, like the castles. Its southern face hangs down to the ground. It hides somebody right behind the wall up to his knees, more on a slope.
- The walls lean a little, so one sees their western face in the light and their eastern one in the shade, as the light of the ground shows a castle.
  Their shadow is on the ground of the next tile to the east, below everything that stands there.
- **A gate is no neighbour**, shut or open. So the wall has a finished end on both sides of it, and only the gate changes when it shuts.
- **Flags** show whose wall it is, and that it can be broken, unlike the castle walls of the maps. They only depend on where the pieces are: on both sides
  of a gate; on every fifth piece in every direction; on an end; never two side by side, except for the posts of a gate. Nothing is saved for them.

| What | Where |
|---|---|
| The pictures, and in which order they are | `res/KM_ResWallSprites.pas`, called by `TKMResSprites.LoadSprites` |
| Pieces, gates, flags, building site: `AddWall`, `AddWallSite`, `HasWallFlag`, `RenderWall` | `render/KM_RenderPool.pas` |
| Planks of an open gate, shadows, plans: `RenderWallGround`, `RenderMarkup` | `render/KM_RenderTerrain.pas` |

What must stay true:

- The pictures come behind the generated tiles, whose numbers are in saved games.
- None is larger than a tile. All tiles have to be on one texture (2048x2048, not half full), and the packer places the largest pictures first: larger
  ones would move all tiles, and then single pixels change everywhere on every map.
- In the list of sprites `TKMRenderList` the pictures of tiles are those of walls, `SendToRender` draws them with `RenderWall`.

Measured on 26 Dec 2026, on a Mac with M4 that was also busy with other work: a picture without walls takes 0.6 to 0.8 ms, 300 pieces with their flags add
0.6 to 1.2 ms, 300 sword fighters 1.5 to 1.7 ms. Not measured on an iPad. In the 34 missions of The Shattered Kingdom and The Peasants Rebellion, without
walls, 585 pictures are the same as before to the pixel; 27 more are not even the same when the game before runs twice.

To look at: `ios/play_mac.sh <dir> start "scene wall town"`, a town with gates and a breach. Also `"scene wall pieces"`, `castle` (beside the walls of
the castle in TSK 20), `opening` (closing its entrance), `snow`, `fog`, `edges`. `android/pascal/KM_AndroidWallPictures.pas` draws such scenes from rows of
characters.

## Controls

- **The button** is in the slot of the build menu that was free, and only where walls can be built. It shows `gRes.Houses[htWall].GUIIcon`, GUI 338.
- **Drawing** with the mouse or one finger: `TKMWallTool` (`gui/KM_WallTool.pas`). The tool does not jump to the tile under the finger, it goes there tile
  by tile, so a quick movement leaves no hole, and always by the sides of the tiles. Where it can go two ways it prefers a tile that has a piece already,
  then one where a piece can be. So on the way back nothing is added, and a tree beside the line makes no gap. Starting on a planned piece erases, as
  with roads.
- Over the sidebar nothing is drawn. When the finger comes back, the line goes on straight from where it left the map. Beside the map it follows the
  edge. A drag that starts on the sidebar neither draws nor erases. One that starts where nobody was yet begins with the first explored tile.
- **Two fingers move the map.** Therefore the wall tool, and the eraser as soon as there are walls, wait on a touch screen until the finger moves or lifts
  (`tsWallPending` in `KM_AndroidExports.pas`). Space and the mouse on a Mac count as two fingers (`ios/host/main.m`).
- **A text above the tile** says why there can be no wall (`WhyNoWall`), that the piece becomes a gate, and how many pieces and stones the line has. Tiles
  that had to be left out keep a red cross until the next line. Those where nobody can walk do not: rocks and water close the wall themselves.
- **On a road that is only planned** there can be no wall, it would cut the road. The tile gets the cross and "The road must be finished first". When the
  road is there the cross goes away, and one more tap plans the gate. For a gate in a finished wall: tear the piece down, lay the road, draw it again.
- **The eraser** tears down walls and their plans at once, also by dragging. A piece on which a labourer is at work gets finished first, as with roads.
- **The panel** (`KM_GUIGameHouse.pas`) has the title "Wall" or "Gate", health, repair and demolishing. Repair is switched for the whole wall that hangs
  together, the state of a gate for the whole gate (`TKMHouseWall.GetConnected`). Demolishing takes this piece only, without a question. The three states
  have pictures of their own (`GATE_MODES`): those of the delivery modes are doors in the original look, but wheelbarrows in the Friendly Mod.
- **A wall is higher than the ground**, by 21/32 tile (`WALL_HEIGHT` in `KM_ResWallSprites.pas`), and hides that much of the tile behind it. There a tap selects the wall, an order
  attacks it and the eraser tears it down, and not what is on the hidden tile (`TKMSpectator.HitTestCell`). An open gate lies on the ground and may be
  hidden itself. A tap on its tile always selects the gate.
- **Drawing on at a finished wall**: a line goes by the ground, where the plans are. But when it begins on top of a wall, beside its end or in a breach, it
  goes where its own top will be under the finger (`TKMWallTool.Locate`, the way from tile to tile is in `gCursor.DragOffset`). On the ground there is
  the tile behind the wall. A piece there looks as if it closed the wall, but only touches it at a corner, and everybody can pass.
- **The words** are in English, Dutch and German, English for all other languages: `WallText` (`res/KM_ResWallTexts.pas`).
- Plans of walls make no sound of their own in `TKMHand`. The tool makes one for all tiles of a movement.

## Enemy towns that start with a wall

Casey's choice, so that siege weapons have walls to break. Computer players never build one themselves.

| Mission, hand | Pieces, gates among them | Where | Behind it |
|---|---|---|---|
| TSK 12, 2 | 12, 2 | From rock to rock over the watchtowers at 102:108 and 108:105, gate at 103:106 | The whole mining town |
| TSK 15, 3 | 12, 3 | Across the pass, gate at 140:90, and two pieces on the river bank at 150:99 | The fort, and the whole town of hand 2 behind it |
| TSK 18, 1 | 12, 6 | Both entrances of the stronghold, beside its watchtowers, gates at 60:23 and 119:23 | 24 of 69 houses, among them barracks and smithies |
| TSK 20, 5 | 4, 2 | In the opening of the castle walls of the map, between two watchtowers, gate at 88:22 | The castle |

- **`AddStartWalls`** (`game/KM_StartWalls.pas`, with the table of all pieces) runs when a new campaign game starts, directly after the siege workshops.
  That is before the base save, so saves and replays contain the pieces and never get them twice, and before the mission script starts.
- It looks at all tiles of a town first, with the rule for the player's walls, and nobody may stand there. If one is refused, for example because a
  mission file was changed, the town gets no piece at all and a line goes to the log.
- **Every line is closed** while the gates are shut, also with all trees felled, and it still was after 3 hours of game time. No guard post is on it, not even
  with all its men, and it is at least 19 tiles away from the siege workshops.
- In TSK 18 the mines and the farms are outside, so both supply roads go through the gates. The watchtowers at its eastern entrance and both of TSK 20
  have their doors outside: they get no new stones while the gates are shut.
- **Repair:** in TSK 12 and 15 the mission has labourers and orders to repair. They made 11 damaged pieces whole within 10 minutes, for nothing. In
  TSK 18 and 20 there is no labourer. A piece that fell never comes back in any of them.
- To see them: `ios/play_mac.sh <dir> start "scene town 12"` (15, 18, 20), with 3 catapults and 72 soldiers of the player before the wall.

**While nobody is before the gates** they stay open, and the towns do what they did. Averages of 6 random seeds, 3 hours of game time each, against a player
who gets back his 32 houses every 5 minutes. In brackets the same games without the wall:

| | TSK 12, hand 2 | TSK 15, hand 2 | TSK 18, hand 1 | TSK 20, hand 5 |
|---|---|---|---|---|
| Wares delivered | 1978 (1979) | 13009 (12982) | 13427 (13365) | 1866 (1842) |
| Weapons made | none | 1637 (1633) | 1743 (1739) | 229 (227) |
| Soldiers trained | 116 (116) | 170 (170) | 116 (116) | 73 (72) |
| Citizens lost | 0.3 (0.2) | 8 (7) | 6 (7) | 0.2 (0.3) |
| First army leaves after | 86 to 91 min (89 to 91) | 108 to 132 (108 to 118) | 115 to 116 (115 to 116) | 283 and 358 min (329 and 341) |
| Its last man is outside after | 50 s (54) | 104 s (160) | 63 s (68) | 74 s (67) |

The castle of TSK 20 only attacks when 70 men are free, so its last two numbers are from two longer games and from an army that was put there.

**Soldiers of the player before a gate** keep it shut. 12 riders before every gate for 100 minutes, replaced when they fell, 3 seeds:

- The work inside goes on, and the wall protects it. The town of TSK 12 delivered 2325 wares by the end of the siege (2348 without the wall) and lost
  7 citizens instead of 126. The stronghold of TSK 18 made 1215 weapons instead of 535. 3 seconds after the last rider was gone the gates were open, and
  goods went through again.
- **Armies that want to attack need gates that open for them.** Without that 12 armies of 10 to 57 men waited inside in TSK 15 (3 games), none of them
  destroyed a house, and some still stood there 5 minutes after the gate was open again, because they had dropped their task but not their order. With it
  (a trial merge with the part for computer opponents) the time in which groups stood waiting was 95 to 99% shorter, and in TSK 15 they destroyed 21
  houses per game during the siege.

**The player can take every town, with and without siege weapons.** Averages of 5 seeds of the test `walls towns taken`: 96 sword fighters and 48 crossbowmen,
filled up when half of them have fallen, from the first order until the stores, schools, barracks and soldiers of the town are gone. Its neighbours have no
soldiers, except for hand 2 behind the fort of TSK 15. Measured in a trial merge with the damage rules for walls and with gates that open for attacks:

| Time and own soldiers lost | No wall | With swords | And 3 catapults | First piece falls |
|---|---|---|---|---|
| TSK 12 | 2:53, 53 | 5:20, 78 | 3:54, 67 | with catapults after 23 s |
| TSK 15, the fort | 3:50, 114 | 3:26, 83 | 4:13, 109 | 64 s |
| TSK 18, with 99 soldiers before the wall | 10:34, 147 | 16:23, 252 | 15:47, 219 | 4:00 |
| TSK 20 | 3:06, 87 | 4:25, 86 | 3:36, 85 | 58 s |

- With swords the player often gets in without breaking a piece: when soldiers of the town come out, and while one of them stands in the gate, it stays open. In
  TSK 15 it was like that in all 5 games.
- A breach of one piece is a trap, because everybody goes in one by one. With three pieces the army gets in.

`only:walls towns` checks all this (`android/pascal/KM_AndroidWallTownTests.pas`): the pieces, closed and joined, saves, the replay, the map editor, somebody on
the line, work and a large attack with and without the wall, riders before the gates, repair, and the player who takes all four towns.

## Checks

`ios/selftest_mac.sh <out dir> walls` plays small games on an empty map in the place of TSK 11 (`android/pascal/KM_AndroidWallTests.pas`): twelve pieces
with exactly the stones they cost, a gate on the road and deliveries through it, an enemy before the gate, the switch, a closed ring, somebody on the
tile, the edges of the map, the limit, where walls can be, saves in every phase of the building task, a replay, and a player who draws, removes and
switches at random for 36,000 ticks. Then the missions 11 to 20 with walls of all players strewn over the map. After every tick it checks that nobody
is inside a wall and that the terrain and the houses agree about the walls, now and then also that the terrain knows which places are connected. The
usual test (194 items) fails when a player can build walls in the wrong mission, or when a mission no longer ends like before.

The controls have tests of their own (`android/pascal/KM_AndroidWallToolTests.pas`), which touch and click like the player does: lines in all directions,
over the sidebar and beside the map, two fingers, the eraser, the top of a wall, drawing on at a finished wall, the limit, every reason, the panel, the
length of the words, a replay, and lines at random.

More tests go into units of their own: `AddTest` in the initialization, and the name of the unit in `android/pascal/kamcore.lpr`.

To see them: `ios/play_mac.sh <dir> start "scene walls"`.

## Not built yet

- Damage and repair. For now a wall takes damage like any house (one militia man needs 98 seconds for a piece, a catapult 101, a ballista 150), and a
  piece with another one right below it is never repaired, because labourers only take a repair when they can walk to the tile below the house.
- Computer opponents who break walls or come out of their gates.
