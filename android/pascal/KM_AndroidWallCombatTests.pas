unit KM_AndroidWallCombatTests;
{$I KaM_Remake.inc}
// Attacks on walls and gates, and their repair, against Docs/walls.md
interface

implementation
uses
  Math, StrUtils, SysUtils, TypInfo,
  KM_AndroidExports, KM_AndroidSelfTest, KM_AndroidWallTests, KMAndroidHost,
  KM_CommonGameTypes, KM_CommonUtils, KM_Defaults, KM_Game, KM_GameApp, KM_GameInputProcess, KM_HandsCollection, KM_HandTypes, KM_Houses, KM_HouseWall,
  KM_Points, KM_Projectiles, KM_ResHouses, KM_ResTypes, KM_System, KM_Terrain, KM_UnitGroup, KM_UnitGroupTypes, KM_Units, KM_UnitTaskAttackHouse,
  KM_UnitTaskBuild, KM_UnitWarrior;

const
  // The enemy's wall of most tests goes from one edge of the map to the other
  WALL_Y = 30;
  LAST_X = 63;
  TARGET: TKMPoint = (X: 32; Y: WALL_Y);

  SIEGE_SAVE = 'wallsiege'; // Folder in Saves


function UnitName(aType: TKMUnitType): string;
begin
  Result := Copy(GetEnumName(TypeInfo(TKMUnitType), Ord(aType)), 3, MaxInt);
end;


// Soldiers of the first player who look north
function AddGroup(aType: TKMUnitType; aX, aY, aCount: Integer): TKMUnitGroup;
begin
  Result := gHands[0].AddUnitGroup(aType, KMPoint(aX, aY), dirN, Min(aCount, 6), aCount);
end;


procedure Attack(aGroup: TKMUnitGroup; aPiece: TKMHouse);
begin
  gGame.GameInputProcess.CmdArmy(gicArmyAttackHouse, aGroup, aPiece);
end;


// 0 where nothing stands
function HealthAt(aX, aY: Integer): Integer;
begin
  Result := 0;
  if gTerrain.TileHasWall(aX, aY) then
    Result := WallAt(aX, aY).GetHealth;
end;


// Pieces of the enemy that have been hit and stand
function DamagedCount: Integer;
var
  I: Integer;
  H: TKMHouse;
begin
  Result := 0;
  for I := 0 to gHands[1].Houses.Count - 1 do
  begin
    H := gHands[1].Houses[I];
    Inc(Result, Ord((H.HouseType = htWall) and not H.IsDestroyed and H.IsDamaged));
  end;
end;


// Is he hitting a piece? Otherwise he waits or is on his way
function IsAtWork(aSoldier: TKMUnitWarrior): Boolean;
begin
  Result := (aSoldier.Task is TKMTaskAttackHouse) and (aSoldier.Task.Phase > 1);
end;


// Every kind of soldier against one piece, then stones of a tower, own shots and scripts
procedure WallsDamage;
const
  SHOTS = 30;
var
  I, health, expected: Integer;
  UT: TKMUnitType;
  piece: TKMHouseWall;
  shooter: TKMUnitWarrior;
  recruit: TKMUnit;
begin
  for UT := WARRIOR_MIN to WARRIOR_MAX do
  begin
    StartArena;
    AddWalls(1, TARGET.X - 5, WALL_Y, TARGET.X + 5, WALL_Y);
    piece := WallAt(TARGET.X, WALL_Y);
    case UT of
      utBowman, utCrossbowman, utRogue: expected := 0;
      utCatapult:                       expected := 8;
      utBallista:                       expected := 12;
    else
      expected := 2;
    end;
    shooter := AddGroup(UT, TARGET.X, WALL_Y + IfThen(expected = 2, 1, 9), 1).FlagBearer;
    PlayOn;
    Attack(TKMUnitGroup(shooter.Group), piece);

    health := piece.GetHealth;
    for I := 1 to 200 do
    begin
      PlayOn;
      if piece.GetHealth = health then Continue;
      Check((expected > 0) and ((health - piece.GetHealth) mod expected = 0) and ((UT = utCatapult) or (health - piece.GetHealth = expected)),
            '%s: %d damage, should be %d', [UnitName(UT), health - piece.GetHealth, expected]);
      Check(Integer(piece.LastHitTick) = Tick, 'hit at tick %d, but the wall says %d', [Tick, piece.LastHitTick]);
      health := piece.GetHealth;
    end;
    Check((health < WALL_HEALTH) = (expected > 0), '%s: health %d', [UnitName(UT), health]);
    if expected > 0 then Continue;

    // Archers stay where they are, and what they shoot at somebody beside the wall does nothing to it
    Check((TKMUnitGroup(shooter.Group).Order = goNone) and (shooter.Position = KMPoint(TARGET.X, WALL_Y + 9)), '%s goes to the wall', [UnitName(UT)]);
    for I := 1 to SHOTS do
      gProjectiles.AimTargetHouse(shooter.PositionF, piece, shooter.ProjectileType, shooter, shooter.RangeMax, shooter.RangeMin);
    PlayOn(50);
    Check((piece.GetHealth = WALL_HEALTH) and (piece.LastHitTick = 0), '%s: %d shots did something', [UnitName(UT), SHOTS]);
  end;

  // The player's own wall. An alarm only for what does damage, also when it was his own machine
  StartArena;
  AddWalls(0, TARGET.X, WALL_Y, TARGET.X, WALL_Y);
  piece := WallAt(TARGET.X, WALL_Y);
  shooter := gHands[1].AddUnitGroup(utBowman, KMPoint(TARGET.X, WALL_Y + 9), dirN, 1, 1).FlagBearer;
  recruit := gHands[1].AddUnit(utRecruit, KMPoint(TARGET.X + 5, WALL_Y + 5));
  for I := 1 to SHOTS do
  begin
    gProjectiles.AimTargetHouse(shooter.PositionF, piece, shooter.ProjectileType, shooter, shooter.RangeMax, shooter.RangeMin);
    gProjectiles.AimTargetHouse(recruit.PositionF, piece, ptTowerRock, recruit, 7, 0);
  end;
  PlayOn(50);
  Check(piece.GetHealth = WALL_HEALTH, 'arrows and stones of a tower did %d damage', [WALL_HEALTH - piece.GetHealth]);
  Check(gGame.GamePlayInterface.Alerts.Count = 0, 'an alarm because of arrows', []);
  shooter := AddGroup(utBallista, TARGET.X, WALL_Y + 9, 1).FlagBearer;
  gProjectiles.AimTargetHouse(shooter.PositionF, piece, shooter.ProjectileType, shooter, shooter.RangeMax, shooter.RangeMin);
  PlayOn(50);
  Check(piece.GetHealth = WALL_HEALTH - 12, 'the own ballista did %d damage', [WALL_HEALTH - piece.GetHealth]);
  Check(gGame.GamePlayInterface.Alerts.Count = 1, 'no alarm', []);

  // Scripts say how much
  StartMission(SIEGE_MISSION, '', 'end;'#10'procedure OnTick;'#10'begin'#10 +
               Format('if States.GameTime = 20 then Actions.HouseAddDamage(States.HouseAt(%d, %d), 7);'#10, [TARGET.X, TARGET.Y]) +
               Format('if States.GameTime = 30 then Actions.HouseAddRepair(States.HouseAt(%d, %d), 3);'#10, [TARGET.X, TARGET.Y]) +
               Format('if States.GameTime = 40 then Actions.HouseAddDamage(States.HouseAt(%d, %d), 1000);'#10, [TARGET.X, TARGET.Y]));
  AddWalls(1, TARGET.X, WALL_Y, TARGET.X, WALL_Y);
  PlayOn(25);
  Check(HealthAt(TARGET.X, WALL_Y) = WALL_HEALTH - 7, 'a script did %d damage, should be 7', [WALL_HEALTH - HealthAt(TARGET.X, WALL_Y)]);
  PlayOn(10);
  Check(HealthAt(TARGET.X, WALL_Y) = WALL_HEALTH - 4, 'a script repaired it to %d', [HealthAt(TARGET.X, WALL_Y)]);
  PlayOn(10);
  Check(not gTerrain.TileHasWall(TARGET.X, WALL_Y), 'a script did not destroy it', []);
  TestMeasure('soldiers 2, rocks 8, bolts of a ballista 12, archers and towers nothing, scripts as much as they say', []);
end;


// A right click on the enemy's wall sends everybody against it, only not a group of archers. Neither does the cursor promise it
procedure WallsOrder;

  procedure Click(aGroup: TKMUnitGroup; aCanAttack: Boolean; const aWhat: string);
  var
    P: TKMPoint;
  begin
    PlayOn;
    gMySpectator.Selected := aGroup;
    gMySpectator.IsSelectedMyObj := True;
    P := gGame.ActiveInterface.Viewport.MapToScreen(gTerrain.FlatToHeight(KMPointF(TARGET.X - 0.5, WALL_Y - 0.5)));
    P := KMPoint(Round(P.X * gHostUIScale), Round(P.Y * gHostUIScale));
    kam_mouse(TOUCH_MOVE, 0, P.X, P.Y);
    Check((gSystem.Cursor = kmcAttack) = aCanAttack, '%s: the cursor should %sbe a sword', [aWhat, IfThen(aCanAttack, '', 'not ')]);
    kam_mouse(TOUCH_DOWN, 1, P.X, P.Y);
    kam_mouse(TOUCH_UP, 1, P.X, P.Y);
    PlayOn(5);
    Check((aGroup.Order = goAttackHouse) = aCanAttack, '%s: the order is "%s"', [aWhat, aGroup.GetOrderText]);
  end;

var
  machines: TKMUnitGroup;
begin
  StartArena;
  gHands[0].FogOfWar.RevealEverything;
  gGame.ActiveInterface.Viewport.Position := KMPointF(TARGET.X, WALL_Y + 5);
  AddWalls(1, TARGET.X - 5, WALL_Y, TARGET.X + 5, WALL_Y);
  Click(AddGroup(utMilitia, 25, WALL_Y + 12, 4), True, 'militia');
  Click(AddGroup(utScout, 30, WALL_Y + 12, 4), True, 'riders');
  Click(AddGroup(utBowman, 35, WALL_Y + 12, 4), False, 'bowmen');
  Click(AddGroup(utRogue, 40, WALL_Y + 12, 4), False, 'slingers');
  machines := AddGroup(utCatapult, 45, WALL_Y + 12, 2);
  AddGroup(utCrossbowman, 45, WALL_Y + 15, 3).OrderLinkTo(machines, True);
  Click(machines, True, 'catapults with crossbowmen');
  TestMeasure('militia, riders and machines with archers go, archers alone do not', []);
end;


// How long a piece in the middle of a long wall stands. Averages for machines, with other random numbers in every run. Swords always need the same time
function MeasureTime(aType: TKMUnitType; aCount, aDistance: Integer): Integer;
const
  MAX_TICKS = 3000;
var
  run, runs, I, start, firstHit, shots, beside, ticks: Integer;
  group: TKMUnitGroup;
  text: string;
begin
  ticks := 0;
  shots := 0;
  beside := 0;
  Result := 0;
  runs := IfThen(aType in UNITS_SIEGE, 20, 1);
  for run := 1 to runs do
  begin
    StartArena;
    SetKaMSeed(run);
    AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
    group := AddGroup(aType, TARGET.X, WALL_Y + aDistance, aCount);
    PlayOn;
    Attack(group, WallAt(TARGET.X, WALL_Y));
    start := Tick;
    firstHit := 0;
    while HealthAt(TARGET.X, WALL_Y) > 0 do
    begin
      Check(Tick - start < MAX_TICKS, '%d %s: %d health left', [aCount, UnitName(aType), HealthAt(TARGET.X, WALL_Y)]);
      PlayOn;
      for I := 0 to group.Count - 1 do
        Inc(shots, Ord(Integer(group.Members[I].LastShootTime) = Tick));
      if (firstHit = 0) and (HealthAt(TARGET.X, WALL_Y) < WALL_HEALTH) then
        firstHit := Tick;
    end;
    Inc(Result, Tick - firstHit);
    Inc(ticks, Tick - start);
    Inc(beside, WALL_HEALTH - HealthAt(TARGET.X + 1, WALL_Y));
  end;
  Result := Round(Result / runs);

  text := '';
  if shots > 0 then
    text := Format(' and %.1f shots', [shots / runs]);
  TestMeasure('%d %s: %.0f s from the order, %.0f s%s from the first hit, the next piece loses %.0f',
              [aCount, UnitName(aType), ticks / runs / 10, Result / 10, text, beside / runs]);
end;


// Which part of what a machine shoots at a piece hits it. The piece is as new after every hit
procedure MeasureHits(aType: TKMUnitType; aPerShot, aDamage: Integer);
const
  TICKS = 6000;
var
  I, shots, hits: Integer;
  group: TKMUnitGroup;
  piece: TKMHouseWall;
begin
  StartArena;
  AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
  piece := WallAt(TARGET.X, WALL_Y);
  group := AddGroup(aType, TARGET.X, WALL_Y + 10, 1);
  PlayOn;
  Attack(group, piece);
  shots := 0;
  hits := 0;
  for I := 1 to TICKS do
  begin
    PlayOn;
    Inc(shots, Ord(Integer(group.FlagBearer.LastShootTime) = Tick));
    Inc(hits, (WALL_HEALTH - piece.GetHealth) div aDamage);
    piece.AddRepair(WALL_HEALTH);
  end;
  TestMeasure('%s: %d of %d hit it, in %d shots', [UnitName(aType), hits, shots * aPerShot, shots]);
end;


// Siege weapons are the best tool, but one can do without
procedure WallsSeconds;
var
  militia, catapult, catapults, ballista: Integer;
begin
  militia := MeasureTime(utMilitia, 1, 1);
  Check((MeasureTime(utAxeFighter, 1, 1) = militia) and (MeasureTime(utKnight, 1, 1) = militia), 'not all soldiers need the same time', []);
  Check(MeasureTime(utMilitia, 6, 5) = militia, 'six men are not as fast as one', []);
  catapult := MeasureTime(utCatapult, 1, 10);
  catapults := MeasureTime(utCatapult, 3, 10);
  ballista := MeasureTime(utBallista, 1, 10);
  MeasureTime(utBallista, 3, 10);
  Check((catapult < 0.7 * militia) and (ballista < 0.9 * militia) and (catapults < 0.4 * catapult), 'siege weapons are not the best tool', []);
  MeasureHits(utCatapult, 3, 8);
  MeasureHits(utBallista, 1, 12);
end;


type
  TKMSoldierCheck = function(aSoldier: TKMUnitWarrior): Boolean;


function CountSoldiers(aGroup: TKMUnitGroup; aCheck: TKMSoldierCheck): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to aGroup.Count - 1 do
    Inc(Result, Ord(aCheck(aGroup.Members[I])));
end;


function IsWaiting(aSoldier: TKMUnitWarrior): Boolean;
begin
  Result := (aSoldier.Task is TKMTaskAttackHouse) and (aSoldier.Task.Phase = 0) and not aSoldier.Action.Locked;
end;


function StandsIdle(aSoldier: TKMUnitWarrior): Boolean;
begin
  Result := aSoldier.IsIdle;
end;


// For a while nobody goes anywhere
procedure CheckAtRest(aGroup: TKMUnitGroup; const aWhat: string);
const
  TICKS = 80;
var
  I: Integer;
  positions: array of TKMPoint;
begin
  SetLength(positions, aGroup.Count);
  for I := 0 to aGroup.Count - 1 do
    positions[I] := aGroup.Members[I].Position;
  PlayOn(TICKS);
  for I := 0 to aGroup.Count - 1 do
    Check(aGroup.Members[I].Position = positions[I], '%s: somebody does not stay at %s', [aWhat, positions[I].ToString]);
end;


// A group is sent against one piece. When it has arrived, so many are at work on so many pieces, and the others wait near them without moving.
// When the piece falls the way is free in the same tick and there is a heap of stones. Then the group stops
procedure CheckAttack(aGroup: TKMUnitGroup; const aPiece: TKMPoint; aAtWork, aPieces: Integer; const aWhat: string);
const
  TICKS_ARRIVE = 300;
  MAX_TICKS = 3000;
var
  I, start: Integer;
begin
  Attack(aGroup, WallAt(aPiece.X, aPiece.Y));
  PlayOn(TICKS_ARRIVE);
  Check((CountSoldiers(aGroup, IsAtWork) = aAtWork) and (DamagedCount = aPieces), '%s: %d men are at work on %d pieces, should be %d on %d',
        [aWhat, CountSoldiers(aGroup, IsAtWork), DamagedCount, aAtWork, aPieces]);
  Check(CountSoldiers(aGroup, IsWaiting) = aGroup.Count - aAtWork, '%s: %d men wait, should be %d', [aWhat, CountSoldiers(aGroup, IsWaiting), aGroup.Count - aAtWork]);

  CheckAtRest(aGroup, aWhat);
  for I := 0 to aGroup.Count - 1 do
    Check(KMLength(aGroup.Members[I].Position, aPiece) <= WALL_ATTACK_RADIUS + 1, '%s: somebody is at %s', [aWhat, aGroup.Members[I].Position.ToString]);

  start := Tick;
  while gTerrain.TileHasWall(aPiece.X, aPiece.Y) do
  begin
    Check(Tick - start < MAX_TICKS, '%s: the piece has %d health left', [aWhat, HealthAt(aPiece.X, aPiece.Y)]);
    PlayOn;
  end;
  Check(gTerrain.CheckPassability(aPiece, tpWalk) and (gTerrain.Land^[aPiece.Y, aPiece.X].Obj = 69), '%s: no breach at %s', [aWhat, aPiece.ToString]);

  // The others finish what they have begun
  start := Tick;
  while (aGroup.Order <> goNone) or (CountSoldiers(aGroup, StandsIdle) < aGroup.Count) do
  begin
    Check(Tick - start < MAX_TICKS, '%s: %d men do not stop', [aWhat, aGroup.Count - CountSoldiers(aGroup, StandsIdle)]);
    PlayOn;
  end;
  TestMeasure('%s: %d of %d at work, all of them stop %d ticks after the piece fell', [aWhat, aAtWork, aGroup.Count, Tick - start]);
  CheckAtRest(aGroup, aWhat + ' afterwards');
end;


// Along the wall, through a gate that shuts before them, at corners, at a short wall, with more men than there is room
procedure WallsGroups;
const
  LEFT = 20;
  TOP = 20;
  RIGHT = 34;
  BOTTOM = 34;

  procedure StartRing;
  begin
    StartArena;
    AddWalls(1, LEFT, TOP, RIGHT, TOP);
    AddWalls(1, LEFT, BOTTOM, RIGHT, BOTTOM);
    AddWalls(1, LEFT, TOP + 1, LEFT, BOTTOM - 1);
    AddWalls(1, RIGHT, TOP + 1, RIGHT, BOTTOM - 1);
  end;

  procedure StartLine;
  begin
    StartArena;
    AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
  end;

var
  I: Integer;
begin
  StartLine;
  CheckAttack(AddGroup(utMilitia, 30, WALL_Y + 10, 6), TARGET, 6, 6, '6 militia men');

  StartLine;
  CheckAttack(AddGroup(utKnight, 40, WALL_Y + 15, 9), TARGET, 9, 9, '9 knights');

  StartLine;
  CheckAttack(AddGroup(utSwordFighter, 30, WALL_Y + 8, 40), TARGET, 2 * WALL_ATTACK_RADIUS + 1, 2 * WALL_ATTACK_RADIUS + 1, '40 sword fighters');

  StartArena;
  for I := 10 to 60 do
    gHands[1].AddRoad(KMPoint(TARGET.X, I));
  AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
  Check(not WallAt(TARGET.X, WALL_Y).IsShut, 'the gate should be open', []);
  CheckAttack(AddGroup(utPikeman, 30, WALL_Y + 12, 8), TARGET, 8, 8, '8 pikemen at a gate');

  // From inside nobody gets at the corner itself. The tile in the corner is there for both pieces beside it, but only for one man
  StartRing;
  CheckAttack(AddGroup(utMilitia, 27, 27, 12), KMPoint(LEFT, TOP), 12, 12, '12 militia men inside a corner');

  StartRing;
  CheckAttack(AddGroup(utMilitia, 45, 45, 12), KMPoint(RIGHT, BOTTOM), 12, 12, '12 militia men outside a corner');

  // Three pieces have room for eight
  StartArena;
  AddWalls(1, 31, WALL_Y, 33, WALL_Y);
  CheckAttack(AddGroup(utMilitia, 30, WALL_Y + 10, 12), TARGET, 8, 3, '12 militia men at 3 pieces');
end;


// Two groups at one piece, and a mixed group: machines break one piece after the other, and the archers who came along keep watch
procedure WallsMoreGroups;
var
  I: Integer;
  first, second: TKMUnitGroup;
begin
  // The second group finds room beside the first one
  StartArena;
  AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
  first := AddGroup(utMilitia, 28, WALL_Y + 10, 8);
  second := AddGroup(utSwordFighter, 38, WALL_Y + 10, 8);
  PlayOn;
  Attack(first, WallAt(TARGET.X, WALL_Y));
  Attack(second, WallAt(TARGET.X, WALL_Y));
  PlayOn(400);
  Check((CountSoldiers(first, IsAtWork) = 8) and (CountSoldiers(second, IsAtWork) = 8) and (DamagedCount = 16),
        'two groups: %d and %d men at work on %d pieces, should be 8 and 8 on 16',
        [CountSoldiers(first, IsAtWork), CountSoldiers(second, IsAtWork), DamagedCount]);

  // When there is no room at all it comes near, waits, and takes over when the first group goes away
  StartArena;
  AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
  first := AddGroup(utMilitia, 30, WALL_Y + 6, 24);
  second := AddGroup(utPikeman, 30, WALL_Y + 28, 12);
  PlayOn;
  Attack(first, WallAt(TARGET.X, WALL_Y));
  PlayOn(300);
  Attack(second, WallAt(TARGET.X, WALL_Y));
  PlayOn(400);
  Check(CountSoldiers(second, IsWaiting) = 12, 'behind another group %d of 12 men wait', [CountSoldiers(second, IsWaiting)]);
  CheckAtRest(second, 'the second group');
  for I := 0 to second.Count - 1 do
    Check(KMLength(second.Members[I].Position, TARGET) <= WALL_ATTACK_RADIUS + 5, 'the second group waits at %s', [second.Members[I].Position.ToString]);
  for I := 0 to gHands[1].Houses.Count - 1 do
    gHands[1].Houses[I].AddRepair(WALL_HEALTH);
  first.OrderWalk(KMPoint(TARGET.X, WALL_Y + 25), True, wtokPlayerOrder);
  PlayOn(300);
  Check(CountSoldiers(second, IsAtWork) = 12, 'only %d of 12 men take over from the first group', [CountSoldiers(second, IsAtWork)]);

  // Machines with archers. All shoot at the same piece
  StartArena;
  AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
  first := AddGroup(utBallista, 30, WALL_Y + 16, 3);
  AddGroup(utBowman, 30, WALL_Y + 19, 6).OrderLinkTo(first, True);
  Check(first.Count = 9, 'the archers did not join the machines', []);
  PlayOn;
  Attack(first, WallAt(TARGET.X, WALL_Y));
  for I := 1 to 1000 do
  begin
    PlayOn;
    Check(DamagedCount <= 1, 'the machines break %d pieces at once', [DamagedCount]);
  end;
  Check(not gTerrain.TileHasWall(TARGET.X, WALL_Y) and (first.Order = goNone), 'the machines did not break the piece, or do not stop', []);
  for I := 0 to first.Count - 1 do
    Check(first.Members[I].IsIdle and (KMLength(first.Members[I].Position, TARGET) <= 11.5), 'one of the mixed group stays at %s', [first.Members[I].Position.ToString]);

  // Now against the next piece, until an enemy comes out of the breach
  Attack(first, WallAt(TARGET.X + 1, WALL_Y));
  PlayOn(100);
  AddSoldier(1, TARGET.X, WALL_Y + 1);
  PlayOn(300);
  Check(gHands[1].Stats.GetArmyCount = 0, 'the archers look on', []);

  // When the machines are gone the archers have nothing left to do there
  Attack(first, WallAt(TARGET.X + 3, WALL_Y));
  PlayOn(20);
  for I := 0 to gHands[0].Units.Count - 1 do
    if gHands[0].Units[I].UnitType = utBallista then
      gHands[0].Units[I].Kill(HAND_NONE, False, False);
  PlayOn(20);
  Check((first.Count = 6) and (first.Order = goNone), '%d archers alone: %s', [first.Count, first.GetOrderText]);
  // A machine that stands too close steps back first
  StartArena;
  AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
  first := AddGroup(utCatapult, TARGET.X, WALL_Y + 1, 1);
  PlayOn;
  Attack(first, WallAt(TARGET.X, WALL_Y));
  PlayOn(400);
  Check((KMLength(first.Position, TARGET) >= 4) and (HealthAt(TARGET.X, WALL_Y) < WALL_HEALTH), 'the catapult stays at %s', [first.Position.ToString]);
  TestMeasure('two groups of 8 at 16 pieces; 12 men wait behind a group and take over; 3 ballistas break one piece at a time, 6 archers with them shoot; ' +
              'a catapult steps back from the wall', []);
end;


// Hit by machines and by men on both sides while its switch goes on and off: whenever it falls, the road is free and nobody is stuck
procedure WallsGateUnderFire;
const
  RUNS = 24;
  MAX_TICKS = 1500;
  SWITCH_PACE = 13; // Takes effect after 10 ticks, and the gate looks every 5
var
  run, I, start, shutAtEnd: Integer;
  gate: TKMHouseWall;
  men, machines: TKMUnitGroup;
begin
  shutAtEnd := 0;
  for run := 1 to RUNS do
  begin
    StartArena;
    SetKaMSeed(run);
    for I := 10 to 55 do
      gHands[1].AddRoad(KMPoint(TARGET.X, I));
    AddWalls(1, 1, WALL_Y, LAST_X, WALL_Y);
    gate := WallAt(TARGET.X, WALL_Y);
    men := AddGroup(utAxeFighter, TARGET.X, WALL_Y - 1, 1);
    machines := AddGroup(utCatapult, TARGET.X, WALL_Y + 9, 2);
    AddSoldier(1, TARGET.X, WALL_Y + 20).OrderWalk(KMPoint(TARGET.X, WALL_Y - 15), True, wtokPlayerOrder); // Through the gate
    PlayOn(run);
    Attack(men, gate);
    Attack(machines, gate);
    start := Tick;
    while gTerrain.TileHasWall(TARGET.X, WALL_Y) do
    begin
      Check(Tick - start < MAX_TICKS, 'the gate has %d health left', [gate.GetHealth]);
      if Tick mod SWITCH_PACE = 0 then
        gGame.GameInputProcess.CmdHouse(gicHouseDeliveryModeNext, gate); // It is the enemy's, so this does nothing ...
      if Tick mod SWITCH_PACE = 0 then
        gate.SetNextDeliveryMode; // ... but this does
      I := Ord(gate.IsShut);
      PlayOn;
    end;
    Inc(shutAtEnd, I);
    Check(gTerrain.TileHasRoad(TARGET.X, WALL_Y) and gTerrain.CheckPassability(TARGET, tpWalkRoad), 'no road where the gate was', []);
    PlayOn(100);
    Check(not gTerrain.TileHasWall(TARGET.X, WALL_Y), 'the gate is back', []);
  end;
  TestMeasure('%d gates fell, %d of them while they were shut', [RUNS, shutAtEnd]);
  Check(InRange(shutAtEnd, 1, RUNS - 1), 'should have been open for some and shut for others', []);
end;


const
  // A town of the first player: 56 pieces around a store, the road goes through a gate in the east
  RING: TKMRect = (Left: 20; Top: 20; Right: 34; Bottom: 34);
  RING_ROAD_Y = 28;


procedure StartTown(aGate: Boolean);
var
  I: Integer;
begin
  StartArena;
  gHands[0].AddHouse(htStore, 27, RING_ROAD_Y - 1, False);
  for I := 24 to IfThen(aGate, 45, RING.Right - 1) do
    gHands[0].AddRoad(KMPoint(I, RING_ROAD_Y));
  AddWalls(0, RING.Left, RING.Top, RING.Right, RING.Top);
  AddWalls(0, RING.Left, RING.Bottom, RING.Right, RING.Bottom);
  AddWalls(0, RING.Left, RING.Top + 1, RING.Left, RING.Bottom - 1);
  AddWalls(0, RING.Right, RING.Top + 1, RING.Right, RING.Bottom - 1);
  PlayOn;
end;


// As the panel does it: the whole wall
procedure SwitchRepair(aPiece: TKMHouseWall);
var
  I: Integer;
  pieces: TKMHouseArray;
begin
  pieces := aPiece.GetConnected(False);
  for I := 0 to High(pieces) do
    gGame.GameInputProcess.CmdHouse(gicHouseRepairToggle, pieces[I]);
end;


// Ticks until all pieces of the first player are whole. Nobody repairs shortly after a hit, and nobody stands in a gate to do it
function WaitForRepair(aLabourersInside: Boolean; const aWhat: string): Integer;
const
  MAX_TICKS = 20000;
var
  I, start, damaged: Integer;
  U: TKMUnit;
  H: TKMHouse;
  health: array of Integer;
begin
  start := Tick;
  damaged := 0;
  SetLength(health, gHands[0].Houses.Count);
  repeat
    Check(Tick - start < MAX_TICKS, '%s: %d pieces are not whole', [aWhat, damaged]);
    for I := 0 to High(health) do
      health[I] := gHands[0].Houses[I].GetHealth;
    PlayOn;
    damaged := 0;
    for I := 0 to High(health) do
    begin
      H := gHands[0].Houses[I];
      if H.HouseType <> htWall then Continue;
      Inc(damaged, Ord(H.IsDamaged));
      Check((H.GetHealth <= health[I]) or (Tick > Integer(TKMHouseWall(H).LastHitTick) + WALL_REPAIR_DELAY), '%s: repaired %d ticks after a hit',
            [aWhat, Tick - Integer(TKMHouseWall(H).LastHitTick)]);
    end;
    for I := 0 to gHands[0].Units.Count - 1 do
    begin
      U := gHands[0].Units[I];
      if U.UnitType <> utBuilder then Continue;
      Check(not aLabourersInside or KMInRect(U.Position, RING), '%s: a labourer is outside at %s', [aWhat, U.Position.ToString]);
      Check(not U.Action.Locked or not gTerrain.TileHasWall(U.Position.X, U.Position.Y), '%s: a labourer works in the gate', [aWhat]);
    end;
  until damaged = 0;
  Result := Tick - start;
end;


procedure DamageAll(aDamage: Integer);
var
  I: Integer;
begin
  for I := 0 to gHands[0].Houses.Count - 1 do
    if gHands[0].Houses[I].HouseType = htWall then
      gHands[0].Houses[I].AddDamage(aDamage, nil);
end;


// In all directions and at the corners, from the inside when that is possible, or else from the outside
procedure WallsRepair;
const
  OUTSIDE: TKMPoint = (X: 40; Y: 30);
var
  I, one: Integer;
  labourer: TKMUnit;
  piece: TKMHouseWall;
begin
  // One piece, from almost nothing. The labourer stands beside it already
  StartTown(True);
  labourer := gHands[0].AddUnit(utBuilder, KMPoint(27, RING.Top + 1));
  piece := WallAt(27, RING.Top);
  piece.AddDamage(WALL_HEALTH - 1, nil);
  SwitchRepair(piece);
  one := WaitForRepair(True, 'one piece') - WALL_REPAIR_DELAY;
  Check(labourer.Position = KMPoint(27, RING.Top + 1), 'he went to %s for it', [labourer.Position.ToString]);

  // The whole wall. The gate is open all the time, but nobody goes out
  StartTown(True);
  for I := 1 to 3 do
    gHands[0].AddUnit(utBuilder, KMPoint(23 + I, 30));
  DamageAll(100);
  SwitchRepair(WallAt(RING.Left, RING.Top));
  TestMeasure('one piece in %d ticks; 56 pieces of 50 health and with a gate by 3 labourers in %d, always from the inside', [one, WaitForRepair(True, 'a town')]);

  // Without a gate somebody outside can only do it from there
  StartTown(False);
  gHands[0].AddUnit(utBuilder, OUTSIDE);
  DamageAll(50);
  SwitchRepair(WallAt(RING.Left, RING.Top));
  TestMeasure('without a gate by one labourer outside in %d', [WaitForRepair(False, 'outside')]);

  // A hit stops him, and 10 seconds later he goes on
  StartTown(True);
  labourer := gHands[0].AddUnit(utBuilder, KMPoint(27, RING.Top + 1));
  piece := WallAt(27, RING.Top);
  piece.AddDamage(140, nil);
  SwitchRepair(piece);
  PlayOn(200);
  Check(InRange(piece.GetHealth, 11, WALL_HEALTH - 1) and (labourer.Task is TKMTaskBuildHouseRepair), 'he does not repair it, %d health', [piece.GetHealth]);
  piece.AddDamage(1, nil);
  I := piece.GetHealth;
  PlayOn(15);
  Check(labourer.IsIdle and (piece.GetHealth = I), 'he goes on after a hit', []);
  PlayOn(100);
  Check(piece.GetHealth > I, 'he does not go on 10 seconds after a hit', []);

  // Who repairs a gate stands on the road before it. The others get past him
  StartTown(True);
  gHands[0].AddUnit(utBuilder, KMPoint(RING.Right - 1, RING_ROAD_Y));
  piece := WallAt(RING.Right, RING_ROAD_Y);
  piece.AddDamage(140, nil);
  SwitchRepair(piece);
  PlayOn(150);
  one := piece.GetHealth;
  Check(one > 10, 'nobody repairs the gate', []);
  WalkTo(gHands[0].AddUnitGroup(utMilitia, KMPoint(RING.Right - 4, RING_ROAD_Y), dirE, 3, 9), RING.Right + 8, RING_ROAD_Y);
  Check((piece.GetHealth > one) and piece.IsDamaged, 'the repair of the gate should go on while they pass', []);
  TestMeasure('stops at a hit and goes on 10 s later; 9 men pass him at a gate', []);
end;


// In a siege everybody repairs from his own side of the wall. Pieces behind a house can only be reached from the outside: somebody goes out for them when
// the siege is over, and then he comes back. An enemy at any gate calls him back at once
procedure WallsRepairOutside;
const
  TICKS = 1200;
  INSIDE: TKMPoint = (X: 25; Y: 30);
  OUTSIDE: TKMPoint = (X: 40; Y: 30);

  procedure WaitUntilHeIsOutside(aLabourer: TKMUnit);
  var
    start: Integer;
  begin
    start := Tick;
    while KMInRect(aLabourer.Position, RING) do
    begin
      Check(Tick - start < 300, 'he does not go out when the siege is over', []);
      PlayOn;
    end;
  end;

  procedure StartWithInn(aGateInTheWest: Boolean);
  var
    X: Integer;
  begin
    StartTown(True);
    gHands[0].AddHouse(htInn, 27, RING.Bottom - 1, False);
    if aGateInTheWest then
    begin
      WallAt(RING.Left, RING_ROAD_Y).Demolish(HAND_NONE);
      for X := RING.Left - 5 to 23 do
        gHands[0].AddRoad(KMPoint(X, RING_ROAD_Y));
      AddWalls(0, RING.Left, RING_ROAD_Y, RING.Left, RING_ROAD_Y);
    end;
    for X := 24 to 30 do
      WallAt(X, RING.Bottom).AddDamage(20, nil);
    SwitchRepair(WallAt(RING.Left, RING.Top));
  end;

var
  I, behindInn: Integer;
  labourer, other: TKMUnit;
  played: array [0..TICKS] of Cardinal;
  whole: Cardinal;
begin
  StartTown(True);
  labourer := gHands[0].AddUnit(utBuilder, INSIDE);
  other := gHands[0].AddUnit(utBuilder, OUTSIDE);
  DamageAll(20);
  SwitchRepair(WallAt(RING.Left, RING.Top));
  for I := 1 to WALL_SIEGE_TIME - 1 do
  begin
    PlayOn;
    Check(KMInRect(labourer.Position, RING) and not KMInRect(other.Position, RING), 'they do not stay on their sides: %s and %s',
          [labourer.Position.ToString, other.Position.ToString]);
  end;

  StartWithInn(False);
  labourer := gHands[0].AddUnit(utBuilder, INSIDE);
  for I := 1 to WALL_SIEGE_TIME - 1 do
  begin
    PlayOn;
    Check(KMInRect(labourer.Position, RING), 'he goes out in a siege', []);
  end;
  behindInn := 0;
  for I := 24 to 30 do
    Inc(behindInn, Ord(WallAt(I, RING.Bottom).IsDamaged));
  Check(InRange(behindInn, 1, 3), '%d pieces behind the inn are not repaired from inside', [behindInn]);

  WaitUntilHeIsOutside(labourer);
  gGame.SaveAndWait(SIEGE_SAVE);
  for I := 1 to TICKS do
  begin
    PlayOn;
    played[I] := GameChecksum;
  end;
  whole := WholeSaveChecksum;
  for I := 24 to 30 do
    Check(not WallAt(I, RING.Bottom).IsDamaged, 'the piece at %d:%d is not whole', [I, RING.Bottom]);
  Check(KMInRect(labourer.Position, RING) and labourer.IsIdle, 'he stays outside at %s', [labourer.Position.ToString]);

  LoadSave(SIEGE_SAVE);
  for I := 1 to TICKS do
  begin
    PlayOn;
    Check(played[I] = GameChecksum, 'other game %d ticks after loading', [I]);
  end;
  Check(whole = WholeSaveChecksum, 'units and houses are the same at the end, something else in the save is not', []);

  // He comes back through the other gate
  StartWithInn(True);
  labourer := gHands[0].AddUnit(utBuilder, INSIDE);
  PlayOn(WALL_SIEGE_TIME);
  WaitUntilHeIsOutside(labourer);
  PlayOn(100);
  Check(not KMInRect(labourer.Position, RING), 'he is back too early', []);
  AddSoldier(1, RING.Left - 4, RING_ROAD_Y);
  PlayOn(400);
  Check(KMInRect(labourer.Position, RING) and labourer.IsIdle and WallAt(27, RING.Bottom).IsDamaged, 'an enemy at a gate, and he stays outside at %s',
        [labourer.Position.ToString]);

  TestMeasure('%d pieces behind an inn, repaired from the outside after the siege; then he is back, or at once when an enemy comes', [behindInn]);
end;


// How long the piece in the north of the town stands against somebody, with labourers behind it who repair as much as they can. Averages
function MeasureHold(aType: TKMUnitType; aDistance, aLabourers: Integer): Integer;
const
  MAX_TICKS = 5000;
var
  run, runs, I, start: Integer;
begin
  Result := 0;
  runs := IfThen(aType in UNITS_SIEGE, 10, 1);
  for run := 1 to runs do
  begin
    StartTown(True);
    SetKaMSeed(run);
    for I := 1 to aLabourers do
      gHands[0].AddUnit(utBuilder, KMPoint(26 + I, RING.Top + 3));
    SwitchRepair(WallAt(RING.Left, RING.Top));
    gHands[1].AddUnitGroup(aType, KMPoint(27, RING.Top - aDistance), dirS, 1, 1).OrderAttackHouse(WallAt(27, RING.Top), True);
    start := Tick;
    while gTerrain.TileHasWall(27, RING.Top) do
    begin
      Check(Tick - start < MAX_TICKS, '%s against %d labourers: %d health left', [UnitName(aType), aLabourers, WallAt(27, RING.Top).GetHealth]);
      PlayOn;
    end;
    Inc(Result, Tick - start);
  end;
  Result := Round(Result / runs);
end;


// No labourer can hold a wall against whoever attacks it, not even against one man or one machine
procedure WallsHold;
const
  TYPES: array [0..2] of TKMUnitType = (utMilitia, utCatapult, utBallista);
var
  I, alone, one, three: Integer;
begin
  for I := Low(TYPES) to High(TYPES) do
  begin
    alone := MeasureHold(TYPES[I], IfThen(TYPES[I] = utMilitia, 1, 10), 0);
    one := MeasureHold(TYPES[I], IfThen(TYPES[I] = utMilitia, 1, 10), 1);
    three := MeasureHold(TYPES[I], IfThen(TYPES[I] = utMilitia, 1, 10), 3);
    TestMeasure('one %s: the piece falls after %.0f s, %.0f s with a labourer behind it, %.0f s with 3', [UnitName(TYPES[I]), alone / 10, one / 10, three / 10]);
    Check(Max(one, three) < 1.15 * alone, 'labourers hold the wall', []);
  end;
end;


// Saved again and again while men spread along a wall, wait, break it and fight, and labourers repair it: every loaded game goes on like the first one
procedure WallsSiegeSaves;
const
  TICKS = 2600;
  PACE = 130;
var
  I: Integer;
  savedAt: array of Integer;
  played: array [0..TICKS] of Cardinal;
  whole: Cardinal;

  procedure GiveOrders;
  begin
    case Tick of
      10:   begin
              gHands[1].UnitGroups[0].OrderAttackHouse(WallAt(RING.Right, RING_ROAD_Y), True);
              gHands[1].UnitGroups[1].OrderAttackHouse(WallAt(RING.Right, RING.Top + 3), True);
              gHands[1].UnitGroups[2].OrderAttackHouse(WallAt(27, RING.Top), True);
            end;
      300:  gHands[1].UnitGroups[1].OrderWalk(KMPoint(50, 24), True, wtokPlayerOrder); // Leaves pieces to repair
      900:  gHands[1].UnitGroups[1].OrderAttackHouse(WallAt(RING.Left, RING.Bottom), True);
    end;
  end;

begin
  StartTown(True);
  for I := 1 to 3 do
    gHands[0].AddUnit(utBuilder, KMPoint(23 + I, 30));
  gHands[0].AddUnitGroup(utAxeFighter, KMPoint(30, 26), dirE, 3, 6);
  gHands[1].AddUnitGroup(utMilitia, KMPoint(46, 28), dirW, 5, 30);
  gHands[1].AddUnitGroup(utKnight, KMPoint(46, 20), dirW, 3, 6);
  gHands[1].AddUnitGroup(utCatapult, KMPoint(28, 8), dirS, 2, 2);
  SwitchRepair(WallAt(RING.Left, RING.Top));
  savedAt := nil;
  while Tick < TICKS do
  begin
    GiveOrders;
    if Tick mod PACE = 0 then
    begin
      SetLength(savedAt, Length(savedAt) + 1);
      savedAt[High(savedAt)] := Tick;
      gGame.SaveAndWait(UnicodeString(SIEGE_SAVE + IntToStr(High(savedAt))));
    end;
    PlayOn;
    played[Tick] := GameChecksum;
  end;
  whole := WholeSaveChecksum;
  TestMeasure('%d of 56 pieces stand, %d of 6 defenders and %d of 38 attackers live', [gHands[0].Stats.GetHouseQty(htWall), gHands[0].Stats.GetArmyCount,
              gHands[1].Stats.GetArmyCount]);

  for I := 0 to High(savedAt) do
  begin
    LoadSave(SIEGE_SAVE + IntToStr(I));
    while Tick < TICKS do
    begin
      if Tick > savedAt[I] then
        GiveOrders;
      PlayOn;
      Check(played[Tick] = GameChecksum, 'saved at tick %d, other game at tick %d', [savedAt[I], Tick]);
    end;
    Check(whole = WholeSaveChecksum, 'saved at tick %d, units and houses are the same at the end, something else in the save is not', [savedAt[I]]);
  end;
  TestMeasure('%d saves of a siege with %d ticks, all with the same end', [Length(savedAt), TICKS]);
end;


// The replay of a game in which the player builds a wall and switches its repair on, and the enemy comes twice
procedure WallsSiegeReplay;
const
  TICKS = 3000;
  X1 = 24;
  X2 = 32;
  Y = 30;
var
  I: Integer;
  mission: string;
  attacked, repaired: Integer;
  played: array [0..TICKS] of Cardinal;

  function Health: Integer;
  var
    X: Integer;
  begin
    Result := 0;
    for X := X1 to X2 do
      Inc(Result, HealthAt(X, Y));
  end;

begin
  // All of it has to be in the mission, which counts tiles from 0
  mission := '!SET_HOUSE 11 27 22 !ADD_WARE_TO_LAST 1 90';
  for I := 1 to 3 do
    mission := mission + Format(' !SET_UNIT 9 %d 25 !SET_UNIT 0 %d 24', [24 + I, 24 + I]);
  mission := mission + ' !SET_CURR_PLAYER 1 !SET_GROUP 14 27 45 0 4 8 !SET_CURR_PLAYER 0';
  StartMission(SIEGE_MISSION, mission, 'end;'#10'var G: Integer;'#10'procedure OnTick;'#10'begin'#10 +
               'if States.GameTime = 1 then G := States.GroupAt(28, 46);'#10 +
               Format('if (States.GameTime = 1500) or (States.GameTime = 2300) then Actions.GroupOrderAttackHouse(G, States.HouseAt(%d, %d));'#10, [X1 + 4, Y]) +
               'if States.GameTime = 1900 then Actions.GroupOrderWalk(G, 28, 46, 0);'#10);
  Check(gGame <> nil, 'the mission does not start', []);

  while Tick < TICKS do
  begin
    case Tick of
      20:   PlanWalls(X1, Y, X2, Y);
      1490: SwitchRepair(WallAt(X1, Y));
      1900: attacked := Health;
      2300: repaired := Health;
    end;
    played[Tick] := GameChecksum;
    PlayOn;
  end;
  Check((attacked < 9 * WALL_HEALTH) and (repaired > attacked) and (Health < repaired), '%d health after the attack, %d after the repair, %d at the end',
        [attacked, repaired, Health]);
  gGame.SaveAndWait(SIEGE_SAVE);

  StartReplay(SIEGE_SAVE);
  while Tick < TICKS do
  begin
    Check(played[Tick] = GameChecksum, 'the replay is different at tick %d', [Tick]);
    PlayOn;
  end;
  TestMeasure('the same for %d ticks, in which 9 pieces were built, attacked by 8 men, repaired and attacked again', [TICKS]);
end;


// Two players with walls, gates, labourers and soldiers of every kind, and orders at random: attacks on pieces, fights, repairs, new pieces on the
// rubble. Nothing sensible is expected, only that nobody gets stuck in a wall and that a game saved in the middle goes on in the same way
procedure WallsSiegeChaos;
const
  RUNS = 3;
  TICKS = 5000;
  SAVE_AT = 2500;
  PACE = 10;
  GROUPS_MIN = 8; // Each player gets new ones when he has less
var
  pieces, lost, attacks: Integer;

  function Any(aMin, aMax: Integer): Integer;
  begin
    Result := aMin + Random(aMax - aMin + 1);
  end;

  function AnyWall(aHand: Integer): TKMHouseWall;
  var
    N: Integer;
    H: TKMHouse;
  begin
    Result := nil;
    for N := 1 to 50 do
    begin
      H := gHands[aHand].Houses[Random(gHands[aHand].Houses.Count)];
      if (H.HouseType = htWall) and not H.IsDestroyed then Exit(TKMHouseWall(H));
    end;
  end;

  // Everything only depends on the run, the tick and the game, so a loaded game gets the same orders
  procedure GiveRandomOrders(aRun: Integer);
  var
    hand, enemy: Integer;
    group, target: TKMUnitGroup;
    piece: TKMHouseWall;
    P: TKMPoint;
  begin
    RandSeed := aRun * TICKS + Tick;
    for hand := 0 to 1 do
    begin
      enemy := 1 - hand;
      P := KMPoint(Any(5, 58), Any(5, 58));
      if (gHands[hand].UnitGroups.Count < GROUPS_MIN) and gTerrain.CheckPassability(P, tpWalk) then
        gHands[hand].AddUnitGroup(TKMUnitType(Any(Ord(WARRIOR_MIN), Ord(WARRIOR_MAX))), P, dirN, 5, Any(1, 15));
      if gHands[hand].UnitGroups.Count = 0 then Continue;
      group := gHands[hand].UnitGroups[Random(gHands[hand].UnitGroups.Count)];
      if group.IsDead or not group.CanTakePlayerOrders then Continue;

      piece := AnyWall(enemy);
      case Random(12) of
        0..5: if piece <> nil then
              begin
                group.OrderAttackHouse(piece, True);
                Inc(attacks);
              end;
        6:    group.OrderWalk(P, True, wtokPlayerOrder);
        7:    group.OrderSplit;
        8:    begin
                target := gHands[hand].UnitGroups[Random(gHands[hand].UnitGroups.Count)];
                if not target.IsDead then
                  group.OrderLinkTo(target, True);
              end;
        9:    if gHands[enemy].UnitGroups.Count > 0 then
              begin
                target := gHands[enemy].UnitGroups[Random(gHands[enemy].UnitGroups.Count)];
                if not target.IsDead then
                  group.OrderAttackUnit(target.FlagBearer, True);
              end;
        10:   group.OrderStorm(True);
        11:   group.OrderHalt(True);
      end;

      piece := AnyWall(hand);
      if piece = nil then Continue;
      case Random(8) of
        0:    piece.SetNextDeliveryMode;
        1:    piece.AddDamage(Any(1, 60), nil);
        2:    piece.BuildingRepair := not piece.BuildingRepair;
        3:    if gTerrain.TileIsClear(P) and gTerrain.CanAddField(P.X, P.Y, ftWall) then
                gHands[hand].AddHouse(htWall, P.X, P.Y, False).BuildingRepair := True;
      end;
    end;
  end;

  procedure CountPieces;
  var
    I: Integer;
  begin
    pieces := 0;
    for I := 0 to 1 do
      Inc(pieces, gHands[I].Stats.GetHouseQty(htWall));
  end;

var
  run, I, K, X, Y: Integer;
  played: array [0..TICKS] of Cardinal;
  whole: Cardinal;
  down: Boolean;
begin
  for run := 1 to RUNS do
  begin
    StartTown(True);
    SetKaMSeed(run);
    RandSeed := run;
    attacks := 0;
    gHands[1].AddHouse(htStore, 50, 50, False);
    for I := 1 to 10 do
      gHands[1].AddRoad(KMPoint(40 + I, 51));
    for I := 1 to 6 do
    begin
      gHands[0].AddUnit(utBuilder, KMPoint(23 + I, 30));
      gHands[1].AddUnit(utBuilder, KMPoint(43 + I, 53));
    end;
    for I := 1 to 14 do
    begin
      X := Any(3, 50);
      Y := Any(3, 50);
      down := Random(2) = 0;
      for K := 0 to Any(3, 12) do
        if gTerrain.TileIsClear(KMPoint(X + K * Ord(not down), Y + K * Ord(down))) and gTerrain.CanAddField(X + K * Ord(not down), Y + K * Ord(down), ftWall) then
          gHands[1].AddHouse(htWall, X + K * Ord(not down), Y + K * Ord(down), False);
    end;
    for I := 0 to 1 do
      for K := 0 to gHands[I].Houses.Count - 1 do
        gHands[I].Houses[K].BuildingRepair := True;
    CountPieces;
    lost := pieces;

    while Tick < TICKS do
    begin
      if Tick mod PACE = 0 then
        GiveRandomOrders(run);
      if Tick = SAVE_AT then
        gGame.SaveAndWait(SIEGE_SAVE);
      PlayOn;
      played[Tick] := GameChecksum;
    end;
    whole := WholeSaveChecksum;
    CountPieces;
    TestMeasure('run %d: %d pieces at the beginning, %d at the end, %d attacks', [run, lost, pieces, attacks]);

    LoadSave(SIEGE_SAVE);
    while Tick < TICKS do
    begin
      if (Tick mod PACE = 0) and (Tick > SAVE_AT) then
        GiveRandomOrders(run);
      PlayOn;
      Check(played[Tick] = GameChecksum, 'run %d, saved at tick %d: other game at tick %d', [run, SAVE_AT, Tick]);
    end;
    Check(whole = WholeSaveChecksum, 'run %d: units and houses are the same at the end, something else in the save is not', [run]);
  end;
end;


// The real missions with their computer players. Around every group stand walls of its enemy, and now and then it is sent against the nearest one, in the
// middle of what it does. Nothing sensible is expected of the computer players, only that the game goes on
procedure WallsSiegeMissions;
const
  TICKS = 1500;
  PACE = 3;
  LINES = 3; // Around each group
  LINE_MAX = 10;
  FAR = 8;
var
  mission, I, K, N, L, X, Y, pieces, attacks: Integer;
  down: Boolean;
  group: TKMUnitGroup;
  piece: TKMHouse;
begin
  for mission := SIEGE_MISSION to 20 do
  begin
    gGameApp.NewGameCampaignMap('TSK', mission - 1);
    Check(gGame <> nil, 'TSK %d does not start', [mission]);
    RandSeed := mission;
    for I := 0 to gHands.Count - 1 do
      for K := 0 to gHands[I].UnitGroups.Count - 1 do
        for L := 1 to LINES do
        begin
          X := gHands[I].UnitGroups[K].Position.X - FAR + Random(2 * FAR);
          Y := gHands[I].UnitGroups[K].Position.Y - FAR + Random(2 * FAR);
          down := Random(2) = 0;
          for N := 1 to LINE_MAX do
          begin
            if gTerrain.TileInMapCoords(X, Y) and gTerrain.CanAddField(X, Y, ftWall) and gTerrain.TileIsClear(KMPoint(X, Y)) then
              gHands[IfThen(I = 0, 1, 0)].AddHouse(htWall, X, Y, False).BuildingRepair := True;
            Inc(X, Ord(not down));
            Inc(Y, Ord(down));
          end;
        end;
    pieces := gTerrain.WallCount;

    attacks := 0;
    while Tick < TICKS do
    begin
      I := Random(gHands.Count);
      if (Tick mod PACE = 0) and (gHands[I].UnitGroups.Count > 0) then
      begin
        group := gHands[I].UnitGroups[Random(gHands[I].UnitGroups.Count)];
        piece := gHands.GetClosestHouse(group.Position, I, atEnemy, [htWall]);
        if not group.IsDead and group.CanTakePlayerOrders and (piece <> nil) and (group.Order <> goAttackHouse) then
        begin
          group.OrderAttackHouse(piece, True);
          Inc(attacks, Ord(group.OrderTargetHouse = piece));
        end;
      end;
      PlayOn;
    end;
    TestMeasure('TSK %d: %d attacks, %d of %d pieces stand', [mission, attacks, gTerrain.WallCount, pieces]);
  end;
end;


// How much time a tick takes when 160 men attack a wall as long as it can be, most of them without room at it
procedure WallsSiegeTime;
const
  TICKS = 500;
  GROUPS = 4;
  ROWS = 5;
var
  I: Integer;
  before, during, slowest, start, took: Int64;
begin
  StartArena;
  for I := 0 to ROWS - 1 do
    AddWalls(1, 2, 10 + 2 * I, 61, 10 + 2 * I);
  for I := 0 to ROWS - 2 do
    AddWalls(1, 2 + 59 * (I mod 2), 11 + 2 * I, 2 + 59 * (I mod 2), 11 + 2 * I); // One wall that goes to and fro
  Check(gHands[1].GetWallCount >= WALLS_MAX, '%d pieces', [gHands[1].GetWallCount]);
  for I := 0 to GROUPS - 1 do
    AddGroup(utSwordFighter, 28 + 4 * (I mod 2), 30 + 10 * (I div 2), 40);

  start := TimeGetUsec;
  TestPlay(TICKS);
  before := TimeGetUsec - start;
  for I := 0 to GROUPS - 1 do
    Attack(gHands[0].UnitGroups[I], WallAt(TARGET.X, 18));
  slowest := 0;
  during := 0;
  for I := 1 to TICKS do
  begin
    start := TimeGetUsec;
    TestPlay(1);
    took := TimeGetUsec - start;
    Inc(during, took);
    slowest := Max(slowest, took);
  end;
  TestMeasure('160 men and %d pieces: %.2f ms per tick, %.2f during the attack, the slowest %.2f', [gHands[1].GetWallCount, before / TICKS / 1000,
              during / TICKS / 1000, slowest / 1000]);
end;


// The Shattered Kingdom 12: a fort of the enemy with a wall, gates and labourers who repair it. The player has soldiers of every kind before it
procedure SceneWallAttack;
const
  ENEMY = 2;
  LEFT = 40;
  TOP = 98;
  RIGHT = 54;
  BOTTOM = 108;
var
  I: Integer;
begin
  gGameApp.NewGameCampaignMap('TSK', 11);
  gHands[0].FogOfWar.RevealEverything;
  gHands[ENEMY].HandType := hndHuman; // Or its AI would call the soldiers away
  gGame.ActiveInterface.Viewport.Position := KMPointF(44, 106);

  for I := LEFT - 6 to RIGHT + 4 do
    gHands[ENEMY].AddRoad(KMPoint(I, 104));
  AddWalls(ENEMY, LEFT, TOP, RIGHT, TOP);
  AddWalls(ENEMY, LEFT, BOTTOM, RIGHT, BOTTOM);
  AddWalls(ENEMY, LEFT, TOP + 1, LEFT, BOTTOM - 1);
  AddWalls(ENEMY, RIGHT, TOP + 1, RIGHT, BOTTOM - 1);
  gHands[ENEMY].AddHouse(htStore, LEFT + 7, 103, False);
  for I := 1 to 3 do
    gHands[ENEMY].AddUnit(utBuilder, KMPoint(LEFT + 6 + I, 106));
  gHands[ENEMY].AddUnitGroup(utBowman, KMPoint(LEFT + 3, 101), dirW, 2, 6);
  for I := 0 to gHands[ENEMY].Houses.Count - 1 do
    gHands[ENEMY].Houses[I].BuildingRepair := True;

  gHands[0].AddUnitGroup(utSwordFighter, KMPoint(46, 114), dirN, 6, 12);
  gHands[0].AddUnitGroup(utKnight, KMPoint(35, 112), dirNE, 3, 6);
  gHands[0].AddUnitGroup(utCatapult, KMPoint(33, 103), dirE, 1, 3);
  gHands[0].AddUnitGroup(utBowman, KMPoint(33, 108), dirE, 3, 6);
end;


initialization
  AddTest('walls damage', WallsDamage);
  AddTest('walls order', WallsOrder);
  AddTest('walls seconds', WallsSeconds);
  AddTest('walls groups', WallsGroups);
  AddTest('walls more groups', WallsMoreGroups);
  AddTest('walls gate under fire', WallsGateUnderFire);
  AddTest('walls repair', WallsRepair);
  AddTest('walls repair outside', WallsRepairOutside);
  AddTest('walls hold', WallsHold);
  AddTest('walls siege saves', WallsSiegeSaves);
  AddTest('walls siege replay', WallsSiegeReplay);
  AddTest('walls siege chaos', WallsSiegeChaos);
  AddTest('walls siege missions', WallsSiegeMissions);
  AddTest('walls siege time', WallsSiegeTime);
  AddTest('scene wall attack', SceneWallAttack);


end.
