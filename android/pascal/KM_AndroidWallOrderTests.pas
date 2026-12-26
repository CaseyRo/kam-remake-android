unit KM_AndroidWallOrderTests;
{$I KaM_Remake.inc}
// The orders of the player and gates that shut in front of his soldiers, against Docs/walls.md
interface

implementation
uses
  Math, StrUtils, SysUtils, TypInfo,
  KM_AndroidSelfTest, KM_AndroidWallTests, KM_CommonClasses, KM_Defaults, KM_Game, KM_GameApp, KM_GameInputProcess, KM_HandsCollection, KM_HandTypes, KM_Houses,
  KM_HouseWall, KM_Points, KM_ResHouses, KM_ResTypes, KM_Terrain, KM_UnitGroup, KM_UnitGroupTypes, KM_Units, KM_UnitTaskAttackHouse, KM_UnitWarrior,
  KMAndroidLog;

const
  // The walls of these tests go from the top of the map to the bottom
  WALL_X = 30;
  GATE_Y = 32;
  ORDER_NAME: array [TKMGroupOrder] of string = ('nothing', 'walk', 'attack a house', 'attack soldiers', 'storm');


function UnitName(aType: TKMUnitType): string;
begin
  Result := Copy(GetEnumName(TypeInfo(TKMUnitType), Ord(aType)), 3, MaxInt);
end;


// Gates of three pieces, one below the other, at these heights
procedure AddBarrier(aHand: Integer; const aGates: array of Integer);
var
  I, K: Integer;
begin
  for I := 0 to High(aGates) do
    for K := -1 to 1 do
      gHands[aHand].AddRoad(KMPoint(WALL_X, aGates[I] + K));
  AddWalls(aHand, WALL_X, 1, WALL_X, gTerrain.MapY - 1);
end;


// The player gives the order. aTarget is a house, somebody of the enemy, or nil for the tile
procedure GiveOrder(aGroup: TKMUnitGroup; aHouse: TKMHouse; aEnemy: TKMUnitGroup; const aLoc: TKMPoint);
begin
  if aHouse <> nil then
    gGame.GameInputProcess.CmdArmy(gicArmyAttackHouse, aGroup, aHouse)
  else
  if aEnemy <> nil then
    gGame.GameInputProcess.CmdArmy(gicArmyAttackUnit, aGroup, aEnemy.FlagBearer)
  else
    gGame.GameInputProcess.CmdArmy(gicArmyWalk, aGroup, aLoc, dirE);
end;


// How far the farthest one of them is from the place
function FarthestFrom(aGroup: TKMUnitGroup; const aLoc: TKMPoint): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to aGroup.Count - 1 do
    Result := Max(Result, Round(KMLength(aGroup.Members[I].Position, aLoc)));
end;


// The player's soldiers want to go out when a rider of the enemy shuts their gate, before they are there or before they even got the order.
// They wait at the gate, although there is another one, and carry out the order when it is open again
procedure OrdersOwnGate;
const
  RIDER_COMES = 120; // They are half way to the gate
  RIDER_LEAVES = 600;
  MAX_TICKS = 2500; // Machines are slow
  OTHER_GATE_Y = 8;
  WAIT_RADIUS = 16;
  GATE: TKMPoint = (X: WALL_X; Y: GATE_Y);
  GOAL: TKMPoint = (X: 46; Y: GATE_Y);
var
  slowest: Integer;

  procedure Play(aOrder: TKMGroupOrder; aType: TKMUnitType; aIsShutBefore, aHasOtherGate: Boolean);
  var
    what: string;
    house: TKMHouse;
    group, enemy, rider: TKMUnitGroup;
    isDone: Boolean;

    // Archers shoot at him, but he does not mind
    procedure AddRider;
    begin
      rider := gHands[1].AddUnitGroup(utScout, KMPoint(WALL_X + 4, GATE_Y), dirW, 1, 1);
      rider.FlagBearer.HitPointsInvulnerable := True;
    end;

    // Only one group in a tick looks for walls. When the player gives the order it can be too late for his soldiers
    procedure LookForWalls;
    var
      route: TKMPointList;
    begin
      route := TKMPointList.Create;
      gGame.PathfindingBreach.Route_Make(1, enemy.Position, house.PointBelowEntrance, 0, nil, route);
      route.Free;
    end;

  begin
    what := Format('%s, %s%s%s', [UnitName(aType), ORDER_NAME[aOrder], IfThen(aIsShutBefore, ', shut before the order'), IfThen(aHasOtherGate, ', two gates')]);
    StartArena;
    if aHasOtherGate then
      AddBarrier(0, [OTHER_GATE_Y, GATE_Y])
    else
      AddBarrier(0, [GATE_Y]);
    gHands[0].AddHouse(htStore, 6, 20, False);
    house := gHands[1].AddHouse(htStore, 52, GATE_Y, False);
    enemy := gHands[1].AddUnitGroup(utMilitia, KMPoint(50, GATE_Y + 8), dirW, 2, 4);
    group := gHands[0].AddUnitGroup(aType, KMPoint(10, GATE_Y), dirE, 3, 9);
    rider := nil;
    if aIsShutBefore then
      AddRider;
    PlayOn(20);
    if aIsShutBefore then
      LookForWalls;
    case aOrder of
      goAttackHouse:  GiveOrder(group, house, nil, GOAL);
      goAttackUnit:   GiveOrder(group, nil, enemy, GOAL);
    else
      GiveOrder(group, nil, nil, GOAL);
    end;

    repeat
      Check(Tick < MAX_TICKS, '%s: after %d ticks they are at %s, the order is %s', [what, Tick, group.Position.ToString, ORDER_NAME[group.Order]]);
      PlayOn;
      if (rider = nil) and (Tick = RIDER_COMES) then
        AddRider;
      if Tick = RIDER_LEAVES then
      begin
        Check(WallAt(GATE.X, GATE.Y).IsShut, '%s: the gate is open', [what]);
        Check(group.Order = aOrder, '%s: the order is %s while they wait', [what, ORDER_NAME[group.Order]]);
        Check(FarthestFrom(group, GATE) <= WAIT_RADIUS, '%s: somebody is %d tiles away from the gate', [what, FarthestFrom(group, GATE)]);
        rider.FlagBearer.HitPointsInvulnerable := False;
        rider.KillGroup;
      end;
      case aOrder of
        goAttackHouse:  isDone := house.GetDamage > 0;
        goAttackUnit:   isDone := enemy.Count < 4;
      else
        isDone := FarthestFrom(group, GOAL) <= 4;
      end;
    until isDone;
    Check(Tick > RIDER_LEAVES, '%s: they are through although the gate is shut', [what]);
    slowest := Max(slowest, Tick - RIDER_LEAVES);
  end;

const
  TYPES: array [0..3] of TKMUnitType = (utSwordFighter, utKnight, utCrossbowman, utCatapult);
var
  UT: TKMUnitType;
  order: TKMGroupOrder;
  I, games, failed: Integer;
begin
  games := 0;
  failed := 0;
  slowest := 0;
  for UT in TYPES do
    for order := goWalkTo to goAttackUnit do
      for I := 0 to 2 do
      begin
        Inc(games);
        try
          Play(order, UT, I = 2, I = 1);
        except
          on E: Exception do
          begin
            Inc(failed);
            ALog('KAMTEST FAILED GAME ' + E.Message);
          end;
        end;
      end;
  TestMeasure('%d games, all orders are carried out at most %d ticks after the rider left', [games, slowest]);
  Check(failed = 0, '%d of %d games failed, see the log', [failed, games]);
end;


// The gate shuts when the first half of them is out. Those go on to the town of the enemy, although a gate that is open lies on their way there. The others
// wait and follow later. Saved while they wait, the game goes on in the same way
procedure OrdersTornApart;
const
  ENEMY_WALL_X = 46;
  HALF = 6;
  RIDER_STAYS = 250;
  MAX_TICKS = 2500;
  SAVE_NAME = 'wallorders';
var
  I, start, saved: Integer;
  group, rider: TKMUnitGroup;
  house: TKMHouse;
  played: array of Cardinal;

  function CountOut: Integer;
  var
    N: Integer;
  begin
    Result := 0;
    for N := 0 to gHands[0].Units.Count - 1 do
      Inc(Result, Ord(gHands[0].Units[N].Position.X > WALL_X));
  end;

begin
  StartArena;
  AddBarrier(0, [GATE_Y]);
  gHands[1].AddRoad(KMPoint(ENEMY_WALL_X, GATE_Y));
  AddWalls(1, ENEMY_WALL_X, 1, ENEMY_WALL_X, gTerrain.MapY - 1);
  house := gHands[1].AddHouse(htStore, 57, GATE_Y, False);
  group := gHands[0].AddUnitGroup(utSwordFighter, KMPoint(WALL_X - 3, GATE_Y), dirE, 2, HALF);
  gHands[0].AddUnitGroup(utSwordFighter, KMPoint(WALL_X - 18, GATE_Y), dirE, 2, HALF).OrderLinkTo(group, True);
  PlayOn;
  GiveOrder(group, house, nil, house.Position);
  while CountOut < HALF do
  begin
    Check(Tick < MAX_TICKS, 'they do not go out', []);
    PlayOn;
  end;
  rider := gHands[1].AddUnitGroup(utScout, KMPoint(WALL_X + 1, GATE_Y - 3), dirW, 1, 1);
  rider.FlagBearer.HitPointsInvulnerable := True;
  start := Tick;
  while Tick < start + RIDER_STAYS do
  begin
    PlayOn;
    Check(CountOut = HALF, '%d of the %d who were out are there, %d ticks after the rider came', [CountOut, HALF, Tick - start]);
    Check(group.Order in [goAttackHouse, goWalkTo, goNone], 'the order is %s', [ORDER_NAME[group.Order]]);
  end;
  Check(FarthestFrom(group, KMPoint(WALL_X, GATE_Y)) > ENEMY_WALL_X - WALL_X - 10, 'those who are out do not go on', []);

  gGame.SaveAndWait(SAVE_NAME);
  saved := Tick;
  rider.FlagBearer.HitPointsInvulnerable := False;
  rider.KillGroup;
  played := nil;
  while CountOut < 2 * HALF do
  begin
    Check(Tick < MAX_TICKS, '%d of %d are out %d ticks after the rider has left, the order is %s', [CountOut, 2 * HALF, Tick - saved, ORDER_NAME[group.Order]]);
    PlayOn;
    SetLength(played, Length(played) + 1);
    played[High(played)] := GameChecksum;
  end;
  TestMeasure('%d of %d were out when the gate shut and went on, the others were out %d ticks after the rider had left', [HALF, 2 * HALF, Tick - saved]);

  LoadSave(SAVE_NAME);
  rider := gHands[1].UnitGroups[0];
  rider.FlagBearer.HitPointsInvulnerable := False;
  rider.KillGroup;
  for I := 0 to High(played) do
  begin
    PlayOn;
    Check(played[I] = GameChecksum, 'saved while they wait, other game after %d ticks', [I + 1]);
  end;
end;


// The gate of an enemy town shuts in front of the player's soldiers. They stop there and forget their order, and don't run to the other gate, which would shut
// as well. Then the player lets them break the gate, and they get in. When there is a breach they take it at once
procedure OrdersEnemyGate;
const
  OTHER_GATE_Y = 8;
  BREACH_Y = 40;
  GROUPS = 2;
  MEN = 12;
  WATCH_TICKS = 1500;
  MAX_TICKS = 4000;
  WAIT_RADIUS = 16;
  GATE: TKMPoint = (X: WALL_X; Y: GATE_Y);
  GOAL: TKMPoint = (X: 46; Y: GATE_Y);

  procedure Play(aOrder: TKMGroupOrder; aType: TKMUnitType; aHasBreach: Boolean);
  var
    I, shutAt: Integer;
    what: string;
    house: TKMHouse;
    enemy: TKMUnitGroup;
    army: array [0..GROUPS - 1] of TKMUnitGroup;

    function CountInside: Integer;
    var
      I: Integer;
    begin
      Result := 0;
      for I := 0 to gHands[0].Units.Count - 1 do
        Inc(Result, Ord(not gHands[0].Units[I].IsDeadOrDying and (gHands[0].Units[I].Position.X > WALL_X)));
    end;

    function IsDone: Boolean;
    begin
      case aOrder of
        goAttackHouse:  Result := house.GetDamage > 0;
        goAttackUnit:   Result := enemy.Count < 4;
      else
        Result := CountInside = GROUPS * MEN;
      end;
    end;

    procedure OrderAll;
    var
      I: Integer;
    begin
      for I := 0 to GROUPS - 1 do
        case aOrder of
          goAttackHouse:  GiveOrder(army[I], house, nil, GOAL);
          goAttackUnit:   GiveOrder(army[I], nil, enemy, GOAL);
        else
          GiveOrder(army[I], nil, nil, KMPoint(GOAL.X, GOAL.Y + 6 * I));
        end;
    end;

  begin
    what := Format('%s, %s%s', [UnitName(aType), ORDER_NAME[aOrder], IfThen(aHasBreach, ', with a breach')]);
    StartArena;
    AddBarrier(1, [OTHER_GATE_Y, GATE_Y]);
    if aHasBreach then
      WallAt(WALL_X, BREACH_Y).Demolish(1, True);
    house := gHands[1].AddHouse(htStore, 52, GATE_Y, False);
    enemy := gHands[1].AddUnitGroup(utMilitia, KMPoint(50, GATE_Y - 12), dirW, 2, 4); // Nearer to the other gate
    for I := 0 to GROUPS - 1 do
      army[I] := gHands[0].AddUnitGroup(aType, KMPoint(WALL_X - 6 - 14 * (1 - I), GATE_Y + 14 * I), dirE, 4, MEN); // One comes along the wall
    PlayOn(20);
    OrderAll;

    shutAt := 0;
    while (shutAt = 0) or (Tick < shutAt + WATCH_TICKS) do
    begin
      Check(Tick < MAX_TICKS, '%s: the gate does not shut', [what]);
      PlayOn;
      if aHasBreach and IsDone then Exit;

      if WallAt(GATE.X, GATE.Y).IsShut and (shutAt = 0) then
        shutAt := Tick;
      Check(aHasBreach or (CountInside = 0), '%s: somebody has got in', [what]);
      Check(WallAt(WALL_X, OTHER_GATE_Y).IsShut = False, '%s: somebody is at the other gate after %d ticks', [what, Tick - shutAt]);
    end;
    Check(not aHasBreach, '%s: they do not go in', [what]);
    for I := 0 to GROUPS - 1 do
    begin
      Check(Abs(army[I].Position.Y - GATE.Y) <= 2, '%s: they do not stand straight before the gate, but at %s', [what, army[I].Position.ToString]);
      Check(army[I].Order = goNone, '%s: they still have the order to %s', [what, ORDER_NAME[army[I].Order]]);
      Check(FarthestFrom(army[I], GATE) <= WAIT_RADIUS, '%s: somebody is %d tiles away from the gate', [what, FarthestFrom(army[I], GATE)]);
    end;
    if army[0].IsRanged then Exit;

    for I := 0 to GROUPS - 1 do
      GiveOrder(army[I], WallAt(GATE.X, GATE.Y - 1 + 2 * I), nil, GATE);
    while gTerrain.TileHasWall(GATE.X, GATE.Y - 1) or gTerrain.TileHasWall(GATE.X, GATE.Y + 1) do
    begin
      Check(Tick < MAX_TICKS, '%s: they do not break the gate', [what]);
      PlayOn;
    end;
    OrderAll;
    while not IsDone do
    begin
      Check(Tick < MAX_TICKS, '%s: they do not get in after the gate has fallen, %d of %d are', [what, CountInside, GROUPS * MEN]);
      PlayOn;
    end;
  end;

const
  TYPES: array [0..1] of TKMUnitType = (utSwordFighter, utCrossbowman);
var
  UT: TKMUnitType;
  order: TKMGroupOrder;
  hasBreach: Boolean;
  games, failed: Integer;
begin
  games := 0;
  failed := 0;
  for UT in TYPES do
    for order := goWalkTo to goAttackUnit do
      for hasBreach := False to True do
      begin
        Inc(games);
        try
          Play(order, UT, hasBreach);
        except
          on E: Exception do
          begin
            Inc(failed);
            ALog('KAMTEST FAILED GAME ' + E.Message);
          end;
        end;
      end;
  TestMeasure('%d games, they stop at the first gate, get in where they broke it, and through a breach at once', [games]);
  Check(failed = 0, '%d of %d games failed, see the log', [failed, games]);
end;


// The house that they are to attack falls just when the gate before it shuts. Then there is no order any more
procedure OrdersTargetGone;
const
  DELAYS = 6; // Until all of them have stopped
  MAX_TICKS = 1000;
var
  delay: Integer;
  house: TKMHouse;
  army: TKMUnitGroup;
begin
  for delay := 0 to DELAYS do
  begin
    StartArena;
    AddBarrier(1, [GATE_Y]);
    house := gHands[1].AddHouse(htStore, 52, GATE_Y, False);
    army := gHands[0].AddUnitGroup(utSwordFighter, KMPoint(WALL_X - 14, GATE_Y), dirE, 4, 12);
    PlayOn;
    GiveOrder(army, house, nil, house.Position);
    while not WallAt(WALL_X, GATE_Y).IsShut do
    begin
      Check(Tick < MAX_TICKS, 'the gate does not shut', []);
      PlayOn;
    end;
    PlayOn(delay);
    house.Demolish(1, True);
    PlayOn(50);
    Check(army.Order = goNone, 'house gone %d ticks after the gate has shut: they have the order to %s', [delay, ORDER_NAME[army.Order]]);
  end;
end;


// The Shattered Kingdom 18: an army is sent against a house in the stronghold, which has two gates, 59 tiles apart. There is nobody inside
procedure OrdersStronghold;
const
  TICKS = 3000;
  GATE: TKMPoint = (X: 60; Y: 24);
var
  I: Integer;
  army: TKMUnitGroup;
  target: TKMHouse;
begin
  gGameApp.NewGameCampaignMap('TSK', 17);
  gHands[1].HandType := hndHuman;
  for I := 0 to gHands[1].Units.Count - 1 do
    if not gHands[1].Units[I].IsDeadOrDying then
      gHands[1].Units[I].Kill(HAND_NONE, False, False);
  army := gHands[0].AddUnitGroup(utSwordFighter, KMPoint(GATE.X - 10, GATE.Y), dirE, 4, 24);
  PlayOn(50);
  target := gHands.HousesHitTest(78, 22);
  Check(target <> nil, 'no house in the stronghold', []);
  GiveOrder(army, target, nil, GATE);
  while Tick < TICKS do
  begin
    PlayOn;
    Check(FarthestFrom(army, GATE) <= 20, 'after %d ticks somebody is %d tiles away from the gate', [Tick, FarthestFrom(army, GATE)]);
  end;
  Check(army.Order = goNone, 'they still have the order to %s', [ORDER_NAME[army.Order]]);
  TestMeasure('they stand at %s, the farthest one %d tiles from the gate', [army.Position.ToString, FarthestFrom(army, GATE)]);
end;


// Shooters are sent against a house, and all of them go on until it falls, about as fast as in a game without walls. Neither a single piece far away nor
// a wall around the house, over which they shoot, makes a difference
procedure OrdersShooters;
const
  TICKS = 1500;
  MIN_DAMAGE = 0.9; // Rocks spread at random
type
  TKMWallKind = (wkNone, wkFarAway, wkAround);
const
  KIND_NAME: array [TKMWallKind] of string = ('no wall', 'a wall far away', 'a wall around the house');

  function CountAttackers: Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to gHands[0].Units.Count - 1 do
      Inc(Result, Ord(gHands[0].Units[I].Task is TKMTaskAttackHouse));
  end;

  function Play(aType: TKMUnitType; aCount, aGroups: Integer; aKind: TKMWallKind; aDamageBefore: Integer): Integer;
  var
    I, before: Integer;
    what: string;
    store: TKMHouse;
  begin
    what := Format('%d groups of %d %s, %s', [aGroups, aCount, UnitName(aType), KIND_NAME[aKind]]);
    StartArena;
    if aKind = wkFarAway then
      AddWalls(0, 2, 2, 2, 2);
    if aKind = wkAround then
    begin
      AddWalls(1, 44, 27, 51, 27);
      AddWalls(1, 44, 28, 44, 34);
      AddWalls(1, 51, 28, 51, 34);
      AddWalls(1, 44, 35, 51, 35);
    end;
    store := gHands[1].AddHouse(htStore, 48, 32, False);
    for I := 0 to aGroups - 1 do
      gHands[0].AddUnitGroup(aType, KMPoint(24, 26 + 8 * I), dirE, 6, aCount);
    TestPlay(1);
    for I := 0 to aGroups - 1 do
      GiveOrder(gHands[0].UnitGroups[I], store, nil, store.Position);

    Result := 0;
    while Tick < TICKS do
    begin
      before := store.GetHealth;
      TestPlay(1);
      Inc(Result, before - store.GetHealth);
      if store.GetDamage > 100 then
        store.AddRepair(store.GetDamage); // It has to stand until the end
    end;
    TestMeasure('%s: %d damage', [what, Result]);
    Check(CountAttackers = aCount * aGroups, '%s: only %d still attack', [what, CountAttackers]);
    Check(Result >= MIN_DAMAGE * aDamageBefore, '%s: %d damage, %d without a wall', [what, Result, aDamageBefore]);
  end;

  procedure Compare(aType: TKMUnitType; aCount, aGroups: Integer);
  var
    damage: Integer;
  begin
    damage := Play(aType, aCount, aGroups, wkNone, 0);
    Play(aType, aCount, aGroups, wkFarAway, damage);
    Play(aType, aCount, aGroups, wkAround, damage);
  end;

begin
  Compare(utCrossbowman, 24, 1);
  Compare(utBowman, 24, 2);
  Compare(utCatapult, 6, 2);
  Compare(utBallista, 6, 2);
end;


// Somebody without work stands in the middle of a gate three pieces thick, or between two gates behind each other, on the only road to the inn. All others
// who want to pass can only push him into a gate
procedure OrdersIdlerInThickGate;
const
  LEFT = 24;
  BREAD = 5;
  MAX_TICKS = 1500; // One gate without anybody in it takes about 700

  procedure Play(aIsTwoGates: Boolean; aIdler: TKMUnitType);
  var
    X, start: Integer;
    store, inn: TKMHouse;
  begin
    StartArena;
    store := AddTown(0, 0, 4);
    inn := gHands[0].AddHouse(htInn, 34, ROAD_Y - 1, False);
    for X := LEFT to LEFT + 2 do
      if aIsTwoGates and (X = LEFT + 1) then
      begin
        AddWalls(0, X, ROAD_Y - 1, X, ROAD_Y - 1);
        AddWalls(0, X, ROAD_Y + 1, X, ROAD_Y + 1);
      end
      else
        AddWalls(0, X, ROAD_Y - 4, X, ROAD_Y + 4);
    if aIdler = utMilitia then
      AddSoldier(0, LEFT + 1, ROAD_Y)
    else
      gHands[0].AddUnit(aIdler, KMPoint(LEFT + 1, ROAD_Y));
    PlayOn(5);
    store.WareAddToIn(wtBread, 2 * BREAD);
    start := Tick;
    while inn.CheckWareIn(wtBread) < BREAD do
    begin
      Check(Tick - start < MAX_TICKS, '%s, a %s in the middle: %d bread in the inn after %d ticks', [IfThen(aIsTwoGates, 'two gates', 'three pieces'),
            UnitName(aIdler), inn.CheckWareIn(wtBread), Tick - start]);
      PlayOn;
    end;
    TestMeasure('%s, a %s in the middle: %d bread after %d ticks', [IfThen(aIsTwoGates, 'two gates', 'three pieces'), UnitName(aIdler), BREAD, Tick - start]);
  end;

var
  isTwoGates: Boolean;
begin
  for isTwoGates := False to True do
  begin
    Play(isTwoGates, utBuilder);
    Play(isTwoGates, utSerf);
    Play(isTwoGates, utMilitia);
  end;
end;


initialization
  AddTest('walls orders at the own gate', OrdersOwnGate);
  AddTest('walls orders torn apart', OrdersTornApart);
  AddTest('walls orders at an enemy gate', OrdersEnemyGate);
  AddTest('walls orders target gone', OrdersTargetGone);
  AddTest('walls orders in TSK 18', OrdersStronghold);
  AddTest('walls shooters at a house', OrdersShooters);
  AddTest('walls idler in a thick gate', OrdersIdlerInThickGate);


end.
