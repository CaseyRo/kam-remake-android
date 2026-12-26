unit KM_AndroidWallAITests;
{$I KaM_Remake.inc}
// Computer players and walls: they break those of their enemies, come out of their own gates and defend their walls. See Docs/walls.md
interface

implementation
uses
  Generics.Collections, Math, StrUtils, SysUtils, TypInfo,
  KM_AIAttacks, KM_AITypes, KM_AndroidSelfTest, KM_AndroidWallTests, KM_CommonUtils, KM_Defaults, KM_Game, KM_GameApp, KM_GameInputProcess,
  KM_GameSettings, KM_GameTypes, KM_HandsCollection, KM_HandTypes, KM_Houses, KM_HouseWall, KM_Points, KM_ResHouses, KM_ResMapElements, KM_ResTypes,
  KM_Terrain, KM_TerrainTypes, KM_UnitGroup, KM_UnitGroupTypes, KM_Units, KM_UnitWarrior;

const
  COMPUTER = 1;
  BARRIER_X = 32; // The walls of these tests go from the top of the map to the bottom
  MID_Y = 32;


// An arena where the second player is a computer opponent. He only does what the test tells him, and what soldiers do by themselves
procedure StartWar;
begin
  StartArena;
  gHands[COMPUTER].HandType := hndComputer;
  gHands[COMPUTER].AI.Setup.AutoBuild := False;
end;


// A road of three tiles makes a gate of three pieces, one below the other
procedure AddBarrier(aHand, aX: Integer; const aGates: array of Integer);
var
  I, K: Integer;
begin
  for I := 0 to High(aGates) do
    for K := -1 to 1 do
      gHands[aHand].AddRoad(KMPoint(aX, aGates[I] + K));
  AddWalls(aHand, aX, 1, aX, gTerrain.MapY - 1);
end;


function CountSoldiers(aHand, aFromX, aToX: Integer): Integer;
var
  I: Integer;
  U: TKMUnit;
begin
  Result := 0;
  for I := 0 to gHands[aHand].Units.Count - 1 do
  begin
    U := gHands[aHand].Units[I];
    if (U is TKMUnitWarrior) and not U.IsDeadOrDying and InRange(U.Position.X, aFromX, aToX) then
      Inc(Result);
  end;
end;


// Something that nobody can walk over
function GetRock: Integer;
begin
  Result := 0;
  while not gMapElements[Result].AllBlocked do
    Inc(Result);
end;


// All walls of the player together
function WallHealth(aHand: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to gHands[aHand].Houses.Count - 1 do
    if (gHands[aHand].Houses[I].HouseType = htWall) and not gHands[aHand].Houses[I].IsDestroyed then
      Inc(Result, gHands[aHand].Houses[I].GetHealth);
end;


function OrderName(aGroup: TKMUnitGroup): string;
begin
  Result := GetEnumName(TypeInfo(TKMGroupOrder), Ord(aGroup.Order));
end;


// Soldiers who are sent against a house, against soldiers and to a place behind a closed wall break it and go on
procedure ComputerBreaksWall;
const
  MAX_TICKS = 4000;
  TARGET: TKMPoint = (X: 48; Y: MID_Y);

  procedure Play(aOrder: TKMGroupOrder; aThickness: Integer);
  var
    I, first, pieces: Integer;
    store: TKMHouse;
    group, enemy: TKMUnitGroup;
    isDone: Boolean;
  begin
    StartWar;
    for I := 0 to aThickness - 1 do
      AddBarrier(0, BARRIER_X + I, []);
    pieces := gTerrain.WallCount;
    store := gHands[0].AddHouse(htStore, TARGET.X, TARGET.Y - 1, False);
    enemy := nil;
    if aOrder = goAttackUnit then
      enemy := gHands[0].AddUnitGroup(utMilitia, TARGET, dirW, 2, 4);
    group := gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(14, MID_Y), dirE, 3, 9);
    PlayOn;
    case aOrder of
      goAttackHouse:  group.OrderAttackHouse(store, True);
      goAttackUnit:   group.OrderAttackUnit(enemy.FlagBearer, True);
      goWalkTo:       group.OrderWalk(TARGET, True, wtokAIAttackCustomPos);
    end;

    first := 0;
    repeat
      Check(Tick < MAX_TICKS, '%s: after %d ticks the soldiers are at %s, %d of %d pieces stand', [GetEnumName(TypeInfo(TKMGroupOrder), Ord(aOrder)), Tick,
            group.Position.ToString, gTerrain.WallCount, pieces]);
      PlayOn;
      if gTerrain.WallCount = pieces then
        Check(group.Order = aOrder, 'the soldiers forgot their order: %s', [OrderName(group)])
      else
      if first = 0 then
        first := Tick;
      case aOrder of
        goAttackHouse:  isDone := store.IsDestroyed;
        goAttackUnit:   isDone := enemy.IsDead;
      else
        isDone := KMLength(group.Position, TARGET) < 3;
      end;
    until isDone;
    TestMeasure('%s behind %d walls: first piece after %d ticks, done after %d, %d pieces broken',
                [GetEnumName(TypeInfo(TKMGroupOrder), Ord(aOrder)), aThickness, first, Tick, pieces - gTerrain.WallCount]);
  end;

begin
  Play(goAttackHouse, 1);
  Play(goAttackUnit, 1);
  Play(goWalkTo, 1);
  Play(goAttackHouse, 3);
end;


// A pass of three tiles with a wall, defenders right behind it and a crowd before it. Those who have to wait see the defenders all the time,
// but nobody lets go of the wall because of them
procedure ComputerInPass;
const
  MAX_TICKS = 2500;
  GROUPS = 3;
  MEN = 18;
var
  I, Y, rock: Integer;
  store: TKMHouse;
begin
  StartWar;
  rock := GetRock;
  for Y := 1 to gTerrain.MapY - 1 do
    if not InRange(Y, MID_Y - 1, MID_Y + 1) then
      Check(gTerrain.ScriptTrySetTileObject(BARRIER_X, Y, rock), 'no rock at %d', [Y]);
  AddWalls(0, BARRIER_X, MID_Y - 1, BARRIER_X, MID_Y + 1);
  store := gHands[0].AddHouse(htStore, 48, MID_Y - 1, False);
  gHands[0].AddUnitGroup(utMilitia, KMPoint(BARRIER_X + 1, MID_Y), dirW, 9, 18);
  for I := 0 to GROUPS - 1 do
    gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(14, MID_Y - 10 + 10 * I), dirE, 6, MEN);
  PlayOn;
  for I := 0 to GROUPS - 1 do
    gHands[COMPUTER].UnitGroups[I].OrderAttackHouse(store, True);
  while gTerrain.WallCount = 3 do
  begin
    Check(Tick < MAX_TICKS, 'the wall still stands after %d ticks', [Tick]);
    PlayOn;
  end;
  TestMeasure('%d soldiers before 3 pieces: the first one is broken after %d ticks', [GROUPS * MEN, Tick]);
end;


// A gap of one tile, closed by the only piece of wall on the map. When it has fallen they go on, although there is no wall any more
procedure ComputerLastPiece;
const
  MAX_TICKS = 2500;
var
  Y, rock: Integer;
  store: TKMHouse;
begin
  StartWar;
  rock := GetRock;
  for Y := 1 to gTerrain.MapY - 1 do
    if Y <> MID_Y then
      Check(gTerrain.ScriptTrySetTileObject(BARRIER_X, Y, rock), 'no rock at %d', [Y]);
  AddWalls(0, BARRIER_X, MID_Y, BARRIER_X, MID_Y);
  store := gHands[0].AddHouse(htStore, 48, MID_Y - 1, False);
  gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(20, MID_Y), dirE, 3, 9);
  PlayOn;
  gHands[COMPUTER].UnitGroups[0].OrderAttackHouse(store, True);
  while not store.IsDestroyed do
  begin
    Check(Tick < MAX_TICKS, 'after %d ticks the soldiers are at %s, %d pieces stand', [Tick, gHands[COMPUTER].UnitGroups[0].Position.ToString, gTerrain.WallCount]);
    PlayOn;
  end;
  TestMeasure('store destroyed after %d ticks', [Tick]);
end;


// Archers of the player shoot over the wall at those who break it, and there is a way to them through a gate far away. The soldiers go on breaking,
// they don't run after everybody who hits them
procedure ComputerUnderFire;
const
  MAX_TICKS = 1500;
  GROUPS = 4;
  MEN = 12;
var
  I: Integer;
  store: TKMHouse;
begin
  StartWar;
  AddBarrier(0, BARRIER_X, [4, 60]);
  store := gHands[0].AddHouse(htStore, 54, MID_Y - 1, False);
  gHands[0].AddUnitGroup(utBowman, KMPoint(BARRIER_X + 4, MID_Y), dirW, 9, 18);
  for I := 0 to GROUPS - 1 do
    gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(14, MID_Y - 9 + 6 * I), dirE, 6, MEN);
  PlayOn;
  for I := 0 to GROUPS - 1 do
    gHands[COMPUTER].UnitGroups[I].OrderAttackHouse(store, True);
  while gTerrain.WallCount = gTerrain.MapY - 1 do
  begin
    Check(Tick < MAX_TICKS, 'the wall still stands after %d ticks, %d of %d soldiers live', [Tick, CountSoldiers(COMPUTER, 1, 63), GROUPS * MEN]);
    PlayOn;
  end;
  TestMeasure('first piece after %d ticks, %d of %d soldiers live', [Tick, CountSoldiers(COMPUTER, 1, 63), GROUPS * MEN]);
end;


// Where there is a gap they go around, however long the way is, and touch no wall. Also when a gate in the middle stands open until they come.
// When the gap is closed for a moment, just when the first one wants to go through, nobody forgets why he came
procedure ComputerDetour;
const
  CLOSED_TICKS = 25;
  MAX_TICKS = 4000;
  MAX_IDLE = 100;

  procedure Play(const aGates: array of Integer; aGapY: Integer; aIsClosed: Boolean);
  var
    I, health, idle, openTick: Integer;
    what: string;
    store: TKMHouse;
    group: TKMUnitGroup;
  begin
    what := Format('gap %d tiles away, %d gates%s', [aGapY - MID_Y, Length(aGates), IfThen(aIsClosed, ', closed for a moment')]);
    StartWar;
    AddBarrier(0, BARRIER_X, aGates);
    WallAt(BARRIER_X, aGapY).Demolish(0, True);
    store := gHands[0].AddHouse(htStore, 48, MID_Y, False);
    group := gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(14, MID_Y), dirE, 3, 9);
    PlayOn;
    health := WallHealth(0);
    group.OrderAttackHouse(store, True);
    idle := 0;
    openTick := 0;
    while not store.IsDestroyed do
    begin
      Check(Tick < MAX_TICKS, '%s: the soldiers are still at %s', [what, group.Position.ToString]);
      PlayOn;
      if Tick = openTick then
        WallAt(BARRIER_X, aGapY).Demolish(0, True);
      Check((WallHealth(0) = health) or (openTick > 0), '%s: they attack the wall', [what]);

      for I := 0 to group.Count - 1 do
      begin
        Inc(idle, Ord(group.Members[I].IsIdle));
        if aIsClosed and (openTick = 0) and (KMLength(group.Members[I].Position, KMPoint(BARRIER_X, aGapY)) <= 1) then
        begin
          gHands[0].AddHouse(htWall, BARRIER_X, aGapY, False);
          openTick := Tick + CLOSED_TICKS;
        end;
      end;
    end;
    Check((openTick > 0) = aIsClosed, '%s: it was not closed', [what]);
    Check(idle <= MAX_IDLE, '%s: the men had nothing to do for %d ticks', [what, idle]);
    TestMeasure('%s: store destroyed after %d ticks', [what, Tick]);
  end;

begin
  Play([], 52, False);
  Play([MID_Y], 52, False);
  Play([MID_Y], 52, True);
  Play([MID_Y], 38, True); // The last ones still keep the gate shut then, so there is no way at all
end;


// Every gate shuts in front of them, and opens again when they go to the next one. They don't walk to and fro between two gates.
// They break one that is kept shut, and go through one that is held open
procedure ComputerAtGates;
const
  MAX_TICKS = 6000;

  procedure Play(const aGates: array of Integer; aMode: TKMDeliveryMode; const aWhat: string);
  var
    I, K, pieces, first, turns, oldY, dir: Integer;
    store: TKMHouse;
    group: TKMUnitGroup;
  begin
    StartWar;
    AddBarrier(0, BARRIER_X, aGates);
    for I := 0 to High(aGates) do
      for K := -1 to 1 do
        WallAt(BARRIER_X, aGates[I] + K).SetDeliveryModeInstantly(aMode);
    pieces := gTerrain.WallCount;
    store := gHands[0].AddHouse(htStore, 48, MID_Y, False);
    group := gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(14, MID_Y), dirE, 3, 9);
    PlayOn(20);
    group.OrderAttackHouse(store, True);

    first := 0;
    turns := 0;
    dir := 0;
    oldY := group.Position.Y;
    while not store.IsDestroyed do
    begin
      Check(Tick < MAX_TICKS, '%s: after %d ticks the soldiers are at %s, and turned around %d times', [aWhat, Tick, group.Position.ToString, turns]);
      PlayOn;
      if (first = 0) and (gTerrain.WallCount < pieces) then
        first := Tick;
      if (Tick mod 50 = 0) and (Abs(group.Position.Y - oldY) > 3) then
      begin
        if Sign(group.Position.Y - oldY) = -dir then
          Inc(turns);
        dir := Sign(group.Position.Y - oldY);
        oldY := group.Position.Y;
      end;
    end;
    Check((first = 0) = (aMode = dmTakeOut), '%s: first piece after %d ticks', [aWhat, first]);
    TestMeasure('%s: first piece after %d ticks, store destroyed after %d, turned around %d times', [aWhat, first, Tick, turns]);
  end;

begin
  Play([MID_Y], dmTakeOut, 'one gate held open');
  Play([MID_Y], dmClosed, 'one gate kept shut');
  Play([MID_Y], dmDelivery, 'one gate');
  Play([20, 44], dmDelivery, 'two gates');
  Play([12, 32, 52], dmDelivery, 'three gates');
end;


// An archer stands in the open gate of the player and has nothing to do, while the others wait before it. He goes to them, and the gate can shut
procedure ComputerInGate;
const
  GATE: TKMPoint = (X: BARRIER_X; Y: MID_Y);
  MAX_TICKS = 200;
var
  group: TKMUnitGroup;
begin
  StartWar;
  gHands[0].AddRoad(GATE);
  AddBarrier(0, BARRIER_X, []);
  gHands[0].AddHouse(htStore, 50, MID_Y - 1, False);
  PlayOn(20);
  group := gHands[COMPUTER].AddUnitGroup(utBowman, GATE, dirE, 1, 3);
  PlayOn;
  group.OrderAttackHouse(gHands[0].FindHouse(htStore), True);
  while not group.IsAtObstacle do
  begin
    Check(Tick < MAX_TICKS, 'the open gate is no obstacle', []);
    PlayOn;
  end;
  group.Members[0].OrderWalk(GATE);
  while not WallAt(GATE.X, GATE.Y).IsShut do
  begin
    Check(Tick < MAX_TICKS, 'somebody stays in the gate', []);
    PlayOn;
  end;
  TestMeasure('shut after %d ticks', [Tick]);
end;


// A gate right before the house, and a breach so far away that it is faster to break the gate: 108 tiles there and as many back. The first group shuts the
// gate, the second one comes when it is shut already. Nobody walks to the breach. One that is not so far away they take
procedure ComputerFarBreach;
const
  MAP_SIZE = 128;
  GATE_Y = 12;
  MAX_TICKS = 2500;
  SECOND_GROUP = 250;

  procedure Play(aBreachY: Integer);
  var
    I, K, farthest, health: Integer;
    store: TKMHouse;
    groups: array [0..1] of TKMUnitGroup;
  begin
    StartArena(SIEGE_MISSION, MAP_SIZE);
    gHands[COMPUTER].HandType := hndComputer;
    gHands[COMPUTER].AI.Setup.AutoBuild := False;
    AddBarrier(0, BARRIER_X, [GATE_Y]);
    WallAt(BARRIER_X, aBreachY).Demolish(0, True);
    health := WallHealth(0);
    store := gHands[0].AddHouse(htStore, BARRIER_X + 14, GATE_Y, False);
    for I := 0 to High(groups) do
      groups[I] := gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(12 - 6 * I, GATE_Y), dirE, 3, 9);
    PlayOn;
    groups[0].OrderAttackHouse(store, True);
    farthest := 0;
    while not store.IsDestroyed do
    begin
      Check(Tick < MAX_TICKS, 'breach at %d: after %d ticks they are at %s and %s', [aBreachY, Tick, groups[0].Position.ToString, groups[1].Position.ToString]);
      PlayOn;
      if Tick = SECOND_GROUP then
        groups[1].OrderAttackHouse(store, True);
      for I := 0 to High(groups) do
        for K := 0 to groups[I].Count - 1 do
          farthest := Max(farthest, groups[I].Members[K].Position.Y);
    end;
    if aBreachY > GATE_Y + 50 then
      Check((farthest < GATE_Y + 20) and (WallHealth(0) < health), 'somebody walks to %d, on the way to the breach at %d', [farthest, aBreachY])
    else
      Check(WallHealth(0) = health, 'they attack the wall, although there is a breach at %d', [aBreachY]);
    TestMeasure('breach %d tiles from the gate: store destroyed after %d ticks', [aBreachY - GATE_Y, Tick]);
  end;

begin
  Play(120);
  Play(40);
end;


// Three pieces close a pass. The next pass, with three more pieces, is only a few tiles away, but a long ridge lies before the wall between the two.
// Riders who find no free piece in the first pass wait there, and don't go around the ridge
procedure ComputerBesideRocks;
const
  PASS_1 = 22; // The middle of it
  PASS_2 = 27;
  RIDGE_Y = 25;
  RIDGE_LEFT = 5;
  MAX_TICKS = 2500;
var
  X, Y, rock, K, farthest: Integer;
  store: TKMHouse;
  riders: TKMUnitGroup;
begin
  StartWar;
  rock := GetRock;
  for Y := 1 to gTerrain.MapY - 1 do
    if not InRange(Y, PASS_1 - 1, PASS_1 + 1) and not InRange(Y, PASS_2 - 1, PASS_2 + 1) then
      Check(gTerrain.ScriptTrySetTileObject(BARRIER_X, Y, rock), 'no rock at %d', [Y]);
  for X := RIDGE_LEFT to BARRIER_X - 1 do
    Check(gTerrain.ScriptTrySetTileObject(X, RIDGE_Y, rock), 'no rock at %d', [X]);
  AddWalls(0, BARRIER_X, PASS_1 - 1, BARRIER_X, PASS_1 + 1);
  AddWalls(0, BARRIER_X, PASS_2 - 1, BARRIER_X, PASS_2 + 1);
  store := gHands[0].AddHouse(htStore, 48, PASS_1, False);
  riders := gHands[COMPUTER].AddUnitGroup(utKnight, KMPoint(20, PASS_1 - 3), dirE, 4, 14);
  PlayOn;
  riders.OrderAttackHouse(store, True);
  farthest := 0;
  while gTerrain.WallCount = 6 do
  begin
    Check(Tick < MAX_TICKS, 'the wall still stands', []);
    PlayOn;
    for K := 0 to riders.Count - 1 do
      farthest := Max(farthest, riders.Members[K].Position.Y);
  end;
  Check(farthest < RIDGE_Y, 'somebody rides around the ridge', []);
  TestMeasure('first piece after %d ticks, all riders stay in their pass', [Tick]);
end;


// Archers can't harm a wall. As long as there are others who can, they wait behind them, also when those come later. When nobody is left they go home,
// and the gate where they stood opens. On the way there without a post for them, too
procedure ComputerArchersLeft;
const
  HOME: TKMPoint = (X: 8; Y: 12);
  GATE_Y = 40;
  MAX_TICKS = 2500;
  HOME_RADIUS = 12;

  procedure Play(aHasSwords, aHasPost: Boolean);
  var
    start: Integer;
    what: string;
    archers, swords: TKMUnitGroup;
    store: TKMHouse;
  begin
    what := Format('%s, %s', [IfThen(aHasSwords, 'with swords', 'alone'), IfThen(aHasPost, 'with a post', 'without a post')]);
    StartWar;
    AddBarrier(0, BARRIER_X, [GATE_Y]);
    store := gHands[0].AddHouse(htStore, 54, GATE_Y, False);
    gHands[COMPUTER].AddHouse(htStore, HOME.X, HOME.Y - 1, False);
    if aHasPost then
      gHands[COMPUTER].AI.General.DefencePositions.Add(KMPointDir(HOME.X + 3, HOME.Y + 6, dirE), gtRanged, 10, dtFrontLine);
    archers := gHands[COMPUTER].AddUnitGroup(utBowman, KMPoint(BARRIER_X - 6, GATE_Y), dirE, 3, 6);
    PlayOn;
    archers.OrderAttackHouse(store, True);
    if aHasSwords then
    begin
      swords := gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(6, GATE_Y + 10), dirE, 3, 9);
      swords.OrderAttackHouse(store, True);
      while swords.Position.X < BARRIER_X - 3 do
      begin
        Check(Tick < MAX_TICKS, '%s: the swords do not come', [what]);
        PlayOn;
        Check(KMLength(archers.Position, KMPoint(BARRIER_X, GATE_Y)) < HOME_RADIUS, '%s: the archers leave although there are others', [what]);
      end;
      swords.KillGroup;
    end;
    start := Tick;
    while (KMLength(archers.Position, HOME) > HOME_RADIUS) or WallAt(BARRIER_X, GATE_Y).IsShut do
    begin
      Check(Tick - start < MAX_TICKS, '%s: after %d ticks the archers are at %s, the gate is %s', [what, Tick - start, archers.Position.ToString,
            IfThen(WallAt(BARRIER_X, GATE_Y).IsShut, 'shut', 'open')]);
      PlayOn;
    end;
    TestMeasure('%s: the archers are at home %d ticks later', [what, Tick - start]);
  end;

begin
  Play(False, True);
  Play(True, True);
  Play(True, False);
end;


// Many men queue before a breach of one piece. The machines make it wider meanwhile
procedure ComputerWidensBreach;
const
  WALL_X = 34;
  SWORDS = 9; // Groups of 12
  MAX_TICKS = 3000;
var
  I, K, pieces, first, shots, idle, men: Integer;
  store: TKMHouse;
  machines: TKMUnitGroup;

  function CountOutside: Integer;
  begin
    Result := CountSoldiers(COMPUTER, 1, WALL_X) - machines.Count;
  end;

begin
  StartWar;
  AddWalls(0, WALL_X, 1, WALL_X, gTerrain.MapY - 1);
  pieces := gTerrain.WallCount;
  store := gHands[0].AddHouse(htStore, WALL_X + 20, MID_Y - 1, False);
  for I := 0 to SWORDS - 1 do
    gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(12 - 6 * (I mod 2), 14 + 4 * I), dirE, 3, 12);
  machines := gHands[COMPUTER].AddUnitGroup(utCatapult, KMPoint(20, MID_Y), dirE, 3, 3);
  PlayOn;
  for I := 0 to gHands[COMPUTER].UnitGroups.Count - 1 do
    gHands[COMPUTER].UnitGroups[I].OrderAttackHouse(store, True);
  while gTerrain.WallCount = pieces do
  begin
    Check(Tick < MAX_TICKS, 'the wall still stands', []);
    PlayOn;
  end;

  first := Tick;
  men := CountOutside;
  shots := 0;
  idle := 0;
  while not store.IsDestroyed do
  begin
    Check(Tick < MAX_TICKS, 'the store stands, %d men are still outside', [CountOutside]);
    PlayOn;
    for K := 0 to machines.Count - 1 do
      Inc(shots, Ord(machines.Members[K].LastShootTime = gGame.Params.Tick));
    Inc(idle, Ord(machines.FlagBearer.IsIdle));
  end;
  TestMeasure('breach after %d ticks, store destroyed %d later by %d of %d men; the machines shot %d times meanwhile and had nothing to do for %d ticks; %d pieces broken, %d own men lost',
              [first, Tick - first, men - CountOutside, men, shots, idle, pieces - gTerrain.WallCount, SWORDS * 12 - CountSoldiers(COMPUTER, 1, 63) + machines.Count]);
  Check((shots > 0) and (pieces - gTerrain.WallCount > 1), 'the machines do not widen the breach', []);
end;


// The attack of an army with soldiers, archers and siege machines on a town far behind its wall. The machines shoot at the wall, the archers wait
// behind the others, and in the end all of them are in the town
procedure ComputerArmy;
const
  WALL_X = 36;
  MAX_TICKS = 6000;
  ARMY: array [0..3] of TKMUnitType = (utSwordFighter, utPikeman, utBowman, utCatapult);
var
  I, K, pieces, first, shots, arrows, atWall, soldiers: Integer;
  store: TKMHouse;
  groups: array [0..3] of TKMUnitGroup;
begin
  StartWar;
  AddBarrier(0, WALL_X, []);
  pieces := gTerrain.WallCount;
  store := gHands[0].AddHouse(htStore, 59, MID_Y, False);
  gHands[COMPUTER].AddHouse(htStore, 6, MID_Y, False);
  gHands[COMPUTER].AI.General.DefencePositions.Add(KMPointDir(14, 50, dirE), gtMelee, 10, dtFrontLine);
  gHands[COMPUTER].AddUnitGroup(utMilitia, KMPoint(14, 50), dirE, 3, 9);
  for I := 0 to High(ARMY) do
    groups[I] := gHands[COMPUTER].AddUnitGroup(ARMY[I], KMPoint(10, 14 + 8 * I), dirE, 3, IfThen(ARMY[I] = utCatapult, 2, 9));
  PlayOn(100);
  gHands[COMPUTER].AI.General.Attacks.AddAttack(aatOnce, 0, 27, 1, 1, 1, 0, False, attClosestBuildingFromArmy, 0, KMPOINT_ZERO);
  soldiers := CountSoldiers(COMPUTER, 1, 63);

  first := 0;
  shots := 0;
  arrows := 0;
  atWall := 0;
  while not store.IsDestroyed do
  begin
    Check(Tick < MAX_TICKS, 'after %d ticks the groups are at %s, %s, %s and %s, %d of %d pieces stand', [Tick, groups[0].Position.ToString,
          groups[1].Position.ToString, groups[2].Position.ToString, groups[3].Position.ToString, gTerrain.WallCount, pieces]);
    PlayOn;
    if first <> 0 then Continue;

    if gTerrain.WallCount < pieces then
      first := Tick;
    for I := 0 to High(ARMY) do
      for K := 0 to groups[I].Count - 1 do
      begin
        if ARMY[I] = utBowman then
          Check(groups[I].Members[K].Position.X <= WALL_X - 3, 'an archer is at the wall', []);
        if groups[I].Members[K].LastShootTime = gGame.Params.Tick then
          if ARMY[I] = utBowman then
            Inc(arrows)
          else
            Inc(shots);
        if (atWall = 0) and (groups[I].Members[K].Position.X = WALL_X - 1) then
          atWall := Tick;
      end;
  end;
  Check(shots > 0, 'the machines do not shoot at the wall', []);
  TestMeasure('soldiers at the wall after %d ticks, first piece after %d, store destroyed after %d; %d shots by 2 catapults and %d arrows before; %d pieces broken; %d of %d soldiers lost',
              [atWall, first, Tick, shots, arrows, pieces - gTerrain.WallCount, soldiers - CountSoldiers(COMPUTER, 1, 63), soldiers]);
end;


// The target is so close behind the wall that archers and machines stop right behind the breach. The soldiers go in before them
procedure ComputerBreach;
const
  WALL_X = 40;
  MAX_TICKS = 3000;
  MAX_TICKS_IN = 600;
  ARMY: array [0..3] of TKMUnitType = (utSwordFighter, utPikeman, utCrossbowman, utCatapult);
var
  I, pieces, first, men: Integer;
  store: TKMHouse;
  groups: array [0..3] of TKMUnitGroup;

  // Swords and pikes that are still before the wall
  function CountOutside: Integer;
  var
    G, K: Integer;
  begin
    Result := 0;
    for G := 0 to 1 do
      for K := 0 to groups[G].Count - 1 do
        Inc(Result, Ord(groups[G].Members[K].Position.X <= WALL_X));
  end;

begin
  StartWar;
  AddBarrier(0, WALL_X, [MID_Y]);
  pieces := gTerrain.WallCount;
  store := gHands[0].AddHouse(htStore, WALL_X + 13, MID_Y - 1, False);
  for I := 0 to High(ARMY) do
    groups[I] := gHands[COMPUTER].AddUnitGroup(ARMY[I], KMPoint(18, MID_Y - 3 + 3 * I), dirE, 6, IfThen(ARMY[I] = utCatapult, 2, 12)).GetPointer;
  PlayOn;
  for I := 0 to High(ARMY) do
    groups[I].OrderAttackHouse(store, True);
  men := CountOutside;
  while gTerrain.WallCount = pieces do
  begin
    Check(Tick < MAX_TICKS, 'the wall still stands', []);
    PlayOn;
  end;
  first := Tick;
  while CountOutside > 0 do
  begin
    Check(Tick - first < MAX_TICKS_IN, '%d of %d soldiers are still outside %d ticks after the breach', [CountOutside, men, Tick - first]);
    PlayOn;
  end;
  TestMeasure('breach after %d ticks, all %d soldiers are in %d later, %d men lost', [first, men, Tick - first,
              3 * 12 + 2 - CountSoldiers(COMPUTER, 1, 63)]);
end;


// There is a breach of one piece already, and archers come to it first. They stop to shoot as soon as the house is in range, and that can be in the
// breach. The others have to get in all the same
procedure ComputerArchersFirst;
const
  NEAREST = 6;
  FARTHEST = 16;
  MAX_TICKS = 1500; // Six archers alone need twice as long

  // Returns after how many ticks the house is destroyed
  function Play(aTilesBehind: Integer): Integer;
  const
    MEN = 24;
  var
    store: TKMHouse;
    archers, others: TKMUnitGroup;
  begin
    StartWar;
    AddBarrier(0, BARRIER_X, []);
    WallAt(BARRIER_X, MID_Y).Demolish(0, True);
    store := gHands[0].AddHouse(htStore, BARRIER_X + aTilesBehind, MID_Y, False);
    archers := gHands[COMPUTER].AddUnitGroup(utBowman, KMPoint(BARRIER_X - 8, MID_Y), dirE, 2, 6);
    others := gHands[COMPUTER].AddUnitGroup(utAxeFighter, KMPoint(BARRIER_X - 16, MID_Y), dirE, 4, MEN);
    PlayOn;
    archers.OrderAttackHouse(store, True);
    others.OrderAttackHouse(store, True);
    while not store.IsDestroyed do
    begin
      Check(Tick < MAX_TICKS, 'store %d tiles behind the wall: it still stands after %d ticks, %d of %d men are in', [aTilesBehind, Tick,
            CountSoldiers(COMPUTER, BARRIER_X + 1, 63), MEN]);
      PlayOn;
    end;
    Result := Tick;
  end;

var
  I, slowest: Integer;
begin
  slowest := 0;
  for I := NEAREST to FARTHEST do
    slowest := Max(slowest, Play(I));
  TestMeasure('a store %d to %d tiles behind the wall is destroyed after %d ticks at the latest', [NEAREST, FARTHEST, slowest]);
end;


// A computer player's town behind a wall, with one gate in the middle. A rider of the first player close to it keeps it shut.
// He stands between rocks, so that the soldiers who come out don't stop to fight him. The way to him is open after FreeRider
const
  RIDER: TKMPoint = (X: BARRIER_X + 2; Y: MID_Y - 3);

procedure SetRocks(aObject: Integer);
var
  X, Y: Integer;
begin
  for Y := RIDER.Y - 1 to RIDER.Y + 1 do
    for X := RIDER.X - 1 to RIDER.X + 1 do
      if (X <> RIDER.X) or (Y <> RIDER.Y) then
        Check(gTerrain.ScriptTrySetTileObject(X, Y, aObject), 'no rock', []);
end;


procedure StartSiege(out aGate: TKMHouseWall; out aRider: TKMUnitGroup);
var
  I: Integer;
begin
  StartWar;
  gHands[COMPUTER].AddHouse(htStore, 6, MID_Y - 1, False);
  gHands[0].AddHouse(htStore, 58, MID_Y - 1, False);
  AddBarrier(COMPUTER, BARRIER_X, [MID_Y]);
  aGate := WallAt(BARRIER_X, MID_Y);
  aRider := gHands[0].AddUnitGroup(utKnight, RIDER, dirW, 1, 1);
  SetRocks(GetRock);
  PlayOn(20);
  for I := -1 to 1 do
    Check(WallAt(BARRIER_X, MID_Y + I).IsShut, 'the gate is open for the rider', []);
end;


// One rider in front of the gate can't lock an army in: the gate opens for soldiers who want to attack, when they are there, and shuts behind them.
// It stays shut for those who go to a guard post, and a human player's gate stays shut in any case
procedure ComputerSally;
const
  GROUPS = 4;
  MEN = 9;
  MAX_TICKS = 1500;
  AWAY: TKMPoint = (X: 50; Y: 10);
var
  I, K, start, opened, closest, allOut, openTicks: Integer;
  gate: TKMHouseWall;
  rider, guards: TKMUnitGroup;
  army: array [0..GROUPS - 1] of TKMUnitGroup;
  isHuman: Boolean;
begin
  for isHuman := False to True do
  begin
    StartSiege(gate, rider);
    guards := gHands[COMPUTER].AddUnitGroup(utPikeman, KMPoint(26, 40), dirE, 3, 3);
    for I := 0 to GROUPS - 1 do
      army[I] := gHands[COMPUTER].AddUnitGroup(TKMUnitType(IfThen(I = 3, Ord(utBowman), Ord(utSwordFighter))), KMPoint(10, 14 + 9 * I), dirE, 3, MEN);

    guards.OrderWalk(KMPoint(44, 40), True, wtokAIGotoDefencePos);
    for I := 1 to 300 do
    begin
      PlayOn;
      Check(gate.IsShut, 'the gate opens for guards', []);
    end;

    if isHuman then
    begin
      gHands[COMPUTER].HandType := hndHuman;
      rider.FlagBearer.HitPointsInvulnerable := True; // Archers who wait at the gate shoot over it
    end;
    for I := 0 to GROUPS - 1 do
      army[I].OrderAttackHouse(gHands[0].FindHouse(htStore), True);
    start := Tick;
    opened := 0;
    closest := 0;
    allOut := 0;
    openTicks := 0;
    while Tick - start < MAX_TICKS do
    begin
      PlayOn;
      Inc(openTicks, Ord(not gate.IsShut));
      if (opened = 0) and not gate.IsShut then
      begin
        opened := Tick - start;
        closest := MaxInt;
        for I := 0 to GROUPS - 1 do
          for K := 0 to army[I].Count - 1 do
            closest := Min(closest, Round(KMLength(army[I].Members[K].Position, gate.Position)));
      end;
      if CountSoldiers(COMPUTER, BARRIER_X + 1, 63) = GROUPS * MEN then
      begin
        allOut := Tick - start;
        Break;
      end;
    end;

    if isHuman then
    begin
      Check(opened = 0, 'the gate of a human player opened by itself', []);
      TestMeasure('a human player''s gate stays shut', []);
      Continue;
    end;

    Check(allOut > 0, 'after %d ticks only %d of %d soldiers are out', [MAX_TICKS, CountSoldiers(COMPUTER, BARRIER_X + 1, 63), GROUPS * MEN]);
    Check(closest <= 10, 'the gate opens when the next soldier is %d tiles away', [closest]);
    TestMeasure('the gate opens %d ticks after the order, with the first soldier %d tiles away; %d soldiers out after %d ticks, open for %d of them',
                [opened, closest, GROUPS * MEN, allOut, openTicks]);

    start := Tick;
    while not gate.IsShut do
    begin
      Check(Tick - start < 150, 'the gate does not shut behind them', []);
      PlayOn;
    end;
    TestMeasure('shut %d ticks later', [Tick - start]);
    Check(CountSoldiers(COMPUTER, 1, BARRIER_X - 1) = guards.Count, 'the guards went out, too', []);

    SetRocks(OBJ_NONE);
    rider.OrderWalk(AWAY, True, wtokPlayerOrder);
    start := Tick;
    while gate.IsShut do
    begin
      Check(Tick - start < 300, 'the gate stays shut without the rider', []);
      PlayOn;
    end;
    TestMeasure('open again %d ticks after the rider got the order to leave', [Tick - start]);
  end;
end;


// The fort in the pass of The Shattered Kingdom 15. The army of another computer player behind it has to go through its gate, and a rider of the player
// stands before it all the time
procedure ComputerAllyGate;
const
  FORT = 3;
  ARMY = 2;
  GATE: TKMPoint = (X: 141; Y: 90); // The piece in the middle
  RIDER: TKMPoint = (X: 141; Y: 94);
  MAX_TICKS = 6000;
var
  inside: array [1..MAX_MAP_SIZE, 1..MAX_MAP_SIZE] of Boolean;

  // Those who have the order to attack
  function CountInside: Integer;
  var
    I, K: Integer;
    G: TKMUnitGroup;
  begin
    Result := 0;
    for I := 0 to gHands[ARMY].UnitGroups.Count - 1 do
    begin
      G := gHands[ARMY].UnitGroups[I];
      if not G.IsDead and (G.Order = goAttackHouse) then
        for K := 0 to G.Count - 1 do
          Inc(Result, Ord(inside[G.Members[K].Position.Y, G.Members[K].Position.X]));
    end;
  end;

  function IsGateShut: Boolean;
  begin
    Result := WallAt(GATE.X - 1, GATE.Y).IsShut and WallAt(GATE.X, GATE.Y).IsShut and WallAt(GATE.X + 1, GATE.Y).IsShut;
  end;

var
  I, X, Y, start, men, half, shutTicks: Integer;
  home: TKMPoint;
begin
  gGameApp.NewGameCampaignMap('TSK', 14);
  if gTerrain.WallCount = 0 then // The mission can start with this wall
  begin
    for X := -1 to 1 do
      gHands[FORT].AddRoad(KMPoint(GATE.X + X, GATE.Y));
    AddWalls(FORT, 137, 89, 137, 89);
    AddWalls(FORT, 137, GATE.Y, 145, GATE.Y);
    AddWalls(FORT, 150, 99, 150, 100);
  end;
  gHands[0].AddUnitGroup(utKnight, RIDER, dirN, 1, 1);
  while not IsGateShut do
  begin
    Check(Tick < MAX_TICKS, 'the gate does not shut', []);
    PlayOn;
  end;

  home := gHands[FORT].FindHouse(htStore).PointBelowEntrance;
  for Y := 1 to gTerrain.MapY - 1 do
    for X := 1 to gTerrain.MapX - 1 do
      inside[Y, X] := gTerrain.CheckPassability(KMPoint(X, Y), tpWalk) and CanWalk(home, KMPoint(X, Y));
  for I := 0 to gHands[ARMY].UnitGroups.Count - 1 do
    if not gHands[ARMY].UnitGroups[I].IsRanged then
      gHands[ARMY].UnitGroups[I].OrderAttackHouse(gHands[0].FindHouse(htStore), True);

  men := CountInside;
  Check(men > 0, 'there is no army', []);
  half := 0;
  shutTicks := 0;
  start := Tick;
  while CountInside > 0 do
  begin
    Check(Tick - start < MAX_TICKS, '%d of %d men are still inside', [CountInside, men]);
    PlayOn;
    Inc(shutTicks, Ord(IsGateShut));
    if (half = 0) and (CountInside <= men div 2) then
      half := Tick - start;
  end;
  TestMeasure('%d men get the order to attack: half of them are out after %d ticks, all after %d; the gate was shut for %d of them',
              [men, half, Tick - start, shutTicks]);
end;


// What the ticks take, in ms
type
  TKMTickTimes = record
    Count: Integer;
    Total, Slowest: Int64;
    procedure Play;
    function ToString: string;
  end;

procedure TKMTickTimes.Play;
const
  PICTURE_PACE = 20; // TestPlay draws one in these ticks
var
  time: Int64;
begin
  time := TimeGetUsec;
  TestPlay(1);
  time := TimeGetUsec - time;
  Inc(Count);
  Inc(Total, time);
  if Tick mod PICTURE_PACE <> 0 then
    Slowest := Max(Slowest, time);
end;


function TKMTickTimes.ToString: string;
begin
  Result := Format('%.2f ms on average, slowest %.1f ms in %d ticks', [Total / Max(Count, 1) / 1000, Slowest / 1000, Count]);
end;


// Ten groups in front of a closed wall on the largest map, compared with the same attack without the wall, and under fire until the first piece falls.
// And ten groups of archers behind their own wall, at which siege machines shoot that are too far away for them
procedure ComputerSpeed;
const
  MAP_SIZE = 256;
  WALL_X = 150;
  GROUPS = 10;
  MEN = 12;
  MAX_TICKS = 6000;

  procedure StartLarge;
  begin
    StartArena(SIEGE_MISSION, MAP_SIZE);
    gHands[COMPUTER].HandType := hndComputer;
    gHands[COMPUTER].AI.Setup.AutoBuild := False;
  end;

  procedure Attack(aWalls: Boolean; const aGates: array of Integer; aArchers: Integer; const aWhat: string);
  var
    I, pieces: Integer;
    order, play: TKMTickTimes;
    store: TKMHouse;
    army: array [0..GROUPS - 1] of TKMUnitGroup;
  begin
    StartLarge;
    if aWalls then
      AddBarrier(0, WALL_X, aGates);
    store := gHands[0].AddHouse(htStore, 200, 128, False);
    for I := 0 to GROUPS - 1 do
      army[I] := gHands[COMPUTER].AddUnitGroup(TKMUnitType(IfThen(I mod 3 = 2, Ord(utBowman), Ord(utSwordFighter))), KMPoint(60, 74 + 12 * I), dirE, 4, MEN);
    for I := 0 to aArchers - 1 do
      gHands[0].AddUnitGroup(utBowman, KMPoint(WALL_X + 4, 74 + 12 * I), dirW, MEN, MEN);
    pieces := gTerrain.WallCount;
    TestPlay(20);
    for I := 0 to GROUPS - 1 do
      army[I].OrderAttackHouse(store, True);
    FillChar(order, SizeOf(order), #0);
    FillChar(play, SizeOf(play), #0);
    order.Play; // Here the men look for their ways, as they always did
    while not store.IsDestroyed and ((aArchers = 0) or (gTerrain.WallCount = pieces)) do
    begin
      Check(play.Count < MAX_TICKS, '%s: the store stands after %d ticks', [aWhat, play.Count]);
      play.Play;
    end;
    TestMeasure('%s: %s; %.1f ms when the order is given', [aWhat, play.ToString, order.Slowest / 1000]);
  end;

  procedure Defend;
  var
    I: Integer;
    play: TKMTickTimes;
    wall: TKMHouse;
  begin
    StartLarge;
    AddBarrier(COMPUTER, WALL_X, [128]);
    for I := 0 to GROUPS - 1 do
    begin
      gHands[COMPUTER].AI.General.DefencePositions.Add(KMPointDir(140, 80 + 4 * I, dirE), gtRanged, 40, dtFrontLine);
      gHands[COMPUTER].AddUnitGroup(utBowman, KMPoint(140, 80 + 4 * I), dirE, 9, 9);
    end;
    TestPlay(100);
    wall := WallAt(WALL_X, 100);
    gHands[0].AddUnitGroup(utCatapult, KMPoint(WALL_X + 10, 100), dirW, 1, 3).OrderAttackHouse(wall, True);
    FillChar(play, SizeOf(play), #0);
    while not wall.IsDestroyed do
    begin
      Check(play.Count < MAX_TICKS, 'the wall stands after %d ticks', [play.Count]);
      play.Play;
    end;
    TestMeasure('archers behind their wall under fire: %s', [play.ToString]);
  end;

begin
  gGameSettings.Autosave := False;
  try
    Attack(False, [], 0, 'no wall');
    Attack(True, [], 0, 'closed wall');
    Attack(True, [64, 128, 192], 0, 'wall with three gates');
    Attack(True, [64, 128, 192], GROUPS, 'the same with 120 archers behind it');
    Defend;
  finally
    gGameSettings.Autosave := True;
  end;
end;


// The newer AI attacks a town behind a wall
procedure ComputerNewer;
const
  MAX_TICKS = 6000;
  GROUPS = 4;
var
  I, first, pieces: Integer;
  store: TKMHouse;
begin
  StartMission(SIEGE_MISSION, '!SET_CURR_PLAYER 1 !SET_ADVANCED_AI_PLAYER !SET_CURR_PLAYER 0', '');
  Check((gGame <> nil) and gHands[COMPUTER].IsAdvancedAI, 'the arena does not start with the newer AI', []);
  gHands[COMPUTER].AI.Setup.AutoBuild := False;
  AddBarrier(0, BARRIER_X, []);
  pieces := gTerrain.WallCount;
  store := gHands[0].AddHouse(htStore, 50, MID_Y, False);
  gHands[COMPUTER].AddHouse(htStore, 8, MID_Y, False);
  for I := 0 to GROUPS - 1 do
    gHands[COMPUTER].AddUnitGroup(TKMUnitType(IfThen(I = 3, Ord(utBowman), Ord(utSwordFighter))), KMPoint(14, 14 + 10 * I), dirE, 3, 9);
  gHands[COMPUTER].AI.Setup.AutoAttack := True;
  first := 0;
  while not store.IsDestroyed do
  begin
    Check(Tick < MAX_TICKS, 'after %d ticks %d of %d pieces stand', [Tick, gTerrain.WallCount, pieces]);
    PlayOn;
    if (first = 0) and (gTerrain.WallCount < pieces) then
      first := Tick;
  end;
  TestMeasure('first piece after %d ticks, store destroyed after %d', [first, Tick]);
end;


// Somebody attacks the wall of a computer player. His soldiers do what they do for a house: those at a guard post close by go for the attackers, through
// the gate, which opens for them. Archers shoot over the wall. When all is over they go back in
procedure ComputerDefence;
const
  MAX_TICKS = 3000;
  POSTS: array [0..2] of TKMPoint = ((X: 24; Y: 24), (X: 24; Y: 40), (X: 28; Y: 22));

  procedure Play(aType: TKMUnitType; aX, aY, aCount: Integer);
  var
    I, K, start, arrows, health: Integer;
    attackers: TKMUnitGroup;
    guards: array [0..2] of TKMUnitGroup;
    wall: TKMHouse;
  begin
    StartWar;
    gHands[COMPUTER].AddHouse(htStore, 6, MID_Y - 1, False);
    gHands[0].AddHouse(htStore, 58, MID_Y - 1, False);
    AddBarrier(COMPUTER, BARRIER_X, [MID_Y]);
    for I := 0 to High(POSTS) do
    begin
      gHands[COMPUTER].AI.General.DefencePositions.Add(KMPointDir(POSTS[I], dirE), TKMGroupType(IfThen(I = 2, Ord(gtRanged), Ord(gtMelee))), 25, dtFrontLine);
      guards[I] := gHands[COMPUTER].AddUnitGroup(TKMUnitType(IfThen(I = 2, Ord(utBowman), Ord(utSwordFighter))), POSTS[I], dirE, 3, 9);
    end;
    PlayOn(100);

    wall := WallAt(BARRIER_X, aY).GetPointer; // It can fall
    attackers := gHands[0].AddUnitGroup(aType, KMPoint(aX, aY), dirW, 3, aCount);
    PlayOn;
    gGame.GameInputProcess.CmdArmy(gicArmyAttackHouse, attackers, wall);
    arrows := 0;
    start := Tick;
    while not attackers.IsDead do
    begin
      Check(Tick - start < MAX_TICKS, '%d of %d attackers are left, the guards are at %s and %s', [attackers.Count, aCount, guards[0].Position.ToString,
            guards[1].Position.ToString]);
      PlayOn;
      for K := 0 to guards[2].Count - 1 do
        Inc(arrows, Ord(guards[2].Members[K].LastShootTime = gGame.Params.Tick));
    end;
    health := wall.GetHealth;
    if wall.IsDestroyed then
      health := 0;
    TestMeasure('%d %s %d tiles from the gate: dead after %d ticks, the wall has %d of %d left, %d arrows', [aCount, GetEnumName(TypeInfo(TKMUnitType), Ord(aType)),
                MID_Y - aY, Tick - start, health, WALL_HEALTH, arrows]);

    start := Tick;
    while CountSoldiers(COMPUTER, 1, BARRIER_X - 1) < guards[0].Count + guards[1].Count + guards[2].Count do
    begin
      Check(Tick - start < MAX_TICKS, 'the guards do not come back, they are at %s, %s and %s', [guards[0].Position.ToString, guards[1].Position.ToString,
            guards[2].Position.ToString]);
      PlayOn;
    end;
    TestMeasure('all %d guards who are left are back after %d', [CountSoldiers(COMPUTER, 1, 63), Tick - start]);
  end;

begin
  Play(utAxeFighter, 38, 20, 6);
  Play(utAxeFighter, 38, MID_Y - 3, 6); // So close to the gate that it shuts
  Play(utCatapult, 42, 20, 3);
end;


// An army comes out of its own gate, which a rider keeps shut, and breaks a wall with a gate in it. Saved again and again on the way,
// all of the loaded games go on like the one that was not loaded
procedure ComputerSaveLoad;
const
  WALL_X = 48;
  PACE = 100;
  MAX_TICKS = 4000;
  SAVE_NAME = 'wallaitest';
var
  I, K, ticks, atOwnGate, atWall: Integer;
  gate: TKMHouseWall;
  rider: TKMUnitGroup;
  store: TKMHouse;
  army: array [0..3] of TKMUnitGroup;
  played: array of Cardinal;
  whole: Cardinal;
begin
  StartSiege(gate, rider);
  AddBarrier(0, WALL_X, [20]);
  store := gHands[0].FindHouse(htStore);
  army[0] := gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(16, 26), dirE, 3, 9);
  army[1] := gHands[COMPUTER].AddUnitGroup(utKnight, KMPoint(16, 38), dirE, 3, 9);
  army[2] := gHands[COMPUTER].AddUnitGroup(utBowman, KMPoint(12, 32), dirE, 3, 9);
  army[3] := gHands[COMPUTER].AddUnitGroup(utCatapult, KMPoint(20, 32), dirE, 2, 2);
  PlayOn;
  for I := 0 to High(army) do
    army[I].OrderAttackHouse(store, True);

  played := nil;
  ticks := 0;
  atOwnGate := 0;
  atWall := 0;
  while not store.IsDestroyed do
  begin
    Check(ticks < MAX_TICKS, 'the store still stands', []);
    if ticks mod PACE = 0 then
    begin
      gGame.SaveAndWait(UnicodeString(SAVE_NAME + IntToStr(ticks div PACE)));
      for I := 0 to High(army) do
      begin
        Inc(atOwnGate, Ord(army[I].IsAtObstacle and (army[I].Position.X < BARRIER_X)));
        Inc(atWall, Ord(army[I].IsAtObstacle and (army[I].Position.X > BARRIER_X)));
      end;
    end;
    SetLength(played, ticks + 1);
    played[ticks] := GameChecksum;
    PlayOn;
    Inc(ticks);
  end;
  whole := WholeSaveChecksum;
  Check((atOwnGate > 0) and (atWall > 0), 'no save while a group is at an obstacle', []);

  for I := 0 to (ticks - 1) div PACE do
  begin
    LoadSave(SAVE_NAME + IntToStr(I));
    for K := I * PACE to ticks - 1 do
    begin
      Check(played[K] = GameChecksum, 'saved after %d ticks, other game after %d', [I * PACE, K]);
      PlayOn;
    end;
    Check(whole = WholeSaveChecksum, 'saved after %d ticks, units and houses are the same at the end, something else in the save is not', [I * PACE]);
  end;
  TestMeasure('%d saves of a game with %d ticks, all with the same end; groups at their own gate %d times, at the wall %d times', [(ticks - 1) div PACE + 1,
              ticks, atOwnGate, atWall]);
end;


// Both have a wall with gates and soldiers of all kinds, who get orders at random, while pieces fall and come back and gates are switched. Now and then
// the game is saved and loaded, it has to go on in the same way. When it is over the soldiers of the computer player still find their way to the store
procedure ComputerChaos;
const
  RUNS = 20;
  TICKS = 1500;
  MAX_TICKS = 4000;
  IDLE_MAX = 320; // A group that found no wall in its way looks for one again after 300
  SAVE_TICKS = 40;
  SAVE_NAME = 'wallaichaos';
  WALLS_X: array [0..1] of Integer = (BARRIER_X, 20);
  TYPES: array [0..7] of TKMUnitType = (utMilitia, utAxeFighter, utSwordFighter, utPikeman, utBowman, utCrossbowman, utKnight, utCatapult);
  MODES: array [0..5] of TKMDeliveryMode = (dmDelivery, dmDelivery, dmDelivery, dmClosed, dmClosed, dmTakeOut);

  procedure AddSoldiers(aHand: Integer);
  begin
    gHands[aHand].AddUnitGroup(TYPES[Random(Length(TYPES))], KMPoint(IfThen(aHand = 0, 24, 10) + Random(6), 4 + Random(56)), dirE, 1 + Random(5), 1 + Random(12));
  end;

  procedure ChangeWall(aHand: Integer);
  var
    P: TKMPoint;
    H: TKMHouse;
  begin
    P := KMPoint(WALLS_X[aHand], 2 + Random(60));
    H := gHands[aHand].HousesHitTest(P.X, P.Y);
    if H = nil then
    begin
      if gTerrain.TileIsClear(P) and gTerrain.CanAddField(P.X, P.Y, ftWall) then
        gHands[aHand].AddHouse(htWall, P.X, P.Y, False);
    end
    else
    if Random(5) = 0 then
      H.Demolish(aHand, True)
    else
    if (aHand = 0) and TKMHouseWall(H).IsGate then
      H.SetDeliveryModeInstantly(MODES[Random(Length(MODES))]);
  end;

  procedure GiveOrder(aHand: Integer);
  var
    G: TKMUnitGroup;
    U: TKMUnit;
    H: TKMHouse;
  begin
    if gHands[aHand].UnitGroups.Count < 4 then
      AddSoldiers(aHand);
    G := gHands[aHand].UnitGroups[Random(gHands[aHand].UnitGroups.Count)];
    if G.IsDead or G.InFight or (gHands[1 - aHand].Units.Count = 0) then Exit;

    case Random(5) of
      0:  G.OrderWalk(KMPoint(2 + Random(60), 2 + Random(60)), True, TKMOrderWalkKind(IfThen(aHand = 0, Ord(wtokPlayerOrder), Ord(wtokAIAttackCustomPos))));
      1:  begin
            U := gHands[1 - aHand].Units[Random(gHands[1 - aHand].Units.Count)];
            if not U.IsDeadOrDying then
              G.OrderAttackUnit(U, True);
          end;
      2:  begin
            H := gHands[1 - aHand].HousesHitTest(WALLS_X[1 - aHand], 2 + Random(60));
            if H <> nil then
              G.OrderAttackHouse(H, True);
          end;
    else
      H := gHands[1 - aHand].FindHouse(htStore);
      if H <> nil then
        G.OrderAttackHouse(H, True);
    end;
  end;

  procedure SaveAndLoad(aRun: Integer);
  var
    I: Integer;
    played: array [1..SAVE_TICKS] of Cardinal;
    whole: Cardinal;
  begin
    gGame.SaveAndWait(SAVE_NAME);
    for I := 1 to SAVE_TICKS do
    begin
      TestPlay(1);
      played[I] := GameChecksum;
    end;
    whole := WholeSaveChecksum;

    LoadSave(SAVE_NAME);
    for I := 1 to SAVE_TICKS do
    begin
      TestPlay(1);
      Check(played[I] = GameChecksum, 'run %d, saved at tick %d: other game after %d ticks', [aRun, Tick - I, I]);
    end;
    Check(whole = WholeSaveChecksum, 'run %d, saved at tick %d: units and houses are the same, something else is not', [aRun, Tick - SAVE_TICKS]);
  end;

  // The longest time in which somebody had nothing to do although his group has a house to attack and no wall before it
  function PlayToTheEnd(aRun: Integer): Integer;
  var
    I, K, start, since: Integer;
    G: TKMUnitGroup;
    U: TKMUnit;
    idle: TDictionary<TKMUnit, Integer>;
  begin
    Result := 0;
    idle := TDictionary<TKMUnit, Integer>.Create;
    start := Tick;
    for I := 0 to gHands[COMPUTER].UnitGroups.Count - 1 do
      if not gHands[COMPUTER].UnitGroups[I].IsDead and (gHands[0].FindHouse(htStore) <> nil) then
        gHands[COMPUTER].UnitGroups[I].OrderAttackHouse(gHands[0].FindHouse(htStore), True);

    while gHands[0].FindHouse(htStore) <> nil do
    begin
      Check(Tick - start < MAX_TICKS, 'run %d: %d soldiers do not get to the store, %d pieces stand', [aRun, CountSoldiers(COMPUTER, 1, 63), gTerrain.WallCount]);
      if (Tick - start < TICKS) and (Random(12) = 0) then
        ChangeWall(0);
      PlayOn;

      for I := 0 to gHands[COMPUTER].UnitGroups.Count - 1 do
      begin
        G := gHands[COMPUTER].UnitGroups[I];
        if G.IsDead or (G.Order <> goAttackHouse) then Continue;
        for K := 0 to G.Count - 1 do
        begin
          U := G.Members[K];
          if not U.IsIdle or G.IsAtObstacle then
            idle.Remove(U)
          else
          if idle.TryGetValue(U, since) then
            Result := Max(Result, Tick - since)
          else
            idle.Add(U, Tick);
        end;
      end;
    end;
    idle.Free;
  end;

var
  run, I, K, H, Y, saves, longest: Integer;
begin
  saves := 0;
  longest := 0;
  for run := 1 to RUNS do
  begin
    StartWar;
    RandSeed := run;
    for H := 0 to 1 do
    begin
      for I := 0 to Random(3) do
      begin
        Y := 4 + Random(50);
        for K := 0 to Random(4) do
          gHands[H].AddRoad(KMPoint(WALLS_X[H], Y + K));
      end;
      AddBarrier(H, WALLS_X[H], []);
      gHands[H].AddHouse(htStore, IfThen(H = 0, 50, 6), 10 + Random(40), False);
    end;
    for I := 1 to 8 do
      AddSoldiers(I mod 2);
    PlayOn;

    while Tick < TICKS do
    begin
      if Random(10) = 0 then
        GiveOrder(Random(2));
      if Random(30) = 0 then
        ChangeWall(Random(2));
      if Random(400) = 0 then
      begin
        SaveAndLoad(run);
        Inc(saves);
      end;
      PlayOn;
    end;

    // The soldiers of the player leave the field
    for I := gHands[0].Units.Count - 1 downto 0 do
      if not gHands[0].Units[I].IsDeadOrDying then
        gHands[0].Units[I].Kill(HAND_NONE, False, False);
    AddSoldiers(COMPUTER);
    gHands[COMPUTER].AddUnitGroup(utSwordFighter, KMPoint(12, MID_Y), dirE, 3, 9);
    longest := Max(longest, PlayToTheEnd(run));
    Check(longest <= IDLE_MAX, 'run %d: somebody stands around for %d ticks', [run, longest]);
  end;
  TestMeasure('%d games, %d saves; in the end the store always falls, and nobody stands around for more than %d ticks', [RUNS, saves, longest]);
end;


// The player closes in the towns of the computer players: a ring of walls around every store, with gates that are kept shut where it crosses a road.
// They bring and make less then, but the game goes on, and it does not get slower
procedure ComputerClosedIn;
const
  TICKS = 6000;
  RADIUS = 9;

  procedure CloseIn(aStore: TKMHouse; var aPieces, aGates: Integer);
  var
    X, Y: Integer;
    wall: TKMHouseWall;
  begin
    for Y := aStore.Position.Y - RADIUS to aStore.Position.Y + RADIUS do
      for X := aStore.Position.X - RADIUS to aStore.Position.X + RADIUS do
      begin
        if (Max(Abs(X - aStore.Position.X), Abs(Y - aStore.Position.Y)) <> RADIUS) or not gTerrain.TileInMapCoords(X, Y)
        or not gTerrain.CanAddField(X, Y, ftWall) or not gTerrain.TileIsClear(KMPoint(X, Y)) then Continue;

        wall := TKMHouseWall(gHands[0].AddHouse(htWall, X, Y, False));
        wall.SetDeliveryModeInstantly(dmClosed);
        Inc(aPieces);
        Inc(aGates, Ord(wall.IsGate));
      end;
  end;

var
  mission, I, K, pieces, gates: Integer;
  isClosed: Boolean;
  play: TKMTickTimes;
  made: string;
begin
  gGameSettings.Autosave := False;
  try
    for mission in [12, 15, 18, 20] do
      for isClosed := False to True do
      begin
        gGameApp.NewGameCampaignMap('TSK', mission - 1);
        pieces := 0;
        gates := 0;
        if isClosed then
          for I := 1 to gHands.Count - 1 do
            for K := gHands[I].Houses.Count - 1 downto 0 do
              if gHands[I].Houses[K].HouseType = htStore then
                CloseIn(gHands[I].Houses[K], pieces, gates);

        FillChar(play, SizeOf(play), #0);
        while Tick < TICKS do
          play.Play;

        made := '';
        for I := 1 to gHands.Count - 1 do
          made := made + ' ' + IntToStr(gHands[I].Stats.GetWaresProduced(wtAll));
        TestMeasure('TSK %d with %d pieces, %d of them gates: %s; the players made this many wares:%s', [mission, pieces, gates, play.ToString, made]);
      end;
  finally
    gGameSettings.Autosave := True;
  end;
end;


// A wall around all houses of the player, so many tiles away from them, with gates where it crosses roads. Returns the number of its pieces
function AddRing(aDistance: Integer): Integer;
var
  X, Y, K, distance: Integer;
  P: TKMPoint;
  H: TKMHouse;
begin
  Result := 0;
  for Y := 1 to gTerrain.MapY - 1 do
    for X := 1 to gTerrain.MapX - 1 do
    begin
      P := KMPoint(X, Y);
      distance := MaxInt;
      for K := 0 to gHands[0].Houses.Count - 1 do
      begin
        H := gHands[0].Houses[K];
        if (H.HouseType <> htWall) and not H.IsDestroyed then
          distance := Min(distance, Max(Abs(X - H.Position.X), Abs(Y - H.Position.Y)));
      end;
      if distance <> aDistance then Continue;

      if gTerrain.ObjectIsChopableTree(X, Y) then
        gTerrain.RemoveObject(P);
      if not gTerrain.CanAddField(X, Y, ftWall) or not gTerrain.TileIsClear(P) then Continue;

      gHands[0].AddHouse(htWall, X, Y, False);
      Inc(Result);
    end;
end;


// The real missions, with a closed wall around the town of the player and all attacks of the computer players at once. No group stands around for longer
// than it takes to break a wall
procedure ComputerInMissions;
const
  TICKS = 8000;
  ATTACK_AT = 300;
  ATTACK_MEN = 40;
  STUCK_TICKS = 1200;
  PACE = 10;
  MISSIONS: array [0..5] of record Mission, Ring: Byte; end = (
    (Mission: 11; Ring: 5), (Mission: 12; Ring: 11), (Mission: 14; Ring: 8), (Mission: 15; Ring: 9), (Mission: 16; Ring: 5), (Mission: 18; Ring: 9));
type
  TKMAttackingGroup = record
    Group: TKMUnitGroup;
    Pos: TKMPoint;
    LastBusy: Integer;
  end;
var
  groups: array of TKMAttackingGroup;

  procedure AddGroup(aGroup: TKMUnitGroup);
  var
    I: Integer;
  begin
    if aGroup.IsDead or not (aGroup.Order in [goAttackHouse, goAttackUnit]) then Exit;
    for I := 0 to High(groups) do
      if groups[I].Group = aGroup then Exit;

    SetLength(groups, Length(groups) + 1);
    groups[High(groups)].Group := aGroup.GetPointer;
    groups[High(groups)].LastBusy := Tick;
  end;

  // They have nothing to attack, or walk, or fight, or are at work at a house
  function IsBusy(const aGroup: TKMAttackingGroup): Boolean;
  var
    I: Integer;
    U: TKMUnit;
  begin
    Result := not (aGroup.Group.Order in [goAttackHouse, goAttackUnit]) or aGroup.Group.InFight(True) or (aGroup.Group.Position <> aGroup.Pos);
    for I := 0 to aGroup.Group.Count - 1 do
    begin
      U := aGroup.Group.Members[I];
      Result := Result or ((U.Task <> nil) and (U.Task.TaskType = uttAttackHouse) and (U.Action.ActionType = uaWork));
    end;
  end;

var
  N, I, K, pieces, houses, broken, destroyed: Integer;
  attack: TKMAIAttack;
  store: TKMHouse;
begin
  for N := Low(MISSIONS) to High(MISSIONS) do
  begin
    gGameApp.NewGameCampaignMap('TSK', MISSIONS[N].Mission - 1);
    houses := gHands[0].Stats.GetHouseQty(htAny);
    pieces := AddRing(MISSIONS[N].Ring);
    for I := 1 to gHands.Count - 1 do
    begin
      store := gHands[I].FindHouse(htStore);
      if (gHands[0].Alliances[I] <> atEnemy) or (store = nil) then Continue;

      for K := 0 to gHands[I].AI.General.Attacks.Count - 1 do
      begin
        attack := gHands[I].AI.General.Attacks[K];
        attack.Delay := ATTACK_AT;
        attack.TotalMen := ATTACK_MEN;
        attack.RandomGroups := True;
        gHands[I].AI.General.Attacks[K] := attack;
      end;
      for K := 0 to 3 do
        gHands[I].AddUnitGroup(TKMUnitType(IfThen(K = 3, Ord(utBowman), Ord(utSwordFighter))), store.PointBelowEntrance, dirS, 4, 12);
    end;

    groups := nil;
    while Tick < TICKS do
    begin
      TestPlay(PACE);
      for I := 1 to gHands.Count - 1 do
        for K := 0 to gHands[I].UnitGroups.Count - 1 do
          AddGroup(gHands[I].UnitGroups[K]);

      for I := 0 to High(groups) do
      begin
        if groups[I].Group.IsDead then Continue;

        if IsBusy(groups[I]) then
          groups[I].LastBusy := Tick;
        groups[I].Pos := groups[I].Group.Position;
        Check(Tick - groups[I].LastBusy < STUCK_TICKS, 'TSK %d, tick %d: %d men of player %d stand around at %s, %s', [MISSIONS[N].Mission, Tick,
              groups[I].Group.Count, groups[I].Group.Owner, groups[I].Pos.ToString, OrderName(groups[I].Group)]);
      end;
    end;
    broken := pieces - gHands[0].Stats.GetHouseQty(htWall);
    destroyed := houses - gHands[0].Stats.GetHouseQty(htAny);
    Check((broken > 0) and (destroyed > 0), 'TSK %d: %d groups attack, but %d pieces and %d houses are destroyed', [MISSIONS[N].Mission, Length(groups), broken,
          destroyed]);
    TestMeasure('TSK %d: %d groups attack, %d of %d pieces broken, %d of %d houses destroyed', [MISSIONS[N].Mission, Length(groups), broken, pieces,
                destroyed, houses]);
  end;
end;


// To play and to take pictures. On the left the town of a computer player, whose army comes out although a rider waits before the gate.
// On the right the town of the player, whose wall it breaks
procedure SceneWar;
const
  WALL_LEFT = 20;
  WALL_RIGHT = 44;
  ARMY: array [0..3] of TKMUnitType = (utSwordFighter, utPikeman, utCrossbowman, utCatapult);
var
  I: Integer;
begin
  StartWar;
  gHands[0].FogOfWar.RevealEverything;
  AddBarrier(COMPUTER, WALL_LEFT, [MID_Y]);
  AddBarrier(0, WALL_RIGHT, [MID_Y]);
  gHands[COMPUTER].AddHouse(htStore, 5, MID_Y - 1, False);
  gHands[COMPUTER].AddHouse(htBarracks, 11, MID_Y - 6, False);
  gHands[0].AddHouse(htStore, 57, MID_Y - 1, False);
  gHands[0].AddHouse(htWatchTower, WALL_RIGHT + 5, MID_Y - 4, False);
  gHands[0].AddUnitGroup(utBowman, KMPoint(WALL_RIGHT + 3, MID_Y), dirW, 9, 9);
  gHands[0].AddUnitGroup(utKnight, KMPoint(WALL_LEFT + 5, MID_Y), dirW, 1, 1);
  for I := 0 to High(ARMY) do
    gHands[COMPUTER].AddUnitGroup(ARMY[I], KMPoint(12, MID_Y - 1 + 3 * I), dirE, 6, IfThen(ARMY[I] = utCatapult, 2, 12)).OrderAttackHouse(gHands[0].FindHouse(htStore), True);
  gGame.ActiveInterface.Viewport.Position := KMPointF((WALL_LEFT + WALL_RIGHT) div 2, MID_Y);
end;


initialization
  AddTest('walls computer breaks through', ComputerBreaksWall);
  AddTest('walls computer in a pass', ComputerInPass);
  AddTest('walls computer last piece', ComputerLastPiece);
  AddTest('walls computer under fire', ComputerUnderFire);
  AddTest('walls computer detour', ComputerDetour);
  AddTest('walls computer at gates', ComputerAtGates);
  AddTest('walls computer in the gate', ComputerInGate);
  AddTest('walls computer far breach', ComputerFarBreach);
  AddTest('walls computer beside rocks', ComputerBesideRocks);
  AddTest('walls computer archers left', ComputerArchersLeft);
  AddTest('walls computer widens a breach', ComputerWidensBreach);
  AddTest('walls computer army', ComputerArmy);
  AddTest('walls computer breach', ComputerBreach);
  AddTest('walls computer archers first', ComputerArchersFirst);
  AddTest('walls computer sally', ComputerSally);
  AddTest('walls computer gate of an ally', ComputerAllyGate);
  AddTest('walls computer speed', ComputerSpeed);
  AddTest('walls computer newer', ComputerNewer);
  AddTest('walls computer defence', ComputerDefence);
  AddTest('walls computer save and load', ComputerSaveLoad);
  AddTest('walls computer chaos', ComputerChaos);
  AddTest('walls computer closed in', ComputerClosedIn);
  AddTest('walls computer in the missions', ComputerInMissions);
  AddTest('scene walls war', SceneWar);


end.
