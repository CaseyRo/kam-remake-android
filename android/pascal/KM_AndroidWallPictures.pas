unit KM_AndroidWallPictures;
{$I KaM_Remake.inc}
// The pictures of walls and gates (Docs/walls.md): scenes to look at, and the checks that a program can do
interface

implementation
uses
  KM_AndroidSelfTest, KM_AndroidWallTests, KM_Defaults, KM_Game, KM_GameApp, KM_HandsCollection, KM_HandTypes, KM_Houses, KM_HouseWall, KM_Points,
  KM_ResTypes, KM_Terrain, KM_Units;


// Lays out walls from a drawing, one character for a tile:
// # wall    d broken    * what is left of a piece
// = road    O gate held open    G kept shut    g kept shut and broken    A automatic
// p planned wall    q planned gate    . nothing
procedure DrawWalls(aHand, aLeft, aTop: Integer; const aRows: array of string);
var
  row, col: Integer;
  P: TKMPoint;
  piece: TKMHouseWall;
begin
  for row := 0 to High(aRows) do
    for col := 1 to Length(aRows[row]) do
    begin
      P := KMPoint(aLeft + col - 1, aTop + row);
      if aRows[row][col] = '.' then Continue;
      gTerrain.RemoveObject(P);

      if aRows[row][col] in ['=', 'O', 'G', 'g', 'A', 'q'] then
        gHands[aHand].AddRoad(P);
      if aRows[row][col] in ['p', 'q'] then
        gHands[aHand].ToggleFieldPlan(P, ftWall, False);
      if not (aRows[row][col] in ['#', 'd', '*', 'O', 'G', 'g', 'A']) then Continue;

      piece := TKMHouseWall(gHands[aHand].AddHouse(htWall, P.X, P.Y, False));
      case aRows[row][col] of
        'd', 'g': piece.AddDamage(100, nil, True);
        '*':      piece.Demolish(HAND_NONE);
      end;
      case aRows[row][col] of
        'O':      piece.SetDeliveryModeInstantly(dmTakeOut);
        'G', 'g': piece.SetDeliveryModeInstantly(dmClosed);
      end;
    end;
end;


procedure StartScene(aMission: Integer; aX, aY: Single);
begin
  gGameApp.NewGameCampaignMap('TSK', aMission - 1);
  gHands[0].FogOfWar.RevealEverything;
  gGame.ActiveInterface.Viewport.Position := KMPointF(aX, aY);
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


// The Shattered Kingdom 12: every piece on hilly ground
procedure ScenePieces;
begin
  StartScene(12, 47, 107);
  RemoveEverybody;
  DrawWalls(0, 33, 100, [
    '......=....................',
    '.#####G###..d###d..#.#.###.',
    '.#....=..#..#...#..#.#...#.',
    '=O====...G==d...###d.##G##.',
    '.#...=...g..#.#.#.#..#...#.',
    '.#..##O###..##d##.###....#.',
    '.#..d..#......#......#.#.#.',
    '.####..#.#.*..#.pppq.###.#.',
    '....#..#...*d###.....#.#.#.',
    '..#.##d#.##*##...#..##...#.',
    '..##...=..=...##.##..###d#.',
    '....##.=.==g==.#..##.#...#.',
    '.....##G##.=...##..###.#.#.']);
end;


// The Shattered Kingdom 20: on snow
procedure SceneSnow;
begin
  StartScene(20, 19, 119);
  RemoveEverybody;
  DrawWalls(0, 8, 113, [
    '.......=.............',
    '.######G####..####...',
    '.#.....=...#..#..#...',
    '.#.....=...d..#..#...',
    '.#.....=...####..###.',
    '==O=====.........#.#.',
    '.#.....=....#....#.#.',
    '.#.....=...##....###.',
    '.###d*dO####.........',
    '.......=.............']);
end;


// The Shattered Kingdom 12: in two corners of the map, on rocks where nobody could build them
procedure SceneEdges;
begin
  StartScene(12, 5, 5);
  DrawWalls(0, 1, 1, [
    '##G##..d',
    '#..=...#',
    '#..=..##',
    'G===..#.',
    '#.....#.',
    '#######.']);
  DrawWalls(0, gTerrain.MapX - 8, gTerrain.MapY - 6, [
    '########',
    '#......#',
    '#......#',
    '#......G',
    '#......#',
    '###G####']);
end;


// The Shattered Kingdom 12 as the player sees it who has explored only a part of it: walls that he sees, that he remembers, and that he does not know
procedure SceneFog;
begin
  StartScene(12, 50, 104);
  gHands[0].FogOfWar.CoverEverything;
  gHands[0].FogOfWar.RevealCircle(KMPoint(50, 104), 9, FOG_OF_WAR_MAX);
  DrawWalls(1, 38, 96, [
    '..........................',
    '.########################.',
    '.#......=.......#.......#.',
    '.#......=.......#.......#.',
    '.#......=.......#.......#.',
    '.#......=.......#.......#.',
    '.##d####G########==O=====.',
    '.#......=.......#.......#.',
    '.#......=.......#.......#.',
    '.#......=.......#.......#.',
    '.########################.']);
end;


// The Shattered Kingdom 20: built walls beside the walls of the castle that belongs to the map
procedure SceneCastle;
begin
  StartScene(20, 80, 13);
  RemoveEverybody;
  DrawWalls(0, 74, 5, [
    '...............',
    '..##########...',
    '..#..#.....#...',
    '..#..#.....#...',
    '..#..#.....G...',
    '..d..#.....#...',
    '..#........#...',
    '..#........#...',
    '..###G#d*dO##..']);
end;


// The Shattered Kingdom 12: a town behind a wall, with a breach, and the enemy before it
procedure SceneTown;
const
  ENEMY = 2;
  LEFT = 33;
  TOP = 97;
var
  I: Integer;
begin
  StartScene(12, 44, 105);
  RemoveEverybody;
  for I := 1 to gHands.Count - 1 do
    gHands[I].HandType := hndHuman; // Or its AI would order the soldiers about
  DrawWalls(0, LEFT, TOP, [
    '............................',
    '..######d#####G#######......',
    '..#...........=......#......',
    '..#...........=......#......',
    '..#...........=......#......',
    '..#...........=......#......',
    '==O==================O===...',
    '..#...........=......#......',
    '..#...........=......d......',
    '..#...........=......#......',
    '..#...........=......#......',
    '..#...........=......#......',
    '..####d*d#####O#######......',
    '..............=.............',
    '..............=.............']);

  gHands[0].AddHouse(htStore, LEFT + 6, TOP + 5, False);
  gHands[0].AddHouse(htBarracks, LEFT + 11, TOP + 5, False);
  gHands[0].AddHouse(htWatchTower, LEFT + 17, TOP + 5, False);
  gHands[0].AddHouse(htInn, LEFT + 7, TOP + 10, False);
  gHands[0].AddHouse(htFarm, LEFT + 18, TOP + 10, False);
  gHands[0].AddUnitGroup(utBowman, KMPoint(LEFT + 10, TOP + 11), dirS, 5, 5);
  gHands[0].AddUnitGroup(utCrossbowman, KMPoint(LEFT + 17, TOP + 11), dirS, 5, 5);
  gHands[0].AddUnitGroup(utSwordFighter, KMPoint(LEFT + 17, TOP + 13), dirS, 6, 12);
  gHands[0].AddUnit(utSerf, KMPoint(LEFT + 14, TOP + 12));
  gHands[0].AddUnit(utSerf, KMPoint(LEFT + 21, TOP + 6));

  gHands[ENEMY].AddUnitGroup(utAxeFighter, KMPoint(LEFT + 7, TOP + 15), dirN, 6, 12);
  gHands[ENEMY].AddUnitGroup(utCatapult, KMPoint(LEFT + 13, TOP + 16), dirN, 2, 2);
end;


// The same map: the enemy closes the opening in the walls of the castle, with a gate two tiles wide
procedure SceneOpening;
const
  ENEMY = 5;
begin
  StartScene(20, 88, 20);
  RemoveEverybody;
  DrawWalls(ENEMY, 86, 22, ['##GG']);
end;


initialization
  AddTest('scene wall pieces', ScenePieces);
  AddTest('scene wall town', SceneTown);
  AddTest('scene wall castle', SceneCastle);
  AddTest('scene wall opening', SceneOpening);
  AddTest('scene wall snow', SceneSnow);
  AddTest('scene wall edges', SceneEdges);
  AddTest('scene wall fog', SceneFog);


end.
