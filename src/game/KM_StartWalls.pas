unit KM_StartWalls;
{$I KaM_Remake.inc}
interface

procedure AddStartWalls;


implementation
uses
  KM_Defaults, KM_Game, KM_HandsCollection, KM_Log, KM_Points, KM_ResTypes, KM_Terrain;

type
  // Pieces in a row
  TKMStartWall = record
    Mission: Byte;
    Hand: TKMHandID;
    X1, Y1, X2, Y2: Word;
    IsGate: Boolean;
  end;

const
  // One town per mission. The watchtowers between the rows are part of the line, rocks and water close the rest
  START_WALLS: array [0..17] of TKMStartWall = (
    (Mission: 12; Hand: 2; X1:  97; Y1: 108; X2: 100; Y2: 108; IsGate: False),
    (Mission: 12; Hand: 2; X1: 102; Y1: 106; X2: 102; Y2: 106; IsGate: False),
    (Mission: 12; Hand: 2; X1: 103; Y1: 106; X2: 104; Y2: 106; IsGate: True),
    (Mission: 12; Hand: 2; X1: 105; Y1: 106; X2: 106; Y2: 106; IsGate: False),
    (Mission: 12; Hand: 2; X1: 106; Y1: 105; X2: 106; Y2: 105; IsGate: False),
    (Mission: 12; Hand: 2; X1: 109; Y1: 104; X2: 110; Y2: 104; IsGate: False),
    (Mission: 15; Hand: 3; X1: 137; Y1:  89; X2: 137; Y2:  89; IsGate: False),
    (Mission: 15; Hand: 3; X1: 137; Y1:  90; X2: 139; Y2:  90; IsGate: False),
    (Mission: 15; Hand: 3; X1: 140; Y1:  90; X2: 142; Y2:  90; IsGate: True),
    (Mission: 15; Hand: 3; X1: 143; Y1:  90; X2: 145; Y2:  90; IsGate: False),
    (Mission: 15; Hand: 3; X1: 150; Y1:  99; X2: 150; Y2: 100; IsGate: False),
    (Mission: 18; Hand: 1; X1:  60; Y1:  23; X2:  60; Y2:  25; IsGate: True),
    (Mission: 18; Hand: 1; X1:  60; Y1:  26; X2:  60; Y2:  26; IsGate: False),
    (Mission: 18; Hand: 1; X1: 118; Y1:  20; X2: 119; Y2:  20; IsGate: False),
    (Mission: 18; Hand: 1; X1: 119; Y1:  23; X2: 119; Y2:  25; IsGate: True),
    (Mission: 18; Hand: 1; X1: 119; Y1:  28; X2: 119; Y2:  30; IsGate: False),
    (Mission: 20; Hand: 5; X1:  86; Y1:  22; X2:  87; Y2:  22; IsGate: False),
    (Mission: 20; Hand: 5; X1:  88; Y1:  22; X2:  89; Y2:  22; IsGate: True)
  );


// Computer players do not build walls, so four towns in The Shattered Kingdom get theirs when a new game starts.
// Saves and replays already have it, see Docs/walls.md
procedure AddStartWalls;
var
  isPlacing: Boolean;
  I, X, Y: Integer;
  wall: TKMStartWall;
  loc: TKMPoint;
begin
  // Look at all tiles of the town before the first piece: half a wall is worse than none
  for isPlacing := False to True do
    for I := Low(START_WALLS) to High(START_WALLS) do
    begin
      wall := START_WALLS[I];
      if not gGame.IsCampaignMission('TSK', wall.Mission, wall.Mission) then Continue;

      for Y := wall.Y1 to wall.Y2 do
        for X := wall.X1 to wall.X2 do
        begin
          loc := KMPoint(X, Y);
          if isPlacing then
          begin
            if wall.IsGate then
              gHands[wall.Hand].AddRoad(loc);
            gHands[wall.Hand].AddHouse(htWall, X, Y, False);
          end
          else
          // Same rule as for the player, and nobody may stand there
          if (wall.Hand >= gHands.Count)
          or not gHands[wall.Hand].CanAddFieldPlan(loc, ftWall)
          or not gTerrain.TileIsClear(loc) then
          begin
            gLog.AddTime('No wall for hand %d, it can not stand at %d:%d', [wall.Hand, X, Y]);
            Exit;
          end;
        end;
    end;
end;


end.
