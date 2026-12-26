unit KM_HouseWall;
{$I KaM_Remake.inc}
interface
uses
  KM_CommonClasses, KM_CommonTypes, KM_Defaults, KM_Points,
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
  WALL_SIEGE_TIME = 1200;  // Ticks after a hit on any piece, or an enemy at any gate, in which no labourer goes through a gate for a repair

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
    procedure UpdateGate(aTick: Cardinal);
  public
    constructor Load(LoadStream: TKMemoryStream); override;
    procedure Save(SaveStream: TKMemoryStream); override;

    function IsGate: Boolean;
    function IsShut: Boolean;
    function IsWholeGateShut: Boolean;
    class function HasOpenGate(aOwner: TKMHandID): Boolean; static;
    class function IsBarrier(aHand: TKMHandID; aX, aY: Integer): Boolean; static;
    class function IsSallyGate(aHand: TKMHandID; aX, aY: Integer): Boolean; static;
    function AllowDeliveryModeChange: Boolean; override;
    function GetConnected(aOnlyGates: Boolean; aMaxDistance: Integer = 2 * MAX_MAP_SIZE): TKMHouseArray;

    class function DamageFactor(aAttacker: TKMUnitType): Integer; static;
    procedure AddDamage(aAmount: Word; aAttacker: TObject; aIsEditor: Boolean = False); override;
    function HasRoomFor(aSoldier: TKMUnit): Boolean;
    function WasJustHit: Boolean;
    function IsSiege: Boolean;
    function FindRepairSpot(aWorker: TKMUnit; var aSide: TBooleanArray; out aSpot: TKMPointDir): Boolean;
    function CanBeRepairedBy(aWorker: TKMUnit; var aSide: TBooleanArray): Boolean;

    // Nobody repairs a wall for a while after it was hit
    property LastHitTick: Cardinal read fLastHitTick write fLastHitTick;
    // Until then the gate of a computer player stays open for his own soldiers, as if no enemy were near
    property SallyUntilTick: Cardinal read fSallyUntilTick write fSallyUntilTick;

    procedure UpdateState(aTick: Cardinal); override;
    procedure Paint; override;
  end;


  // The ways from everywhere to the stores of a player, as they will be when every piece of wall stands at which somebody is at work now.
  // They lead over a piece that is only planned when there is no other way. So they tell who would be shut out, where a labourer has to stand
  // to be on the right side of the wall when it is finished, and which pieces have to wait because the way to other work leads over them.
  // A gate that is shut because of enemies will open again. Without it the way home could lead around the whole map, through the land of the enemy.
  // No labourer comes near a watchtower of the enemy (TKMUnitActionWalkTo.CheckForObstacle), he would stop there and the plan be lost
  TKMWaysHome = class
  private
    fTiles: array of record
      Order: Integer;    // In which the tiles were found, beginning at the stores. 0 = there is no way
      Next: Integer;     // The next tile on the way, 0 = here is a store
      Pieces: Integer;   // How many unfinished pieces are on the way, this tile included
      IsPiece: Boolean;  // Planned or being built, also a gate
      IsClosed: Boolean; // Nobody gets through now: a piece that is being built, a shut gate that will open again, or near a tower of the enemy
      IsNeeded: Boolean; // On the way of somebody who builds or will build
      IsTaken: Boolean;  // Here stands a labourer who builds a piece
    end;
    procedure MarkNeeded(aTile: Integer);
    function IsOpen(aTile: Integer): Boolean;
  public
    constructor Create(aHand: TKMHandID; aAvoidTowers: Boolean = False);
    function HasWay(const aLoc: TKMPoint): Boolean;
    function HasOpenWay(const aLoc: TKMPoint): Boolean;
    procedure AddPlanned(const aPiece: TKMPoint);
    procedure AddBegun(const aPiece, aSpot: TKMPoint);
    function CanBegin(const aPiece: TKMPoint; out aSpot: TKMPoint): Boolean;
  end;


function IsOnSide(const aSide: TBooleanArray; const aLoc: TKMPoint): Boolean;
function GetSideOfWalls(const aFrom: TKMPoint; aMaxSteps: Integer = MaxInt): TBooleanArray;
function IsEnemyNear(const aLoc: TKMPoint; aHand: TKMHandID): Boolean;


implementation
uses
  Math,
  KM_GameParams, KM_HandConstructions, KM_HandsCollection, KM_RenderPool, KM_Resource, KM_ResTypes, KM_ResUnits, KM_Terrain, KM_UnitWarrior;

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


// The pieces shut one by one. Is there none left through which one can go?
function TKMHouseWall.IsWholeGateShut: Boolean;
var
  I: Integer;
  gate: TKMHouseArray;
begin
  Result := True;
  gate := GetConnected(True);
  for I := 0 to High(gate) do
    Result := Result and TKMHouseWall(gate[I]).IsShut;
end;


// A way through the walls of this player that will shut when his enemies come
class function TKMHouseWall.HasOpenGate(aOwner: TKMHandID): Boolean;
var
  I: Integer;
  H: TKMHouse;
begin
  Result := False;
  for I := 0 to gHands[aOwner].Houses.Count - 1 do
  begin
    H := gHands[aOwner].Houses[I];
    if (H is TKMHouseWall) and not H.IsDestroyed and not TKMHouseWall(H).IsShut and (H.DeliveryMode <> dmTakeOut) then
      Exit(True);
  end;
end;


// Does a wall or gate on this tile keep the soldiers of aHand out? Also an open gate, for it shuts when they come close, unless it is held open
class function TKMHouseWall.IsBarrier(aHand: TKMHandID; aX, aY: Integer): Boolean;
begin
  Result := gTerrain.TileHasWall(aX, aY)
            and (gHands[aHand].Alliances[gTerrain.Land^[aY, aX].TileOwner] = atEnemy)
            and (gTerrain.TileHasHighWall(aX, aY) or (gHands.HousesHitTest(aX, aY).DeliveryMode <> dmTakeOut));
end;


// Is there a shut gate that is on the side of aHand and will let his soldiers through? Those of computer players open when soldiers of one of them want to
// go out and attack, see SallyUntilTick. The soldiers of the player wait until the enemies are gone
class function TKMHouseWall.IsSallyGate(aHand: TKMHandID; aX, aY: Integer): Boolean;
var
  owner: TKMHandID;
begin
  if not gTerrain.TileHasHighWall(aX, aY) or not gTerrain.TileHasRoad(aX, aY) then Exit(False);

  owner := gTerrain.Land^[aY, aX].TileOwner;
  Result := (gHands[owner].IsComputer or gHands[aHand].IsHuman) and (gHands[owner].Alliances[aHand] = atAlly);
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


// Is there a tile beside the piece from which he can hit it? Along a straight wall that is a single one, so there is room for one man.
// The one behind the wall does not count when it takes an open gate to get there
function TKMHouseWall.HasRoomFor(aSoldier: TKMUnit): Boolean;

  function IsBehind(const aLoc: TKMPoint): Boolean;
  begin
    Result := (aLoc.X - Position.X) * (aSoldier.Position.X - Position.X) + (aLoc.Y - Position.Y) * (aSoldier.Position.Y - Position.Y) < 0;
  end;

var
  I: Integer;
  P: TKMPoint;
begin
  Result := False;
  for I := Low(SIDES) to High(SIDES) do
  begin
    P := KMGetPointInDir(Position, SIDES[I]);
    Result := Result or (CanWorkFrom(P, aSoldier) and IsFreeFor(P, aSoldier) and not (IsBehind(P) and HasOpenGate(Owner)));
  end;
end;


// Is it less than so many ticks ago? At 0 it has never happened
function IsRecent(aTick, aTicks: Cardinal): Boolean;
begin
  Result := (aTick > 0) and (gGameParams.Tick < aTick + aTicks);
end;


// Nobody repairs it now
function TKMHouseWall.WasJustHit: Boolean;
begin
  Result := IsRecent(fLastHitTick, WALL_REPAIR_DELAY);
end;


// Was any wall of this player hit lately, or an enemy at any of his gates?
function TKMHouseWall.IsSiege: Boolean;
var
  I: Integer;
  H: TKMHouse;
begin
  Result := False;
  for I := 0 to gHands[Owner].Houses.Count - 1 do
  begin
    H := gHands[Owner].Houses[I];
    if (H is TKMHouseWall)
    and (IsRecent(TKMHouseWall(H).fLastHitTick, WALL_SIEGE_TIME) or IsRecent(TKMHouseWall(H).fEnemySeenTick, WALL_SIEGE_TIME)) then
      Exit(True);
  end;
end;


// Is the tile on this side of the walls? See TKMHouseWall.FindRepairSpot
function IsOnSide(const aSide: TBooleanArray; const aLoc: TKMPoint): Boolean;
begin
  Result := (aSide <> nil) and aSide[aLoc.Y * gTerrain.MapX + aLoc.X];
end;


// All tiles to which somebody gets from here while every gate is shut: his side of the walls. Or only what he reaches with so many steps
function GetSideOfWalls(const aFrom: TKMPoint; aMaxSteps: Integer = MaxInt): TBooleanArray;
var
  first, last, step, stepLast: Integer;
  dir: TKMDirection;
  P: TKMPoint;
  tiles: TKMPointArray;

  procedure Visit(const aLoc: TKMPoint);
  begin
    if not gTerrain.CheckPassability(aLoc, tpWalk) or gTerrain.TileHasWall(aLoc.X, aLoc.Y) or IsOnSide(Result, aLoc) then Exit;

    Result[aLoc.Y * gTerrain.MapX + aLoc.X] := True;
    Inc(last);
    tiles[last] := aLoc;
  end;

begin
  Result := nil; // It may still hold the last one
  SetLength(Result, gTerrain.MapX * gTerrain.MapY);
  SetLength(tiles, gTerrain.MapX * gTerrain.MapY);
  first := 0;
  last := -1;
  Visit(aFrom);
  step := 0;
  stepLast := last;
  while (first <= last) and (step < aMaxSteps) do
  begin
    for dir := dirN to dirNW do
    begin
      P := KMGetPointInDir(tiles[first], dir);
      if gTerrain.CanWalkDiagonally(tiles[first], P.X, P.Y) then
        Visit(P);
    end;
    if first = stepLast then
    begin
      Inc(step);
      stepLast := last;
    end;
    Inc(first);
  end;
end;


// Where a labourer stands to repair the piece: beside it, in a corner or next to a house also at an angle to it, and on his own side of the wall. Through
// a gate he only goes when there is no other tile and no siege. Otherwise it might shut behind him, and he would be locked out.
// aSide is nil or what the last labourer got. Mostly all of them are on the same side, and it takes a while to find out which one that is
function TKMHouseWall.FindRepairSpot(aWorker: TKMUnit; var aSide: TBooleanArray; out aSpot: TKMPointDir): Boolean;

  function FindNearest(aOnlyOnHisSide: Boolean): Boolean;
  const
    ANGLE_HANDICAP = 1000000; // Rather any tile straight in front of the piece
  var
    dir: TKMDirection;
    P: TKMPoint;
    bid, bestBid: Integer;
  begin
    bestBid := MaxInt;
    for dir := dirN to dirNW do
    begin
      P := KMGetPointInDir(Position, dir);
      if not CanWorkFrom(P, aWorker) or (aOnlyOnHisSide and not IsOnSide(aSide, P)) then Continue;

      bid := KMLengthSqr(P, aWorker.Position) + ANGLE_HANDICAP * Ord(KMStepIsDiag(P, Position));
      if bid < bestBid then
      begin
        bestBid := bid;
        aSpot := KMPointDir(P, KMGetDirection(P, Position));
      end;
    end;
    Result := bestBid < MaxInt;
  end;

begin
  Result := FindNearest(False);
  if not Result then Exit; // There is no way at all

  if not IsOnSide(aSide, aWorker.Position) then
    aSide := GetSideOfWalls(aWorker.Position);

  Result := (FindNearest(True) or (not IsSiege and FindNearest(False))) and IsFreeFor(aSpot.Loc, aWorker);
end;


function TKMHouseWall.CanBeRepairedBy(aWorker: TKMUnit; var aSide: TBooleanArray): Boolean;
var
  spot: TKMPointDir;
begin
  Result := not WasJustHit and FindRepairSpot(aWorker, aSide, spot);
end;


function IsEnemyNear(const aLoc: TKMPoint; aHand: TKMHandID): Boolean;
begin
  // Without a soldier it returns a citizen, but those do no harm and may pass
  Result := TObject(gTerrain.UnitsHitTestWithinRad(aLoc, 0, GATE_GUARD_RADIUS, aHand, atEnemy, dirNA, False, False)) is TKMUnitWarrior;
end;


procedure TKMHouseWall.UpdateGate(aTick: Cardinal);

  // Who has nothing to do would stand in the gate for ever. Soldiers stay, because their player has put them there
  procedure SendIdlerHome;
  var
    U: TKMUnit;
    store: TKMHouse;
  begin
    U := gTerrain.UnitsHitTest(Position.X, Position.Y);
    if (U = nil) or (U is TKMUnitWarrior) or not U.IsIdle then Exit;

    store := gHands[U.Owner].FindHouse(htStore, Position);
    if (store <> nil) and U.CanWalkTo(store.PointBelowEntrance, tpWalk, 0) then
      U.SetActionWalkToSpot(store.PointBelowEntrance);
  end;

var
  shut: Boolean;
begin
  if IsEnemyNear(Position, Owner) then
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
    gTerrain.SetWallLock(Position, tlWall)
  else
    SendIdlerHome;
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


{ TKMWaysHome }
function TileIndex(const aLoc: TKMPoint): Integer;
begin
  Result := aLoc.Y * gTerrain.MapX + aLoc.X;
end;


constructor TKMWaysHome.Create(aHand: TKMHandID; aAvoidTowers: Boolean = False);
var
  tiles, crossings: array of Integer;
  tileCount, crossingCount: Integer;

  procedure Add(aTile: Integer);
  begin
    tiles[tileCount] := aTile;
    Inc(tileCount);
    fTiles[aTile].Order := tileCount;
  end;

  procedure Visit(aTile, aNext: Integer);
  begin
    fTiles[aTile].Next := aNext;
    fTiles[aTile].Pieces := fTiles[aNext].Pieces + Ord(fTiles[aTile].IsPiece);
    if fTiles[aTile].IsPiece then
    begin
      crossings[crossingCount] := aTile;
      Inc(crossingCount);
    end
    else
      Add(aTile);
  end;

  // The same towers as in TKMHandsCollection.DistanceToEnemyTowers
  procedure CloseAroundTowers(aEnemy: TKMHandID);
  var
    I, X, Y: Integer;
    H: TKMHouse;
  begin
    for I := 0 to gHands[aEnemy].Houses.Count - 1 do
    begin
      H := gHands[aEnemy].Houses[I];
      if not (H is TKMHouseTower) or not H.IsComplete or H.IsDestroyed or not H.HasWorker or (H.CurrentAction.State = hstEmpty) then Continue;

      for Y := Max(H.Position.Y - Trunc(WATCHTOWER_RANGE_MAX), 1) to Min(H.Position.Y + Trunc(WATCHTOWER_RANGE_MAX), gTerrain.MapY - 1) do
        for X := Max(H.Position.X - Trunc(WATCHTOWER_RANGE_MAX), 1) to Min(H.Position.X + Trunc(WATCHTOWER_RANGE_MAX), gTerrain.MapX - 1) do
          if KMLength(H.Position, KMPoint(X, Y)) <= WATCHTOWER_RANGE_MAX then
            fTiles[TileIndex(KMPoint(X, Y))].IsClosed := True;
    end;
  end;

  // Is that the gate of a friend, and does he not keep it shut himself?
  function WillOpenAgain(aX, aY: Integer): Boolean;
  begin
    Result := gTerrain.TileHasHighWall(aX, aY) and gTerrain.TileHasRoad(aX, aY)
              and (gHands[aHand].Alliances[gTerrain.Land^[aY, aX].TileOwner] = atAlly) and (gHands.HousesHitTest(aX, aY).DeliveryMode <> dmClosed);
  end;

  procedure VisitAround(aTile: Integer);
  var
    I, K, X, Y, tile: Integer;
    canPass: Boolean;
  begin
    X := aTile mod gTerrain.MapX;
    Y := aTile div gTerrain.MapX;
    for I := -1 to 1 do
      for K := -1 to 1 do
      begin
        tile := aTile + I * gTerrain.MapX + K;
        // Most of them are known already, so ask for that first
        if (fTiles[tile].Order > 0) or (fTiles[tile].Pieces > 0) or fTiles[tile].IsClosed then Continue;

        canPass := tpWalk in gTerrain.Land^[Y + I, X + K].Passability;
        if (canPass or WillOpenAgain(X + K, Y + I)) and gTerrain.CanWalkDiagonally(KMPoint(X, Y), X + K, Y + I) then
        begin
          Visit(tile, aTile);
          fTiles[tile].IsClosed := not canPass;
        end;
      end;
  end;

var
  I, first: Integer;
  fieldworks: TKMFieldworksList;
  store: TKMHouse;
  loc: TKMPoint;
begin
  inherited Create;

  // The tiles all around the map are closed, so nobody has to look where it ends. To the east of the last one of a row is the first one of the next row
  SetLength(fTiles, gTerrain.MapX * (gTerrain.MapY + 2));
  for I := 0 to gTerrain.MapX do
  begin
    fTiles[I].IsClosed := True;
    fTiles[gTerrain.MapY * gTerrain.MapX + I].IsClosed := True;
  end;
  for I := 1 to gTerrain.MapY - 1 do
    fTiles[I * gTerrain.MapX].IsClosed := True;

  fieldworks := gHands[aHand].Constructions.FieldworksList;
  for I := 0 to fieldworks.Count - 1 do
    if fieldworks.Fields[I].FieldType = ftWall then
    begin
      loc := fieldworks.Fields[I].Loc;
      fTiles[TileIndex(loc)].IsPiece := True;
      fTiles[TileIndex(loc)].IsClosed := (fieldworks.Fields[I].JobStatus = jsTaken) and not gTerrain.TileHasRoad(loc);
    end;

  if aAvoidTowers then
    for I := 0 to gHands.Count - 1 do
      if gHands[aHand].Alliances[I] = atEnemy then
        CloseAroundTowers(I);

  SetLength(tiles, Length(fTiles));
  SetLength(crossings, fieldworks.Count);
  tileCount := 0;
  crossingCount := 0;

  I := 1;
  store := gHands[aHand].FindHouse(htStore, I);
  while store <> nil do
  begin
    if gTerrain.CheckPassability(store.PointBelowEntrance, tpWalk) and not HasWay(store.PointBelowEntrance) then
      Visit(TileIndex(store.PointBelowEntrance), 0);
    Inc(I);
    store := gHands[aHand].FindHouse(htStore, I);
  end;

  first := 0;
  repeat
    while first < tileCount do
    begin
      VisitAround(tiles[first]);
      Inc(first);
    end;

    // Everything is found that can be reached without one more piece
    for I := 0 to crossingCount - 1 do
      Add(crossings[I]);
    crossingCount := 0;
  until first = tileCount;
end;


procedure TKMWaysHome.MarkNeeded(aTile: Integer);
begin
  while (aTile > 0) and not fTiles[aTile].IsNeeded do
  begin
    fTiles[aTile].IsNeeded := True;
    aTile := fTiles[aTile].Next;
  end;
end;


// Can one go there now? Nobody has begun a piece on the way since it was found, and no gate on it is shut
function TKMWaysHome.IsOpen(aTile: Integer): Boolean;
begin
  while (aTile > 0) and not fTiles[aTile].IsClosed do
    aTile := fTiles[aTile].Next;
  Result := aTile = 0;
end;


function TKMWaysHome.HasWay(const aLoc: TKMPoint): Boolean;
begin
  Result := fTiles[TileIndex(aLoc)].Order > 0;
end;


function TKMWaysHome.HasOpenWay(const aLoc: TKMPoint): Boolean;
begin
  Result := HasWay(aLoc) and IsOpen(TileIndex(aLoc));
end;


// Somebody has to get to this piece later
procedure TKMWaysHome.AddPlanned(const aPiece: TKMPoint);
begin
  MarkNeeded(fTiles[TileIndex(aPiece)].Next);
end;


// Somebody stands there and builds this piece, and has to get home when it is finished
procedure TKMWaysHome.AddBegun(const aPiece, aSpot: TKMPoint);
begin
  fTiles[TileIndex(aPiece)].IsClosed := not gTerrain.TileHasRoad(aPiece);
  fTiles[TileIndex(aSpot)].IsTaken := True;
  MarkNeeded(TileIndex(aSpot));
end;


// Can somebody begin this piece now, and where would he stand? Beside it, on a tile with fewer unfinished pieces on the way home. That is no tile of another
// piece, except in a wall of several rows. When all these tiles are taken the piece has to wait
function TKMWaysHome.CanBegin(const aPiece: TKMPoint; out aSpot: TKMPoint): Boolean;
const
  HANDICAP_ANGLE = MAX_MAP_SIZE * MAX_MAP_SIZE; // Somebody else may need the corner for the piece beside this one
  HANDICAP_ROAD = 2 * HANDICAP_ANGLE;           // Nobody can pass while he digs
  HANDICAP_GATE = 2 * HANDICAP_ROAD;            // It can't shut
var
  piece, tile, bid, bestBid: Integer;
  dir: TKMDirection;
  P: TKMPoint;
begin
  bestBid := MaxInt;
  piece := TileIndex(aPiece);
  if (fTiles[piece].Order > 0) and not fTiles[piece].IsNeeded and not fTiles[piece].IsClosed then
    for dir := dirN to dirNW do
    begin
      P := KMGetPointInDir(aPiece, dir);
      if not gTerrain.TileInMapCoords(P.X, P.Y) or not gTerrain.CanWalkDiagonally(aPiece, P.X, P.Y) then Continue;

      tile := TileIndex(P);
      if (fTiles[tile].Order = 0) or (fTiles[tile].Pieces >= fTiles[piece].Pieces) or fTiles[tile].IsTaken or not IsOpen(tile)
      or not (gTerrain.Land^[P.Y, P.X].TileLock in [tlNone, tlGate]) or gTerrain.TileIsLocked(P) then Continue;

      bid := fTiles[tile].Order + HANDICAP_ANGLE * Ord(KMStepIsDiag(aPiece, P)) + HANDICAP_ROAD * Ord(gTerrain.TileHasRoad(P))
             + HANDICAP_GATE * Ord(gTerrain.TileHasWall(P.X, P.Y));
      if bid < bestBid then
      begin
        bestBid := bid;
        aSpot := P;
      end;
    end;
  Result := bestBid < MaxInt;
end;


end.
