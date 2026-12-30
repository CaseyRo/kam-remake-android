unit KM_AndroidWallToolTests;
{$I KaM_Remake.inc}
// The mode "walls" of the self-test (KM_AndroidSelfTest): the controls for walls and gates against Docs/walls.md.
// All of it goes through the touch and mouse input of the host, as on the iPad
interface

implementation
uses
  Math, SysUtils,
  KM_AndroidExports, KM_AndroidSelfTest, KM_AndroidWallTests, KM_Campaigns, KMAndroidHost,
  KM_Controls, KM_ControlsBase, KM_Cursor, KM_Defaults, KM_Game, KM_GameApp, KM_GameInputProcess, KM_Hand, KM_HandsCollection, KM_HandTypes, KM_Houses, KM_HouseWall,
  KM_InterfaceGame, KM_InterfaceTypes, KM_Points, KM_ResFonts, KM_ResHouses, KM_ResKeys, KM_ResLocales, KM_ResMapElements, KM_Resource, KM_ResTexts, KM_ResTypes,
  KM_ResWallTexts, KM_Terrain, KM_TerrainTypes, KM_Units, KM_Utils, KM_WallTool;


// Middle of the tile in the pixels that the host sends
function PixelsOf(X, Y: Integer): TKMPointF;
var
  P: TKMPoint;
begin
  P := gGame.ActiveInterface.Viewport.MapToScreen(gTerrain.FlatToHeight(KMPointF(X - 0.5, Y - 0.5)));
  Result := KMPointF(P.X * gHostUIScale, P.Y * gHostUIScale);
end;


// Middle of the walkway on top of a wall. On the ground this is the tile behind it
function PixelsOnTopOf(X, Y: Integer): TKMPointF;
begin
  Result := PixelsOf(X, Y);
  Result.Y := Result.Y - 0.65 * CELL_SIZE_PX * gGame.ActiveInterface.Viewport.Zoom * gHostUIScale;
end;


procedure Finger(aAction: Integer; const aPixels: TKMPointF);
begin
  kam_touch(aAction, 1, aPixels.X, aPixels.Y, aPixels.X, aPixels.Y);
end;


procedure TwoFingers(aAction: Integer; const aPixels: TKMPointF; aDistance: Integer);
begin
  kam_touch(aAction, 2, aPixels.X, aPixels.Y, aPixels.X + aDistance, aPixels.Y);
end;


// One finger, or the mouse, from place to place. There is a single event for each of them, however far apart they are
procedure DragTo(const aPixels: array of TKMPointF; aMouse: Boolean = False);
var
  I, action: Integer;
  P: TKMPointF;
begin
  for I := 0 to Length(aPixels) do
  begin
    P := aPixels[Min(I, High(aPixels))];
    if I = 0 then
      action := TOUCH_DOWN
    else
    if I = Length(aPixels) then
      action := TOUCH_UP
    else
      action := TOUCH_MOVE;

    if aMouse then
      kam_mouse(action, 0, Round(P.X), Round(P.Y))
    else
      Finger(action, P);
  end;
end;


procedure DrawOver(const aLocs: array of TKMPoint; aMouse: Boolean = False);
var
  I: Integer;
  pixels: array of TKMPointF;
begin
  SetLength(pixels, Length(aLocs));
  for I := 0 to High(aLocs) do
    pixels[I] := PixelsOf(aLocs[I].X, aLocs[I].Y);
  DragTo(pixels, aMouse);
end;


// The control with this hint in the sidebar, nil if it is not there or hidden
function FindControl(const aHint: UnicodeString): TKMControl;
const
  STEP = 8;
var
  X, Y: Integer;
begin
  for Y := 0 to gHostScreenHeight div STEP do
    for X := 0 to TOOLBAR_WIDTH div STEP do
    begin
      Result := gGame.ActiveInterface.MyControls.HitControl(X * STEP, Y * STEP);
      if (Result <> nil) and (Result.Hint = aHint) then Exit;
    end;
  Result := nil;
end;


function PixelsOfControl(const aHint: UnicodeString): TKMPointF;
var
  C: TKMControl;
begin
  C := FindControl(aHint);
  Check(C <> nil, 'tick %d: no control with the hint "%s"', [Tick, aHint]);
  Result := KMPointF((C.AbsLeft + C.Width / 2) * gHostUIScale, (C.AbsTop + C.Height / 2) * gHostUIScale);
end;


procedure TapControl(const aHint: UnicodeString);
begin
  DragTo([PixelsOfControl(aHint)]);
end;


procedure ChooseTool(aMode: TKMCursorMode);
begin
  if gCursor.Mode = cmNone then
    TapControl(gResTexts[TX_MENU_TAB_HINT_BUILD]);
  if aMode = cmWall then
    TapControl(WallText(wtxBuildHint))
  else
    TapControl(GetHintWHotkey(TX_BUILD_CANCEL_HINT, kfErasePlan));
  Check(gCursor.Mode = aMode, 'the button does not choose its tool', []);
end;


procedure LookAt(X, Y: Integer; aZoom: Single = 1);
begin
  gGame.ActiveInterface.Viewport.Zoom := aZoom;
  gGame.ActiveInterface.Viewport.Position := KMPointF(X, Y);
end;


function IsPlanned(X, Y: Integer): Boolean;
begin
  Result := gHands[0].Constructions.FieldworksList.HasField(KMPoint(X, Y)) = ftWall;
end;


function PlanCount(aFieldType: TKMFieldType = ftWall): Integer;
begin
  Result := gHands[0].Constructions.FieldworksList.FieldCount(aFieldType);
end;


function PieceCount(aHand: Integer = 0): Integer;
begin
  Result := gHands[aHand].Stats.GetHouseQty(htWall);
end;


procedure RemoveAllPlans;
var
  X, Y: Integer;
begin
  for Y := 1 to gTerrain.MapY - 1 do
    for X := 1 to gTerrain.MapX - 1 do
      if IsPlanned(X, Y) then
        gGame.GameInputProcess.CmdBuild(gicBuildRemoveFieldPlan, KMPoint(X, Y));
end;


// Is there a way from one tile to the other over planned pieces, by their sides?
function IsClosedLine(const aFrom, aTo: TKMPoint): Boolean;
var
  I: Integer;
  way: TKMPointArray;

  procedure Add(X, Y: Integer);
  var
    K: Integer;
  begin
    if not gTerrain.TileInMapCoords(X, Y) or not IsPlanned(X, Y) then Exit;
    for K := 0 to High(way) do
      if way[K] = KMPoint(X, Y) then Exit;
    SetLength(way, Length(way) + 1);
    way[High(way)] := KMPoint(X, Y);
  end;

begin
  Result := False;
  way := nil;
  Add(aFrom.X, aFrom.Y);
  I := 0;
  while I < Length(way) do
  begin
    if way[I] = aTo then Exit(True);
    Add(way[I].X, way[I].Y - 1);
    Add(way[I].X, way[I].Y + 1);
    Add(way[I].X - 1, way[I].Y);
    Add(way[I].X + 1, way[I].Y);
    Inc(I);
  end;
end;


// One jump in every direction makes a closed line, as short and as straight as it can be. On the way back nothing is added,
// and starting on one of its pieces erases it
procedure WallsToolLines;
const
  C: TKMPoint = (X: 32; Y: 32);
  RADIUS = 12;
  JUMPS: array [0..5] of Integer = (20, 23, 28, 29, 37, 44);
var
  I, K, X, Y, dX, dY, pieces, lines: Integer;
  mouse: Boolean;
  target: TKMPoint;
  way: array [0..11] of TKMPoint;
begin
  StartArena;
  PlayOn;
  LookAt(C.X, C.Y, 0.7);
  ChooseTool(cmWall);
  lines := 0;
  for mouse := False to True do
    for dY := -RADIUS to RADIUS do
      for dX := -RADIUS to RADIUS do
      begin
        if Max(Abs(dX), Abs(dY)) <> RADIUS then Continue;
        target := KMPoint(C.X + dX, C.Y + dY);
        pieces := Abs(dX) + Abs(dY) + 1;

        DrawOver([C, target, C, target], mouse);
        Check(PlanCount = pieces, 'to %d:%d and back %d pieces, should be %d', [dX, dY, PlanCount, pieces]);
        Check(IsClosedLine(C, target), 'the line to %d:%d has a hole', [dX, dY]);
        for Y := 1 to gTerrain.MapY - 1 do
          for X := 1 to gTerrain.MapX - 1 do
            Check(not IsPlanned(X, Y) or (Abs((X - C.X) * dY - (Y - C.Y) * dX) <= RADIUS), 'the line to %d:%d goes over %d:%d',
                  [dX, dY, X - C.X, Y - C.Y]);

        DrawOver([target, C], mouse);
        Check(PlanCount = 0, '%d pieces to %d:%d are still there', [PlanCount, dX, dY]);
        Inc(lines);
      end;

  // A quick finger that does not go straight, there and back
  RandSeed := 1;
  for I := 1 to 200 do
  begin
    for K := 0 to High(JUMPS) do
    begin
      way[K] := KMPoint(JUMPS[K], 25 + Random(15));
      way[High(way) - K] := way[K];
    end;
    DrawOver(Slice(way, Length(JUMPS)));
    pieces := PlanCount;
    for K := 1 to High(JUMPS) do
      Check(IsClosedLine(way[K - 1], way[K]), 'the crooked line %d has a hole', [I]);
    RemoveAllPlans;

    DrawOver(way);
    Check(PlanCount = pieces, 'on its way back the crooked line %d gets from %d to %d pieces', [I, pieces, PlanCount]);
    RemoveAllPlans;
    Inc(lines);
  end;
  TestMeasure('%d lines without a hole', [lines]);
end;


// The finger leaves the map, goes over the sidebar, lifts there and starts there
procedure WallsToolOutside;
const
  SMALL = 0.3;
var
  road, wood, off: TKMPointF;
  mouse: Boolean;
begin
  for mouse := False to True do
  begin
    StartArena;
    PlayOn;
    LookAt(32, 32);
    ChooseTool(cmWall);
    road := PixelsOfControl(GetHintWHotkey(TX_BUILD_ROAD_HINT, kfPlanRoad));
    wood := KMPointF(road.X, (gHostScreenHeight - 5) * gHostUIScale); // Sidebar without buttons

    DragTo([PixelsOf(22, 26), road, wood, PixelsOf(21, 36)], mouse);
    Check(IsClosedLine(KMPoint(22, 26), KMPoint(21, 36)) and (PlanCount = 12), 'the line is not closed after the way over the sidebar, %d pieces', [PlanCount]);
    RemoveAllPlans;

    DragTo([PixelsOf(26, 26), PixelsOf(23, 26), road], mouse);
    Check(gCursor.Mode = cmWall, 'lifting over the button for roads chooses it', []);
    DragTo([PixelsOf(40, 38), PixelsOf(43, 38)], mouse);
    Check(PlanCount = 8, 'two lines of 4 pieces are %d, the second one goes on where the first one left the map', [PlanCount]);
    RemoveAllPlans;

    DragTo([wood, PixelsOf(30, 30), PixelsOf(35, 35)], mouse);
    Check(PlanCount = 0, '%d pieces by a finger that started on the sidebar', [PlanCount]);
    AddWalls(0, 30, 30, 35, 30);
    ChooseTool(cmErase);
    DragTo([wood, PixelsOf(30, 30), PixelsOf(33, 30), PixelsOf(33, 34)], mouse);
    Check(PieceCount = 6, 'only %d of 6 pieces are left after a finger that started on the sidebar', [PieceCount]);

    // The wall begins with the first tile that is explored
    gHands[0].FogOfWar.CoverRect(KMPoint(40, 36), KMPoint(50, 44));
    ChooseTool(cmWall);
    DrawOver([KMPoint(44, 40), KMPoint(34, 40)], mouse);
    Check(IsClosedLine(KMPoint(38, 40), KMPoint(34, 40)) and not IsPlanned(42, 40), 'the line out of the dark has %d pieces', [PlanCount]);
    RemoveAllPlans;

    // The whole map is smaller than the screen now. Beside it the line goes along its edge
    LookAt(32, 32, SMALL);
    ChooseTool(cmWall);
    off := KMPointF(-10 * CELL_SIZE_PX * SMALL * gHostUIScale, 0);
    DragTo([PixelsOf(5, 30), PixelsOf(5, 30) + off, PixelsOf(5, 36) + off, PixelsOf(5, 36)], mouse);
    Check(IsClosedLine(KMPoint(5, 30), KMPoint(5, 36)) and IsPlanned(1, 30) and IsPlanned(1, 33) and (PlanCount = 15),
          'the line at the edge of the map is not closed, %d pieces, the last one at %s', [PlanCount, gCursor.Cell.ToString]);
  end;
  TestMeasure('closed over the sidebar and along the edge of the map, nothing by a drag that starts on the sidebar', []);
end;


// Two fingers move the map. The first one of them neither plans nor tears down anything, whatever tool is chosen
procedure WallsToolTwoFingers;
const
  FREE: TKMPoint = (X: 26; Y: 36);
var
  before: Single;

  function CountPlans: Integer;
  begin
    Result := PlanCount(ftWall) + PlanCount(ftRoad) + PlanCount(ftCorn) + PlanCount(ftWine) + gHands[0].Constructions.HousePlanList.Count;
  end;

  procedure MoveMap(X, Y: Integer);
  var
    P: TKMPointF;
  begin
    P := PixelsOf(X, Y);
    before := gGame.ActiveInterface.Viewport.Position.X;
    Finger(TOUCH_DOWN, P);
    TwoFingers(TOUCH_POINTER_DOWN, P, 200);
    P := P + KMPointF(2 * CELL_SIZE_PX * gHostUIScale, 0);
    TwoFingers(TOUCH_MOVE, P, 200);
    TwoFingers(TOUCH_POINTER_UP, P, 200);
    Finger(TOUCH_UP, P);
    Check(SameValue(gGame.ActiveInterface.Viewport.Position.X, before - 2, 0.1), 'the map moves from %.1f to %.1f', [before, gGame.ActiveInterface.Viewport.Position.X]);
  end;

  // The same tool with two fingers, by a tap and by a drag
  procedure TryTool(aMode: TKMCursorMode; aTag, aByDrag: Integer; const aWhat: string);

    procedure Choose;
    begin
      gCursor.Mode := aMode;
      gCursor.Tag1 := aTag;
    end;

  begin
    StartArena;
    PlayOn;
    LookAt(32, 32);
    Choose;
    MoveMap(FREE.X, FREE.Y);
    Check(CountPlans = 0, 'the finger that only moved the map planned %s', [aWhat]);
    Choose;
    DrawOver([FREE]);
    Check(CountPlans = 1, 'a tap does not plan %s', [aWhat]);
    Choose;
    DrawOver([KMPoint(FREE.X, FREE.Y + 5), KMPoint(FREE.X + 1, FREE.Y + 5), KMPoint(FREE.X + 2, FREE.Y + 5), KMPoint(FREE.X + 3, FREE.Y + 5)]);
    Check(CountPlans = 1 + aByDrag, 'a drag plans %d times %s, should be %d', [CountPlans - 1, aWhat, aByDrag]);
  end;

  // A brush of the map editor works in the frame after the tap
  procedure TryMapEditor;
  begin
    gGameApp.NewGameMapEditor('', 64, 64);
    LookAt(32, 32);
    gCursor.Mode := cmObjects;
    gCursor.Tag1 := 0;
    MoveMap(FREE.X, FREE.Y);
    gGameApp.UpdateStateIdle(1);
    Check(gTerrain.Land^[FREE.Y, FREE.X].Obj = OBJ_NONE, 'the finger that only moved the map placed an object in the map editor', []);
    LookAt(32, 32);
    DrawOver([FREE]);
    gGameApp.UpdateStateIdle(1);
    Check(gTerrain.Land^[FREE.Y, FREE.X].Obj = 0, 'a tap does not place an object in the map editor', []);
    Finger(TOUCH_CANCEL, PixelsOf(FREE.X, FREE.Y)); // As the end of the frame does
    gCursor.Mode := cmHouses;
    gCursor.Tag1 := Ord(htStore);
    MoveMap(FREE.X, FREE.Y);
    Check(gMySpectator.Hand.Houses.Count = 0, 'the finger that only moved the map placed a house in the map editor', []);
    LookAt(32, 32);
    DrawOver([KMPoint(36, 36)]);
    Finger(TOUCH_CANCEL, PixelsOf(36, 36));
    Check(gMySpectator.Hand.Houses.Count = 1, 'a tap does not place a house in the map editor', []);
  end;

var
  P: TKMPointF;
begin
  TryTool(cmRoad, 0, 4, 'a road');
  TryTool(cmField, 0, 4, 'a field');
  TryTool(cmHouses, Ord(htStore), 1, 'a house');
  TryMapEditor;

  StartArena;
  PlayOn;
  AddWalls(0, 30, 30, 34, 30);
  LookAt(32, 32);

  ChooseTool(cmErase);
  MoveMap(32, 30);
  Check(PieceCount = 5, 'the finger that only moved the map tore a wall down', []);
  DrawOver([KMPoint(32, 30)]);
  Check(PieceCount = 4, 'the eraser does not tear down a wall at once', []);

  ChooseTool(cmWall);
  MoveMap(36, 36);
  Check(PlanCount = 0, 'the finger that only moved the map planned a wall', []);
  DrawOver([KMPoint(36, 36)]);
  Check(PlanCount = 1, 'a tap does not plan a piece', []);

  // In the middle of a line the second finger ends it
  P := PixelsOf(39, 38);
  Finger(TOUCH_DOWN, PixelsOf(36, 38));
  Finger(TOUCH_MOVE, P);
  TwoFingers(TOUCH_POINTER_DOWN, P, 200);
  TwoFingers(TOUCH_MOVE, P + KMPointF(0, 100), 200);
  TwoFingers(TOUCH_POINTER_UP, P, 200);
  Finger(TOUCH_UP, P);
  Check(PlanCount = 5, '%d pieces, should be 1 and a line of 4', [PlanCount]);
  TestMeasure('nothing planned, nothing torn down', []);
end;


// Walls and their plans go at once and without a question, also by a quick finger. For everything else it is as before
procedure WallsToolEraser;
var
  store: TKMHouse;
  question: UnicodeString;
  mouse: Boolean;
  I: Integer;
begin
  for mouse := False to True do
  begin
    StartArena;
    store := AddTown(0, 0, 0);
    question := gResTexts[TX_HOUSE_DEMOLISH_YES_HINT];
    LookAt(30, 29);

    AddWalls(0, 22, 25, 30, 25);
    AddWalls(0, 30, 26, 30, 32);
    AddWalls(0, 31, 32, 31, 33);
    AddWalls(0, 32, 33, 32, 34);
    PlanWalls(33, 34, 38, 34);
    AddWalls(1, 34, 36, 38, 36);
    ChooseTool(cmErase);
    DrawOver([KMPoint(22, 25), KMPoint(30, 25), KMPoint(30, 32), KMPoint(32, 34), KMPoint(38, 34), KMPoint(38, 36), KMPoint(34, 36)], mouse);
    Check((PieceCount = 0) and (PlanCount = 0), '%d pieces and %d plans are left', [PieceCount, PlanCount]);
    Check(PieceCount(1) = 5, 'the wall of somebody else is gone too', []);
    Check((FindControl(question) = nil) and (gCursor.Mode = cmErase), 'the eraser asks about walls', []);

    // Between two events it only looks for walls
    for I := 22 to 30 do
      gGame.GameInputProcess.CmdBuild(gicBuildToggleFieldPlan, KMPoint(I, 38), ftRoad);
    DrawOver([KMPoint(21, 38), KMPoint(24, 38), KMPoint(30, 38)], mouse);
    Check(PlanCount(ftRoad) = 7, '%d of 9 plans of a road are left, should be 7', [PlanCount(ftRoad)]);

    // From a wall onto a house: that one stays, and there is no question. Touched alone it asks
    AddWalls(0, 20, 23, 23, 23);
    LookAt(25, 25);
    DrawOver([KMPoint(23, 23), KMPoint(20, 23), store.Entrance], mouse);
    Check((PieceCount = 0) and not store.IsDestroyed and (FindControl(question) = nil), 'a line that ends on a house', []);
    DrawOver([store.Entrance], mouse);
    Check(not store.IsDestroyed and (FindControl(question) <> nil), 'the eraser does not ask about the store', []);
  end;
  TestMeasure('walls, plans and corners by finger and mouse; roads, houses and the walls of others stay', []);
end;


// A wall is higher than the ground. The player touches what he sees: the wall, and not the tile that it hides
procedure WallsToolOnTop;
const
  Y = 30;
  HILL_Y = 40;
  STEP = 0.05;
var
  I, col, row, places: Integer;
  mouse: Boolean;
  P: TKMPointF;
  loc: TKMPoint;
  top, bottom: Single;
begin
  for mouse := False to True do
  begin
    StartArena;
    PlayOn;
    LookAt(32, 32);
    for I := 24 to 34 do
      gGame.GameInputProcess.CmdBuild(gicBuildToggleFieldPlan, KMPoint(I, Y - 1), ftRoad);
    gHands[0].AddRoad(KMPoint(38, Y - 2));
    AddWalls(0, 24, Y, 34, Y);
    AddWalls(0, 38, Y - 4, 38, Y);
    AddWalls(1, 30, 36, 30, 36);

    // A tap selects the piece, also where it hides another one. Farther up it is on the ground behind the wall again
    DragTo([PixelsOnTopOf(26, Y)], mouse);
    Check(gMySpectator.Selected = WallAt(26, Y), 'a tap on the top of a wall does not select it', []);
    DragTo([PixelsOnTopOf(38, Y - 3)], mouse);
    Check(gMySpectator.Selected = WallAt(38, Y - 3), 'a tap on the top of a wall from north to south does not select the right piece', []);
    DragTo([PixelsOf(26, Y - 1) + KMPointF(0, -0.3 * CELL_SIZE_PX * gHostUIScale)], mouse);
    Check(gMySpectator.Selected = WallAt(38, Y - 3), 'a tap on the ground behind a wall selects something', []);
    DrawOver([KMPoint(38, Y - 2)], mouse);
    Check(gMySpectator.Selected = WallAt(38, Y - 2), 'a tap on an open gate selects the wall in front of it', []);
    kam_mouse(TOUCH_MOVE, 0, Round(PixelsOnTopOf(30, 36).X), Round(PixelsOnTopOf(30, 36).Y));
    Check(gMySpectator.HitTestCursor = WallAt(30, 36), 'an enemy wall cannot be attacked at its top', []);

    // The hand trembles, but only one piece falls
    ChooseTool(cmErase);
    P := PixelsOnTopOf(38, Y);
    DragTo([P, P + KMPointF(1, 0), P + KMPointF(1, 1), P], mouse);
    Check(PieceCount = 15, '%d of 16 pieces are left after one, should be 15', [PieceCount]);

    // Along the top all pieces fall, the road that is planned behind them stays
    DragTo([PixelsOnTopOf(24, Y), PixelsOnTopOf(27, Y), PixelsOnTopOf(34, Y)], mouse);
    Check((PieceCount = 4) and (PlanCount(ftRoad) = 11), '%d of 4 pieces and %d of 11 plans of a road are left', [PieceCount, PlanCount(ftRoad)]);
    DragTo([PixelsOnTopOf(38, Y - 1), PixelsOnTopOf(38, Y - 4)], mouse);
    Check(PieceCount = 0, '%d pieces of the wall from north to south are left', [PieceCount]);

    // Somebody else's wall in front of his own one
    AddWalls(0, 30, 35, 30, 35);
    DragTo([PixelsOnTopOf(30, 36)], mouse);
    Check((PieceCount = 1) and (FindControl(gResTexts[TX_HOUSE_DEMOLISH_YES_HINT]) = nil), 'the eraser on an enemy wall means the one behind it', []);
  end;

  // On every slope each place on the picture of a wall belongs to it
  places := 0;
  for col := 20 to 44 do
    for row := HILL_Y - 3 to HILL_Y + 3 do
      Check(gTerrain.ScriptTrySetTileHeight(col, row, EnsureRange(50 + (row - HILL_Y) * (col - 32) * 2, 0, 100)), 'no hill at %d:%d', [col, row]);
  AddWalls(0, 21, HILL_Y, 43, HILL_Y);
  LookAt(32, HILL_Y);
  for col := 21 to 43 do
  begin
    top := gTerrain.FlatToHeight(col - 0.5, HILL_Y - 1) - 0.65;
    bottom := gTerrain.FlatToHeight(col - 0.5, HILL_Y) - STEP;
    while top + STEP < bottom do
    begin
      top := top + STEP;
      loc := gGame.ActiveInterface.Viewport.MapToScreen(KMPointF(col - 0.5, top));
      kam_mouse(TOUCH_MOVE, 0, Round(loc.X * gHostUIScale), Round(loc.Y * gHostUIScale));
      Check(gMySpectator.HitTestCell(KMPOINT_ZERO) = KMPoint(col, HILL_Y), 'on a slope of %d the cursor on the wall %d:%d is on %s, %.2f above the ground',
            [2 * (col - 32), col, HILL_Y, gMySpectator.HitTestCell(KMPOINT_ZERO).ToString, bottom - top]);
      Inc(places);
    end;
  end;
  TestMeasure('selected, attacked and erased at its top; %d places on slopes', [places]);
end;


// A breach of one tile: a tap anywhere on the tile closes it, and the next one takes the plan back. In a wall from north to south the piece south of it hides
// most of the tile
procedure WallsToolGap;
const
  ZOOMS: array [0..2] of Single = (0.8, 1, 1.4);
  GAPS: array [0..3] of TKMPoint = ((X: 42; Y: 30), (X: 42; Y: 35), (X: 27; Y: 32), (X: 34; Y: 26)); // In a line, above a corner, from west to east, with a road
  EDGE = 0.41; // From the middle of the tile. Beyond that a pixel may belong to the next one
  STEP = 0.1;
var
  I, taps: Integer;
  zoom, place: Single;
  mouse: Boolean;
  gap: TKMPoint;
  P: TKMPointF;
begin
  taps := 0;
  for mouse := False to True do
  begin
    StartArena;
    PlayOn;
    AddWalls(0, 42, 26, 42, 36);
    AddWalls(0, 38, 36, 41, 36);
    AddWalls(0, 24, 32, 32, 32);
    AddWalls(0, 34, 22, 34, 25);
    AddWalls(0, 34, 27, 34, 30);
    gHands[0].AddRoad(GAPS[3]);
    for I := 0 to 2 do
      WallAt(GAPS[I].X, GAPS[I].Y).Demolish(0, True);
    for zoom in ZOOMS do
      for gap in GAPS do
      begin
        LookAt(gap.X, gap.Y, zoom);
        ChooseTool(cmWall);
        place := -EDGE;
        while place <= EDGE do
        begin
          P := PixelsOf(gap.X, gap.Y) + KMPointF(0, place * CELL_SIZE_PX * zoom * gHostUIScale);
          DragTo([P], mouse);
          Check(IsPlanned(gap.X, gap.Y) and (PlanCount = 1), 'zoom %.1f: a tap %.2f tiles from the middle does not close the breach at %s, %d plans, the cursor is on %s',
                [zoom, place, gap.ToString, PlanCount, gCursor.Cell.ToString]);
          DragTo([P], mouse);
          Check(PlanCount = 0, 'zoom %.1f: the second tap %.2f tiles from the middle of %s does not take the plan back', [zoom, place, gap.ToString]);
          place := place + STEP;
          Inc(taps);
        end;
      end;
  end;
  TestMeasure('%d places in 4 breaches', [taps]);
end;


// What begins on a finished wall, beside its end or in a breach goes on in line with it. One tile behind the wall it would leave a hole
procedure WallsToolGoOn;
const
  Y = 30;

  procedure CheckLine(aX1, aX2, aY: Integer; const aWhat: string);
  var
    X: Integer;
  begin
    for X := aX1 to aX2 do
      Check(IsPlanned(X, aY), 'no piece at %d:%d %s', [X, aY, aWhat]);
    Check(PlanCount = aX2 - aX1 + 1, '%d pieces %s, should be %d', [PlanCount, aWhat, aX2 - aX1 + 1]);
    RemoveAllPlans;
  end;

  procedure RemoveWall(aX, aY: Integer);
  begin
    gGame.GameInputProcess.CmdBuild(gicBuildRemoveHouse, KMPoint(aX, aY));
  end;

var
  mouse: Boolean;
begin
  for mouse := False to True do
  begin
    StartArena;
    PlayOn;
    LookAt(32, 32);
    AddWalls(0, 24, Y, 34, Y);
    AddWalls(0, 42, Y - 4, 42, Y + 4);
    ChooseTool(cmWall);

    DragTo([PixelsOnTopOf(34, Y), PixelsOnTopOf(39, Y)], mouse);
    Check(gCursor.AdjustedCell = KMPoint(39, Y), 'the marker is on %s', [gCursor.AdjustedCell.ToString]);
    CheckLine(35, 39, Y, 'from the top of a wall');
    DragTo([PixelsOnTopOf(23, Y), PixelsOnTopOf(20, Y)], mouse);
    CheckLine(20, 23, Y, 'from beside the top of a wall');
    DragTo([PixelsOnTopOf(34, Y), PixelsOnTopOf(42, Y)], mouse);
    CheckLine(35, 41, Y, 'from the top of a wall to that of another one');
    DragTo([PixelsOnTopOf(42, Y - 4), PixelsOnTopOf(39, Y - 4)], mouse);
    CheckLine(39, 41, Y - 4, 'from the top of the northern end of a wall');
    DrawOver([KMPoint(34, Y), KMPoint(39, Y)], mouse);
    CheckLine(35, 39, Y, 'from the foot of a wall');
    DrawOver([KMPoint(20, Y), KMPoint(23, Y)], mouse);
    CheckLine(20, 23, Y, 'to the foot of a wall');

    // The same place twice plans the piece and erases it again
    RemoveWall(28, Y);
    DragTo([PixelsOnTopOf(28, Y)], mouse);
    Check(IsPlanned(28, Y) and (PlanCount = 1), 'a tap does not close the breach', []);
    DragTo([PixelsOnTopOf(28, Y)], mouse);
    Check(PlanCount = 0, 'the second tap does not erase the plan', []);
    DrawOver([KMPoint(28, Y)], mouse);
    CheckLine(28, 28, Y, 'by a tap on the ground of the breach');
    RemoveWall(42, Y - 1);
    DragTo([PixelsOnTopOf(42, Y - 1)], mouse);
    Check(IsPlanned(42, Y - 1) and (PlanCount = 1), 'a tap does not close the breach in a wall from north to south', []);
    RemoveAllPlans;

    // A plan that one sees there goes first
    PlanWalls(35, Y - 1, 35, Y - 1);
    DragTo([PixelsOnTopOf(35, Y)], mouse);
    Check(PlanCount = 0, 'the plan beside the end of a wall is not erased', []);

    // Behind the wall, where one sees the ground, he plans on the ground
    DrawOver([KMPoint(26, Y - 2), KMPoint(26, Y - 3)], mouse);
    Check(IsPlanned(26, Y - 2) and IsPlanned(26, Y - 3) and (PlanCount = 2), 'the ground behind a wall', []);
    RemoveAllPlans;

    // A wall longer than the screen: from the end of the plan to free ground it goes on, also around a corner.
    // Back along the plan it erases, and so does a tap
    DrawOver([KMPoint(24, 40), KMPoint(32, 40)], mouse);
    LookAt(38, 40);
    DrawOver([KMPoint(32, 40), KMPoint(40, 40)], mouse);
    DrawOver([KMPoint(40, 40), KMPoint(40, 44)], mouse);
    Check(IsClosedLine(KMPoint(24, 40), KMPoint(40, 40)) and IsClosedLine(KMPoint(40, 40), KMPoint(40, 44)) and (PlanCount = 21),
          'the line does not go on from the end of its plan, %d of 21 pieces', [PlanCount]);
    DrawOver([KMPoint(40, 44), KMPoint(40, 41)], mouse);
    DrawOver([KMPoint(40, 40)], mouse);
    CheckLine(24, 39, 40, 'after a corner was erased');
  end;
  TestMeasure('in line with the wall from its top, from its foot, from beside it and in a breach; on from the end of a plan', []);
end;


// Two pieces are left, so the third one is refused. One less, and there is room for one again
procedure WallsToolLimit;
const
  Y = 56;
var
  I: Integer;
begin
  StartArena;
  PlayOn;
  for I := 0 to 9 do
    PlanWalls(20, 25 + 3 * I, 49 - 2 * Ord(I = 9), 25 + 3 * I);
  Check(gHands[0].GetWallCount = WALLS_MAX - 2, '%d pieces', [gHands[0].GetWallCount]);

  LookAt(32, 50);
  ChooseTool(cmWall);
  DrawOver([KMPoint(20, Y), KMPoint(29, Y)]);
  Check((gHands[0].GetWallCount = WALLS_MAX) and IsPlanned(21, Y) and not IsPlanned(22, Y), '%d pieces, the line has the wrong ones', [gHands[0].GetWallCount]);
  Check((WhyNoWall(KMPoint(21, Y)) = wtxNone) and (WhyNoWall(KMPoint(22, Y)) = wtxLimit), 'the player does not learn why', []);

  DrawOver([KMPoint(20, Y)]);
  Check(gHands[0].GetWallCount = WALLS_MAX - 1, 'the piece is not erased', []);
  DrawOver([KMPoint(22, Y), KMPoint(24, Y)]);
  Check((gHands[0].GetWallCount = WALLS_MAX) and IsPlanned(22, Y) and not IsPlanned(23, Y), 'no room for one more', []);
  TestMeasure('%d pieces and not one more', [WALLS_MAX]);
end;


// The reason for every tile that is refused. A line across two roads: on the finished one it gets its gate at once,
// on the planned one only when the road is there
procedure WallsToolReasons;

  procedure CheckWhy(X, Y: Integer; aWhy: TKMWallText; const aWhat: string);
  begin
    Check(WhyNoWall(KMPoint(X, Y)) = aWhy, '%s: "%s" instead of "%s"', [aWhat, WallText(WhyNoWall(KMPoint(X, Y))), WallText(aWhy)]);
    Check((aWhy = wtxNone) or not gHands[0].CanAddFakeFieldPlan(KMPoint(X, Y), ftWall) or (aWhy = wtxUnexplored), 'there can be a wall %s', [aWhat]);
  end;

  function IsBuilderAt(X, Y: Integer): Boolean;
  var
    U: TKMUnit;
  begin
    U := gTerrain.Land^[Y, X].IsUnit;
    Result := (U <> nil) and (U.UnitType = utBuilder);
  end;

const
  TREE = 88;
  X = 26;
  OLD_ROAD = ROAD_Y;
  NEW_ROAD = ROAD_Y + 4;
var
  tile, row, col, start: Integer;
  store: TKMHouse;
  sawWork: Boolean;
begin
  StartArena;
  store := AddTown(100, 2, 2);
  CheckWhy(30, 30, wtxNone, 'on a free tile');
  CheckWhy(store.Position.X, store.Position.Y, wtxInTheWay, 'on a house');
  CheckWhy(store.PointBelowEntrance.X, store.PointBelowEntrance.Y, wtxEntrance, 'in front of a house');
  gHands[0].AddField(KMPoint(30, 32), ftCorn);
  CheckWhy(30, 32, wtxOnField, 'on a corn field');
  gHands[0].AddField(KMPoint(32, 32), ftWine);
  CheckWhy(32, 32, wtxOnField, 'in a vineyard');
  Check(gTerrain.ScriptTrySetTileObject(34, 32, TREE), 'no tree', []);
  CheckWhy(34, 32, wtxInTheWay, 'on a tree');
  tile := 0;
  while gRes.Tileset.TileIsWalkable(tile) do
    Inc(tile);
  Check(gTerrain.ScriptTrySetTile(36, 32, tile, 0), 'tile %d does not fit there', [tile]);
  CheckWhy(36, 32, wtxNobodyWalks, 'where nobody can walk');
  gHands[0].AddHousePlan(htInn, KMPoint(36, 40));
  CheckWhy(36, 40, wtxInTheWay, 'on a planned house');
  CheckWhy(36, 41, wtxEntrance, 'in front of a planned house');
  CheckWhy(37, 41, wtxNone, 'beside the entrance of a planned house');
  gHands[0].RemHousePlan(KMPoint(36, 40));
  gGame.GameInputProcess.CmdBuild(gicBuildToggleFieldPlan, KMPoint(40, 32), ftCorn);
  CheckWhy(40, 32, wtxInTheWay, 'on a planned field');
  gGame.GameInputProcess.CmdBuild(gicBuildRemoveFieldPlan, KMPoint(40, 32));
  AddWalls(1, 42, 32, 42, 32);
  CheckWhy(42, 32, wtxNone, 'on a wall');
  gHands[0].FogOfWar.CoverRect(KMPoint(44, 40), KMPoint(55, 55));
  CheckWhy(50, 48, wtxUnexplored, 'where nobody was yet');
  AddWalls(1, 50, 48, 50, 48);
  CheckWhy(50, 48, wtxUnexplored, 'on a wall where nobody was yet');

  // Up to the edges of the map there is a reason exactly where there can be no wall
  for row := 1 to gTerrain.MapY - 1 do
    for col := 1 to gTerrain.MapX - 1 do
      if not InRange(col, 44, 55) and not gTerrain.TileHasWall(col, row) then
        Check((WhyNoWall(KMPoint(col, row)) = wtxNone) = gHands[0].CanAddFakeFieldPlan(KMPoint(col, row), ftWall), 'the tile %d:%d', [col, row]);

  for tile := X - 2 to X + 2 do
    gGame.GameInputProcess.CmdBuild(gicBuildToggleFieldPlan, KMPoint(tile, NEW_ROAD), ftRoad);
  LookAt(X, 24);
  ChooseTool(cmWall);
  DrawOver([KMPoint(X, OLD_ROAD - 2), KMPoint(X, NEW_ROAD + 2)]);
  Check((PlanCount = 8) and IsPlanned(X, OLD_ROAD) and not IsPlanned(X, NEW_ROAD), 'the line across the roads has %d pieces', [PlanCount]);
  CheckWhy(X, OLD_ROAD, wtxNone, 'on a road');
  start := Tick;
  sawWork := False;
  while not gTerrain.TileHasRoad(X, NEW_ROAD) do
  begin
    CheckWhy(X, NEW_ROAD, wtxRoadFirst, 'on a road that is not finished');
    sawWork := sawWork or (gTerrain.Land^[NEW_ROAD, X].TileLock = tlRoadWork);
    PlayOn;
    Check(Tick - start < 5000, 'the road is not finished', []);
  end;
  Check(sawWork, 'nobody worked on the road', []);
  CheckWhy(X, NEW_ROAD, wtxNone, 'on the finished road');
  DrawOver([KMPoint(X, NEW_ROAD)]);

  // Also while the labourers are at work a piece is no gap
  start := Tick;
  while PieceCount < 9 do
  begin
    for tile := OLD_ROAD - 2 to NEW_ROAD + 2 do
      if (gTerrain.Land^[tile, X].TileLock = tlNone) or IsBuilderAt(X, tile) then // Not in the moment when he has left and the wall is not there yet
        CheckWhy(X, tile, wtxNone, 'while the wall is being built');
    PlayOn;
    Check(Tick - start < 10000, '%d of 9 pieces are finished', [PieceCount]);
  end;
  Check(WallAt(X, OLD_ROAD).IsGate and WallAt(X, NEW_ROAD).IsGate and not WallAt(X, OLD_ROAD + 1).IsGate, 'the wrong pieces are gates', []);
  TestMeasure('every reason but the limit; a line across a finished and a planned road', []);
end;


// The panel: the switch is for the whole gate, repair for the whole wall, and demolishing for one piece
procedure WallsToolPanel;
const
  X = 26;
  ALONE = 34; // Another wall
var
  gateY: Integer;

  procedure CheckGate(aMode: TKMDeliveryMode; const aText: TKMWallText);
  var
    Y: Integer;
    C: TKMControl;
  begin
    TapControl(WallText(aText));
    gGame.ActiveInterface.UpdateState(Tick);
    C := FindControl(WallText(aText));
    Check((C is TKMButtonFlat) and TKMButtonFlat(C).Down, 'the switch does not show "%s"', [WallText(aText)]);
    PlayOn(20);
    for Y := ROAD_Y to ROAD_Y + 2 do
      Check((WallAt(X, Y).DeliveryMode = aMode) and (WallAt(X, Y).IsShut = (aMode = dmClosed)), 'the piece at %d:%d of the gate does not follow "%s"',
            [X, Y, WallText(aText)]);
    Check((WallAt(ALONE, ROAD_Y).DeliveryMode = dmDelivery) and (WallAt(X, ROAD_Y - 1).DeliveryMode = dmDelivery), 'another gate or a wall follows the switch', []);
  end;

  function RepairCount(aX: Integer): Integer;
  var
    Y: Integer;
  begin
    Result := 0;
    for Y := ROAD_Y - 3 to ROAD_Y + 5 do
      if gTerrain.TileHasWall(aX, Y) then
        Inc(Result, Ord(WallAt(aX, Y).BuildingRepair));
  end;

begin
  StartArena;
  AddTown(0, 0, 0);
  for gateY := ROAD_Y + 1 to ROAD_Y + 2 do
    gHands[0].AddRoad(KMPoint(X, gateY));
  AddWalls(0, X, ROAD_Y - 3, X, ROAD_Y + 5);
  AddWalls(0, ALONE, ROAD_Y - 3, ALONE, ROAD_Y + 5);
  LookAt(30, 22);

  DrawOver([KMPoint(X, ROAD_Y + 1)]);
  Check(gMySpectator.Selected = WallAt(X, ROAD_Y + 1), 'a tap does not select the gate', []);
  gGame.GameInputProcess.CmdHouse(gicHouseDeliveryModePrev, WallAt(X, ROAD_Y)); // One of them is somewhere else
  CheckGate(dmClosed, wtxGateShut);
  CheckGate(dmTakeOut, wtxGateOpen);
  CheckGate(dmDelivery, wtxGateAutomatic);
  CheckGate(dmTakeOut, wtxGateOpen);
  CheckGate(dmClosed, wtxGateShut);
  CheckGate(dmDelivery, wtxGateAutomatic);

  gGame.GameInputProcess.CmdHouse(gicHouseRepairToggle, WallAt(X, ROAD_Y - 2));
  TapControl(WallText(wtxRepairHint));
  Check((RepairCount(X) = 9) and (RepairCount(ALONE) = 0), 'repair is on for %d of 9 pieces and for %d of another wall', [RepairCount(X), RepairCount(ALONE)]);
  gGame.GameInputProcess.CmdHouse(gicHouseRepairToggle, WallAt(X, ROAD_Y - 2));
  TapControl(WallText(wtxRepairHint));
  Check(RepairCount(X) = 0, 'repair is still on for %d pieces', [RepairCount(X)]);

  DragTo([PixelsOnTopOf(X, ROAD_Y - 2)]);
  Check((gMySpectator.Selected = WallAt(X, ROAD_Y - 2)) and (FindControl(WallText(wtxGateShut)) = nil), 'a wall has the switch of a gate', []);
  TapControl(gResTexts[TX_HOUSE_DEMOLISH_YES_HINT]);
  Check(not gTerrain.TileHasWall(X, ROAD_Y - 2) and (PieceCount = 17) and (gMySpectator.Selected = nil), '%d of 17 pieces are left', [PieceCount]);
  Check(FindControl(gResTexts[TX_HOUSE_DEMOLISH_YES_HINT]) = nil, 'the panel is still open', []);
  TestMeasure('a gate of 3 pieces, a wall of 9', []);
end;


// Every text fits where it belongs, and its letters are in the font
procedure WallsToolWords;
const
  LANGUAGES: array [0..3] of AnsiString = ('eng', 'dut', 'ger', 'fre'); // French has no words of its own
  MAP_WIDTH = 600; // An iPad mini has 653 beside the sidebar
  LABEL_HEIGHT = 64; // In the panel, above the button for demolishing
var
  I, K, widest: Integer;
  text: TKMWallText;
  font: TKMFont;
  str: UnicodeString;
begin
  widest := 0;
  try
    for I := 0 to High(LANGUAGES) do
    begin
      gResLocales.UserLocale := LANGUAGES[I];
      for text := Succ(wtxNone) to High(TKMWallText) do
      begin
        str := WallText(text);
        font := fntOutline;
        if text in [wtxGateAutomatic, wtxGateShut, wtxGateOpen, wtxTask] then
          font := fntGrey;
        Check(str <> '', 'text %d is missing in %s', [Ord(text), LANGUAGES[I]]);
        for K := 1 to Length(str) do
          Check((str[K] = '|') or (str[K] = ' ') or (gRes.Fonts[font].Used[Ord(str[K])] <> 0), 'no letter for "%s" in "%s"', [str[K], str]);

        case text of
          wtxWall, wtxGate, wtxBuild:
                Check(gRes.Fonts[font].GetTextSize(str).X <= TB_WIDTH - 2 * 20, '"%s" is too long for a title', [str]);
          wtxGateAutomatic, wtxGateShut, wtxGateOpen:
                Check(gRes.Fonts[font].GetTextSize(gRes.Fonts[font].WordWrap(str, TB_WIDTH, True, False)).Y <= LABEL_HEIGHT, '"%s" is too long for the panel', [str]);
        else
          Check(gRes.Fonts[font].GetTextSize(str).X <= MAP_WIDTH, '"%s" is too long for a hint', [str]);
          widest := Max(widest, gRes.Fonts[font].GetTextSize(str).X);
        end;
      end;
      if I = High(LANGUAGES) then
        Check(WallText(wtxWall) = 'Wall', 'not English in %s', [LANGUAGES[I]]);
    end;
  finally
    gResLocales.UserLocale := gResLocales.DefaultLocale;
  end;
  TestMeasure('%d texts in 3 languages, the widest hint has %d of %d', [Ord(High(TKMWallText)), widest, MAP_WIDTH]);
end;


const
  DRAWN_SAVE = 'walltooltest'; // Folder in Saves


// The replay of a game that was played with the finger goes like the game
procedure WallsToolReplay;
const
  TICKS = 8000;
var
  I: Integer;
  mission: string;
  played: array [0..TICKS] of Cardinal;
begin
  // As in WallsReplay: all of the town has to be in the mission, which counts tiles from 0
  mission := Format('!SET_HOUSE 11 %d %d !ADD_WARE_TO_LAST 1 90', [STORE_X - 1, ROAD_Y - 2]);
  for I := ROAD_LEFT to ROAD_RIGHT do
    mission := mission + Format(' !SET_STREET %d %d', [I - 1, ROAD_Y - 1]);
  for I := 1 to 4 do
    mission := mission + Format(' !SET_UNIT 9 %d %d !SET_UNIT 0 %d %d', [STORE_X + I - 1, ROAD_Y + 1, STORE_X + I - 1, ROAD_Y - 1]);
  StartMission(SIEGE_MISSION, mission, '');
  Check(gGame <> nil, 'the mission does not start', []);

  while Tick < TICKS do
  begin
    case Tick of
      20:   begin
              LookAt(26, 24);
              ChooseTool(cmWall);
              DrawOver([KMPoint(24, 18), KMPoint(24, 24), KMPoint(33, 29)]); // Across the road, then a staircase
              Check(PlanCount = 21, '%d plans, should be 21', [PlanCount]);
            end;
      30:   DrawOver([KMPoint(33, 29), KMPoint(33, 28), KMPoint(31, 28)]); // Not the end of it ...
      35:   DrawOver([KMPoint(32, 27), KMPoint(36, 24)]); // ... but another one
      6000: begin
              TapControl(gResTexts[TX_MENU_TAB_HINT_GO_BACK]);
              DrawOver([KMPoint(24, ROAD_Y)]);
              TapControl(WallText(wtxGateShut));
              TapControl(WallText(wtxRepairHint));
            end;
      6100: begin
              Check(WallAt(24, ROAD_Y).IsShut, 'the gate is not shut', []);
              TapControl(WallText(wtxGateOpen));
            end;
      6300: begin
              Check(PlanCount = 0, '%d plans are left', [PlanCount]);
              ChooseTool(cmErase);
              DragTo([PixelsOnTopOf(24, 18), PixelsOnTopOf(24, 20)]);
            end;
      6400: begin
              ChooseTool(cmWall);
              DrawOver([KMPoint(24, 19), KMPoint(20, 19)]);
            end;
    end;
    played[Tick] := GameChecksum;
    PlayOn;
  end;
  Check(not WallAt(24, ROAD_Y).IsShut and WallAt(24, ROAD_Y).BuildingRepair, 'the switch or repair', []);
  Check(not gTerrain.TileHasWall(24, 18) and gTerrain.TileHasWall(20, 19), 'the finished wall, %d plans left', [PlanCount]);
  I := PieceCount;
  gGame.SaveAndWait(DRAWN_SAVE);

  StartReplay(DRAWN_SAVE);
  while Tick < TICKS do
  begin
    Check(played[Tick] = GameChecksum, 'the replay is different at tick %d', [Tick]);
    PlayOn;
  end;
  Check(PieceCount = I, '%d pieces instead of %d', [PieceCount, I]);
  TestMeasure('the same for %d ticks with %d pieces, drawn, erased and switched by finger', [TICKS, I]);
end;


// Lines from anywhere to anywhere, while labourers build what they find. Neither the game nor the tool gets out of step
procedure WallsToolChaos;
const
  TICKS = 10000;
  PACE = 25;
var
  I, lines: Integer;
  mouse: Boolean;
  pixels: array of TKMPointF;
begin
  StartArena;
  AddTown(3000, 10, 10);
  RandSeed := 1;
  lines := 0;
  while Tick < TICKS do
  begin
    if Tick mod PACE = 0 then
    begin
      if Random(4) = 0 then
        ChooseTool(cmErase)
      else
        ChooseTool(cmWall);
      LookAt(Random(65), Random(65), 0.4 + Random);
      mouse := Random(2) = 0;
      SetLength(pixels, 1 + Random(5));
      for I := 0 to High(pixels) do
        pixels[I] := KMPointF(Random(gHostBufferWidth), Random(gHostBufferHeight));
      pixels[0].X := Max(pixels[0].X, (TOOLBAR_WIDTH + 1) * gHostUIScale); // Not on a button
      DragTo(pixels, mouse);
      Check((gCursor.Mode in [cmWall, cmErase]) or (FindControl(gResTexts[TX_HOUSE_DEMOLISH_YES_HINT]) <> nil), 'tick %d: another tool', [Tick]);
      if gCursor.Mode = cmNone then
        TapControl(gResTexts[TX_HOUSE_DEMOLISH_NO]);
      Check(gHands[0].GetWallCount <= WALLS_MAX, 'tick %d: %d pieces', [Tick, gHands[0].GetWallCount]);
      Inc(lines);
    end;
    PlayOn;
  end;
  TestMeasure('%d lines at random, in the end %d pieces and %d plans', [lines, PieceCount, PlanCount]);
end;


// Taps a button of the main menu by its text, or with aFlag the flag of that mission on the campaign map
procedure TapMenu(const aCaption: UnicodeString; aFlag: Integer = 0);
const
  STEP = 8;
var
  X, Y: Integer;
  C: TKMControl;
begin
  for Y := 0 to gHostScreenHeight div STEP do
    for X := 0 to gHostScreenWidth div STEP do
    begin
      C := gGameApp.MainMenuInterface.MyControls.HitControl(X * STEP, Y * STEP);
      if ((aFlag = 0) and (C is TKMButton) and (TKMButton(C).Caption = aCaption))
        or ((aFlag > 0) and (C is TKMImage) and (C.Tag = aFlag - 1)) then
      begin
        DragTo([KMPointF(X * STEP * gHostUIScale, Y * STEP * gHostUIScale)]);
        Exit;
      end;
    end;
  Check(False, 'nothing to tap in the menu: "%s", flag %d', [aCaption, aFlag]);
end;


// Walls begin in mission 11. Testers can choose any mission (kam_open_all_missions), and that never counts as progress
procedure MissionsOpen;
var
  C: TKMCampaign;

  function Started(aFlag: Integer): Integer;
  begin
    gGameApp.StopGame(grSilent);
    gGameApp.MainMenuInterface.PageChange(gpCampaign, 'TSK');
    if aFlag > 0 then
      TapMenu('', aFlag);
    TapMenu(gResTexts[TX_MENU_START_MISSION]);
    Check(gGame <> nil, 'no mission started', []);
    Result := gGame.CampaignMap + 1;
  end;

begin
  C := gGameApp.Campaigns.CampaignById('TSK');
  Check(C.SavedData.UnlockedMission = 0, 'this test needs a new player', []);
  try
    Check(Started(11) = 1, 'a new player can choose mission 11', []);

    ALL_MISSIONS_OPEN := True;
    Check(Started(0) = 1, 'the campaign map does not begin where the player is', []);
    Check(Started(11) = 11, 'a tester can not choose mission 11', []);
    C.UnlockNextMission(10);
    Check(Started(0) = 12, 'the mission after the one just won is not chosen', []);
    C.SavedData.SaveProgress;
    C.SavedData.LoadProgress;
    Check(C.SavedData.UnlockedMission = 0, 'winning mission 11 counts as progress: %d', [C.SavedData.UnlockedMission]);

    ALL_MISSIONS_OPEN := False;
    Check(Started(11) = 1, 'mission 11 stays open without the switch', []);
    C.UnlockNextMission(0);
    Check(C.SavedData.UnlockedMission = 1, 'winning mission 1 does not open mission 2', []);
    Check(Started(2) = 2, 'mission 2 can not be chosen', []);
  finally
    ALL_MISSIONS_OPEN := False;
  end;
end;


initialization
  AddTest('walls tool lines', WallsToolLines);
  AddTest('walls tool outside the map', WallsToolOutside);
  AddTest('walls tool two fingers', WallsToolTwoFingers);
  AddTest('walls tool eraser', WallsToolEraser);
  AddTest('walls tool on top', WallsToolOnTop);
  AddTest('walls tool gap', WallsToolGap);
  AddTest('walls tool go on', WallsToolGoOn);
  AddTest('walls tool limit', WallsToolLimit);
  AddTest('walls tool reasons', WallsToolReasons);
  AddTest('walls tool panel', WallsToolPanel);
  AddTest('walls tool words', WallsToolWords);
  AddTest('walls tool replay', WallsToolReplay);
  AddTest('walls tool chaos', WallsToolChaos);
  AddTest('walls missions open for testers', MissionsOpen);
end.
