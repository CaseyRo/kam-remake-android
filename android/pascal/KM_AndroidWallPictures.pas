unit KM_AndroidWallPictures;
{$I KaM_Remake.inc}
// The pictures of walls and gates (Docs/walls.md): scenes to look at, and the checks that a program can do
interface

implementation
uses
  Math, SysUtils,
  KM_AndroidSelfTest, KM_AndroidWallTests, KM_Defaults, KM_Game, KM_GameApp, KM_HandsCollection, KM_HandTypes, KM_Houses, KM_HouseWall, KM_Points,
  KM_RenderPool, KM_Resource, KM_ResSprites, KM_ResTilesetTypes, KM_ResTypes, KM_ResWallSprites, KM_Terrain, KM_Units;


// Lays out walls from a drawing, one character for a tile:
// # wall    d broken    * what is left of a piece
// = road    O gate held open    G kept shut    g kept shut and broken
// p planned wall    q planned gate    . as it is    a space: without trees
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

      if aRows[row][col] in ['=', 'O', 'G', 'g', 'q'] then
        gHands[aHand].AddRoad(P);
      if aRows[row][col] in ['p', 'q'] then
        gHands[aHand].ToggleFieldPlan(P, ftWall, False);
      if not (aRows[row][col] in ['#', 'd', '*', 'O', 'G', 'g']) then Continue;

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
  DrawWalls(0, 74, 7, [
    '          ',
    ' ###d###  ',
    ' #  #  #  ',
    ' #  #  G  ',
    ' d  #  #  ',
    ' #     #  ',
    ' #     #  ',
    ' #G#*dO#  ']);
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


// The ground is drawn in one go only when all tiles are on one texture. The pictures of walls are there too, behind the generated tiles, whose
// numbers are in saved games
procedure WallsTexture;
var
  I, transitions: Integer;
  texture: Cardinal;
  TK: TKMTerrainKind;
  MK: TKMTileMaskKind;
  MT: TKMTileMaskType;
  MST: TKMTileMaskSubType;

  procedure CheckSprite(aId: Integer);
  begin
    Check(gGFXData[rxTiles, aId].Tex.TexID = texture, 'sprite %d is on another texture', [aId]);
  end;

begin
  Check(TKMResSprites.AllTilesOnOneAtlas, 'the tiles are not on one texture', []);
  texture := gGFXData[rxTiles, 1].Tex.TexID;
  Check(texture <> 0, 'no tiles', []);
  for I := 1 to TILES_CNT do
    CheckSprite(I);

  transitions := 0;
  for TK := Succ(tkCustom) to High(TKMTerrainKind) do
    for MK := Succ(mkNone) to High(TKMTileMaskKind) do
      for MT := Succ(tmtNone) to High(TKMTileMaskType) do
        for MST := Low(TKMTileMaskSubType) to High(TKMTileMaskSubType) do
          if gRes.Sprites.GenTerrainTransitions[TK, MK, MT, MST] <> 0 then
          begin
            transitions := Max(transitions, gRes.Sprites.GenTerrainTransitions[TK, MK, MT, MST] + 1);
            CheckSprite(gRes.Sprites.GenTerrainTransitions[TK, MK, MT, MST] + 1);
          end;
  Check((transitions > TILES_CNT) and (transitions < gRes.Sprites.WallSprites), 'the walls start at %d, the last generated tile is %d',
        [gRes.Sprites.WallSprites, transitions]);

  for I := gRes.Sprites.WallSprites to gRes.Sprites.WallSprites + WALL_SPRITES_CNT - 1 do
  begin
    CheckSprite(I);
    // Or the packer would put it before the tiles, which would then all be drawn a little differently
    Check((gGFXData[rxTiles, I].PxWidth <= gGFXData[rxTiles, 1].PxWidth) and (gGFXData[rxTiles, I].PxHeight <= gGFXData[rxTiles, 1].PxHeight),
          'sprite %d is larger than a tile', [I]);
  end;
  TestMeasure('%d tiles, generated ones up to %d and walls from %d on one texture of %dx%d pixels', [TILES_CNT, transitions, gRes.Sprites.WallSprites,
              Round(gGFXData[rxTiles, 1].PxWidth / (gGFXData[rxTiles, 1].Tex.u2 - gGFXData[rxTiles, 1].Tex.u1)),
              Round(gGFXData[rxTiles, 1].PxHeight / (gGFXData[rxTiles, 1].Tex.v2 - gGFXData[rxTiles, 1].Tex.v1))]);
end;


// Lines and staircases of every length up to 60, in all 25 positions of the pattern: there is always a flag, never far away, and never two side by side.
// Next to a gate there is one on both sides, but not on the pieces after them
procedure WallsFlags;
const
  LENGTH_MAX = 60;
  FARTHEST: array [0..3] of Integer = (5, 5, 7, 7);
  KINDS: array [0..3] of string = ('eastwards', 'southwards', 'staircase to the south-east', 'staircase to the north-east');
var
  kind, pos, I, K, last, farthestFlag: Integer;
  P: array [1..LENGTH_MAX] of TKMPoint;
begin
  StartArena;
  for kind := Low(KINDS) to High(KINDS) do
  begin
    farthestFlag := 0;
    for pos := 0 to 24 do
    begin
      for I := 1 to LENGTH_MAX do
      begin
        if I = 1 then
          P[I] := KMPoint(1 + pos mod 5, IfThen(kind = 3, 40, 1) + pos div 5)
        else
        case kind of
          0:  P[I] := KMPointRight(P[I-1]);
          1:  P[I] := KMPointBelow(P[I-1]);
        else
          if Odd(I) then
            P[I] := KMPointRight(P[I-1])
          else
          if kind = 2 then
            P[I] := KMPointBelow(P[I-1])
          else
            P[I] := KMPointAbove(P[I-1]);
        end;
        if not gTerrain.TileInMapCoords(P[I]) then Break;
        gTerrain.SetWallLock(P[I], tlWall);

        // How far is it from each flag to the next one, and from the ends to a flag
        last := 0;
        for K := 1 to I do
          if TKMRenderPool.HasWallFlag(P[K].X, P[K].Y) then
          begin
            Check((last = 0) or (K - last > 1), '%s from %s, %d pieces: two flags side by side at %s', [KINDS[kind], P[1].ToString, I, P[K].ToString]);
            farthestFlag := Max(farthestFlag, K - Max(last, 1));
            last := K;
          end;
        Check(last > 0, '%s from %s, %d pieces: no flag', [KINDS[kind], P[1].ToString, I]);
        farthestFlag := Max(farthestFlag, I - last);
      end;
      for I := 1 to LENGTH_MAX do
        if gTerrain.TileHasWall(P[I].X, P[I].Y) then
          gTerrain.SetWallLock(P[I], tlNone);
    end;
    TestMeasure('%s: the next flag is at most %d pieces away', [KINDS[kind], farthestFlag]);
    Check(farthestFlag <= FARTHEST[kind], 'should be %d', [FARTHEST[kind]]);
  end;

  for pos := 0 to 4 do
  begin
    for I := -5 to 5 do
      gTerrain.SetWallLock(KMPoint(20 + pos + I, 20), tlWall);
    gTerrain.SetRoad(KMPoint(20 + pos, 20), 0);
    for I := -2 to 2 do
      Check(TKMRenderPool.HasWallFlag(20 + pos + I, 20) = (Abs(I) = 1), 'gate at %d:20: wrong at %d', [20 + pos, 20 + pos + I]);
    gTerrain.RemRoad(KMPoint(20 + pos, 20));
    for I := -5 to 5 do
      gTerrain.SetWallLock(KMPoint(20 + pos + I, 20), tlNone);
  end;
end;


// Milliseconds for a picture of the map, without walls and with as many pieces as a player can have
procedure WallsFrameTime;
const
  FRAMES = 500;
  LEFT = 17;
  TOP = 20;
  PER_ROW = 30;
  ROWS = 10; // ROWS * PER_ROW = WALLS_MAX

  function TimePerFrame: Single;
  var
    I: Integer;
    start: QWord;
  begin
    start := GetTickCount64;
    for I := 1 to FRAMES do
      gGameApp.Render;
    Result := (GetTickCount64 - start) / FRAMES;
  end;

var
  row, sprites: Integer;
  before: Single;
begin
  StartArena;
  gHands[0].FogOfWar.RevealEverything;
  gGame.ActiveInterface.Viewport.Zoom := 0.8;
  gGame.ActiveInterface.Viewport.Position := KMPointF(LEFT + PER_ROW / 2, TOP + ROWS);
  PlayOn;
  before := TimePerFrame;
  sprites := gRenderPool.RenderList.DbgSpritesDrawn;
  for row := 0 to ROWS - 1 do
    AddWalls(0, LEFT, TOP + 2 * row, LEFT + PER_ROW - 1, TOP + 2 * row);
  TestMeasure('%.2f ms for a picture without walls, %.2f ms with %d pieces and their flags', [before, TimePerFrame, WALLS_MAX]);
  TestMeasure('%d sprites more', [gRenderPool.RenderList.DbgSpritesDrawn - sprites]);
end;


initialization
  AddTest('walls pictures on one texture', WallsTexture);
  AddTest('walls flags', WallsFlags);
  AddTest('walls time for a picture', WallsFrameTime);
  AddTest('scene wall pieces', ScenePieces);
  AddTest('scene wall town', SceneTown);
  AddTest('scene wall castle', SceneCastle);
  AddTest('scene wall opening', SceneOpening);
  AddTest('scene wall snow', SceneSnow);
  AddTest('scene wall edges', SceneEdges);
  AddTest('scene wall fog', SceneFog);


end.
