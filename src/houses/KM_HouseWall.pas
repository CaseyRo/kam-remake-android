unit KM_HouseWall;
{$I KaM_Remake.inc}
interface
uses
  KM_CommonClasses, KM_Defaults,
  KM_Houses;

const
  // First values, see Docs/walls.md
  WALLS_MAX = 300;        // Pieces of one player, planned ones too. Over 1000 could enclose more areas than the terrain can tell apart (255)
  GATE_GUARD_RADIUS = 5;  // An enemy soldier this close shuts the gate
  GATE_OPEN_DELAY = 30;   // Ticks from when the last one was seen until the gate opens again, so that it does not flicker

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
    function GetConnected(aOnlyGates: Boolean): TKMHouseArray;

    // Nobody repairs a wall for a while after it was hit
    property LastHitTick: Cardinal read fLastHitTick write fLastHitTick;
    // Until then the gate of a computer player stays open for his own soldiers, as if no enemy were near
    property SallyUntilTick: Cardinal read fSallyUntilTick write fSallyUntilTick;

    procedure UpdateState(aTick: Cardinal); override;
    procedure Paint; override;
  end;


implementation
uses
  KM_HandsCollection, KM_Points, KM_RenderPool, KM_ResTypes, KM_Terrain, KM_UnitWarrior;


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


// All pieces of the owner that hang together side by side, beginning with this one: the whole wall, or only the whole gate
function TKMHouseWall.GetConnected(aOnlyGates: Boolean): TKMHouseArray;

  procedure Add(X, Y: Integer);
  var
    I: Integer;
    H: TKMHouse;
  begin
    if not gTerrain.TileHasWall(X, Y) or (aOnlyGates and not gTerrain.TileHasRoad(X, Y)) then Exit;

    H := gHands[Owner].HousesHitTest(X, Y);
    if H = nil then Exit;

    for I := 0 to High(Result) do
      if Result[I] = H then Exit;

    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := H;
  end;

var
  I: Integer;
  P: TKMPoint;
begin
  SetLength(Result, 1);
  Result[0] := Self;

  I := 0;
  while I < Length(Result) do
  begin
    P := Result[I].Position;
    Add(P.X, P.Y - 1);
    Add(P.X + 1, P.Y);
    Add(P.X, P.Y + 1);
    Add(P.X - 1, P.Y);
    Inc(I);
  end;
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


// shortcut: stand-in made of the map's own wall and bridge tiles, one look for every neighbour and state of health, until walls have their own sprites
procedure TKMHouseWall.Paint;
const
  TEX_TOP: array [Boolean] of Word = (223, 246);
  TEX_FRONT: array [Boolean] of Word = (206, 214);
  FRONT_HEIGHT = 26;
  OVERLAP = 8; // Tile sprites are 32 px wide, a tile on the map is 40 px
var
  I: Integer;
  baseX, baseY, topY, ground: Single;
begin
  baseX := Position.X - 1;
  baseY := gTerrain.RenderFlatToHeight(Position.X - 0.5, Position.Y);

  // The planks of an open gate lie on the ground, so whoever is in the gate is in front of them
  topY := baseY;
  ground := Position.Y - 1;
  if IsShut then
  begin
    topY := topY - FRONT_HEIGHT / CELL_SIZE_PX;
    ground := Position.Y;
  end;

  for I := 0 to 3 do
    if I = 0 then
      gRenderPool.RenderList.AddSpriteG(rxTiles, TEX_TOP[IsGate] + 1, 0, baseX, topY - OVERLAP / CELL_SIZE_PX, baseX, ground)
    else
      gRenderPool.RenderList.AddSprite(rxTiles, TEX_TOP[IsGate] + 1, baseX + (I mod 2) * OVERLAP / CELL_SIZE_PX, topY - Ord(I < 2) * OVERLAP / CELL_SIZE_PX);

  if IsShut then
    for I := 0 to 1 do
      gRenderPool.RenderList.AddSprite(rxTiles, TEX_FRONT[IsGate] + 1, baseX + I * OVERLAP / CELL_SIZE_PX, baseY);
end;


end.
