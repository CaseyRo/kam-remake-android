unit KM_HouseWall;
{$I KaM_Remake.inc}
interface
uses
  KM_CommonClasses, KM_Defaults, KM_Points,
  KM_Houses, KM_Units;

const
  // First values, see Docs/walls.md
  WALLS_MAX = 300;        // Pieces of one player, planned ones too. Over 1000 could enclose more areas than the terrain can tell apart (255)
  GATE_GUARD_RADIUS = 5;  // An enemy soldier this close shuts the gate
  GATE_OPEN_DELAY = 30;   // Ticks from when the last one was seen until the gate opens again, so that it does not flicker

  // Damage to a wall, in times of what the same blow or shot does to any other house
  WALL_DAMAGE_ARROW = 0;  // Also bolts and sling stones. Nine archers would break a wall faster than a catapult
  WALL_DAMAGE_MELEE = 1;
  WALL_DAMAGE_SIEGE = 2;

  WALL_ATTACK_RADIUS = 10; // Soldiers who are sent against one piece spread over all that are not farther away from it than this

  WALL_REPAIR_DELAY = 100; // Ticks after a hit in which nobody repairs. Otherwise one labourer mends faster than one catapult breaks

  NO_WAY_TO_STORE = 1000000; // Farther than any store on any map

type
  // One piece of a wall. For what can happen to it on the map it is a house: of one tile, without entrance, worker and wares.
  // On a road it is a gate: a road like any other while it is open, a wall while it is shut
  //
  // The delivery mode of the gate is its switch:
  // - dmDelivery: shuts by itself while enemy soldiers are near
  // - dmClosed:   kept shut
  // - dmTakeOut:  held open
  TKMHouseWall = class(TKMHouse)
  private
    fEnemySeenTick: Cardinal; // The last time that an enemy soldier was near the gate, 0 = never
    fLastHitTick: Cardinal;
    fSallyUntilTick: Cardinal;
    function IsEnemyNear: Boolean;
    procedure UpdateGate(aTick: Cardinal);
  public
    constructor Load(LoadStream: TKMemoryStream); override;
    procedure Save(SaveStream: TKMemoryStream); override;

    function IsGate: Boolean;
    function IsShut: Boolean;
    function AllowDeliveryModeChange: Boolean; override;
    function GetConnected(aOnlyGates: Boolean; aMaxDistance: Integer = 2 * MAX_MAP_SIZE): TKMHouseArray;

    class function DamageFactor(aAttacker: TKMUnitType): Integer; static;
    procedure AddDamage(aAmount: Word; aAttacker: TObject; aIsEditor: Boolean = False); override;
    function HasRoomFor(aSoldier: TKMUnit): Boolean;

    class function DistanceToStore(const aLoc: TKMPoint; aOwner: TKMHandID): Integer; static;
    function FindRepairSpot(aWorker: TKMUnit; out aSpot: TKMPointDir): Boolean;
    function CanBeRepairedBy(aWorker: TKMUnit): Boolean;

    // Nobody repairs a wall for a while after it was hit
    property LastHitTick: Cardinal read fLastHitTick write fLastHitTick;
    // Until then the gate of a computer player stays open for his own soldiers, as if no enemy were near
    property SallyUntilTick: Cardinal read fSallyUntilTick write fSallyUntilTick;

    procedure UpdateState(aTick: Cardinal); override;
    procedure Paint; override;
  end;


implementation
uses
  Math,
  KM_GameParams, KM_HandsCollection, KM_RenderPool, KM_Resource, KM_ResTypes, KM_ResUnits, KM_Terrain, KM_UnitWarrior;

const
  SIDES: array [0..3] of TKMDirection = (dirN, dirE, dirS, dirW);


{ TKMHouseWall }
constructor TKMHouseWall.Load(LoadStream: TKMemoryStream);
begin
  inherited;

  LoadStream.CheckMarker('HouseWall');
  LoadStream.Read(fEnemySeenTick);
  LoadStream.Read(fLastHitTick);
  LoadStream.Read(fSallyUntilTick);
end;


procedure TKMHouseWall.Save(SaveStream: TKMemoryStream);
begin
  inherited;

  SaveStream.PlaceMarker('HouseWall');
  SaveStream.Write(fEnemySeenTick);
  SaveStream.Write(fLastHitTick);
  SaveStream.Write(fSallyUntilTick);
end;


function TKMHouseWall.IsGate: Boolean;
begin
  Result := PlacedOverRoad;
end;


// Can nobody pass? Always true for a plain piece of wall
function TKMHouseWall.IsShut: Boolean;
begin
  Result := gTerrain.Land^[Position.Y, Position.X].TileLock = tlWall;
end;


function TKMHouseWall.AllowDeliveryModeChange: Boolean;
begin
  Result := IsGate;
end;


// All pieces of the owner that hang together side by side, beginning with this one: the whole wall, or only the whole gate.
// With a distance only as far as that
function TKMHouseWall.GetConnected(aOnlyGates: Boolean; aMaxDistance: Integer = 2 * MAX_MAP_SIZE): TKMHouseArray;

  procedure Add(const aLoc: TKMPoint);
  var
    I: Integer;
    H: TKMHouse;
  begin
    if not gTerrain.TileHasWall(aLoc.X, aLoc.Y)
    or (aOnlyGates and not gTerrain.TileHasRoad(aLoc))
    or (KMLengthSqr(Position, aLoc) > Sqr(aMaxDistance)) then Exit;

    for I := 0 to High(Result) do
      if Result[I].Position = aLoc then Exit;

    H := gHands[Owner].HousesHitTest(aLoc.X, aLoc.Y); // Looks through all houses, so do this last
    if H = nil then Exit;

    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := H;
  end;

var
  I, K: Integer;
begin
  SetLength(Result, 1);
  Result[0] := Self;

  I := 0;
  while I < Length(Result) do
  begin
    for K := Low(SIDES) to High(SIDES) do
      Add(KMGetPointInDir(Result[I].Position, SIDES[K]));
    Inc(I);
  end;
end;


// How strong somebody is against a wall, compared with other houses. 0 means that he can't do anything
class function TKMHouseWall.DamageFactor(aAttacker: TKMUnitType): Integer;
begin
  if aAttacker in UNITS_SIEGE then
    Result := WALL_DAMAGE_SIEGE
  else
  if gRes.Units[aAttacker].FightType = ftRanged then
    Result := WALL_DAMAGE_ARROW
  else
    Result := WALL_DAMAGE_MELEE;
end;


procedure TKMHouseWall.AddDamage(aAmount: Word; aAttacker: TObject; aIsEditor: Boolean = False);
begin
  // Scripts have no attacker, they do as much damage as they say
  if aAttacker <> nil then
    aAmount := aAmount * DamageFactor(TKMUnit(aAttacker).UnitType);

  if aAmount = 0 then Exit; // No alarm either

  fLastHitTick := gGameParams.Tick;

  inherited AddDamage(aAmount, aAttacker, aIsEditor);
end;


// Can he stand there to work on the piece beside it? Not in a gate, because that can't shut while somebody works there
function CanWorkFrom(const aLoc: TKMPoint; aUnit: TKMUnit): Boolean;
begin
  Result := aUnit.CanWalkTo(aLoc, tpWalk, 0) and not gTerrain.TileHasWall(aLoc.X, aLoc.Y);
end;


// Is nobody else at work there?
function IsFreeFor(const aLoc: TKMPoint; aUnit: TKMUnit): Boolean;
begin
  Result := not gTerrain.TileIsLocked(aLoc) or (gTerrain.Land^[aLoc.Y, aLoc.X].IsUnit = aUnit);
end;


// Is there a tile beside the piece from which he can hit it? Along a straight wall that is a single one, so there is room for one man
function TKMHouseWall.HasRoomFor(aSoldier: TKMUnit): Boolean;
var
  I: Integer;
  P: TKMPoint;
begin
  Result := False;
  for I := Low(SIDES) to High(SIDES) do
  begin
    P := KMGetPointInDir(Position, SIDES[I]);
    Result := Result or (CanWorkFrom(P, aSoldier) and IsFreeFor(P, aSoldier));
  end;
end;


// To the nearest one that can be reached from there, squared
class function TKMHouseWall.DistanceToStore(const aLoc: TKMPoint; aOwner: TKMHandID): Integer;
var
  I: Integer;
  store: TKMHouse;
begin
  Result := NO_WAY_TO_STORE;
  I := 1;
  store := gHands[aOwner].FindHouse(htStore, I);
  while store <> nil do
  begin
    if gTerrain.RouteCanBeMade(aLoc, store.PointBelowEntrance, tpWalk) then
      Result := Min(Result, KMLengthSqr(aLoc, store.PointBelowEntrance));
    Inc(I);
    store := gHands[aOwner].FindHouse(htStore, I);
  end;
end;


// Where a labourer stands to repair the piece: on that side of the wall which is nearest to a store. The gates may shut while he is at work, and on
// the other side he would be locked out. In the corner of a wall, or beside a house, that can be a tile at an angle to the piece
function TKMHouseWall.FindRepairSpot(aWorker: TKMUnit; out aSpot: TKMPointDir): Boolean;
var
  dir, best, beside: TKMDirection;
  P: TKMPoint;
  cost: array [dirN..dirNW] of Integer;
begin
  best := dirN;
  for dir := dirN to dirNW do
  begin
    P := KMGetPointInDir(Position, dir);
    cost[dir] := MaxInt;
    if CanWorkFrom(P, aWorker) then
    begin
      cost[dir] := DistanceToStore(P, Owner);
      if cost[dir] = NO_WAY_TO_STORE then
        Inc(cost[dir], KMLengthSqr(P, aWorker.Position));
    end;
    if cost[dir] < cost[best] then
      best := dir;
  end;

  // Rather straight in front of it, if he can stand there on the same side
  if best in [dirNE, dirSE, dirSW, dirNW] then
  begin
    beside := KMPrevDirection(best);
    if cost[KMNextDirection(best)] < cost[beside] then
      beside := KMNextDirection(best);
    if cost[beside] < MaxInt then
      best := beside;
  end;

  P := KMGetPointInDir(Position, best);
  aSpot := KMPointDir(P, KMGetDirection(P, Position));
  Result := (cost[best] < MaxInt) and IsFreeFor(P, aWorker);
end;


function TKMHouseWall.CanBeRepairedBy(aWorker: TKMUnit): Boolean;
var
  spot: TKMPointDir;
begin
  Result := (gGameParams.Tick >= fLastHitTick + WALL_REPAIR_DELAY) and FindRepairSpot(aWorker, spot);
end;


function TKMHouseWall.IsEnemyNear: Boolean;
begin
  // Without a soldier it returns a citizen, but those do no harm and may pass
  Result := TObject(gTerrain.UnitsHitTestWithinRad(Position, 0, GATE_GUARD_RADIUS, Owner, atEnemy, dirNA, False, False)) is TKMUnitWarrior;
end;


procedure TKMHouseWall.UpdateGate(aTick: Cardinal);
var
  shut: Boolean;
begin
  if IsEnemyNear then
    fEnemySeenTick := aTick;

  case DeliveryMode of
    dmClosed:   shut := True;
    dmTakeOut:  shut := False;
  else
    shut := (fEnemySeenTick > 0) and (aTick < fEnemySeenTick + GATE_OPEN_DELAY) and (aTick >= fSallyUntilTick);
  end;

  if shut = IsShut then Exit;

  if not shut then
    gTerrain.SetWallLock(Position, tlGate)
  else
  // Whoever is in the gate goes on first, he would be stuck in a wall
  if gTerrain.TileIsClear(Position) then
    gTerrain.SetWallLock(Position, tlWall);
end;


procedure TKMHouseWall.UpdateState(aTick: Cardinal);
const
  GATE_CHECK_PACE = 5;
begin
  inherited;

  if IsGate and (aTick mod GATE_CHECK_PACE = 0) then
    UpdateGate(aTick);
end;


procedure TKMHouseWall.Paint;
begin
  // An open gate lies on the ground, see TKMRenderTerrain.RenderWallGround
  if IsShut then
    gRenderPool.AddWall(Position, 2 * GetHealth < MaxHealth, gHands[Owner].GameFlagColor);
end;


end.
