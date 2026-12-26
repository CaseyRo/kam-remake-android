unit KM_AndroidWallTogetherTests;
{$I KaM_Remake.inc}
// The mode "walls" of the self-test (KM_AndroidSelfTest): what needs all parts of the walls at once, against Docs/walls.md.
// Every game is played as it is, then from saves in the middle, then as a replay
interface

implementation
uses
  Generics.Collections, Math, SysUtils,
  KM_AITypes, KM_AndroidSelfTest, KM_AndroidWallTests, KM_AndroidWallTownTests, KM_Defaults, KM_FileIO, KM_Game, KM_GameInputProcess,
  KM_HandsCollection, KM_HandTypes, KM_Houses, KM_HouseWall, KM_Points, KM_ResHouses, KM_ResTypes, KM_Terrain, KM_UnitActionFight, KM_UnitGroup,
  KM_UnitGroupTypes, KM_Units, KM_UnitTaskAttackHouse, KM_UnitTaskBuild, KM_UnitWarrior;

type
  TKMWallGame = class
  protected
    // Puts everything on the map
    procedure SetUp; virtual; abstract;
    // What the player does in this tick. It only looks at the game and remembers nothing, because a loaded game has to get the same orders
    procedure GiveOrders; virtual;
    // Looks at the first game after every tick
    procedure Watch; virtual; abstract;
    // Is it the moment that has to be in one of the saves?
    function IsInTheMiddle: Boolean; virtual; abstract;
    function IsDone: Boolean; virtual; abstract;
    // What went on so far, for the messages
    function Report: string; virtual; abstract;
  public
    procedure Play(aMaxTicks: Integer);
  end;


procedure TKMWallGame.GiveOrders;
begin
  // Mostly the player only looks on
end;


procedure TKMWallGame.Play(aMaxTicks: Integer);
const
  SAVE_NAME = 'wallstogether'; // Folder in Saves
  SAVE_PACE = 1000;
var
  I, start, finish, middle: Integer;
  savedAt: array of Integer;
  played: array of Cardinal;
  whole: Cardinal;
begin
  SetUp;
  PlayOn;

  // The base save of a replay is made when the mission starts. Here it has to contain what the test has put on the map since then
  gGame.SaveAndWait(SAVE_NAME);
  KMCopyFile(TKMGame.SaveName(SAVE_NAME, EXT_SAVE_MAIN, False), TKMGame.SaveName(BASESAVE_NAME, EXT_SAVE_BASE, False), True);

  start := Tick;
  middle := 0;
  savedAt := nil;
  played := nil;
  while (Tick = start) or not IsDone do
  begin
    Check(Tick - start < aMaxTicks, 'not done after %d ticks: %s', [Tick - start, Report]);
    PlayOn;
    Watch;
    if (middle = 0) and IsInTheMiddle then
      middle := Tick;
    if (middle = Tick) or ((Tick - start) mod SAVE_PACE = 0) then
    begin
      SetLength(savedAt, Length(savedAt) + 1);
      savedAt[High(savedAt)] := Tick;
      gGame.SaveAndWait(SAVE_NAME + IntToStr(High(savedAt)));
    end;
    GiveOrders;
    SetLength(played, Tick + 1);
    played[Tick] := GameChecksum;
  end;
  finish := Tick;
  whole := WholeSaveChecksum;
  TestMeasure('%s', [Report]);
  Check(middle > 0, 'nothing happened in the middle', []);
  gGame.SaveAndWait(SAVE_NAME);

  StartReplay(SAVE_NAME);
  Check(Tick = start, 'the replay starts at tick %d, should be %d', [Tick, start]);
  while Tick < finish do
  begin
    PlayOn;
    Check(played[Tick] = GameChecksum, 'the replay is different at tick %d', [Tick]);
  end;

  for I := 0 to High(savedAt) do
  begin
    LoadSave(SAVE_NAME + IntToStr(I));
    GiveOrders;
    while Tick < finish do
    begin
      Check(played[Tick] = GameChecksum, 'saved at tick %d, other game at tick %d', [savedAt[I], Tick]);
      PlayOn;
      GiveOrders;
    end;
    Check(whole = WholeSaveChecksum, 'saved at tick %d, units and houses are the same at the end, something else in the save is not', [savedAt[I]]);
  end;
  TestMeasure('%d ticks, the same as a replay and from %d saves, one of them in tick %d', [finish - start, Length(savedAt), middle]);
end;


procedure PlayGame(aGame: TKMWallGame; aMaxTicks: Integer);
begin
  try
    aGame.Play(aMaxTicks);
  finally
    aGame.Free;
  end;
end;


// Is he hitting a piece of wall, or shooting at one? Otherwise he waits or is on his way
function IsBreaking(aUnit: TKMUnit): Boolean;
begin
  Result := (aUnit.Task is TKMTaskAttackHouse) and (aUnit.Task.Phase > 1) and (TKMTaskAttackHouse(aUnit.Task).House.HouseType = htWall);
end;


// How far soldiers of this player are from a gate or wall
function GetDistanceTo(aHand: Integer; const aLoc: TKMPoint): Single;
var
  I: Integer;
  U: TKMUnit;
begin
  Result := MaxSingle;
  for I := 0 to gHands[aHand].Units.Count - 1 do
  begin
    U := gHands[aHand].Units[I];
    if (U is TKMUnitWarrior) and not U.IsDeadOrDying then
      Result := Min(Result, KMLength(U.Position, aLoc));
  end;
end;


type
  // The Shattered Kingdom 15: the army behind the fort leaves for its attack through the gate, although riders of the player stand before it
  TKMSallyGame = class(TKMWallGame)
  private
    fPassed: TList<Integer>; // Soldiers who went through the gate while a rider was near enough to keep it shut
    fShutTicks: Integer; // Before the first one
    function IsGateShut: Boolean;
    function GetSoldierInGate: TKMUnit;
  protected
    procedure SetUp; override;
    procedure GiveOrders; override;
    procedure Watch; override;
    function IsInTheMiddle: Boolean; override;
    function IsDone: Boolean; override;
    function Report: string; override;
  public
    constructor Create;
    destructor Destroy; override;
  end;

const
  TOWN_15 = 1; // In TOWNS


constructor TKMSallyGame.Create;
begin
  inherited;
  fPassed := TList<Integer>.Create;
end;


destructor TKMSallyGame.Destroy;
begin
  fPassed.Free;
  inherited;
end;


procedure TKMSallyGame.SetUp;
const
  RIDERS = 7; // Groups, three of them at the gate and the others in the camp
  MAX_TICKS = 200;
var
  I: Integer;
  P: TKMPoint;
begin
  StartTown(TOWNS[TOWN_15]);
  FindInside(TOWNS[TOWN_15]);
  for I := 0 to RIDERS - 1 do
  begin
    P := TOWNS[TOWN_15].Camp;
    if I < 3 then
      P := Tiles(TOWNS[TOWN_15].Outside)[0];
    gHands[0].AddUnitGroup(utKnight, KMPoint(P.X - 5 + 5 * (I mod 3), P.Y + 4 * (I div 6)), dirN, 4, 12);
  end;
  while not IsGateShut do
  begin
    Check(Tick < MAX_TICKS, 'the gate does not shut for the riders', []);
    PlayOn;
  end;
  SendArmy(TOWNS[TOWN_15]);
end;


// Whenever only a few riders are left before the gate the next group goes there
procedure TKMSallyGame.GiveOrders;
const
  PACE = 50;
  ENOUGH = 6;
  RADIUS = 6;
var
  I: Integer;
  G: TKMUnitGroup;
  post: TKMPoint;
begin
  post := Tiles(TOWNS[TOWN_15].Outside)[0];
  if (Tick mod PACE <> 0) or (CountOwn(utKnight, post, RADIUS) >= ENOUGH) then Exit;

  for I := 0 to gHands[0].UnitGroups.Count - 1 do
  begin
    G := gHands[0].UnitGroups[I];
    if not G.IsDead and (G.UnitType = utKnight) and not G.InFight and (KMLength(G.Position, post) > RADIUS) then
    begin
      gGame.GameInputProcess.CmdArmy(gicArmyWalk, G, post, dirN);
      Exit;
    end;
  end;
end;


function TKMSallyGame.IsGateShut: Boolean;
var
  P: TKMPoint;
begin
  Result := True;
  for P in Tiles(TOWNS[TOWN_15].Gates) do
    Result := Result and WallAt(P.X, P.Y).IsShut;
end;


function TKMSallyGame.GetSoldierInGate: TKMUnit;
var
  P: TKMPoint;
begin
  for P in Tiles(TOWNS[TOWN_15].Gates) do
  begin
    Result := gTerrain.UnitsHitTest(P.X, P.Y);
    if (Result is TKMUnitWarrior) and (Result.Owner = TOWNS[TOWN_15].Army) and (GetDistanceTo(0, P) <= GATE_GUARD_RADIUS) then Exit;
  end;
  Result := nil;
end;


procedure TKMSallyGame.Watch;
var
  U: TKMUnit;
begin
  Inc(fShutTicks, Ord((fPassed.Count = 0) and IsGateShut));
  U := GetSoldierInGate;
  if (U <> nil) and not fPassed.Contains(U.UID) then
    fPassed.Add(U.UID);
end;


function TKMSallyGame.IsInTheMiddle: Boolean;
begin
  Result := GetSoldierInGate <> nil;
end;


// Nobody behind the wall has an attack left to do, and the gate shuts for the riders again
function TKMSallyGame.IsDone: Boolean;
const
  SOLDIERS = 40;
begin
  Result := (fPassed.Count > 0) and (CountAttackersInside(TOWNS[TOWN_15]) = 0) and IsGateShut;
  Check(not Result or (fPassed.Count >= SOLDIERS), 'only %d soldiers went out while a rider stood before the gate', [fPassed.Count]);
end;


function TKMSallyGame.Report: string;
begin
  Result := Format('gate shut for %d ticks, then %d soldiers went out past the riders; %d attackers inside, %d riders left', [fShutTicks, fPassed.Count,
                   CountAttackersInside(TOWNS[TOWN_15]), gHands[0].Stats.GetUnitQty(utKnight)]);
end;


procedure TogetherSally;
begin
  PlayGame(TKMSallyGame.Create, 6000);
end;


type
  // A computer player attacks a town behind a wall with an army and siege machines. There are soldiers of the player before the wall and archers behind
  // it. The machines shoot at the soldiers, then at the wall, and then they go on to the house that they were sent against. With archers they are the
  // only ones who can break the wall
  TKMBreachGame = class(TKMWallGame)
  private
    fOnlyArchers: Boolean;
    fShots: array [0..2] of Integer; // At soldiers, at the wall, at other houses
    fFirstBreach: Integer;
  protected
    procedure SetUp; override;
    procedure Watch; override;
    function IsInTheMiddle: Boolean; override;
    function IsDone: Boolean; override;
    function Report: string; override;
  public
    constructor Create(aOnlyArchers: Boolean);
  end;

const
  COMPUTER = 1;
  ARENA_WALL_X = 36; // From the top of the arena to the bottom
  ARENA_LAST = 63;
  MID_Y = 32;


constructor TKMBreachGame.Create(aOnlyArchers: Boolean);
begin
  inherited Create;
  fOnlyArchers := aOnlyArchers;
end;


procedure TKMBreachGame.SetUp;
const
  ARMY: array [Boolean, 0..5] of TKMUnitType = (
    (utSwordFighter, utSwordFighter, utPikeman, utCrossbowman, utCatapult, utBallista),
    (utCrossbowman, utCrossbowman, utBowman, utBowman, utCatapult, utBallista));
  ATTACK_AT = 200;
var
  I: Integer;
begin
  StartArena;
  gHands[COMPUTER].HandType := hndComputer;
  gHands[COMPUTER].AI.Setup.AutoBuild := False;
  gHands[COMPUTER].AddHouse(htStore, 6, MID_Y, False);
  gHands[COMPUTER].AI.General.DefencePositions.Add(KMPointDir(8, 54, dirE), gtMelee, 10, dtFrontLine);
  gHands[COMPUTER].AddUnitGroup(utMilitia, KMPoint(8, 54), dirE, 3, 9);
  for I := 0 to 5 do
    gHands[COMPUTER].AddUnitGroup(ARMY[fOnlyArchers, I], KMPoint(12, 14 + 6 * I), dirE, 4, IfThen(ARMY[fOnlyArchers, I] in UNITS_SIEGE, 2, 12));
  gHands[COMPUTER].AI.General.Attacks.AddAttack(aatOnce, ATTACK_AT, 48, 0, 0, 0, 0, True, attClosestBuildingFromArmy, 0, KMPOINT_ZERO);

  AddWalls(0, ARENA_WALL_X, 1, ARENA_WALL_X, ARENA_LAST);
  gHands[0].AddHouse(htStore, 54, MID_Y, False);
  gHands[0].AddUnitGroup(utAxeFighter, KMPoint(ARENA_WALL_X - 4, MID_Y), dirW, 6, 12);
  gHands[0].AddUnitGroup(utBowman, KMPoint(ARENA_WALL_X - 2, MID_Y + 6), dirW, 6, 6); // They hit the machines. After such a fight these have to go on, too
  gHands[0].AddUnitGroup(utBowman, KMPoint(ARENA_WALL_X + 2, MID_Y), dirW, 6, 12);
end;


procedure TKMBreachGame.Watch;
var
  I: Integer;
  U: TKMUnit;
begin
  if (fFirstBreach = 0) and (gTerrain.WallCount < ARENA_LAST) then
    fFirstBreach := Tick;
  for I := 0 to gHands[COMPUTER].Units.Count - 1 do
  begin
    U := gHands[COMPUTER].Units[I];
    if (U.UnitType in UNITS_SIEGE) and (Integer(TKMUnitWarrior(U).LastShootTime) = Tick) then
      if U.Action is TKMUnitActionFight then
        Inc(fShots[0])
      else
      if U.Task is TKMTaskAttackHouse then
        Inc(fShots[1 + Ord(TKMTaskAttackHouse(U.Task).House.HouseType <> htWall)]);
  end;
end;


// Rocks are on their way to the wall
function TKMBreachGame.IsInTheMiddle: Boolean;
begin
  Result := fShots[1] > 0;
end;


function TKMBreachGame.IsDone: Boolean;
begin
  Result := gHands[0].Stats.GetHouseQty(htStore) = 0;
  Check(not Result or (MinIntValue(fShots) > 0), 'the machines should shoot at soldiers, at the wall and at the store: %s', [Report]);
end;


function TKMBreachGame.Report: string;
begin
  Result := Format('first piece fell in tick %d, %d stand; the machines shot %d times at soldiers, %d at the wall, %d at the store; %d attackers and %d defenders left',
                   [fFirstBreach, gTerrain.WallCount, fShots[0], fShots[1], fShots[2], gHands[COMPUTER].Stats.GetArmyCount, gHands[0].Stats.GetArmyCount]);
end;


procedure TogetherBreach;
begin
  PlayGame(TKMBreachGame.Create(False), 6000);
end;


procedure TogetherMachines;
begin
  PlayGame(TKMBreachGame.Create(True), 6000);
end;


type
  // The player has beaten everybody before the wall of an enemy town. His catapults open it, the other soldiers wait until the breach is wide enough
  // and get in
  TKMTownGame = class(TKMWallGame)
  private
    fTown: TKMWalledTown;
    fCatapults, fFirstBreach, fFallen: Integer;
    fInside: TList<Integer>; // Sword fighters who got in. Not how many are there at the same time, that depends on the battle
  protected
    procedure SetUp; override;
    procedure GiveOrders; override;
    procedure Watch; override;
    function IsInTheMiddle: Boolean; override;
    function IsDone: Boolean; override;
    function Report: string; override;
  public
    constructor Create(const aTown: TKMWalledTown; aCatapults: Integer);
    destructor Destroy; override;
  end;


constructor TKMTownGame.Create(const aTown: TKMWalledTown; aCatapults: Integer);
begin
  inherited Create;
  fTown := aTown;
  fCatapults := aCatapults;
  fInside := TList<Integer>.Create;
end;


destructor TKMTownGame.Destroy;
begin
  fInside.Free;
  inherited;
end;


procedure TKMTownGame.SetUp;
var
  I, K: Integer;
  U: TKMUnit;
begin
  StartTown(fTown);
  FindInside(fTown);
  for I := 1 to gHands.Count - 1 do
    for K := gHands[I].Units.Count - 1 downto 0 do
    begin
      U := gHands[I].Units[K];
      if (U is TKMUnitWarrior) and not U.IsDeadOrDying and not IsInside(U.Position) then
        U.Kill(HAND_NONE, False, False);
    end;
  AddArmy(fTown, fCatapults);
end;


procedure TKMTownGame.GiveOrders;
begin
  LeadArmy(fTown, False);
end;


procedure TKMTownGame.Watch;
var
  I: Integer;
  U: TKMUnit;
begin
  fFallen := Length(Tiles(fTown.Walls)) + Length(Tiles(fTown.Gates)) - gTerrain.WallCount;
  if (fFirstBreach = 0) and (fFallen > 0) then
    fFirstBreach := Tick;
  for I := 0 to gHands[0].Units.Count - 1 do
  begin
    U := gHands[0].Units[I];
    if (U.UnitType = utSwordFighter) and not U.IsDeadOrDying and IsInside(U.Position) and not fInside.Contains(U.UID) then
      fInside.Add(U.UID);
  end;
end;


function TKMTownGame.IsInTheMiddle: Boolean;
begin
  Result := fFallen = 1;
end;


function TKMTownGame.IsDone: Boolean;
const
  SOLDIERS = 24;
begin
  Result := (fInside.Count >= SOLDIERS) and (fFallen >= WIDE_BREACH);
end;


function TKMTownGame.Report: string;
begin
  Result := Format('TSK %d: first piece fell in tick %d, %d in all, %d sword fighters got in within %d; %d soldiers and %d catapults lost',
                   [fTown.Mission, fFirstBreach, fFallen, fInside.Count, Tick, Integer(gHands[0].Stats.GetWarriorsLost - gHands[0].Stats.GetUnitLostQty(utCatapult)),
                   gHands[0].Stats.GetUnitLostQty(utCatapult)]);
end;


procedure TogetherTown12;
begin
  PlayGame(TKMTownGame.Create(TOWNS[0], 3), 6000);
end;


procedure TogetherTown15;
begin
  PlayGame(TKMTownGame.Create(TOWNS[1], 3), 6000);
end;


// Crossbowmen stand on the rocks beside the entrance and hit every machine that comes close enough to the wall
procedure TogetherTown18;
begin
  PlayGame(TKMTownGame.Create(TOWNS[2], 12), 6000);
end;


procedure TogetherTown20;
begin
  PlayGame(TKMTownGame.Create(TOWNS[3], 3), 6000);
end;


type
  // A computer player attacks the town of the player, who has a wall around it, archers and labourers. They repair one side of the town while the enemy is
  // at work on the other one, and in the end everything that still stands
  TKMRepairGame = class(TKMWallGame)
  private
    fHealth: array [1..ARENA_LAST, 1..ARENA_LAST] of Integer; // Of every piece in the last tick
    fBreakers, fLabourers: Integer; // Who is at work now
    fBothTicks: Integer; // Ticks in which both were
    fRepaired: Integer; // How much health in these ticks
    fDamaged: Integer; // Pieces that are not whole
  protected
    procedure SetUp; override;
    procedure GiveOrders; override;
    procedure Watch; override;
    function IsInTheMiddle: Boolean; override;
    function IsDone: Boolean; override;
    function Report: string; override;
  end;

const
  RING: TKMRect = (Left: 20; Top: 20; Right: 34; Bottom: 34);
  RING_PIECES = 56;
  RING_ROAD_Y = 28;


procedure TKMRepairGame.SetUp;
const
  OLD_DAMAGE = 100;
  ATTACK_AT = 200;
var
  I: Integer;
begin
  StartArena;
  gHands[0].AddHouse(htStore, 27, RING_ROAD_Y - 1, False);
  for I := 24 to RING.Right + 6 do
    gHands[0].AddRoad(KMPoint(I, RING_ROAD_Y));
  AddWalls(0, RING.Left, RING.Top, RING.Right, RING.Top);
  AddWalls(0, RING.Left, RING.Bottom, RING.Right, RING.Bottom);
  AddWalls(0, RING.Left, RING.Top + 1, RING.Left, RING.Bottom - 1);
  AddWalls(0, RING.Right, RING.Top + 1, RING.Right, RING.Bottom - 1);
  PlayOn; // A hit in tick 0 would count as none
  for I := RING.Top to RING.Bottom do
    WallAt(RING.Left, I).AddDamage(OLD_DAMAGE, nil);
  for I := 1 to 3 do
    gHands[0].AddUnit(utBuilder, KMPoint(22 + I, 30));
  gHands[0].AddUnitGroup(utBowman, KMPoint(30, 25), dirE, 6, 12);

  gHands[COMPUTER].HandType := hndComputer;
  gHands[COMPUTER].AI.Setup.AutoBuild := False;
  gHands[COMPUTER].AddHouse(htStore, 58, 50, False);
  gHands[COMPUTER].AddUnitGroup(utAxeFighter, KMPoint(54, 28), dirW, 6, 12);
  gHands[COMPUTER].AI.General.Attacks.AddAttack(aatOnce, ATTACK_AT, 12, 1, 0, 0, 0, False, attClosestBuildingFromArmy, 0, KMPOINT_ZERO);
end;


// Before the enemy comes the player switches the repair on, as the panel does it: for the whole wall
procedure TKMRepairGame.GiveOrders;
const
  SWITCH_AT = 20;
var
  I: Integer;
begin
  if Tick = SWITCH_AT then
    for I := 0 to gHands[0].Houses.Count - 1 do
      if gHands[0].Houses[I].HouseType = htWall then
        gGame.GameInputProcess.CmdHouse(gicHouseRepairToggle, gHands[0].Houses[I]);
end;


procedure TKMRepairGame.Watch;
var
  I, gained: Integer;
  H: TKMHouse;
  U: TKMUnit;
begin
  fBreakers := 0;
  for I := 0 to gHands[COMPUTER].Units.Count - 1 do
    Inc(fBreakers, Ord(IsBreaking(gHands[COMPUTER].Units[I])));
  fLabourers := 0;
  for I := 0 to gHands[0].Units.Count - 1 do
  begin
    U := gHands[0].Units[I];
    if U.UnitType <> utBuilder then Continue;
    Inc(fLabourers, Ord((U.Task is TKMTaskBuildHouseRepair) and (U.Action.ActionType = uaWork)));
    Check(U.IsDeadOrDying or KMInRect(U.Position, RING), 'a labourer goes out in a siege, to %s', [U.Position.ToString]);
  end;
  Inc(fBothTicks, Ord(IsInTheMiddle));

  fDamaged := 0;
  for I := 0 to gHands[0].Houses.Count - 1 do
  begin
    H := gHands[0].Houses[I];
    if (H.HouseType <> htWall) or H.IsDestroyed then Continue;

    Inc(fDamaged, Ord(H.IsDamaged));
    gained := H.GetHealth - fHealth[H.Position.Y, H.Position.X];
    if (gained > 0) and (fHealth[H.Position.Y, H.Position.X] > 0) then
    begin
      Check(Tick > Integer(TKMHouseWall(H).LastHitTick) + WALL_REPAIR_DELAY, 'the piece at %s is repaired %d ticks after a hit',
            [H.Position.ToString, Tick - Integer(TKMHouseWall(H).LastHitTick)]);
      Inc(fRepaired, gained * Ord(fBreakers > 0));
    end;
    fHealth[H.Position.Y, H.Position.X] := H.GetHealth;
  end;
end;


function TKMRepairGame.IsInTheMiddle: Boolean;
begin
  Result := (fBreakers > 0) and (fLabourers > 0);
end;


function TKMRepairGame.IsDone: Boolean;
begin
  Result := (gHands[COMPUTER].Stats.GetArmyCount = 0) and (fDamaged = 0);
end;


function TKMRepairGame.Report: string;
begin
  Result := Format('labourers and attackers at work at the same time for %d ticks, %d health repaired meanwhile; %d attackers and %d archers left, %d of %d pieces stand, %d not whole',
                   [fBothTicks, fRepaired, gHands[COMPUTER].Stats.GetArmyCount, gHands[0].Stats.GetArmyCount, gTerrain.WallCount, RING_PIECES, fDamaged]);
end;


procedure TogetherRepair;
begin
  PlayGame(TKMRepairGame.Create, 8000);
end;


initialization
  AddTest('walls together sally', TogetherSally);
  AddTest('walls together breach', TogetherBreach);
  AddTest('walls together machines', TogetherMachines);
  AddTest('walls together TSK 12', TogetherTown12);
  AddTest('walls together TSK 15', TogetherTown15);
  AddTest('walls together TSK 18', TogetherTown18);
  AddTest('walls together TSK 20', TogetherTown20);
  AddTest('walls together repair', TogetherRepair);


end.
