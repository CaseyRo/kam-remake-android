unit KM_AndroidWallPictures;
{$I KaM_Remake.inc}
// The pictures of walls and gates (Docs/walls.md): scenes to look at, and the checks that a program can do
interface

implementation
uses
  KM_AndroidSelfTest, KM_AndroidWallTests, KM_Defaults, KM_GameApp, KM_Game, KM_HandsCollection, KM_HandTypes, KM_Houses, KM_Points, KM_ResTypes, KM_Terrain, KM_Units;


// Half broken
procedure DamageWall(aX, aY: Integer);
begin
  WallAt(aX, aY).AddDamage(100, nil, True);
end;


procedure AddGate(aHand, aX, aY: Integer; aMode: TKMDeliveryMode);
begin
  gHands[aHand].AddRoad(KMPoint(aX, aY));
  AddWalls(aHand, aX, aY, aX, aY);
  WallAt(aX, aY).SetDeliveryModeInstantly(aMode);
end;


// Only a heap of stones is left
procedure Breach(aX, aY: Integer);
begin
  AddWalls(0, aX, aY, aX, aY);
  WallAt(aX, aY).Demolish(HAND_NONE);
end;


procedure RemoveEverybody;
var
  I, K: Integer;
begin
  for I := 0 to gHands.Count - 1 do
    for K := 0 to gHands[I].Units.Count - 1 do
      if not gHands[I].Units[K].IsDeadOrDying then
        gHands[I].Units[K].Kill(HAND_NONE, False, False);
end;


// The Shattered Kingdom 20: built walls beside the walls of the castle that belongs to the map
procedure SceneCastle;
var
  X, Y: Integer;
begin
  gGameApp.NewGameCampaignMap('TSK', 19);
  gHands[0].FogOfWar.RevealEverything;
  RemoveEverybody;

  for Y := 5 to 13 do
    for X := 74 to 88 do
      gTerrain.RemoveObject(KMPoint(X, Y));

  AddWalls(0, 76, 6, 86, 6);
  AddWalls(0, 76, 7, 76, 13);
  AddWalls(0, 86, 7, 86, 8);
  AddGate(0, 86, 9, dmClosed);
  AddWalls(0, 86, 10, 86, 13);
  AddWalls(0, 77, 13, 78, 13);
  AddGate(0, 79, 13, dmClosed);
  AddWalls(0, 80, 13, 81, 13);
  Breach(82, 13);
  AddWalls(0, 83, 13, 83, 13);
  AddGate(0, 84, 13, dmTakeOut);
  AddWalls(0, 85, 13, 85, 13);
  AddWalls(0, 81, 7, 81, 10);
  DamageWall(81, 13);
  DamageWall(83, 13);
  DamageWall(76, 10);
  DamageWall(81, 6);

  gGame.ActiveInterface.Viewport.Position := KMPointF(80, 13);
end;


initialization
  AddTest('scene wall castle', SceneCastle);


end.
