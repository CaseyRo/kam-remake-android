# Walls and gates (COS-921)

Walls and gates that the player builds. Casey's choices, 25 Dec 2026: only where siege weapons are; some enemy towns start with a wall; the castle
walls on the maps stay landscape that nobody can break; the gate shuts by itself, with a switch.

This describes what is built (26 Dec 2026): building, gates, pictures, controls, attack and repair, computer opponents, and four enemy towns with a wall
of their own. What was left out on purpose is at the end.

## Rules

- **Planned like a road, stands like a house.** Every piece is one tile. A labourer stands beside it and digs, and serfs bring him 2 stones, off the road
  too. Then it is a house of the type `htWall` with 150 health: it can be selected, demolished and attacked like any other.
- **Repairs, roads, fields and houses come first.** A labourer takes a piece of wall only when none of them needs him, and only when the stores have 2 stones
  for it that nobody else needs: no house that is planned or being built, and no labourer at another piece. Until then the plan waits, and no woodcutter
  plants a tree there. When stones get scarce later, for example because the player plans a house, a labourer who still waits for his gives up and is free.
- **The plan stays until the piece stands.** So the eraser works at any time: the labourer is free at once, stones that he already had are lost. When he
  starves somebody else goes on. But nobody begins a piece while an enemy soldier is within 5 tiles, and when an enemy kills him the plan is gone.
- **Nobody is sent through the land of the enemy.** A piece behind a gate that is shut waits until the gate opens. And labourers never come near a watchtower
  of the enemy that has a recruit and stones, on roads and houses neither. So a piece to which every way leads past one waits until the tower is gone.
- **A piece on a road is a gate.** Nobody has to choose: where a line of wall crosses a finished road, the road stays and goes through the gate. On a
  planned road there can be no wall yet.
- **Where:** on every tile where somebody can walk, also beside rocks and water where no road can be. Not on a corn field or vineyard, on a tree or
  another thing that cannot be cleared away, or in front of the entrance of a house, a planned one and that of an ally included. Houses may stand right
  beside a wall, but not with their entrance in front of it, whether it is planned, being built or finished. The ground is not flattened.
- **At most 300 per player**, plans and building sites included.
- **Nobody gets shut out by his own work.** The labourer stands on the side from which he gets to a store when all pieces stand that are planned or being
  built now. While he waits he lets everybody pass. In a wall of several rows, or with work behind the wall, the pieces farthest from the stores come first.
  He stands in an open gate only when there is no other tile, and leaves it when an enemy comes, because it has to shut.
- **Before the last gap is closed the people outside come home**: whoever has nothing to do is sent to the store, and for those who are busy the labourer waits,
  but not longer than 2 minutes and not with an enemy within 5 tiles. Those whose house is outside stay there, and so do soldiers.
- A wall appears when nobody is on its tile, whoever stands there idle has to make room. A gate may appear around somebody.
- **Who is shut out shows it**: he thinks of his home, as somebody does who can't get to his house, and later of food. The player has to tear down a piece.
- **The gate shuts when an enemy soldier or siege machine is within 5 tiles**, but never on somebody: it waits until he is through. A citizen without
  work would never go, so he is sent home to the store. A soldier stays, because his player has put him there. It opens 30 ticks after the last enemy
  was seen. While it is shut nobody passes, the people of its owner neither. Allies and enemy citizens leave it open. What soldiers do who want to go
  through is in "Soldiers of the player at a gate" and "Computer opponents".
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
| `WALL_DAMAGE_ARROW`, `_MELEE`, `_SIEGE` | 0, 1 and 2 times the damage to a house | `houses/KM_HouseWall.pas` |
| `WALL_ATTACK_RADIUS` | 10 tiles, over which a group spreads | `houses/KM_HouseWall.pas` |
| `WALL_REPAIR_DELAY` | 100 ticks after a hit without repair | `houses/KM_HouseWall.pas` |
| `WALL_SIEGE_TIME` | 1200 ticks after a hit, or an enemy at a gate, in which no labourer goes through a gate for a repair | `houses/KM_HouseWall.pas` |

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
| Who builds which piece, and when: `AssignWalls`, `GetFreeStones` | `hands/KM_HandConstructions.pas` |
| Where he stands, which pieces have to wait, who would be shut out: `TKMWaysHome` | `houses/KM_HouseWall.pas` |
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
- Who has nothing to do stands where he is until somebody pushes him. Whoever waits for a free tile has to walk there, or send him away, or he waits for
  the rest of the game (`TKMTaskBuildWall.Execute`, `TKMHouseWall.UpdateGate`).
- Whoever waits for others near a wall must not be locked in his action (`SetActionStay`, not `SetActionLockedStay`). Nobody can push him then, and a serf
  whose only way leads over his tile waits for him while he waits for the serf. And he must not push others off his tile meanwhile: on a road between two
  walls he pushed them all back again who had made room for the serf with his stone, and that never ended.
- **No piece may be begun that is on the only way** to an unfinished one, or home from a labourer at work. `TKMWaysHome` finds the ways from the stores outwards,
  over as few planned pieces as possible. On such a way only the last piece can be begun, so there is always one, and nobody is shut in at his work.
  Gates that are shut because of enemies count as open there. Without them the only way home led around the whole map, and walls were built from the outside.
  The search takes 1.2 ms on an open map of 256x256 tiles and 0.3 ms with 128x128. It runs when a labourer without work could begin a piece, and before
  a piece is closed.
- The terrain can tell 255 separate areas apart and stops the game with an assertion at the next one. The limit of 300 pieces keeps players away from that.
- While a labourer works on a piece its tile is locked with `tlFieldWork`. `tlRoadWork` would tell the road planning of the AI that a road comes there.
- The gate only sees enemies on tiles that its owner sees, therefore `WALL_SIGHT` is larger than `GATE_GUARD_RADIUS`.
- Who is pushed gives way into an open gate only when no other tile is left (`TKMTerrain.GetOutOfTheWay`), because he keeps it from shutting there. But he
  has to: in the middle of a gate three pieces deep, or between two gates, there is nothing else, and he blocked the only road for the rest of the game.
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

- **The button** is in the slot of the build menu that was free, and only where walls can be built. It shows `gRes.Houses[htWall].GUIIcon`, GUI 338, for which the Friendly Mod has
  a plate of its own.
- **Drawing** with the mouse or one finger: `TKMWallTool` (`gui/KM_WallTool.pas`). The tool does not jump to the tile under the finger, it goes there tile
  by tile, so a quick movement leaves no hole, and always by the sides of the tiles. Where it can go two ways it prefers a tile that has a piece already,
  then one where a piece can be. So on the way back nothing is added, and a tree beside the line makes no gap.
- **Starting on a planned piece** draws on from it when the first step goes to free ground, because a wall can be longer than the screen. Along the plan
  it erases, and so does a tap, as with roads.
- Over the sidebar nothing is drawn. When the finger comes back, the line goes on straight from where it left the map. Beside the map it follows the
  edge. A drag that starts on the sidebar neither draws nor erases. One that starts where nobody was yet begins with the first explored tile.
- **Two fingers move the map, and never place anything**, also no house. So on a touch screen every tool waits until the finger moves or lifts
  (`tsToolPending` in `KM_AndroidExports.pas`). A house, and in the map editor a unit or a marker, goes where the finger lifts; until then only its picture
  moves (`IsPlacingTool`). All other tools of the map editor work as long as the button is down, so they also begin when one finger stays alone for 0.2 s
  (`TOOL_HOLD_MS`), and a tap lasts for one frame (`FinishToolTap`). Space and the mouse on a Mac count as two fingers (`ios/host/main.m`).
- **A text above the tile** says why there can be no wall (`WhyNoWall`), that the piece becomes a gate, and how many pieces and stones the line has. Tiles
  that had to be left out keep a red cross until the next line. Those where nobody can walk do not: rocks and water close the wall themselves.
- **On a road that is only planned** there can be no wall, it would cut the road. The tile gets the cross and "The road must be finished first". When the
  road is there the cross goes away, and one more tap plans the gate. For a gate in a finished wall: tear the piece down, lay the road, draw it again.
- **The eraser** tears down walls and their plans at once, also by dragging, and also the pieces at which labourers are at work.
- **The panel** (`KM_GUIGameHouse.pas`) has the title "Wall" or "Gate", health, repair and demolishing. Repair is switched for the whole wall that hangs
  together, the state of a gate for the whole gate (`TKMHouseWall.GetConnected`). Demolishing takes this piece only, without a question. The three states
  have pictures of their own (`GATE_MODES`): those of the delivery modes are doors in the original look, but wheelbarrows in the Friendly Mod.
- **A wall is higher than the ground**, by 21/32 tile (`WALL_HEIGHT` in `KM_ResWallSprites.pas`), and hides that much of the tile behind it. There a tap selects the wall, an order
  attacks it and the eraser tears it down, and not what is on the hidden tile (`TKMSpectator.HitTestCell`). An open gate lies on the ground and may be
  hidden itself. A tap on its tile always selects the gate.
- **Drawing on at a finished wall**: a line goes by the ground, where the plans are. But when it begins on top of a wall, beside its end or in a breach, it
  goes where its own top will be under the finger (`TKMWallTool.Locate`, the way from tile to tile is in `gCursor.DragOffset`). On the ground there is
  the tile behind the wall. A piece there looks as if it closed the wall, but only touches it at a corner, and everybody can pass.
- **A breach of one tile in a wall from north to south** counts on the ground: the piece south of it hides two thirds of the tile, and who touches it there
  wants to close the breach (`IsGap` in `TKMWallTool.Locate`). Before that a tap did nothing on most of the tile, because on top of the wall there is a piece.
- **The words** are in English, Dutch and German, English for all other languages: `WallText` (`res/KM_ResWallTexts.pas`).
- Plans of walls make no sound of their own in `TKMHand`. The tool makes one for all tiles of a movement.

## Attack and repair

| Who | Damage | One piece (150 health) falls after |
|---|---|---|
| Soldier with a hand weapon: militia, axe fighter, knight and all others | 2 per blow, as at every house | 89 seconds |
| Six militia men in a group | 2 per blow each | 89 seconds, and with it five more pieces |
| Catapult | 8 per rock, 3 rocks | 54 seconds, 10 shots; three of them 15 seconds |
| Ballista | 12 per bolt | 74 seconds, 13 shots; three of them 24 seconds |
| Archers, slingers, watchtowers | none, and no alarm | never |
| Scripts | what they say | |

Measured on 26 Dec 2026 from the first hit on, over 20 games each; machines from 10 tiles away. 72% of the rocks hit the piece they are meant for, the
one beside it loses 18 health until it falls. Bolts always hit. Own shots do the same damage as those of the enemy.

- **Siege weapons do twice their usual damage to a house, arrows nothing** (`WALL_DAMAGE_*`). Nine archers would break a wall faster than a catapult.
  All of it is decided in one place, `TKMHouseWall.AddDamage`, by the kind of the attacker. Projectiles know nothing about walls.
- **In front of a piece there is room for one man**, because soldiers only hit a house from the tile beside it. So a group that is sent against one
  piece spreads: every man looks for a piece near the ordered one, at most 10 tiles away (`WALL_ATTACK_RADIUS`), where there is room and nobody of his
  group (`TKMTaskAttackHouse.FindPieceOfWall`). The ordered piece comes first. That works the same at gates, at corners, for riders and next to another
  group. When somebody else is faster he looks again.
- Who finds no room waits near the wall and takes over when a man in front of it falls, or a piece.
- **Machines** all shoot at the same piece, so they break one after the other. Archers in their group come along and shoot at whoever shows himself.
- **Archers alone can't be sent against a wall**: `OrderAttackHouse` does nothing, there is no sword as cursor and a click makes the sound for "not
  possible". Whoever gives orders to a group can ask `TKMUnitGroup.CanDamageWalls` first.
- **Shooters let others pass.** Archers and machines stop as soon as their target is in range, which can be right in a breach, and nobody can push a man
  who is locked in an action. So where there are walls they are not locked while they reload after a shot at a house (`TKMTaskAttackHouse.Execute`).
  Before that a single archer kept 24 men out of a breach until the house had fallen. How fast they shoot stays the same. Who was pushed out of range
  meanwhile goes back, five times at most until his next shot (`GO_BACK_TRIES`). Without that a third of 24 crossbowmen had stopped after 2.5 minutes,
  on every map with a wall, also far away from it.
- **When the ordered piece has fallen, the group stops there**, as after a house. Only pieces that are already broken by half are finished.
- **Repair** is that of every house, 5 health per blow and without stones: a piece with 1 health left is whole again after 34 seconds. But only one
  labourer works on a piece, and **nobody within 10 seconds after a hit** (`WALL_REPAIR_DELAY`, `LastHitTick`). A labourer mends faster than one
  catapult breaks, so he could hold a wall for ever. With labourers behind it a piece now falls as fast as without, also against a single man.
- **Nobody gets locked out by a repair** (`TKMHouseWall.FindRepairSpot`). The labourer works from the side of the wall on which he is, that is every tile
  to which he gets while all gates are shut. In a corner, or beside a house, he stands at an angle to the piece. Some pieces can only be reached from
  the other side, for example behind a house or in the outer layer of a double wall. For those he goes out through a gate, but only when for 2 minutes
  no piece of the player was hit and no enemy came near any of his gates (`WALL_SIEGE_TIME`). He comes back afterwards, or at once when an enemy comes.
  He never works in a gate, because it could not shut then.
- For a wall the usual rules did not work: labourers only took a repair when they could walk to the tile below the house, which is often the next piece
  (`TKMRepairList.FindBestJob`, `TKMHandConstructions.GetBestWorkerForWall`), and stopped after 5 blows when there was no other tile to go to.
- **Other houses can be part of a wall**, for example a watchtower. Labourers also build and repair them from their own side as long as there is a tile for them
  (`TKMUnitWorker.PickRandomSpot`). Before that they ran through the gate after every 5 blows, and it took twice as long.

## Soldiers of the player at a gate

Casey's rules, 26 Dec 2026: an order is never silently forgotten, and nobody runs round to another gate. `TKMUnitGroup.CheckGate` and `StopsAtGate` look
after that, for the groups of human players and only when there are walls.

- **The own gate shuts in front of them: they wait there, and go on with their order as soon as it opens**, to walk, to attack a house or to attack
  soldiers. The same at the gate of an ally, and when the order comes while the gate is shut. They stand before it, up to 6 tiles away, until it is open.
  Who is out already goes on alone. When there is another way, or the enemies they are after have come in, they don't wait any longer.
- **The gate of an enemy shuts in front of them: all of them stop before it**, 6 tiles away, where the towers behind the wall don't reach them, and have
  no order any more. The player decides what to do next. When the flag bearer has got in, those inside go on.
- **An open gate of an enemy is no way for them** when there is one without a gate that is at most 100 tiles longer: it would shut. The group finds that
  out once, when it gets the order (`LookForWayAround`). When every man looked for himself, the tick of the order took up to 160 ms instead of 60.
- **Who is attacked by hand defends himself first**, and carries on with the order after that.
- **Whoever is sent against a wall looks for room on his own side of it.** As long as another gate was open there was also room behind the wall, and some
  ran there through it (`TKMHouseWall.HasRoomFor`, and `palAvoidAsUnwalkable` in `KM_PathFinding.pas`).
- A new order takes the place of the one that waits.

## Computer opponents

A computer player's attack must not end at a wall, and one rider before his gate must not lock his army in. `TKMUnitGroup.CheckObstacle` looks after
both. It runs for his groups that have the order to attack a house or soldiers, or to walk somewhere for an attack, and only when there are walls.

**Walls of his enemies**

- **A way around comes first, unless it is more than 100 tiles longer.** They only look for a wall when one of them can't get to the target, or walks such
  a long way (`HasShortWay`). Then `TKMPathFindingBreach` finds the way on which the fewest pieces have to fall. One piece counts like 100 tiles
  (`AVOID_WALL_PENALTY` in `KM_PathFinding.pas`), the time that one man needs for it. That holds at every gate, also for a group that comes later, and it
  is asked again when a piece has fallen and every 300 ticks. Before that an army left the only gate for a breach at the other end of the map.
- **An open gate counts as a wall**, because it shuts as soon as soldiers come near. Otherwise an army would run from one gate to the next and back. If
  there is a way without a gate, at most 100 tiles longer, the group takes it and keeps away from gates for 300 ticks. If not, it breaks the gate. Only
  a gate that is held open is a way like any other.
- **One man per piece**, on the pieces up to 5 tiles away from the first one on their way that he reaches within 20 steps from where they wait
  (`OBSTACLE_SHORT_WALK`). A piece can be close by and still 80 tiles to walk, behind rocks. Who finds none waits 6 tiles before the wall.
- **Archers wait there, too**, because they can't harm a wall, and shoot at everybody they see from there. When for 300 ticks there was nobody left in
  the attack who can break it (`OBSTACLE_PATIENCE`), they give up and go home. Before that they stood there for the rest of the game.
- **Siege machines** shoot at a piece beside the soldiers, because their rocks would hit them. They help even when they could shoot at their own target.
  After a fight with soldiers before the wall they go on with the attack, as long as they are closer to it than to their camp. The attack is where the
  soldiers stand at a wall, not only at the house far behind it (`GetDistanceToAttack` in `ai/KM_AIGeneral.pas`).
- **As soon as there is a way they go on with their order**, also when a piece fell somewhere else. Archers and machines let the soldiers go in before
  them. They stop as soon as they can shoot, often right behind the breach, and then nobody got through it any more. Meanwhile, as long as soldiers queue
  before the breach, the machines widen it.
- **Enemies behind the wall don't distract them**, neither those they see (`CheckForEnemyPassingBy`) nor archers who shoot over it (`IsBehindObstacle`,
  asked by `UnitAttackNotification`). Soldiers go for everybody who shoots at them if there is a way. With one more gate far away there always was one,
  and they ran to and fro between the gates and never broke a piece. Who is attacked by hand defends himself.

**His own gate** (the sally)

- When it is shut because enemies are near, **it opens for soldiers who want to attack**, his own and those of an ally who is a computer player, too. The
  first one has to be within 10 tiles. Then all pieces of the gate stay open for 100 ticks (`SallyUntilTick`), and longer as long as others follow.
- Not for guards on the way to their post, new soldiers, serfs and hungry people. Siege machines don't ask either: they are not sent out while the gate
  is shut, and those that are on their way go out together with the soldiers.
- **The gate of a human player never opens by itself**, not for his ally either.

**When his wall is attacked** his soldiers do what they do for a house: groups at a post near by go for the attackers, through the gate, which opens for
them. Archers shoot over the wall. Then all go back to their posts. No soldiers are kept for the wall only.

**Closed in by the player:** when his walls cut a computer player's town in two, the game goes on as it does for the player himself. Nothing is brought
or built across, and who can't get to an inn starves. After 75 minutes with a closed ring around every store player 3 of TSK 12 has made 763 wares
instead of 4152 and lost 228 people, player 2 of TSK 15 has made 1366 instead of 4531. The ticks take as long as before. His soldiers don't care about
the ring until an attack has to go through it.

**The newer AI** gives its groups no new order while they deal with a wall (`KM_ArmyAttackNew.pas`), and attacks towns that are closed, too
(`KM_NavMeshArmyVectorField.pas`). No mission with walls uses it.

| Constant | Value | File |
|---|---|---|
| `AVOID_WALL_PENALTY` | 100 tiles | `pathfinding/KM_PathFinding.pas` |
| `OBSTACLE_TILES` | the 11x11 tiles around a piece belong to one breach | `units/KM_UnitGroup.pas` |
| `OBSTACLE_WAIT_DISTANCE`, `_RADIUS` | who has nothing to do waits 6 tiles before the wall, up to 8 tiles around that place | `units/KM_UnitGroup.pas` |
| `OBSTACLE_SEARCH_PACE` | 300 ticks until a group asks again for the best way | `units/KM_UnitGroup.pas` |
| `OBSTACLE_LONG_WAY` | a detour of 100 tiles is too long, like `AVOID_WALL_PENALTY` | `units/KM_UnitGroup.pas` |
| `OBSTACLE_SHORT_WALK` | 20 steps from the place to wait to a piece | `units/KM_UnitGroup.pas` |
| `OBSTACLE_PATIENCE` | 300 ticks for which archers wait without anybody who can break the wall | `units/KM_UnitGroup.pas` |
| `SALLY_DISTANCE`, `SALLY_TIME` | 10 tiles, 100 ticks | `units/KM_UnitGroup.pas` |

What must stay true:

- **One search per tick**, for all groups together (`TKMPathFindingBreach.LastTick`). It can go over the whole map, 3 to 6 ms with 256x256 tiles. Who has
  to wait for his turn comes in the next tick.
- `TKMHouseWall.IsBarrier` and `IsSallyGate` say for whom a tile is a wall that he can break, or a gate of his side that opens: at once for the soldiers of
  a computer player, when the enemies are gone for those of the player. The path finder and the groups ask both.
- **Only stop a man who is idle.** One who walks is between two tiles, and the game ends with an error when he gets a new action there. He gets an order.
- **A group that is at a wall gets looked after until it goes on**, also when that was the last wall on the map and `WallCount` is 0 again.
- Saved with the group: the piece, the place to wait, the number of pieces on the map, the tick of the next search, the one in which there was last
  somebody who can break the wall, and whether there is a way around the gates of enemies. The breach finder has no cache, that of `TKMPathFinding` is in
  the saved game.

Measured on 26 Dec 2026 (Mac with M4, busy with other work): ten groups with 120 men before a wall of 255 pieces on the largest map take 0.09 to 0.20 ms
per tick, 0.07 to 0.10 without the wall; the slowest tick 6 to 16 ms, that is a search. With 120 archers behind the wall it is the same. In the tick of
the order all men look for their own way, as before: 32 to 47 ms, only 10 to 23 when the wall is closed. Nine sword fighters who come from 17 tiles away
are through the wall after 1073 ticks. When the target is close behind the breach, 24 soldiers have gone in 309 ticks after the first piece fell. An army
of 36 is out of its own gate after 736 ticks although a rider waits before it, and in TSK 15 87 men go through the gate of their ally in 1464.

The tests are in `android/pascal/KM_AndroidWallAITests.pas`, their names begin with "walls computer": all of the above on small maps, saves every 100 ticks
of an attack that begins at the own gate and ends behind the wall of the enemy, and 20 games in which walls fall and come back, gates are switched and
groups get orders at random. In six real missions there is a closed wall around the town of the player, and all attacks come at once: no group may stand
around for more than 1200 ticks, and the town has to lose houses. Without `CheckObstacle` 19 of the 23 fail.

To see it: `ios/play_mac.sh <dir> start "scene walls war"`.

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
| Wares delivered | 1978 (1975) | 12980 (13014) | 13424 (13358) | 1874 (1842) |
| Weapons made | none | 1639 (1632) | 1741 (1736) | 234 (227) |
| Soldiers trained | 116 (116) | 170 (170) | 116 (116) | 72 (72) |
| Citizens lost | 1.0 (0.7) | 7 (8) | 6 (6) | 0.5 (0.3) |
| First army leaves after | 85 to 91 min (89 to 91) | 108 to 119 (108 to 125) | 115 to 116 (115 to 116) | 283 and 358 min (329 and 341) |
| Its last man is outside after | 53 s (54) | 95 s (80) | 63 s (81) | 74 s (67) |

The castle of TSK 20 only attacks when 70 men are free, so its last two numbers are from two longer games and from an army that was put there, before
the other parts of the walls came in.

**Soldiers of the player before a gate** keep it shut. 12 riders before every gate for 100 minutes, replaced when they fell, 3 seeds:

- The work inside goes on, and the wall protects it. The town of TSK 12 delivered 2318 wares by the end of the siege (2345 without the wall) and lost
  11 citizens instead of 158. The stronghold of TSK 18 made 1203 weapons instead of 535. 3 seconds after the last rider was gone the gates were open, and
  goods went through again.
- **Armies that want to attack need gates that open for them.** Without that 12 armies of 10 to 57 men waited inside in TSK 15 (3 games), none of them
  destroyed a house, and some still stood there 5 minutes after the gate was open again, because they had dropped their task but not their order. Now the
  gate opens, and they fight the riders: 5 of 10 armies of 50 men (10 seeds) got to the player and destroyed up to 25 houses, although every rider was
  replaced within 10 seconds. The other armies were used up before the gate.

**The player can take every town, with and without siege weapons.** Averages of 16 seeds of the test `walls towns taken`, 5 without the wall: 96 sword
fighters and 48 crossbowmen, filled up when half of them have fallen, from the first order until the stores, schools, barracks and soldiers of the town are
gone. Its neighbours have no soldiers, except for hand 2 behind the fort of TSK 15:

| Time and own soldiers lost | No wall | With swords | And 3 catapults | First piece falls |
|---|---|---|---|---|
| TSK 12 | 2:48, 50 | 5:02, 74 | 3:50, 60 | with catapults after 24 s |
| TSK 15, the fort | 4:35, 137 | 4:29, 105 | 4:33, 123 | 68 s |
| TSK 18, with 99 soldiers before the wall | 9:59, 161 | 17:34, 249 | 14:05, 220 | 130 s |
| TSK 20 | 3:07, 87 | 4:35, 86 | 3:27, 78 | 55 s |

- With swords the player often gets in without breaking a piece: when soldiers of the town come out, and while one of them stands in the gate, it stays open. It
  was like that in 9 of the 16 games in TSK 12 and in TSK 15, and in 2 in TSK 20.
- **TSK 18 costs machines**: crossbowmen stand on the rocks beside the entrance and hit every catapult that comes close enough to the wall. 11 were lost per
  game; three alone die within 25 seconds. Soldiers have to go first, or many machines at once.
- A breach of one piece is a trap, because everybody goes in one by one. With three pieces the army gets in.

`only:walls towns` checks all this (`android/pascal/KM_AndroidWallTownTests.pas`): the pieces, closed and joined, saves, the replay, the map editor, somebody on
the line, work and a large attack with and without the wall, riders before the gates, repair, and the player who takes all four towns.

## Everything together

Eight games that need all parts at once (`android/pascal/KM_AndroidWallTogetherTests.pas`). Each is played as it is, then as a replay, then from every save
that was made on the way, one of them in the tick that matters. Every tick has to end with the same units, houses and random number.

| `only:walls together ...` | What happens |
|---|---|
| `sally` | TSK 15: riders of the player keep the gate of the fort shut. When the army behind it gets the order to attack, the gate opens after 63 ticks, 81 soldiers go out past the riders, and it shuts behind them |
| `breach` | A computer player attacks a store behind a wall. His catapults and ballistas shoot 21 times at soldiers before the wall, once at the wall and 5 times at the store, which falls after 2028 ticks |
| `machines` | The same with archers instead of swords, so only the machines can break the wall: 8, 13 and 22 shots, the store falls after 2710 ticks |
| `TSK 12`, `15`, `18`, `20` | Catapults of the player open the wall of the town, 3 pieces wide. The first piece falls after 248, 753, 645 and 562 ticks, and 24 sword fighters have got in after 2640, 1558, 3387 and 1597. 12 catapults in TSK 18, 3 in the others |
| `repair` | Labourers repair one side of a town while 12 axe fighters break the other one, for 875 ticks at the same time. In the end the attackers are dead and all 56 pieces whole |

**Whole missions**, 3 hours of game time each: the four towns with and without their wall (48 games), the same with riders of the player before every gate
(12), and the missions 11, 12, 14, 15, 16, 18 and 20 with a closed wall around the town of the player, 6 tiles from his houses, 48 soldiers and 4 towers
behind it and all attacks that the missions have (28). No game crashed, nobody was ever inside a wall, and nobody stood before one without a reason.
They also showed what small tests did not:

- **A single archer held up an army** in a breach (see "Shooters let others pass"). The time that soldiers spend in jams near the wall is 29% shorter now, in
  TSK 12, 14, 15 and 16 it is 55 to 86%, and the computer players destroy 13% more houses.
- **What is left are queues.** A hundred men need 132 seconds through a hole of one tile, 90 through one of two, and a third does not make it faster. It
  did not help that soldiers finish the pieces beside the hole first: the player lost 75% more wall, and the jams stayed.
- **A labourer waited for ever** between idle people, and **a serf without work kept a gate open** for the enemy. In towns with many people somebody idle
  stands in a gate up to 0.9% of the time.

After the corrections for soldiers and computer players 21 games with a wall around the town of the player were played again with the same seeds. Before and
now: 125 and 128 attacks, 27 and 23 of them held off at the wall, 48 and 33 houses and 4061 and 4109 soldiers lost by the player. No group of a computer
player stood around for 1200 ticks. In 8 more games the player attacked, too. No game crashed.

## Checks

`ios/selftest_mac.sh <out dir> walls` plays small games on an empty map in the place of TSK 11 (`android/pascal/KM_AndroidWallTests.pas`): twelve pieces
with exactly the stones they cost, a gate on the road and deliveries through it, an enemy before the gate, a serf without work in it, the switch, a
closed ring, somebody on the tile, a crowd around it, the edges of the map, the limit, where walls can be, saves in every phase of the building task, a
replay, and a player who draws, removes and switches at random for 36,000 ticks. Then the missions 11 to 20 with walls of all players strewn over the map. After every tick it checks that nobody
is inside a wall and that the terrain and the houses agree about the walls, now and then also that the terrain knows which places are connected. The
usual test (194 items) fails when a player can build walls in the wrong mission, or when a mission no longer ends like before.

The people around a wall that is being built (`android/pascal/KM_AndroidWallBuilderTests.pas`, names with "walls builders"): 40 rings, 38 passes, the bridge of
TSK 12, 13 rings around the store in TSK 14, 16 and 18, and walls of several rows, all with other random numbers. In the end every piece has to stand, and nobody
may be shut out or still wait for something. Then the school of TSK 14 with too few stones for the wall, the last gate with the quarry outside, the eraser and
an entrance in every phase of the work, a tower in the wall, people outside before the last gap is closed, a piece between two gates, a road between two
walls, a woodcutter beside planned walls, enemies, a shut gate, and a watchtower of the enemy beside the only way. And 8 games with lines, blocks and rings at
random between rocks and houses, because those found what nobody had thought of.

The controls have tests of their own (`android/pascal/KM_AndroidWallToolTests.pas`), which touch and click like the player does: lines in all directions,
over the sidebar and beside the map, two fingers with every kind of tool and in the map editor, the eraser, the top of a wall, taps all over a breach of
one tile, drawing on at a finished wall, the limit, every reason, the panel, the length of the words, a replay, and lines at random.

Attacks and repair (`android/pascal/KM_AndroidWallCombatTests.pas`): every kind of soldier, towers, own shots and scripts against one piece, the times
above, groups at a long and a short wall, at a gate, inside and outside of a corner, beside other groups and together with archers, a gate that is hit
while its switch goes on and off, a town that is repaired from inside, pieces that can only be repaired from outside, labourers against attackers,
19 saves of one siege, a replay, two players who attack, repair and build at random, and the missions 11 to 20 with walls around every group. 160 men at
a wall of 300 pieces take 0.2 ms more per tick, the slowest tick about 10 ms (Mac with M4).

Orders and gates (`android/pascal/KM_AndroidWallOrderTests.pas`): 36 games in which a rider keeps the player's gate shut for a while, with sword fighters,
knights, crossbowmen and catapults, each with orders to walk, to attack a house and to attack soldiers, with a second gate, and with a gate that was shut
before the order. All of them carry it out at most 51 seconds after the rider has left. Half of a group outside when the gate shuts, with a save. 12 games
before a town of the enemy with two gates, with and without a breach, a target that falls in that moment, and the stronghold of TSK 18. Archers and machines
at a house do as much damage with walls on the map as without. Somebody idle in the middle of a thick gate.

More tests go into units of their own: `AddTest` in the initialization, and the name of the unit in `android/pascal/kamcore.lpr`.

To see them: `ios/play_mac.sh <dir> start "scene walls"`, and `"scene wall attack"` with an enemy fort and soldiers of every kind before it.

## Left out on purpose

Walking and shooting on top of a wall, stairs, diagonal pieces, palisades of wood. A tool in the map editor and functions for scripts. Breaking the
castles of the maps. Computer players who build walls or put up fallen pieces again. Groups of a human player who break a wall in their way by themselves.
Soldiers of a computer player who break out when the breach is closed behind them: on their way home they stay where they are until the next attack.
