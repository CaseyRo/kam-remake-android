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

    // Nobody repairs a wall for a while after it was hit
    property LastHitTick: Cardinal read fLastHitTick write fLastHitTick;
    // Until then the gate of a computer player stays open for his own soldiers, as if no enemy were near
    property SallyUntilTick: Cardinal read fSallyUntilTick write fSallyUntilTick;

    procedure UpdateState(aTick: Cardinal); override;
    procedure Paint; override;
  end;


implementation
uses
  KM_HandsCollection, KM_Points, KM_RenderPool, KM_Terrain, KM_UnitWarrior;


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
