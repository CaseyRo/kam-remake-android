unit KM_AndroidWallBuilderTests;
{$I KaM_Remake.inc}
// The mode "walls" of the self-test (KM_AndroidSelfTest): the people around a wall that is being built, against Docs/walls.md. In the end every piece has to
// stand, nobody may be shut in or out, and nobody may still wait for something. Mostly these are many games with other random numbers, because
// what went wrong here went wrong in one game out of ten or twenty
interface

implementation
uses
  Math, StrUtils, SysUtils, TypInfo,
  KM_AndroidSelfTest, KM_AndroidWallTests, KM_CommonUtils, KM_Defaults, KM_Game, KM_GameApp, KM_GameInputProcess, KM_GameTypes, KM_Hand,
  KM_HandConstructions, KM_HandsCollection, KM_HandTypes, KM_Houses, KM_HouseWall, KM_Points, KM_ResHouses, KM_ResMapElements, KM_ResTypes,
  KM_Resource, KM_Terrain, KM_UnitGroup, KM_Units, KM_UnitTaskBuild, KM_UnitWarrior,
  KMAndroidLog;


function PiecesReady: Integer;
begin
  Result := gHands[0].Stats.GetHouseQty(htWall);
end;


function CountAlive(aType: TKMUnitType): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to gHands[0].Units.Count - 1 do
    Inc(Result, Ord((gHands[0].Units[I].UnitType = aType) and not gHands[0].Units[I].IsDeadOrDying));
end;


// The place as text, for the log: # wall, G gate, p planned, w somebody is at work, = road, ~ nobody can walk there, B labourer, S serf
procedure LogPlace(aX1, aY1, aX2, aY2: Integer);
var
  X, Y: Integer;
  row: string;
  C: Char;
  U: TKMUnit;
begin
  for Y := Max(aY1, 1) to Min(aY2, gTerrain.MapY - 1) do
  begin
    row := '';
    for X := Max(aX1, 1) to Min(aX2, gTerrain.MapX - 1) do
    begin
      C := '.';
      if not gTerrain.CheckPassability(X, Y, tpWalk) then C := '~';
      if gTerrain.TileHasRoad(X, Y) then C := '=';
      if gHands[0].Constructions.FieldworksList.HasField(KMPoint(X, Y)) = ftWall then
        C := IfThen(gTerrain.Land^[Y, X].TileLock = tlFieldWork, 'w', 'p')[1];
      if gTerrain.TileHasWall(X, Y) then
        C := IfThen(gTerrain.TileHasRoad(X, Y), 'G', '#')[1];
      U := gTerrain.UnitsHitTest(X, Y);
      if U <> nil then
        case U.UnitType of
          utBuilder: C := 'B';
          utSerf:    C := 'S';
        else
          C := 'u';
        end;
      row := row + C;
    end;
    ALog(Format('KAMTEST %4d:%-3d %s', [Max(aX1, 1), Y, row]));
  end;
end;


// What is not as it has to be when a wall is finished. aTotal pieces should stand, and everybody has a way to a store and nothing more to do with walls
function FindFault(aTotal: Integer): string;
var
  I: Integer;
  U: TKMUnit;
begin
  Result := '';
  if PiecesReady < aTotal then
    Result := Format(' %d of %d pieces;', [PiecesReady, aTotal]);
  for I := 0 to gHands[0].Units.Count - 1 do
  begin
    U := gHands[0].Units[I];
    if U.IsDeadOrDying or not U.Visible or (U is TKMUnitWarrior) then Continue;

    if gHands[0].FindStoreInReach(U.Position) = nil then
      Result := Result + Format(' %s at %s has no way to a store;', [GetEnumName(TypeInfo(TKMUnitType), Ord(U.UnitType)), U.Position.ToString])
    else
    if U.Task is TKMTaskBuildWall then
      Result := Result + Format(' labourer at %s still in phase %d;', [U.Position.ToString, U.Task.Phase])
    else
    if Pos('blocked', string(U.Action.GetExplanation)) > 0 then
      Result := Result + Format(' %s at %s waits: %s;', [GetEnumName(TypeInfo(TKMUnitType), Ord(U.UnitType)), U.Position.ToString, string(U.Action.GetExplanation)]);
  end;
end;


// Until everything stands that is planned now, but not longer than aMaxTicks
procedure Build(aMaxTicks: Integer);
var
  start, total: Integer;
begin
  total := gHands[0].GetWallCount;
  start := Tick;
  while (PiecesReady < total) and (Tick - start < aMaxTicks) do
    TestPlay(1);
end;


// A ring of 50 pieces, 5 labourers and 8 serfs
procedure WallBuildersRing;
const
  RUNS = 40;
  MAX_TICKS = 6000;
var
  run, start, ticks, slowest, faults: Integer;
  fault: string;
begin
  faults := 0;
  ticks := 0;
  slowest := 0;
  for run := 1 to RUNS do
  begin
    StartArena;
    AddTown(200, 5, 8);
    SetKaMSeed(1000 + run);
    PlanWalls(10, 15, 24, 15);
    PlanWalls(10, 26, 24, 26);
    PlanWalls(10, 16, 10, 25);
    PlanWalls(24, 16, 24, 25);
    start := Tick;
    Build(MAX_TICKS);
    Inc(ticks, Tick - start);
    slowest := Max(slowest, Tick - start);
    TestPlay(200);
    fault := FindFault(50);
    if fault = '' then Continue;
    Inc(faults);
    ALog(Format('KAMTEST run %d:%s', [run, fault]));
    LogPlace(7, 12, 27, 29);
  end;
  TestMeasure('%d rings of 50 pieces in %d ticks on average, the slowest in %d', [RUNS, ticks div RUNS, slowest]);
  Check(faults = 0, '%d of %d games did not end well, see the log', [faults, RUNS]);
end;


// Rings around the store of real missions, on their hills, between their rocks and trees, with a road that goes out through a gate, built by the people
// with whom the mission starts. There are stones enough and nobody is hungry
procedure WallBuildersTowns;
const
  MISSIONS: array [0..2] of Integer = (16, 14, 18);
  RUNS: array [0..2] of Integer = (7, 3, 3);
  STEP = 400;
  PATIENCE = 7; // Steps without a new piece
var
  M, run, I, X, Y, left, right, top, bottom, roadY, total, built, lastBuilt, same, faults, all: Integer;
  store: TKMHouse;
  fault: string;

  procedure Plan(aX, aY: Integer);
  begin
    if gTerrain.TileInMapCoords(aX, aY) and gHands[0].CanAddFieldPlan(KMPoint(aX, aY), ftWall) then
      gGame.GameInputProcess.CmdBuild(gicBuildToggleFieldPlan, KMPoint(aX, aY), ftWall);
  end;

begin
  faults := 0;
  all := 0;
  for M := Low(MISSIONS) to High(MISSIONS) do
    for run := 1 to RUNS[M] do
    begin
      Inc(all);
      gGameApp.NewGameCampaignMap('TSK', MISSIONS[M] - 1);
      for I := 1 to gHands.Count - 1 do
        gHands[I].HandType := hndHuman; // No attacks
      SetKaMSeed(100 * MISSIONS[M] + run);
      RandSeed := 100 * MISSIONS[M] + run;
      store := gHands[0].FindHouse(htStore);
      store.WareAddToIn(wtStone, 400);
      TestPlay(1);
      left := Max(2, store.Entrance.X - 5 - Random(8));
      right := Min(gTerrain.MapX - 6, store.Entrance.X + 6 + Random(8));
      top := Max(2, store.Entrance.Y - 5 - Random(6));
      bottom := Min(gTerrain.MapY - 2, store.Entrance.Y + 6 + Random(6));
      roadY := store.Entrance.Y + 1;
      for X := store.Entrance.X to right + 4 do
        if gTerrain.CanAddField(X, roadY, ftRoad) then
          gHands[0].AddRoad(KMPoint(X, roadY));
      for X := left to right do
      begin
        Plan(X, top);
        Plan(X, bottom);
      end;
      for Y := top + 1 to bottom - 1 do
      begin
        Plan(left, Y);
        Plan(right, Y);
      end;
      total := gHands[0].GetWallCount;
      lastBuilt := -1;
      same := 0;
      repeat
        for I := 0 to gHands[0].Units.Count - 1 do
          gHands[0].Units[I].Condition := UNIT_MAX_CONDITION;
        TestPlay(STEP);
        built := PiecesReady;
        same := IfThen(built = lastBuilt, same + 1, 0);
        lastBuilt := built;
      until (built >= total) or (same >= PATIENCE);
      TestPlay(200);

      fault := FindFault(total);
      if fault = '' then Continue;
      Inc(faults);
      ALog(Format('KAMTEST TSK %d run %d, tick %d:%s', [MISSIONS[M], run, Tick, fault]));
      LogPlace(left - 3, top - 3, right + 3, bottom + 3);
    end;
  TestMeasure('%d rings around the store in TSK 14, 16 and 18', [all]);
  Check(faults = 0, '%d of %d games did not end well, see the log', [faults, all]);
end;


// A pass without a road is closed, so there is no gate and nobody gets through afterwards. aStoreY: the store is in the south, on the side of the people,
// or in the north, behind a ridge, where it is closer to the other side of the wall as the crow flies
procedure WallBuildersPass;
const
  WALL_Y = 26;
  SOUTH = 58;
  NORTH = 14;
  MAX_TICKS = 9000; // A long way for the stones
var
  faults, all, slowest: Integer;

  procedure AddRidge(aX, aY1, aY2: Integer);
  var
    Y, rock: Integer;
  begin
    rock := 0;
    while not gMapElements[rock].AllBlocked do
      Inc(rock);
    for Y := aY1 to aY2 do
      Check(gTerrain.ScriptTrySetTileObject(aX, Y, rock), 'no rock', []);
  end;

  procedure Play(aStoreY, aWidth, aLabourers, aSerfs, aGames: Integer; aGate: Boolean);
  var
    I, game, start: Integer;
    fault: string;
  begin
    for game := 1 to aGames do
    begin
      StartArena;
      SetKaMSeed(game);
      AddRidge(24, 1, 50);
      AddRidge(25 + aWidth, 10, 63);
      gHands[0].AddHouse(htStore, 14, aStoreY, False).WareAddToIn(wtStone, 50);
      for I := 1 to aLabourers do
        gHands[0].AddUnit(utBuilder, KMPoint(12 + I, 54));
      for I := 0 to aSerfs - 1 do
        gHands[0].AddUnit(utSerf, KMPoint(8 + I mod 12, 60 + I div 12));
      TestPlay(1);
      if aGate then
        gHands[0].AddRoad(KMPoint(25 + aWidth div 2, WALL_Y));
      PlanWalls(25, WALL_Y, 24 + aWidth, WALL_Y);
      start := Tick;
      Build(MAX_TICKS);
      slowest := Max(slowest, Tick - start);
      TestPlay(200);
      Inc(all);
      fault := FindFault(aWidth);
      if fault = '' then Continue;
      Inc(faults);
      ALog(Format('KAMTEST store at %d, %d pieces, %d labourers, %d serfs, game %d:%s', [aStoreY, aWidth, aLabourers, aSerfs, game, fault]));
      LogPlace(20, 20, 42, 32);
    end;
  end;

begin
  faults := 0;
  all := 0;
  slowest := 0;
  Play(SOUTH, 7, 7, 14, 4, False);
  Play(SOUTH, 12, 6, 4, 4, False);
  Play(SOUTH, 12, 12, 24, 4, False);
  Play(NORTH, 7, 3, 4, 4, False);
  Play(NORTH, 12, 6, 12, 20, False);
  Play(NORTH, 12, 6, 12, 2, True);

  // The bridge in the south-east of The Shattered Kingdom 12, with the people whom the player has there
  gGameApp.NewGameCampaignMap('TSK', 11);
  TestPlay(1);
  PlanWalls(61, 111, 61, 117);
  Build(MAX_TICKS);
  TestPlay(200);
  Check(FindFault(7) = '', 'the bridge of TSK 12:%s', [FindFault(7)]);

  TestMeasure('%d passes without a gate or with one, the slowest closed after %d ticks, and a bridge', [all, slowest]);
  Check(faults = 0, '%d of %d games did not end well, see the log', [faults, all]);
end;


// Walls of several rows, rows right beside houses, and two rings of which the outer one has to come first. The pieces in the middle must not be the last ones
procedure WallBuildersThick;
const
  MAX_TICKS = 9000;
var
  all, faults: Integer;

  procedure Finish(const aWhat: string; aTotal, aLabourers: Integer);
  var
    fault: string;
  begin
    Check(gHands[0].GetWallCount = aTotal, '%s: %d plans', [aWhat, gHands[0].GetWallCount]);
    Build(MAX_TICKS);
    TestPlay(200);
    Inc(all);
    fault := FindFault(aTotal);
    if CountAlive(utBuilder) < aLabourers then
      fault := fault + ' somebody died';
    if fault = '' then Exit;
    Inc(faults);
    ALog(Format('KAMTEST %s, %d labourers:%s', [aWhat, aLabourers, fault]));
    LogPlace(6, 10, 44, 46);
  end;

var
  I, seed: Integer;
begin
  all := 0;
  faults := 0;
  for seed := 1 to 4 do
  begin
    StartArena;
    AddTown(200, 5, 8);
    SetKaMSeed(seed);
    PlanWalls(26, 24, 37, 26);
    Finish('three rows', 36, 5);

    StartArena;
    AddTown(200, 1 + seed, 5);
    SetKaMSeed(seed);
    for I := 0 to 1 do // Two free tiles between them and the wall
      gHands[0].AddHouse(htBarracks, 28, 30 + 6 * I, False);
    PlanWalls(24, 28, 25, 36);
    Finish('two rows beside houses', 18, 1 + seed);

    StartArena;
    AddTown(300, 5, 8);
    SetKaMSeed(seed);
    // The inner ring first in the list, and nearer to the labourers
    PlanWalls(12, 17, 22, 17);
    PlanWalls(12, 25, 22, 25);
    PlanWalls(12, 18, 12, 20);
    PlanWalls(12, 22, 12, 24);
    PlanWalls(22, 18, 22, 20);
    PlanWalls(22, 22, 22, 24);
    PlanWalls(8, 13, 26, 13);
    PlanWalls(8, 29, 26, 29);
    PlanWalls(8, 14, 8, 28);
    PlanWalls(26, 14, 26, 20);
    PlanWalls(26, 22, 26, 28);
    // Their gates come later. Until then both rings are open there, but only for as long as somebody has to pass
    PlanWalls(12, 21, 12, 21);
    PlanWalls(22, 21, 22, 21);
    PlanWalls(26, 21, 26, 21);
    Finish('two rings', 36 + 68, 5);
  end;
  TestMeasure('%d walls of several rows', [all]);
  Check(faults = 0, '%d of %d games did not end well, see the log', [faults, all]);
end;


// Houses come first, and nobody begins a piece without stones
procedure WallBuildersStones;

  function FindSite(aType: TKMHouseType): TKMHouse;
  var
    I: Integer;
  begin
    Result := nil;
    for I := 0 to gHands[0].Houses.Count - 1 do // FindHouse knows only what is finished
      if gHands[0].Houses[I].HouseType = aType then
        Result := gHands[0].Houses[I];
  end;

  // The Shattered Kingdom 14 starts with 60 stones, 3 labourers, a store and no quarry. The player plans his school, and then a ring of 66 pieces
  // around the store, or not. Returns the tick in which the school is finished
  function PlaySchool(aWall: Boolean): Integer;
  const
    MAX_TICKS = 6000;
  var
    I: Integer;
    school: TKMHouse;
  begin
    gGameApp.NewGameCampaignMap('TSK', 13);
    SetKaMSeed(4);
    TestPlay(1);
    for I := 30 to 34 do
      gHands[0].AddRoad(KMPoint(I, 62));
    gHands[0].AddHousePlan(htSchool, KMPoint(34, 61));
    if aWall then
    begin
      PlanWalls(22, 54, 39, 54);
      PlanWalls(39, 55, 39, 69);
      PlanWalls(22, 69, 38, 69);
      PlanWalls(22, 55, 22, 68);
    end;
    repeat
      TestPlay(1);
      Check(Tick < MAX_TICKS, 'the school is not finished, %d pieces of wall are', [PiecesReady]);
      Check(gHands[0].Constructions.GetFreeStones(0) >= 0, 'tick %d: the wall takes the stones of the school', [Tick]);
      school := FindSite(htSchool);
    until (school <> nil) and school.IsComplete;
    Result := Tick;
  end;

const
  STONES = 13;
var
  I, alone, together, begun: Integer;
  store: TKMHouse;
begin
  alone := PlaySchool(False);
  together := PlaySchool(True);
  Check(together < 1.5 * alone, 'the school takes %d ticks, %d without the wall', [together, alone]);

  // The wall goes on until the stones are used up. Then everybody is free again
  I := Tick;
  while gHands[0].Constructions.GetFreeStones(0) >= WALL_STONE_COST do
  begin
    Check(Tick - I < 20000, '%d stones are not used', [gHands[0].Constructions.GetFreeStones(0)]);
    TestPlay(1);
  end;
  TestPlay(1500);
  for I := 0 to gHands[0].Units.Count - 1 do
    Check(not (gHands[0].Units[I].Task is TKMTaskBuildWall), 'a labourer still waits for stones', []);
  TestMeasure('TSK 14: the school is finished after %d ticks, with a ring of 66 pieces after %d, of which %d get built', [alone, together, PiecesReady]);

  // A house that is planned later gets the stones for which labourers wait at the wall already
  StartArena;
  store := AddTown(STONES, 6, 0);
  store.WareAddToIn(wtTimber, 20);
  PlanWalls(26, 24, 45, 24);
  TestPlay(300);
  begun := 0;
  for I := 0 to gHands[0].Units.Count - 1 do
    Inc(begun, Ord(gHands[0].Units[I].Task is TKMTaskBuildWall));
  Check(begun = STONES div WALL_STONE_COST, '%d labourers at the wall with %d stones', [begun, STONES]);
  gGame.GameInputProcess.CmdBuild(gicBuildHousePlan, KMPoint(26, ROAD_Y - 1), htSchool);
  for I := 1 to 3 do
    gHands[0].AddUnit(utSerf, KMPoint(STORE_X + I, ROAD_Y));
  repeat
    TestPlay(1);
    Check(Tick < 5000, 'the school is not finished', []);
  until (FindSite(htSchool) <> nil) and FindSite(htSchool).IsComplete;
  TestPlay(1500);
  Check(PiecesReady = (STONES - gRes.Houses[htSchool].StoneCost) div WALL_STONE_COST, '%d pieces', [PiecesReady]);
  TestMeasure('%d labourers at the wall, then a school is planned: it gets its stones, and %d pieces theirs', [begun, PiecesReady]);
end;


// The wall around a town stands, only the gate on the road is missing. There are no stones, the quarry is outside
procedure WallBuildersLastGate;
const
  LEFT = 10;
  RIGHT = 26;
  TOP = ROAD_Y - 5;
  BOTTOM = ROAD_Y + 5;
  MAX_TICKS = 6000;
  LABOURERS = 3;
  SERFS = 6;

  function Play(aSeed, aStones: Integer): Integer;
  var
    quarry: TKMHouse;
  begin
    StartArena;
    SetKaMSeed(aSeed);
    AddTown(aStones, LABOURERS, SERFS);
    quarry := gHands[0].AddHouse(htQuarry, 34, ROAD_Y - 1, False);
    AddWalls(0, LEFT, TOP, RIGHT, TOP);
    AddWalls(0, LEFT, BOTTOM, RIGHT, BOTTOM);
    AddWalls(0, LEFT, TOP + 1, LEFT, BOTTOM - 1);
    AddWalls(0, RIGHT, TOP + 1, RIGHT, ROAD_Y - 1);
    AddWalls(0, RIGHT, ROAD_Y + 1, RIGHT, BOTTOM - 1);
    PlayOn(10 + aSeed);
    PlanWalls(RIGHT, ROAD_Y, RIGHT, ROAD_Y);
    while not gTerrain.TileHasWall(RIGHT, ROAD_Y) do
    begin
      if (Tick mod 120 = 0) and (quarry.CheckWareOut(wtStone) < 5) then
        quarry.WareAddToOut(wtStone);
      PlayOn;
      Check(Tick < MAX_TICKS, 'the gate is not finished, %d stones in the store', [gHands[0].FindHouse(htStore).CheckWareIn(wtStone)]);
    end;
    Check((CountAlive(utBuilder) = LABOURERS) and (CountAlive(utSerf) = SERFS), 'somebody died', []);
    Result := Tick;
  end;

begin
  TestMeasure('the gate stands after %d and %d ticks without a stone at the start, after %d with one', [Play(1, 0), Play(2, 0), Play(1, 1)]);
end;


// The eraser in every phase: the labourer is free at once, and nothing of the piece is left
procedure WallBuildersEraser;
const
  LOC: TKMPoint = (X: 26; Y: 26);
  LAST_PHASE = 8;
var
  phase, I, demands: Integer;
  store: TKMHouse;
  labourer: TKMUnit;
begin
  for phase := 0 to LAST_PHASE do
  begin
    StartArena;
    store := AddTown(20, 0, 1);
    labourer := gHands[0].AddUnit(utBuilder, KMPoint(STORE_X, ROAD_Y + 2)); // After the serf, so that one sees every phase at the end of a tick
    PlanWalls(LOC.X, LOC.Y, LOC.X, LOC.Y);
    if phase = LAST_PHASE then
      gHands[0].AddUnit(utSerf, LOC, False).SetActionLockedStay(10000, uaWalk); // The wall can not be closed
    while not ((labourer.Task is TKMTaskBuildWall) and (labourer.Task.Phase = phase)) do
    begin
      Check(Tick < 3000, 'phase %d does not come', [phase]);
      PlayOn;
    end;
    Check(gHands[0].GetWallCount = 1, 'phase %d: %d pieces', [phase, gHands[0].GetWallCount]);

    gGame.GameInputProcess.CmdBuild(gicBuildRemoveFieldPlan, LOC);
    PlayOn(15); // He ends what he does with his hands
    Check(gHands[0].GetWallCount = 0, 'phase %d: the plan is still there', [phase]);
    Check(gTerrain.Land^[LOC.Y, LOC.X].TileLock = tlNone, 'phase %d: the tile is still locked', [phase]);
    Check(labourer.IsIdle, 'phase %d: the labourer has something to do', [phase]);

    PlayOn(400); // The serf brings the stone back
    demands := 0;
    for I := 0 to gHands[0].Deliveries.Queue.DemandCount[wtStone] - 1 do
      Inc(demands, Ord(gHands[0].Deliveries.Queue.Demand[wtStone, I].IsActive));
    Check(demands = 0, 'phase %d: somebody still wants %d stones', [phase, demands]);
    Check(store.CheckWareIn(wtStone) >= 20 - Max(phase - 4, 0), 'phase %d: only %d stones left', [phase, store.CheckWareIn(wtStone)]);
    if phase < LAST_PHASE then
    begin
      PlanWalls(LOC.X, LOC.Y, LOC.X, LOC.Y);
      WaitForWalls(1);
    end;
  end;
  TestMeasure('erased in all %d phases and planned again', [LAST_PHASE + 1]);
end;


// No entrance in front of a piece at any stage, and no piece in front of an entrance. Allies keep to it, too
procedure WallBuildersEntrance;
const
  LOC: TKMPoint = (X: 26; Y: 26);
  LAST_PHASE = 8;
var
  hand: Integer;
  phases: set of Byte;
  labourer: TKMUnit;

  procedure CheckRefused(const aWhat: string);
  var
    H: Integer;
  begin
    for H := 0 to 1 do
    begin
      Check(not gHands[H].CanAddHousePlan(KMPointAbove(LOC), htWoodcutters), '%s: player %d may build a house with its entrance there', [aWhat, H]);
      Check(not gHands[H].CanAddHousePlanAI(LOC.X, LOC.Y - 1, htWoodcutters, False), '%s: computer player %d may, too', [aWhat, H]);
    end;
  end;

begin
  StartArena;
  gHands[0].Alliances[1] := atAlly;
  gHands[1].Alliances[0] := atAlly;
  gHands[1].FogOfWar.RevealEverything;
  AddTown(2, 0, 1);
  labourer := gHands[0].AddUnit(utBuilder, KMPoint(STORE_X, ROAD_Y + 2)); // After the serf, so that one sees every phase at the end of a tick
  Check(gHands[1].CanAddHousePlan(KMPointAbove(LOC), htWoodcutters), 'the place is not free', []);
  PlanWalls(LOC.X, LOC.Y, LOC.X, LOC.Y);
  phases := [];
  while PiecesReady = 0 do
  begin
    CheckRefused(Format('tick %d', [Tick]));
    if labourer.Task is TKMTaskBuildWall then
      Include(phases, labourer.Task.Phase);
    Check(Tick < 3000, 'the piece is not finished', []);
    PlayOn;
  end;
  Check(phases = [0..LAST_PHASE], 'not every phase was there', []);
  CheckRefused('finished');

  // The other way round: planned by himself, by an ally and by an enemy, whose plans he does not know
  for hand := 0 to 2 do
  begin
    StartArena;
    if hand = 1 then
    begin
      gHands[0].Alliances[1] := atAlly;
      gHands[1].Alliances[0] := atAlly;
    end;
    PlayOn;
    gHands[Min(hand, 1)].AddHousePlan(htWoodcutters, KMPointAbove(LOC));
    Check(gHands[0].CanAddFieldPlan(LOC, ftWall) = (hand = 2), 'a wall below the planned house of player %d is %s', [Min(hand, 1), IfThen(hand = 2, 'refused', 'allowed')]);
    Check(gHands[0].CanAddFieldPlan(KMPoint(LOC.X + 1, LOC.Y), ftWall), 'a wall beside the entrance is refused', []);
  end;
  TestMeasure('refused in all %d phases, also for an ally and for computer players', [LAST_PHASE + 1]);
end;


// A watchtower that is a part of the wall around a town. It is repaired and built from inside
procedure WallBuildersTower;
const
  LEFT = 10;
  RIGHT = 26;
  TOP = ROAD_Y - 7;
  BOTTOM = ROAD_Y + 5;
  TOWER_X = 18;
  DAMAGE = 200;
  GAMES = 3;
  MAX_TICKS = 6000;

  function Play(aSeed: Integer; aIsBuilt: Boolean): Integer;
  var
    I, start: Integer;
    tower, inn: TKMHouse;
  begin
    StartArena;
    SetKaMSeed(aSeed);
    AddTown(20, 2, 2).WareAddToIn(wtTimber, 20);
    inn := gHands[0].AddHouse(htInn, 22, ROAD_Y - 1, False);
    inn.WareAddToIn(wtBread, 5);
    AddWalls(0, LEFT, TOP, TOWER_X - 2, TOP);
    AddWalls(0, TOWER_X + 1, TOP, RIGHT, TOP);
    AddWalls(0, LEFT, BOTTOM, RIGHT, BOTTOM);
    AddWalls(0, LEFT, TOP + 1, LEFT, BOTTOM - 1);
    AddWalls(0, RIGHT, TOP + 1, RIGHT, BOTTOM - 1); // With a gate on the road
    for I := TOP + 2 to ROAD_Y do
      gHands[0].AddRoad(KMPoint(TOWER_X, I));
    PlayOn(5);
    tower := nil;
    if aIsBuilt then
      gGame.GameInputProcess.CmdBuild(gicBuildHousePlan, KMPoint(TOWER_X, TOP + 1), htWatchTower)
    else
    begin
      tower := gHands[0].AddHouse(htWatchTower, TOWER_X, TOP + 1, False);
      tower.AddDamage(DAMAGE, nil);
      tower.BuildingRepair := True;
    end;
    start := Tick;
    repeat
      PlayOn;
      if tower = nil then
        tower := gHands[0].HousesHitTest(TOWER_X, TOP + 1);
      Check(Tick - start < MAX_TICKS, 'the tower is not whole', []);
      for I := 0 to gHands[0].Units.Count - 1 do
        Check((gHands[0].Units[I].UnitType <> utBuilder)
              or (InRange(gHands[0].Units[I].Position.X, LEFT, RIGHT) and InRange(gHands[0].Units[I].Position.Y, TOP, BOTTOM)),
              'tick %d: a labourer is outside at %s', [Tick, gHands[0].Units[I].Position.ToString]);
    until (tower <> nil) and tower.IsComplete and not tower.IsDamaged;
    Result := Tick - start;
  end;

var
  seed, repaired, built: Integer;
begin
  repaired := 0;
  built := 0;
  for seed := 1 to GAMES do
  begin
    Inc(repaired, Play(seed, False));
    Inc(built, Play(seed, True));
  end;
  TestMeasure('a tower in the wall: %d damage repaired in %d ticks, built in %d, always from the inside', [DAMAGE, repaired div GAMES, built div GAMES]);
end;


// Before the last gap is closed everybody comes home. Who does not come is shut out, and one sees it
procedure WallBuildersShutOut;
const
  // A ring with one gap
  LEFT = 10;
  RIGHT = 24;
  TOP = 15;
  BOTTOM = 26;
  GAP: TKMPoint = (X: RIGHT; Y: 23);
  LAST_PHASE = 8;

  procedure SetUp(aPeople: Integer; out aFirst: TKMUnit);
  var
    I: Integer;
    U: TKMUnit;
  begin
    StartArena;
    gHands[0].AddHouse(htStore, STORE_X, ROAD_Y - 1, False).WareAddToIn(wtStone, 10);
    AddWalls(0, LEFT, TOP, RIGHT, TOP);
    AddWalls(0, LEFT, BOTTOM, RIGHT, BOTTOM);
    AddWalls(0, LEFT, TOP + 1, LEFT, BOTTOM - 1);
    AddWalls(0, RIGHT, TOP + 1, RIGHT, GAP.Y - 1);
    AddWalls(0, RIGHT, GAP.Y + 1, RIGHT, BOTTOM - 1);
    gHands[0].AddUnit(utBuilder, KMPoint(18, 23));
    gHands[0].AddUnit(utSerf, KMPoint(18, 22));
    aFirst := nil;
    for I := 1 to aPeople do
    begin
      U := gHands[0].AddUnit(TKMUnitType(IfThen(Odd(I), Ord(utSerf), Ord(utBuilder))), KMPoint(RIGHT + 6 + 3 * I, 20 + I));
      if I = 1 then
        aFirst := U;
    end;
    PlayOn;
    PlanWalls(GAP.X, GAP.Y, GAP.X, GAP.Y);
  end;

  // How long the labourer waits before he closes the gap
  function WaitForGap: Integer;
  var
    I, ready: Integer;
  begin
    ready := 0;
    while not gTerrain.TileHasWall(GAP.X, GAP.Y) do
    begin
      for I := 0 to gHands[0].Units.Count - 1 do
        if (ready = 0) and (gHands[0].Units[I].Task is TKMTaskBuildWall) and (gHands[0].Units[I].Task.Phase = LAST_PHASE) then
          ready := Tick;
      Check(Tick < 5000, 'the gap is still open, the labourer was ready in tick %d', [ready]);
      PlayOn;
    end;
    Result := Tick - ready;
  end;

var
  home, busy, enemy, soldiers: Integer;
  U, soldier: TKMUnit;
begin
  // Idle people from everywhere. It does not matter that some of them get work: one of the labourers may close the gap
  SetUp(8, U);
  home := WaitForGap;
  Check(FindFault(gTerrain.WallCount) = '', '%s', [FindFault(gTerrain.WallCount)]);

  // Somebody outside is busy for a long time
  SetUp(1, U);
  U.SetActionLockedStay(100000, uaWalk);
  busy := WaitForGap;
  Check(busy > 1000, 'he waited only %d ticks for somebody outside', [busy]);
  Check(U.Thought <> thHome, 'he is busy and thinks of home', []);
  U.SetActionLockedStay(0, uaWalk);
  PlayOn(100);
  Check(U.Thought = thHome, 'one does not see that he can not get home', []);
  U.Condition := UNIT_MIN_CONDITION - 1;
  PlayOn(100);
  Check(U.Thought = thEat, 'one does not see that he is hungry', []);
  U.Condition := UNIT_MAX_CONDITION;
  gGame.GameInputProcess.CmdBuild(gicBuildRemoveHouse, GAP);
  PlayOn(100);
  Check(U.Thought <> thHome, 'he can get home and thinks of it', []);

  // Not with an enemy before the gap. He comes when the labourer has got his stones, and does nothing
  SetUp(1, U);
  U.SetActionLockedStay(100000, uaWalk);
  while gHands[0].FindHouse(htStore).CheckWareIn(wtStone) + Ord(TKMUnitSerf(gHands[0].Units[1]).Carry = wtStone) > 8 do
    PlayOn;
  soldier := gHands[1].AddUnitGroup(utMilitia, KMPoint(GAP.X + 4, GAP.Y), dirE, 1, 1).FlagBearer;
  soldier.SetActionLockedStay(100000, uaWalk);
  enemy := WaitForGap;
  Check(enemy < 50, 'he waited %d ticks with an enemy before the gap', [enemy]);

  // A soldier of the player stands in the gap. He goes aside, and not home
  SetUp(0, U);
  soldier := AddSoldier(0, GAP.X, GAP.Y).FlagBearer;
  soldiers := WaitForGap;
  Check(not soldier.IsDeadOrDying and (KMLength(soldier.Position, GAP) < 3), 'the soldier went to %s', [soldier.Position.ToString]);
  TestMeasure('the last gap waits %d ticks until 8 people are at home, %d for somebody who is busy outside, %d with an enemy before it, %d for a soldier in it',
              [home, busy, enemy, soldiers]);
end;


// Nobody begins a piece with an enemy near. Who is killed there takes the plan with him, or all labourers would die there one after the other.
// But when he starves somebody else goes on
procedure WallBuildersEnemy;
const
  LOC: TKMPoint = (X: 26; Y: 26);
var
  I: Integer;
  labourer: TKMUnit;
  enemy: TKMUnitGroup;

  procedure WaitForLabourer;
  begin
    while not ((labourer.Task is TKMTaskBuildWall) and (labourer.Task.Phase >= 4)) do
    begin
      Check(Tick < 5000, 'he does not begin', []);
      PlayOn;
    end;
  end;

begin
  StartArena;
  AddTown(20, 0, 2);
  labourer := gHands[0].AddUnit(utBuilder, KMPoint(18, 23));
  enemy := AddSoldier(1, LOC.X + 3, LOC.Y + 3);
  enemy.FlagBearer.SetActionLockedStay(100000, uaWalk);
  PlanWalls(LOC.X, LOC.Y, LOC.X, LOC.Y);
  for I := 1 to 600 do
  begin
    PlayOn;
    Check(labourer.IsIdle, 'he goes there with an enemy near', []);
  end;
  enemy.KillGroup;
  WaitForLabourer;

  labourer.Condition := 1;
  PlayOn(30);
  Check(labourer.IsDeadOrDying and (gHands[0].GetWallCount = 1), 'the plan is gone with somebody who starved', []);
  labourer := gHands[0].AddUnit(utBuilder, KMPoint(18, 23));
  WaitForLabourer;

  labourer.Kill(1, True, False);
  PlayOn(30);
  Check(labourer.IsDeadOrDying and (gHands[0].GetWallCount = 0), 'the plan is still there after an enemy killed the labourer', []);
  TestMeasure('waits while an enemy is near, goes on after somebody starved, and not after he was killed', []);
end;


// The middle one of three gates behind each other comes last. Only open gates are beside it, so the labourer has to stand in one of them.
// When an enemy comes he leaves it, because it has to shut
procedure WallBuildersGate;
const
  X = 26;
var
  labourer: TKMUnit;
  enemy: TKMUnitGroup;
  start: Integer;
  fault: string;
begin
  StartArena;
  AddTown(20, 0, 0); // Nobody brings the stones yet
  labourer := gHands[0].AddUnit(utBuilder, KMPoint(18, 23));
  AddWalls(0, X - 1, ROAD_Y - 1, X - 1, ROAD_Y + 1);
  AddWalls(0, X + 1, ROAD_Y - 1, X + 1, ROAD_Y + 1);
  AddWalls(0, X, ROAD_Y - 1, X, ROAD_Y - 1);
  AddWalls(0, X, ROAD_Y + 1, X, ROAD_Y + 1);
  PlanWalls(X, ROAD_Y, X, ROAD_Y);
  while not ((labourer.Task is TKMTaskBuildWall) and (labourer.Task.Phase >= 4)) do
  begin
    Check(Tick < 1000, 'nobody begins the piece between the gates', []);
    PlayOn;
  end;
  Check(gTerrain.TileHasWall(labourer.Position.X, labourer.Position.Y), 'he does not stand in a gate', []);

  enemy := AddSoldier(1, X + 3, ROAD_Y);
  enemy.FlagBearer.SetActionLockedStay(100000, uaWalk);
  start := Tick;
  while not (WallAt(X - 1, ROAD_Y).IsShut and WallAt(X + 1, ROAD_Y).IsShut) do
  begin
    Check(Tick - start < 300, 'a gate stays open for the enemy, the labourer is at %s', [labourer.Position.ToString]);
    PlayOn;
  end;
  start := Tick - start;

  enemy.KillGroup;
  gHands[0].AddUnit(utSerf, KMPoint(18, ROAD_Y));
  Build(3000);
  TestPlay(200);
  fault := FindFault(9);
  Check(fault = '', 'in the end:%s', [fault]);
  TestMeasure('built from a gate beside it; the gates shut %d ticks after an enemy came', [start]);
end;


// Between two walls and two gates there are three tiles of road, for the labourer and two serfs without work. The one with the stones has to get past them
procedure WallBuildersCorridor;
const
  RUNS = 20;
  X = 28;
  SERFS: array [0..5] of Integer = (-7, -6, -3, -2, 0, 1); // The first two fetch the stones. The labourer comes to -1
var
  run, I, slowest, faults: Integer;
  fault: string;
begin
  slowest := 0;
  faults := 0;
  for run := 1 to RUNS do
  begin
    StartArena;
    AddTown(20, 1, 0);
    AddWalls(0, X - 5, ROAD_Y - 1, X + 5, ROAD_Y - 1);
    AddWalls(0, X - 5, ROAD_Y + 1, X - 1, ROAD_Y + 1);
    AddWalls(0, X + 1, ROAD_Y + 1, X + 5, ROAD_Y + 1);
    AddWalls(0, X - 1, ROAD_Y + 2, X + 1, ROAD_Y + 2);
    AddWalls(0, X - 4, ROAD_Y, X - 4, ROAD_Y);
    AddWalls(0, X, ROAD_Y, X, ROAD_Y);
    for I := Low(SERFS) to High(SERFS) do
      gHands[0].AddUnit(utSerf, KMPoint(X + SERFS[I], ROAD_Y));
    SetKaMSeed(run);
    PlanWalls(X, ROAD_Y + 1, X, ROAD_Y + 1);
    Build(6000);
    slowest := Max(slowest, Tick);
    TestPlay(200);
    fault := FindFault(27);
    if fault = '' then Continue;
    Inc(faults);
    ALog(Format('KAMTEST run %d:%s', [run, fault]));
    LogPlace(12, 18, 36, 25);
  end;
  TestMeasure('%d games, the slowest took %d ticks', [RUNS, slowest]);
  Check(faults = 0, '%d of %d games did not end well, see the log', [faults, RUNS]);
end;


// A piece is planned behind a gate that is shut because of an enemy. There is a way around, but it is long and leads past the enemies.
// So the labourers wait until the gate opens again
procedure WallBuildersShutGate;
const
  X = 26;
  LAST_Y = 50;
  LOC: TKMPoint = (X: 38; Y: 27);
var
  I, K: Integer;
  enemy: TKMUnitGroup;
  fault: string;
begin
  StartArena;
  AddTown(20, 3, 3);
  AddWalls(0, X, 1, X, LAST_Y);
  Check(CanWalk(KMPoint(X - 1, LAST_Y + 2), KMPoint(X + 1, LAST_Y + 2)), 'no way around', []);
  enemy := AddSoldier(1, X + 3, ROAD_Y - 2);
  enemy.FlagBearer.SetActionLockedStay(100000, uaWalk);
  PlayOn(50);
  Check(WallAt(X, ROAD_Y).IsShut, 'the gate is open', []);
  PlanWalls(LOC.X, LOC.Y, LOC.X, LOC.Y);
  for I := 1 to 1500 do
  begin
    PlayOn;
    for K := 0 to gHands[0].Units.Count - 1 do
      Check(gHands[0].Units[K].IsIdle, 'tick %d: somebody goes around, he is at %s', [Tick, gHands[0].Units[K].Position.ToString]);
  end;

  enemy.KillGroup;
  I := Tick;
  Build(3000);
  I := Tick - I;
  TestPlay(200);
  fault := FindFault(LAST_Y + 1);
  Check(fault = '', 'in the end:%s', [fault]);
  TestMeasure('nobody goes around in 1500 ticks; built %d ticks after the enemy is gone', [I]);
end;


// The only way to a piece leads past a watchtower of the enemy. No labourer comes near one, so he must not even set out: he would stop on the way,
// the plan would be lost, and later he might not get home. The piece waits until the tower is gone
procedure WallBuildersEnemyTower;
const
  X = 44;
  GAP_Y = 40;
  LOC: TKMPoint = (X: 54; Y: 24);
var
  I, K, pieces: Integer;
  tower: TKMHouse;
  fault: string;
begin
  StartArena;
  AddTown(20, 3, 3);
  AddWalls(0, X, 1, X, GAP_Y - 1);
  AddWalls(0, X, GAP_Y + 1, X, gTerrain.MapY - 1);
  tower := gHands[1].AddHouse(htWatchTower, X + 5, GAP_Y, False);
  tower.WareAddToIn(wtStone, 5);
  gHands[1].AddUnit(utRecruit, tower.PointBelowEntrance);
  PlayOn(300);
  Check(gHands.DistanceToEnemyTowers(KMPoint(X, GAP_Y), 0) <= WATCHTOWER_RANGE_MAX, 'the tower does not guard the gap', []);
  Check(CanWalk(KMPoint(X - 1, GAP_Y), LOC), 'no way through the gap', []);

  PlanWalls(LOC.X, LOC.Y, LOC.X, LOC.Y);
  pieces := gHands[0].GetWallCount;
  for I := 1 to 1500 do
  begin
    PlayOn;
    Check(gHands[0].GetWallCount = pieces, 'tick %d: the plan is lost', [Tick]);
    for K := 0 to gHands[0].Units.Count - 1 do
      Check(gHands[0].Units[K].IsIdle, 'tick %d: somebody goes there, he is at %s', [Tick, gHands[0].Units[K].Position.ToString]);
  end;

  tower.Demolish(0);
  I := Tick;
  Build(4000);
  I := Tick - I;
  TestPlay(200);
  fault := FindFault(pieces);
  Check(fault = '', 'in the end:%s', [fault]);
  TestMeasure('nobody goes there in 1500 ticks; built %d ticks after the tower fell', [I]);
end;


// Without stones a plan waits for a long time. Meanwhile no woodcutter plants a tree there
procedure WallBuildersTrees;
const
  LEFT = 20;
  TOP = 28;
  RIGHT = 40;
  BOTTOM = 40;
var
  X, Y, plans, trees: Integer;
begin
  StartArena;
  AddTown(0, 0, 0);
  gHands[0].AddHouse(htWoodcutters, 30, TOP - 2, False);
  gHands[0].AddUnit(utWoodcutter, KMPoint(28, TOP - 1));
  PlanWalls(LEFT, TOP, RIGHT, BOTTOM);
  plans := gHands[0].GetWallCount;
  TestPlay(10000);
  trees := 0;
  for Y := TOP - 12 to BOTTOM do
    for X := LEFT - 5 to RIGHT + 5 do
      if gTerrain.Land^[Y, X].TreeAge > 0 then
      begin
        Inc(trees);
        Check(gHands[0].Constructions.FieldworksList.HasField(KMPoint(X, Y)) <> ftWall, 'a tree on the planned piece at %d:%d', [X, Y]);
        Check(not (InRange(X, LEFT, RIGHT) and InRange(Y, TOP, BOTTOM)), 'a tree at %d:%d, where a piece was planned', [X, Y]);
      end;
  Check(trees > 0, 'he plants nothing', []);
  TestMeasure('%d trees beside %d planned pieces', [trees, plans]);
end;


// Lines, blocks and rings at random between rocks and houses, also along the road. Every piece that somebody can get to has to stand in the end
procedure WallBuildersRandom;
const
  RUNS = 8;
  MAX_TICKS = 4000; // Without a new piece
  GATE_PACE = 4;    // Only every fourth tile of the road becomes a gate. With 1 there are deep gates, too, and then idle people must be able to leave them

  function Any(aMin, aMax: Integer): Integer;
  begin
    Result := aMin + Random(aMax - aMin + 1);
  end;

var
  run, I, X, Y, rock, labourers, left, top, width, height, thick, ready, lastTick, total, pieces, faults: Integer;
  HT: TKMHouseType;
  P: TKMPoint;
  fault: string;
begin
  rock := 0;
  while not gMapElements[rock].AllBlocked do
    Inc(rock);
  pieces := 0;
  faults := 0;
  for run := 1 to RUNS do
  begin
    StartArena;
    RandSeed := run;
    labourers := Any(1, 8);
    AddTown(600, labourers, Any(2, 10));
    SetKaMSeed(run);
    for I := 1 to Any(0, 60) do
    begin
      P := KMPoint(Any(3, 50), Any(3, 45));
      if gTerrain.CanAddField(P.X, P.Y, ftWall) and not gTerrain.HasUnit(P) and not gTerrain.TileHasRoad(P) then
        gTerrain.ScriptTrySetTileObject(P.X, P.Y, rock);
    end;
    for I := 1 to Any(0, 6) do
    begin
      P := KMPoint(Any(5, 48), Any(5, 45));
      HT := TKMHouseType(Any(Ord(HOUSE_MIN), Ord(HOUSE_MAX)));
      if not InRange(P.Y, 20, 27) // There are people
      and not (HT in [htIronMine, htGoldMine, htStore]) and gHands[0].CanAddHousePlan(P, HT) then
        gHands[0].AddHouse(HT, P.X, P.Y, True);
    end;
    for I := 1 to Any(1, 6) do
    begin
      left := Any(4, 44);
      top := Any(4, 40);
      width := Any(1, 20);
      height := Any(1, 14);
      thick := Any(1, 3);
      for Y := 0 to height - 1 do
        for X := 0 to width - 1 do
          if (Min(X, Y) < thick) or (Min(width - 1 - X, height - 1 - Y) < thick) then
            if ((top + Y <> ROAD_Y) or ((left + X) mod GATE_PACE = 0)) and gHands[0].CanAddFieldPlan(KMPoint(left + X, top + Y), ftWall) then
              PlanWalls(left + X, top + Y, left + X, top + Y);
    end;

    ready := 0;
    lastTick := Tick;
    while (gHands[0].GetWallCount > ready) and (Tick - lastTick < MAX_TICKS) do
    begin
      TestPlay(20);
      if PiecesReady > ready then
        lastTick := Tick;
      ready := PiecesReady;
      if Tick mod 1000 < 20 then // There is no food
        for I := 0 to gHands[0].Units.Count - 1 do
          gHands[0].Units[I].Condition := UNIT_MAX_CONDITION;
    end;
    TestPlay(400);

    total := PiecesReady;
    Inc(pieces, total);
    for I := 0 to gHands[0].Constructions.FieldworksList.Count - 1 do
      with gHands[0].Constructions.FieldworksList.Fields[I] do
        if (FieldType = ftWall) and (gHands[0].FindStoreInReach(Loc) <> nil) then
          Inc(total);
    fault := FindFault(total);
    if CountAlive(utBuilder) < labourers then
      fault := fault + ' somebody died';
    if fault = '' then Continue;
    Inc(faults);
    ALog(Format('KAMTEST run %d, %d labourers:%s', [run, labourers, fault]));
    LogPlace(1, 1, 60, 56);
  end;
  TestMeasure('%d pieces between rocks and houses in %d games', [pieces, RUNS]);
  Check(faults = 0, '%d of %d games did not end well, see the log', [faults, RUNS]);
end;


initialization
  AddTest('walls builders ring', WallBuildersRing);
  AddTest('walls builders towns', WallBuildersTowns);
  AddTest('walls builders pass', WallBuildersPass);
  AddTest('walls builders thick', WallBuildersThick);
  AddTest('walls builders stones', WallBuildersStones);
  AddTest('walls builders last gate', WallBuildersLastGate);
  AddTest('walls builders eraser', WallBuildersEraser);
  AddTest('walls builders entrance', WallBuildersEntrance);
  AddTest('walls builders tower', WallBuildersTower);
  AddTest('walls builders shut out', WallBuildersShutOut);
  AddTest('walls builders enemy', WallBuildersEnemy);
  AddTest('walls builders gate', WallBuildersGate);
  AddTest('walls builders corridor', WallBuildersCorridor);
  AddTest('walls builders shut gate', WallBuildersShutGate);
  AddTest('walls builders enemy tower', WallBuildersEnemyTower);
  AddTest('walls builders trees', WallBuildersTrees);
  AddTest('walls builders random', WallBuildersRandom);


end.
