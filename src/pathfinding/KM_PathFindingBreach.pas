unit KM_PathFindingBreach;
{$I KaM_Remake.inc}
interface
uses
  KM_CommonClasses, KM_Defaults, KM_Houses, KM_PathFinding, KM_PathFindingAStarNew, KM_Points;


type
  // The way for soldiers of a computer player whom walls keep from their target: also through walls and gates of his enemies, which they can break,
  // and through the shut gates of his own side, which open for them. See TKMUnitGroup.CheckObstacle
  TKMPathFindingBreach = class(TKMPathFindingAStarNew)
  private
    fLastTick: Cardinal;
  protected
    function CanWalkTo(const aFrom: TKMPoint; bX, bY: SmallInt): Boolean; override;
    function IsWalkableTile(aX, aY: Word): Boolean; override;
  public
    function Route_Make(aSoldierOf: TKMHandID; const aLocA, aLocB: TKMPoint; aDistance: Single; aTargetHouse: TKMHouse; NodeList: TKMPointList): Boolean; reintroduce;
    // It can go over the whole map, so one search in a tick is enough
    property LastTick: Cardinal read fLastTick;
  end;


implementation
uses
  KM_GameParams, KM_HouseWall, KM_Terrain;


{ TKMPathFindingBreach }
function TKMPathFindingBreach.CanWalkTo(const aFrom: TKMPoint; bX, bY: SmallInt): Boolean;
begin
  Result := inherited CanWalkTo(aFrom, bX, bY)
            // Soldiers attack a wall from beside it, not over a corner
            and ((aFrom.X = bX) or (aFrom.Y = bY) or not (gTerrain.TileHasHighWall(aFrom.X, aFrom.Y) or gTerrain.TileHasHighWall(bX, bY)));
end;


// What a wall costs is in the inherited MovementCost
function TKMPathFindingBreach.IsWalkableTile(aX, aY: Word): Boolean;
begin
  Result := inherited IsWalkableTile(aX, aY)
            or TKMHouseWall.IsBarrier(fSoldierOf, aX, aY)
            or TKMHouseWall.IsSallyGate(fSoldierOf, aX, aY);
end;


function TKMPathFindingBreach.Route_Make(aSoldierOf: TKMHandID; const aLocA, aLocB: TKMPoint; aDistance: Single; aTargetHouse: TKMHouse;
                                         NodeList: TKMPointList): Boolean;
begin
  fLastTick := gGameParams.Tick;

  fRouteKind := rkRoute;
  fLocA := aLocA;
  fLocB := aLocB;
  fPass := [tpWalk];
  fDistance := aDistance;
  fAvoidLocked := palNoAvoid;
  fSoldierOf := aSoldierOf;
  fTargetHouse := aTargetHouse;
  if fTargetHouse = nil then
    fDestination := pdLocation
  else
    fDestination := pdHouse;

  // Not the inherited Route_Make: its cache would have to be in the savegame
  Result := MakeRoute;
  if Result then
    ReturnRoute(NodeList)
  else
    NodeList.Clear;
end;


end.
