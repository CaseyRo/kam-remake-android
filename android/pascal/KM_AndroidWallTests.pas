unit KM_AndroidWallTests;
{$I KaM_Remake.inc}
// The mode "walls" of the self-test (KM_AndroidSelfTest): walls and gates against Docs/walls.md
interface

const
  WALL_TESTS: array [0..9] of string = (
    'building', 'gate', 'enemy at the gate', 'switch of the gate', 'ring', 'somebody on the tile', 'limit', 'where',
    'save and load', 'replay');

procedure RunWallTest(aIndex: Integer);

// A town with walls and gates, to play and to take pictures
procedure StartWallScene;

implementation
uses
  Math, StrUtils, SysUtils,
  KM_AndroidSelfTest, KM_Defaults, KM_Game, KM_GameApp, KM_GameInputProcess, KM_GameTypes, KM_Hand, KM_HandsCollection, KM_HandTypes,
  KM_Houses, KM_HouseWall, KM_Points, KM_ResHouses, KM_ResMapElements, KM_ResTypes, KM_Resource, KM_Terrain,
  KM_UnitGroup, KM_UnitGroupTypes, KM_Units, KM_UnitTaskBuild;

const
  // The town of the tests: a road with a store at its western end
  ROAD_Y = 21;
  ROAD_LEFT = 12;
  ROAD_RIGHT = 40;
  STORE_X = 16;


function Tick: Integer;
begin
  Result := gGame.Params.Tick;
end;


// Plays on, and checks after every tick what always has to be true: nobody is inside a wall, and the terrain and the houses agree about the walls
procedure PlayOn(aTicks: Integer = 1);
var
  T, I, K, cnt: Integer;
  H: TKMHouse;
  U: TKMUnit;
begin
  for T := 1 to aTicks do
  begin
    TestPlay(1);
    cnt := 0;
    for I := 0 to gHands.Count - 1 do
    begin
      for K := 0 to gHands[I].Houses.Count - 1 do
      begin
        H := gHands[I].Houses[K];
        if (H.HouseType <> htWall) or H.IsDestroyed then Continue;
        Inc(cnt);
        Check(gTerrain.TileHasWall(H.Position.X, H.Position.Y), 'tick %d: the terrain knows nothing of the wall at %s', [Tick, H.Position.ToString]);
        Check(gTerrain.CheckPassability(H.Position, tpWalk) <> TKMHouseWall(H).IsShut, 'tick %d: the wall at %s is %s, but the way is %s',
              [Tick, H.Position.ToString, IfThen(TKMHouseWall(H).IsShut, 'shut', 'open'), IfThen(TKMHouseWall(H).IsShut, 'free', 'blocked')]);
      end;
      for K := 0 to gHands[I].Units.Count - 1 do
      begin
        U := gHands[I].Units[K];
        if not U.IsDeadOrDying and U.Visible then
          Check((gTerrain.Land^[U.Position.Y, U.Position.X].TileLock <> tlWall) and (gTerrain.Land^[U.PositionNext.Y, U.PositionNext.X].TileLock <> tlWall),
                'tick %d: somebody is inside the wall at %s', [Tick, U.Position.ToString]);
      end;
    end;
    Check(cnt = gTerrain.WallCount, 'tick %d: %d pieces of wall, the terrain counts %d', [Tick, cnt, gTerrain.WallCount]);
  end;
end;


// A store with stones, a road, labourers and serfs
function AddTown(aStones, aLabourers, aSerfs: Integer): TKMHouse;
var
  I: Integer;
begin
  Result := gHands[0].AddHouse(htStore, STORE_X, ROAD_Y - 1, False);
  Result.WareAddToIn(wtStone, aStones);
  for I := ROAD_LEFT to ROAD_RIGHT do
    gHands[0].AddRoad(KMPoint(I, ROAD_Y));
  for I := 1 to aLabourers do
    gHands[0].AddUnit(utBuilder, KMPoint(STORE_X + I, ROAD_Y + 2));
  for I := 1 to aSerfs do
    gHands[0].AddUnit(utSerf, KMPoint(STORE_X + I, ROAD_Y));
  PlayOn; // Before the first tick the orders of the player would have to wait
end;


// As if the player drew this line
procedure PlanWalls(aX1, aY1, aX2, aY2: Integer);
var
  X, Y: Integer;
begin
  for Y := aY1 to aY2 do
    for X := aX1 to aX2 do
      gGame.GameInputProcess.CmdBuild(gicBuildToggleFieldPlan, KMPoint(X, Y), ftWall);
end;


// The same line, but finished
procedure AddWalls(aHand, aX1, aY1, aX2, aY2: Integer);
var
  X, Y: Integer;
begin
  for Y := aY1 to aY2 do
    for X := aX1 to aX2 do
      gHands[aHand].AddHouse(htWall, X, Y, False);
end;


function WallAt(aX, aY: Integer): TKMHouseWall;
var
  H: TKMHouse;
begin
  H := gHands.HousesHitTest(aX, aY);
  Check((H <> nil) and (H.HouseType = htWall), 'tick %d: no wall at %d:%d', [Tick, aX, aY]);
  Result := TKMHouseWall(H);
end;


function PlanCount: Integer;
begin
  Result := gHands[0].Constructions.FieldworksList.FieldCount(ftWall);
end;


// Until the first player has this many pieces
procedure WaitForWalls(aCount: Integer);
const
  MAX_TICKS_PER_PIECE = 1500;
var
  start: Integer;
begin
  start := Tick;
  while gHands[0].Stats.GetHouseQty(htWall) < aCount do
  begin
    Check(Tick - start < MAX_TICKS_PER_PIECE * aCount, '%d pieces of wall after %d ticks, %d planned, %d stones left',
          [gHands[0].Stats.GetHouseQty(htWall), Tick - start, PlanCount, CountWare(gHands[0], wtStone)]);
    PlayOn;
  end;
end;


function AddSoldier(aHand, aX, aY: Integer): TKMUnitGroup;
begin
  Result := gHands[aHand].AddUnitGroup(utMilitia, KMPoint(aX, aY), dirS, 1, 1);
end;


procedure WalkTo(aGroup: TKMUnitGroup; aX, aY: Integer);
const
  MAX_TICKS = 1000;
var
  start: Integer;
begin
  aGroup.OrderWalk(KMPoint(aX, aY), True, wtokPlayerOrder);
  start := Tick;
  while aGroup.FlagBearer.Position <> KMPoint(aX, aY) do
  begin
    Check(Tick - start < MAX_TICKS, 'the soldier stays at %s on his way to %d:%d', [aGroup.FlagBearer.Position.ToString, aX, aY]);
    PlayOn;
  end;
end;


function CanWalk(const aFrom, aTo: TKMPoint): Boolean;
begin
  Result := gTerrain.RouteCanBeMade(aFrom, aTo, tpWalk);
end;


// Twelve pieces in the shape of an L, with exactly the stones they cost
procedure WallsBuilding;
const
  PIECES = 12;
  LABOURERS = 3;
  SERFS = 3;
var
  I: Integer;
  store: TKMHouse;
begin
  StartArena;
  store := AddTown(PIECES * WALL_STONE_COST, LABOURERS, SERFS);
  PlanWalls(26, 24, 31, 24);
  PlanWalls(31, 25, 31, 30);
  Check(PlanCount = PIECES, '%d plans', [PlanCount]);
  WaitForWalls(PIECES);
  TestMeasure('%d pieces by %d labourers and %d serfs after %d ticks', [PIECES, LABOURERS, SERFS, Tick]);
  Check((PlanCount = 0) and (CountWare(gHands[0], wtStone) = 0), '%d plans and %d stones left', [PlanCount, CountWare(gHands[0], wtStone)]);

  for I := 0 to gHands[0].Houses.Count - 1 do
    if gHands[0].Houses[I].HouseType = htWall then
      Check(TKMHouseWall(gHands[0].Houses[I]).IsShut and gHands[0].Houses[I].IsComplete and (gHands[0].Houses[I].GetHealth = WALL_HEALTH),
            'the wall at %s is not whole', [gHands[0].Houses[I].Position.ToString]);

  PlayOn(200);
  Check((CountUnits(gHands[0], utBuilder) = LABOURERS) and (CountUnits(gHands[0], utSerf) = SERFS), 'somebody died', []);
  for I := 0 to gHands[0].Units.Count - 1 do
    Check(CanWalk(gHands[0].Units[I].Position, store.PointBelowEntrance), 'somebody at %s is cut off', [gHands[0].Units[I].Position.ToString]);
end;


// Where the line crosses the own road there is a gate, and the town works through it as before
procedure WallsGate;
const
  WALL_X = 24;
  BREAD = 5;
var
  I, Y, start: Integer;
  passed: Boolean;
  store, inn: TKMHouse;
begin
  StartArena;
  store := AddTown(50, 2, 2);
  inn := gHands[0].AddHouse(htInn, 32, ROAD_Y - 1, False);
  PlanWalls(WALL_X, ROAD_Y - 4, WALL_X, ROAD_Y + 4);
  WaitForWalls(9);
  for I := 0 to gHands[0].Units.Count - 1 do
    Check((gHands[0].Units[I].UnitType <> utBuilder) or (gHands[0].Units[I].Position.X < WALL_X), 'a labourer is not on the side of the store', []);
  for Y := ROAD_Y - 4 to ROAD_Y + 4 do
    Check((WallAt(WALL_X, Y).IsGate = (Y = ROAD_Y)) and (WallAt(WALL_X, Y).IsShut = (Y <> ROAD_Y)), 'wrong kind of wall at %d:%d', [WALL_X, Y]);
  Check(gTerrain.TileHasRoad(WALL_X, ROAD_Y), 'no road in the gate', []);
  Check(gTerrain.GetRoadConnectID(KMPoint(WALL_X - 1, ROAD_Y)) = gTerrain.GetRoadConnectID(KMPoint(WALL_X + 1, ROAD_Y)), 'the road is cut', []);

  start := Tick;
  passed := False;
  store.WareAddToIn(wtBread, BREAD);
  while inn.CheckWareIn(wtBread) < BREAD do
  begin
    Check(Tick - start < 3000, '%d bread in the inn behind the gate', [inn.CheckWareIn(wtBread)]);
    PlayOn;
    passed := passed or (gTerrain.Land^[ROAD_Y, WALL_X].IsUnit <> nil);
  end;
  Check(passed, 'the bread did not go through the gate', []);
  TestMeasure('9 pieces with a gate on the road; %d bread through the gate in %d ticks', [BREAD, Tick - start]);
end;


// Shut by an enemy soldier at 5 tiles, but not on somebody in the gate, and open again when he is gone
procedure WallsEnemy;
const
  WALL_X = 24;
  EAST = 36;
var
  start, seen: Integer;
  gate: TKMHouseWall;
  guard, enemy: TKMUnitGroup;
begin
  StartArena;
  AddTown(0, 0, 0);
  AddWalls(0, WALL_X, ROAD_Y - 4, WALL_X, ROAD_Y + 4);
  gate := WallAt(WALL_X, ROAD_Y);
  guard := AddSoldier(0, WALL_X, ROAD_Y);
  enemy := AddSoldier(1, EAST, ROAD_Y);
  gHands[1].AddUnit(utSerf, KMPoint(WALL_X + 2, ROAD_Y));
  PlayOn(100);
  Check(not gate.IsShut, 'the gate shuts because of a serf', []);

  WalkTo(enemy, WALL_X + GATE_GUARD_RADIUS, ROAD_Y);
  PlayOn(100);
  Check(not gate.IsShut, 'the gate shuts on somebody', []);

  start := Tick;
  guard.OrderWalk(KMPoint(WALL_X - 4, ROAD_Y), True, wtokPlayerOrder);
  while not gate.IsShut do
  begin
    Check(Tick - start < 50, 'the gate stays open', []);
    PlayOn;
  end;
  TestMeasure('shut %d ticks after the soldier in it got the order to leave', [Tick - start]);
  Check(gTerrain.GetRoadConnectID(KMPoint(WALL_X - 1, ROAD_Y)) <> gTerrain.GetRoadConnectID(KMPoint(WALL_X + 1, ROAD_Y)), 'the road is not cut', []);
  PlayOn(200);
  Check(gate.IsShut, 'the gate opened for the enemy', []);

  enemy.OrderWalk(KMPoint(EAST, ROAD_Y), True, wtokPlayerOrder);
  seen := Tick;
  while gate.IsShut do
  begin
    if KMLength(enemy.FlagBearer.Position, gate.Position) <= GATE_GUARD_RADIUS then
      seen := Tick;
    Check(Tick - seen < 2 * GATE_OPEN_DELAY, 'the gate stays shut', []);
    PlayOn;
  end;
  TestMeasure('open %d ticks after the enemy left', [Tick - seen]);
  Check(Abs(Tick - seen - GATE_OPEN_DELAY) <= 10, 'should be %d', [GATE_OPEN_DELAY]);
  Check(gTerrain.GetRoadConnectID(KMPoint(WALL_X - 1, ROAD_Y)) = gTerrain.GetRoadConnectID(KMPoint(WALL_X + 1, ROAD_Y)), 'the road is still cut', []);

  // An ally may come near, until he is one no more
  gHands[0].Alliances[1] := atAlly;
  gHands[1].Alliances[0] := atAlly;
  WalkTo(enemy, WALL_X + 1, ROAD_Y);
  PlayOn(20);
  Check(not gate.IsShut, 'the gate shuts because of an ally', []);
  gHands[0].Alliances[1] := atEnemy;
  gHands[1].Alliances[0] := atEnemy;
  PlayOn(20);
  Check(gate.IsShut, 'the gate is open for a former ally', []);
end;


// Kept shut with nobody around, held open with the enemy in front of it
procedure WallsSwitch;
const
  WALL_X = 24;
  DELAY = 20; // What the player clicks counts after 10 ticks, and the gate looks every 5
var
  I: Integer;
  gate: TKMHouseWall;
begin
  StartArena;
  AddTown(0, 0, 0);
  AddWalls(0, WALL_X, ROAD_Y - 4, WALL_X, ROAD_Y + 4);
  gate := WallAt(WALL_X, ROAD_Y);
  Check(gate.AllowDeliveryModeChange and not WallAt(WALL_X, ROAD_Y - 1).AllowDeliveryModeChange, 'only the gate should have a switch', []);

  gGame.GameInputProcess.CmdHouse(gicHouseDeliveryModeNext, gate);
  PlayOn(DELAY);
  for I := 1 to 200 do
  begin
    Check((gate.DeliveryMode = dmClosed) and gate.IsShut, 'the gate does not stay shut', []);
    PlayOn;
  end;

  AddSoldier(1, WALL_X + 2, ROAD_Y);
  gGame.GameInputProcess.CmdHouse(gicHouseDeliveryModeNext, gate);
  PlayOn(DELAY);
  for I := 1 to 200 do
  begin
    Check((gate.DeliveryMode = dmTakeOut) and not gate.IsShut, 'the gate does not stay open', []);
    PlayOn;
  end;

  gGame.GameInputProcess.CmdHouse(gicHouseDeliveryModeNext, gate);
  PlayOn(DELAY);
  Check((gate.DeliveryMode = dmDelivery) and gate.IsShut, 'the gate does not look after itself again', []);
  TestMeasure('kept shut, held open and automatic again', []);
end;


// A ring has no way out, also where it ends on ground on which there can be no road. One piece less, and there is one
procedure WallsRing;
const
  // 5x5 tiles, so 16 pieces around 3x3 tiles
  X1 = 30;
  X2 = X1 + 4;
  Y1 = 30;
  Y2 = Y1 + 4;
  GAP: TKMPoint = (X: X1; Y: Y1 + 2);
var
  tile: Integer;
  outside, piece: TKMPoint;
  prisoner: TKMUnitGroup;
begin
  StartArena;
  outside := AddTown(2 * WALL_STONE_COST, 1, 1).PointBelowEntrance;
  prisoner := AddSoldier(0, X1 + 2, Y1 + 2);
  AddWalls(0, X1, Y1, X2, Y1);
  AddWalls(0, X1, Y2, X2, Y2);
  AddWalls(0, X2, Y1 + 1, X2, Y2 - 1);
  AddWalls(0, X1, Y1 + 1, X1, Y1 + 1);
  AddWalls(0, X1, Y2 - 1, X1, Y2 - 1);

  tile := 0;
  while not gRes.Tileset.TileIsWalkable(tile) or gRes.Tileset.TileIsRoadable(tile) do
    Inc(tile);
  Check(gTerrain.ScriptTrySetTile(GAP.X, GAP.Y, tile, 0), 'can''t put tile %d there', [tile]);
  Check(not gTerrain.CanAddField(GAP.X, GAP.Y, ftRoad), 'a road can be on tile %d', [tile]);
  Check(CanWalk(prisoner.FlagBearer.Position, outside), 'no way through the gap', []);

  PlanWalls(GAP.X, GAP.Y, GAP.X, GAP.Y);
  WaitForWalls(16);
  Check(not CanWalk(prisoner.FlagBearer.Position, outside), 'a way through the ring', []);
  PlayOn(100);
  Check(CanWalk(gHands[0].Units[0].Position, outside), 'the labourer is on the wrong side of the wall he built', []);
  prisoner.OrderWalk(outside, True, wtokPlayerOrder);
  PlayOn(300);
  Check(InRange(prisoner.FlagBearer.Position.X, X1 + 1, X2 - 1) and InRange(prisoner.FlagBearer.Position.Y, Y1 + 1, Y2 - 1), 'the soldier got out', []);

  piece := KMPoint(X2, Y1 + 2);
  gGame.GameInputProcess.CmdBuild(gicBuildRemoveHouse, piece);
  Check(CanWalk(prisoner.FlagBearer.Position, outside), 'no way where the wall was', []);
  PlayOn(10);
  Check(gHands[0].GetWallCount = 15, '%d pieces left', [gHands[0].GetWallCount]);
  Check(gTerrain.Land^[piece.Y, piece.X].Obj in [68, 69], 'no rubble', []);
  WalkTo(prisoner, outside.X, outside.Y);

  // Onto the rubble
  PlanWalls(piece.X, piece.Y, piece.X, piece.Y);
  WaitForWalls(16);
  TestMeasure('no way out of 16 pieces, one of them on tile %d without roads; out without one of them; built again on its rubble', [tile]);
end;


// The labourer sends somebody off the tile, and he does not finish the wall while somebody is still there
procedure WallsOccupiedTile;
const
  WALL: TKMPoint = (X: 24; Y: 25);
var
  start: Integer;
  soldier: TKMUnitGroup;
  serf: TKMUnit;
begin
  StartArena;
  AddTown(2 * WALL_STONE_COST, 1, 1);
  soldier := AddSoldier(0, WALL.X, WALL.Y);
  PlanWalls(WALL.X, WALL.Y, WALL.X, WALL.Y);
  WaitForWalls(1);
  Check(not soldier.IsDead, 'the soldier on the plan died', []);
  gGame.GameInputProcess.CmdBuild(gicBuildRemoveHouse, WALL);

  // As soon as the labourer steps off, nobody can come onto the tile anymore. So put somebody there
  PlanWalls(WALL.X, WALL.Y, WALL.X, WALL.Y);
  start := Tick;
  repeat
    Check(Tick - start < 2000, 'the labourer does not leave the tile', []);
    PlayOn;
  until (gTerrain.Land^[WALL.Y, WALL.X].TileLock = tlDigged) and (gTerrain.Land^[WALL.Y, WALL.X].IsUnit = nil);
  serf := gHands[0].AddUnit(utSerf, WALL, False);
  PlayOn(300);
  Check((gHands[0].Stats.GetHouseQty(htWall) = 0) and (serf.Position = WALL), 'the wall was finished around somebody', []);
  serf.Kill(HAND_NONE, False, False);
  start := Tick;
  WaitForWalls(1);
  TestMeasure('the wall stands %d ticks after the last one on its tile is gone', [Tick - start]);
end;


// Plans, building sites and walls count together, and one more is refused
procedure WallsLimit;
const
  ROWS = 10;
  PER_ROW = 30; // ROWS * PER_ROW = WALLS_MAX
  X1 = 20;
  Y1 = 25;
var
  I: Integer;

  procedure CheckCount(aCount: Integer);
  begin
    Check(gHands[0].GetWallCount = aCount, 'tick %d: %d pieces, should be %d', [Tick, gHands[0].GetWallCount, aCount]);
  end;

begin
  StartArena;
  AddTown(500, 6, 6);
  for I := 0 to ROWS - 1 do
    PlanWalls(X1, Y1 + 3 * I, X1 + PER_ROW - 1, Y1 + 3 * I);
  CheckCount(WALLS_MAX);
  PlanWalls(X1, Y1 + 1, X1, Y1 + 1);
  CheckCount(WALLS_MAX);

  // The same command again takes a plan away
  PlanWalls(X1, Y1, X1, Y1);
  CheckCount(WALLS_MAX - 1);
  PlanWalls(X1, Y1 + 1, X1, Y1 + 1);
  CheckCount(WALLS_MAX);

  while gHands[0].Stats.GetHouseQty(htWall) < 30 do
  begin
    Check(Tick < 10000, '%d pieces after %d ticks', [gHands[0].Stats.GetHouseQty(htWall), Tick]);
    PlayOn;
    CheckCount(WALLS_MAX);
  end;
  for I := gHands[0].Houses.Count - 1 downto 0 do
    if gHands[0].Houses[I].HouseType = htWall then
      gGame.GameInputProcess.CmdBuild(gicBuildRemoveHouse, gHands[0].Houses[I].Position);
  CheckCount(WALLS_MAX - 30);
  TestMeasure('%d planned, no more; always the same number while 30 were built, in %d ticks', [WALLS_MAX, Tick]);
end;


// In which missions and on which tiles. The usual test checks every other mission and map, see TKMSelfTest.FinishItem
procedure WallsWhere;
const
  FREE: TKMPoint = (X: 30; Y: 30);

  procedure CheckMission(aNumber: Integer; const aCommands, aScript: string; aAllowed: Boolean);
  begin
    StartMission(aNumber, aCommands, aScript);
    PlayOn;
    PlanWalls(FREE.X, FREE.Y, FREE.X, FREE.Y);
    Check(PlanCount = Ord(aAllowed), '%s with "%s%s": a wall should %sbe allowed',
          [IfThen(aNumber = NO_CAMPAIGN, 'a map', 'TSK ' + IntToStr(aNumber)), aCommands, aScript, IfThen(aAllowed, '', 'not ')]);
  end;

  procedure CheckTile(const aLoc: TKMPoint; aAllowed: Boolean; const aWhat: string);
  begin
    Check(gHands[0].CanAddFieldPlan(aLoc, ftWall) = aAllowed, 'a wall should %sbe allowed %s', [IfThen(aAllowed, '', 'not '), aWhat]);
  end;

  // A house plan with its entrance at this tile
  procedure CheckInn(aX, aY: Integer; aAllowed: Boolean; const aWhat: string);
  begin
    Check(gHands[0].CanAddHousePlan(KMPoint(aX, aY), htInn) = aAllowed, 'an inn should %sbe allowed %s', [IfThen(aAllowed, '', 'not '), aWhat]);
  end;

const
  TREE = 88;
var
  store: TKMHouse;
  door: TKMPoint;
begin
  CheckMission(NO_CAMPAIGN, '!RELEASE_ALL_HOUSES', '', False);
  CheckMission(NO_CAMPAIGN, '!RELEASE_HOUSE 30', '', False);
  CheckMission(SIEGE_MISSION - 1, '!RELEASE_ALL_HOUSES', '', False);
  CheckMission(SIEGE_MISSION, '', '', True);
  CheckMission(20, '', '', True);

  StartArena;
  store := AddTown(0, 0, 0);
  CheckTile(FREE, True, 'on a free tile');
  CheckTile(KMPoint(ROAD_RIGHT, ROAD_Y), True, 'on a road');
  CheckTile(store.PointBelowEntrance, False, 'in front of the store');
  CheckTile(KMPoint(store.PointBelowEntrance.X + 1, ROAD_Y), True, 'beside the way out of the store');
  CheckTile(store.Entrance, False, 'in the store');
  gHands[0].AddField(FREE, ftCorn);
  CheckTile(FREE, False, 'in a corn field');
  gHands[0].AddField(KMPoint(32, 30), ftWine);
  CheckTile(KMPoint(32, 30), False, 'in a vineyard');
  Check(not gMapElements[TREE].CanBeRemoved and gTerrain.ScriptTrySetTileObject(34, 30, TREE), 'no tree', []);
  CheckTile(KMPoint(34, 30), False, 'on a tree');

  // Next to an inn, but neither on its plan nor in front of its entrance
  door := KMPoint(26, 40);
  CheckInn(door.X, door.Y, True, 'on a free place');
  gHands[0].AddHousePlan(htInn, door);
  CheckTile(door, False, 'on a planned inn');
  CheckTile(KMPointBelow(door), False, 'in front of a planned inn');
  CheckTile(KMPoint(door.X + 1, door.Y + 1), True, 'below a planned inn');
  gHands[0].RemHousePlan(door);

  PlanWalls(door.X, door.Y + 1, door.X, door.Y + 1);
  CheckInn(door.X, door.Y, False, 'with a planned wall in front of the entrance');
  CheckInn(door.X, door.Y + 1, False, 'on a planned wall');
  CheckInn(door.X - 1, door.Y, True, 'with the entrance beside a planned wall');
  PlanWalls(door.X, door.Y + 1, door.X, door.Y + 1);
  Check(PlanCount = 0, 'the plan is still there', []);

  AddWalls(0, door.X, door.Y + 1, door.X, door.Y + 1);
  CheckInn(door.X, door.Y, False, 'with a wall in front of the entrance');
  CheckInn(door.X, door.Y + 1, False, 'on a wall');
  CheckInn(door.X - 1, door.Y, True, 'with the entrance beside a wall');
  CheckTile(KMPoint(door.X, door.Y + 1), False, 'on a wall');
  TestMeasure('5 missions and 18 tiles as designed', []);
end;


const
  // The game that is saved and replayed
  LINE_X = 24;  // Nine pieces across the road, which the labourers build
  DOOR_X = 34;  // A finished gate on the same road, with an enemy who comes and goes
  AWAY_X = 45;
  GAME_TICKS = 2000;


// Orders at certain ticks
procedure GiveOrders;

  procedure OrderEnemy(aX: Integer);
  begin
    if gHands[1].UnitGroups.Count > 0 then
      gHands[1].UnitGroups[0].OrderWalk(KMPoint(aX, ROAD_Y), True, wtokPlayerOrder);
  end;

begin
  case Tick of
    20:   PlanWalls(LINE_X, ROAD_Y - 4, LINE_X, ROAD_Y + 4);
    40:   PlanWalls(LINE_X, ROAD_Y + 4, LINE_X, ROAD_Y + 4); // Not this one ...
    45:   PlanWalls(LINE_X, ROAD_Y + 4, LINE_X, ROAD_Y + 4); // ... but yes
    60, 900:
          OrderEnemy(DOOR_X + 3);
    500, 1300:
          OrderEnemy(AWAY_X);
    1000, 1100, 1450:
          gGame.GameInputProcess.CmdHouse(gicHouseDeliveryModeNext, WallAt(DOOR_X, ROAD_Y));
    1600: gGame.GameInputProcess.CmdBuild(gicBuildRemoveHouse, KMPoint(DOOR_X, ROAD_Y - 1));
    1650: PlanWalls(DOOR_X, ROAD_Y - 1, DOOR_X, ROAD_Y - 1);
  end;
end;


// Saved in every phase of the building task, and now and then while a gate opens and shuts and its switch is used:
// all of the loaded games go on like the one that was not loaded
procedure WallsSaveLoad;
const
  PACE = 200;
var
  I: Integer;
  phases: set of Byte;
  savedAt: array of Integer;
  played: array [0..GAME_TICKS] of Cardinal;
  whole: Cardinal;

  function SaveName(aNumber: Integer): string;
  begin
    Result := SIEGE_SAVE + IntToStr(aNumber);
  end;

  // Is a labourer in a phase in which there was no save yet?
  function NewPhase: Boolean;
  var
    N: Integer;
    U: TKMUnit;
  begin
    Result := False;
    for N := 0 to gHands[0].Units.Count - 1 do
    begin
      U := gHands[0].Units[N];
      if (U.Task is TKMTaskBuildWall) and not (U.Task.Phase in phases) then
      begin
        Include(phases, U.Task.Phase);
        Result := True;
      end;
    end;
  end;

begin
  StartArena;
  AddTown(60, 2, 3);
  gHands[0].AddUnit(utBuilder, KMPoint(STORE_X, ROAD_Y + 2)); // After the serfs, so that a tick can also end between the last stone and his next step
  AddWalls(0, DOOR_X, ROAD_Y - 3, DOOR_X, ROAD_Y + 3);
  AddSoldier(1, AWAY_X, ROAD_Y);
  phases := [];
  savedAt := nil;
  while Tick < GAME_TICKS do
  begin
    if NewPhase or (Tick mod PACE = 0) then
    begin
      SetLength(savedAt, Length(savedAt) + 1);
      savedAt[High(savedAt)] := Tick;
      gGame.SaveAndWait(UnicodeString(SaveName(High(savedAt))));
    end;
    GiveOrders;
    PlayOn;
    played[Tick] := GameChecksum;
  end;
  whole := WholeSaveChecksum;
  Check(phases = [0..9], 'not every phase of the building task was saved', []);
  Check(gHands[0].GetWallCount = 16, '%d pieces, should be 16', [gHands[0].GetWallCount]);

  for I := 0 to High(savedAt) do
  begin
    LoadSave(SaveName(I));
    Check(Tick = savedAt[I], 'saved at tick %d, loaded at tick %d', [savedAt[I], Tick]);
    while Tick < GAME_TICKS do
    begin
      GiveOrders;
      PlayOn;
      Check(played[Tick] = GameChecksum, 'saved at tick %d, other game at tick %d', [savedAt[I], Tick]);
    end;
    Check(whole = WholeSaveChecksum, 'saved at tick %d, units and houses are the same at the end, something else in the save is not', [savedAt[I]]);
  end;
  TestMeasure('%d saves of a game with %d ticks, all with the same end', [Length(savedAt), GAME_TICKS]);
end;


// The replay of such a game goes exactly like the game
procedure WallsReplay;
const
  TICKS = 3000;
var
  I: Integer;
  mission: string;
  played: array [0..TICKS] of Cardinal;

  // Script that moves the enemy at this time
  function Move(aTime, aFromX, aToX: Integer): string;
  begin
    Result := Format('if States.GameTime = %d then Actions.GroupOrderWalk(States.GroupAt(%d, %d), %d, %d, 0);'#10, [aTime, aFromX, ROAD_Y, aToX, ROAD_Y]);
  end;

begin
  // All of it has to be in the mission, which counts tiles from 0. The gate is built during the game, then the enemy comes and goes
  mission := Format('!SET_HOUSE 11 %d %d !ADD_WARE_TO_LAST 1 90', [STORE_X - 1, ROAD_Y - 2]);
  for I := ROAD_LEFT to ROAD_RIGHT do
    mission := mission + Format(' !SET_STREET %d %d', [I - 1, ROAD_Y - 1]);
  for I := 1 to 3 do
    mission := mission + Format(' !SET_UNIT 9 %d %d !SET_UNIT 0 %d %d', [STORE_X + I - 1, ROAD_Y + 1, STORE_X + I - 1, ROAD_Y - 1]);
  mission := mission + Format(' !SET_CURR_PLAYER 1 !SET_GROUP 14 %d %d 4 1 1 !SET_CURR_PLAYER 0', [AWAY_X - 1, ROAD_Y - 1]);
  StartMission(SIEGE_MISSION, mission, 'end;'#10'procedure OnTick;'#10'begin'#10 +
               Move(1900, AWAY_X, LINE_X + 3) + Move(2150, LINE_X + 3, AWAY_X) + Move(2500, AWAY_X, LINE_X + 3));
  Check(gGame <> nil, 'the mission does not start', []);

  while Tick < TICKS do
  begin
    case Tick of
      20:   PlanWalls(LINE_X, ROAD_Y - 4, LINE_X, ROAD_Y + 4);
      40:   PlanWalls(LINE_X, ROAD_Y + 4, LINE_X, ROAD_Y + 4);
      45:   PlanWalls(LINE_X, ROAD_Y + 4, LINE_X, ROAD_Y + 4);
      1900: Check(not WallAt(LINE_X, ROAD_Y).IsShut, 'the gate is shut without an enemy', []);
      2150: Check(WallAt(LINE_X, ROAD_Y).IsShut, 'the gate is open for the enemy', []);
      2400, 2450:
            gGame.GameInputProcess.CmdHouse(gicHouseDeliveryModeNext, WallAt(LINE_X, ROAD_Y));
      2700: gGame.GameInputProcess.CmdBuild(gicBuildRemoveHouse, KMPoint(LINE_X, ROAD_Y - 1));
    end;
    played[Tick] := GameChecksum;
    PlayOn;
  end;
  Check(gHands[0].Stats.GetHouseQty(htWall) = 8, '%d pieces, should be 8', [gHands[0].Stats.GetHouseQty(htWall)]);
  Check((WallAt(LINE_X, ROAD_Y).DeliveryMode = dmTakeOut) and not WallAt(LINE_X, ROAD_Y).IsShut, 'the gate is not held open', []);
  gGame.SaveAndWait(SIEGE_SAVE);

  StartReplay(SIEGE_SAVE);
  while Tick < TICKS do
  begin
    Check(played[Tick] = GameChecksum, 'the replay is different at tick %d', [Tick]);
    PlayOn;
  end;
  TestMeasure('the same for %d ticks, in which 9 pieces were built, an enemy came twice, the gate was switched and a piece demolished', [TICKS]);
end;


procedure RunWallTest(aIndex: Integer);
begin
  case aIndex of
    0:  WallsBuilding;
    1:  WallsGate;
    2:  WallsEnemy;
    3:  WallsSwitch;
    4:  WallsRing;
    5:  WallsOccupiedTile;
    6:  WallsLimit;
    7:  WallsWhere;
    8:  WallsSaveLoad;
    9:  WallsReplay;
  end;
end;


// The Shattered Kingdom 12: a corner of wall with a gate that is open until the enemy comes, and one that is kept shut.
// Labourers build the next side of it
procedure StartWallScene;
const
  ENEMY = 2;
var
  I: Integer;
begin
  gGameApp.NewGameCampaignMap('TSK', 11);
  gHands[0].FogOfWar.RevealEverything;
  gHands[ENEMY].HandType := hndHuman; // Or its AI would call the soldiers away

  for I := 30 to 54 do
    gHands[0].AddRoad(KMPoint(I, 104));
  for I := 105 to 114 do
    gHands[0].AddRoad(KMPoint(40, I));
  AddWalls(0, 48, 99, 48, 110);
  AddWalls(0, 36, 110, 47, 110);
  WallAt(40, 110).SetDeliveryModeInstantly(dmClosed);

  gHands[0].Houses[0].WareAddToIn(wtStone, 100);
  for I := 1 to 4 do
  begin
    gHands[0].AddUnit(utBuilder, KMPoint(38 + I, 102));
    gHands[0].AddUnit(utSerf, KMPoint(38 + I, 104));
  end;
  PlanWalls(36, 99, 47, 99);

  gHands[ENEMY].AddUnitGroup(utSwordFighter, KMPoint(60, 104), dirW, 3, 6);
  gGame.ActiveInterface.Viewport.Position := KMPointF(43, 106);
end;


end.
