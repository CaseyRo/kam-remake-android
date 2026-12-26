unit KM_WallTool;
{$I KaM_Remake.inc}
interface
uses
  KM_CommonClasses, KM_Points, KM_ResSound, KM_ResWallTexts, KM_Viewport;


type
  // Draws walls with the mouse or a finger (cmWall) and erases them (cmErase, which others use for everything that is no wall)
  //
  // A quick movement skips tiles, but a wall must not have holes. So the tool does not jump to the tile under the mouse, it goes there tile by tile
  TKMWallTool = class
  private
    fIsDown: Boolean;     // The mouse button or the finger
    fLoc: TKMPoint;       // Where the stretch ends that is being drawn, or that was the last one
    fPieceCount: Integer; // Planned in this stretch
    fGaps: TKMPointList;  // Tiles of this stretch without a piece, except where nobody can walk anyway
    fMayGoOn: Boolean;    // It began on a plan. The first step to free ground goes on from there, everything else erases
    fIsOnTop: Boolean;    // This stretch goes where its top is to be under the mouse, not where it is to stand
    fFallen: TKMPoint;    // The finished piece that this movement erased last
    fMadeSound: Boolean;
    procedure MakeSound(aSound: TKMSoundEffectOriginal; aVolume: Single = 1);
    function NextLoc(const aFrom, aTo: TKMPoint): TKMPoint;
    procedure PlanPiece(const aLoc: TKMPoint);
    function ErasePiece(const aLoc: TKMPoint): Boolean;
    function DoTile(const aLoc: TKMPoint): Boolean;
    function GetText: UnicodeString;
  public
    constructor Create;
    destructor Destroy; override;

    // When the mouse has moved. The other methods act on the tile where that puts the tool: gCursor.AdjustedCell
    procedure Locate;

    // Both return True if they erased something
    function Press: Boolean;
    function Drag: Boolean;
    procedure Release;

    procedure Paint(aViewport: TKMViewport);
  end;


// Why there can be no piece of wall on the tile. wtxNone when there can be one, or when there is one already
function WhyNoWall(const aLoc: TKMPoint): TKMWallText;


implementation
uses
  Math, SysUtils,
  KM_Cursor, KM_Defaults, KM_Game, KM_GameInputProcess, KM_GameParams,
  KM_Hand, KM_HandConstructions, KM_HandsCollection, KM_Houses, KM_HouseWall,
  KM_RenderUI, KM_ResFonts, KM_ResHouses, KM_Resource, KM_ResTypes, KM_Sound, KM_Terrain, KM_Units, KM_UnitTaskBuild;


function IsExplored(const aLoc: TKMPoint): Boolean;
begin
  Result := gMySpectator.Hand.FogOfWar.CheckTileRevelation(aLoc.X, aLoc.Y) > 0;
end;


function IsPlanned(const aLoc: TKMPoint): Boolean;
begin
  Result := gMySpectator.Hand.Constructions.FieldworksList.HasFakeField(aLoc) = ftWall;
end;


function CanPlan(const aLoc: TKMPoint): Boolean;
begin
  Result := IsExplored(aLoc) and gMySpectator.Hand.CanAddFakeFieldPlan(aLoc, ftWall);
end;


// A piece that is planned, being built or finished. The player must not learn of walls where he was not yet
function HasPiece(const aLoc: TKMPoint): Boolean;

  // While the labourer is at work there is no plan anymore and no wall yet
  function IsBeingBuilt: Boolean;
  var
    U: TKMUnit;
  begin
    U := gTerrain.Land^[aLoc.Y, aLoc.X].IsUnit;
    Result := (gTerrain.Land^[aLoc.Y, aLoc.X].TileLock in [tlFieldWork, tlDigged]) and (U <> nil) and (U.Task is TKMTaskBuildWall);
  end;

begin
  Result := IsExplored(aLoc) and (gTerrain.TileHasWall(aLoc.X, aLoc.Y) or IsPlanned(aLoc) or IsBeingBuilt);
end;


function WhyNoWall(const aLoc: TKMPoint): TKMWallText;
var
  hand: TKMHand;
  tileLock: TKMTileLock;

  function IsBelowEntrance: Boolean;
  var
    H: TKMHouse;
    plan: TKMHousePlan;
  begin
    H := gHands.HousesHitTest(aLoc.X, aLoc.Y - 1);
    if H <> nil then
      Result := (H.HouseType <> htWall) and (H.PointBelowEntrance = aLoc)
    else
      Result := hand.Constructions.HousePlanList.TryGetPlan(KMPointAbove(aLoc), plan)
                and (KMPoint(plan.Loc.X + gRes.Houses[plan.HouseType].EntranceOffsetX, plan.Loc.Y + 1) = aLoc);
  end;

begin
  if HasPiece(aLoc) or CanPlan(aLoc) then Exit(wtxNone);

  hand := gMySpectator.Hand;
  tileLock := gTerrain.Land^[aLoc.Y, aLoc.X].TileLock;

  if not IsExplored(aLoc) then
    Result := wtxUnexplored
  else
  if (tileLock = tlRoadWork) or (hand.Constructions.FieldworksList.HasFakeField(aLoc) = ftRoad) then
    Result := wtxRoadFirst
  else
  if gTerrain.TileIsCornField(aLoc) or gTerrain.TileIsWineField(aLoc) then
    Result := wtxOnField
  else
  if (tileLock = tlNone) and not gTerrain.CheckPassability(aLoc, tpWalk) then
    Result := wtxNobodyWalks
  else
  if IsBelowEntrance then
    Result := wtxEntrance
  else
  if gTerrain.CanAddField(aLoc.X, aLoc.Y, ftWall) and (hand.GetWallCount >= WALLS_MAX) then
    Result := wtxLimit
  else
    Result := wtxInTheWay; // A house, a tree, another plan ...
end;


{ TKMWallTool }
constructor TKMWallTool.Create;
begin
  inherited;

  fGaps := TKMPointList.Create;
end;


destructor TKMWallTool.Destroy;
begin
  fGaps.Free;

  inherited;
end;


// One sound for all tiles of a movement, ten of them at once are only louder
procedure TKMWallTool.MakeSound(aSound: TKMSoundEffectOriginal; aVolume: Single = 1);
begin
  if not fMadeSound then
    gSoundPlayer.Play(aSound, aVolume);
  fMadeSound := True;
end;


// The next tile on the straight way between the two, after fLoc. It is always one beside fLoc, because
// between two pieces of wall that only touch at a corner everybody can pass
function TKMWallTool.NextLoc(const aFrom, aTo: TKMPoint): TKMPoint;

  function Preference(const aLoc: TKMPoint): Integer;
  begin
    if HasPiece(aLoc) then
      Result := 2
    else
      Result := Ord(CanPlan(aLoc));
  end;

var
  dx, dy, aside, better: Integer;
  viaX, viaY: TKMPoint;
begin
  dx := Abs(aTo.X - aFrom.X);
  dy := Abs(aTo.Y - aFrom.Y);
  viaX := KMPoint(fLoc.X + Sign(aTo.X - aFrom.X), fLoc.Y);
  viaY := KMPoint(fLoc.X, fLoc.Y + Sign(aTo.Y - aFrom.Y));

  // How far fLoc is aside from the straight line, positive when it is ahead in X. Max(dx, dy) is one tile.
  // Farther than that it must not get, so there is not always a choice
  aside := Abs(fLoc.X - aFrom.X) * dy - Abs(fLoc.Y - aFrom.Y) * dx;
  if (fLoc.Y = aTo.Y) or (aside - dx < -Max(dx, dy)) then Exit(viaX);
  if (fLoc.X = aTo.X) or (aside + dy > Max(dx, dy)) then Exit(viaY);

  // Where there is one, it goes over a piece that is there already: on the way back no second line comes beside the first one.
  // Otherwise it goes where a piece can be, and if both sides are equal closer to the straight line
  better := Preference(viaX) - Preference(viaY);
  if better = 0 then
    better := Abs(aside - dx) - Abs(aside + dy);
  if better >= 0 then
    Result := viaX
  else
    Result := viaY;
end;


// Plans a piece on the tile
procedure TKMWallTool.PlanPiece(const aLoc: TKMPoint);
begin
  if CanPlan(aLoc) then
  begin
    gGame.GameInputProcess.CmdBuild(gicBuildToggleFieldPlan, aLoc, ftWall);
    Inc(fPieceCount);
    MakeSound(sfxPlaceMarker);
  end
  else
  // Rocks and water close the wall as well as a piece would
  if not (WhyNoWall(aLoc) in [wtxNone, wtxNobodyWalks]) then
  begin
    if fGaps.Count = 0 then
      MakeSound(sfxCantPlace, 4); // As loud as for houses
    fGaps.AddUnique(aLoc);
  end;
end;


// Erases the plan on the tile, or with cmErase also the player's finished piece. Walls fall at once, without the question that houses ask
function TKMWallTool.ErasePiece(const aLoc: TKMPoint): Boolean;
begin
  if IsPlanned(aLoc) then
  begin
    gGame.GameInputProcess.CmdBuild(gicBuildRemoveFieldPlan, aLoc);
    MakeSound(sfxClick);
    Exit(True);
  end;

  Result := (gCursor.Mode = cmErase) and gTerrain.TileHasWall(aLoc.X, aLoc.Y) and (gMySpectator.Hand.HousesHitTest(aLoc.X, aLoc.Y) <> nil);
  if Result then
  begin
    gGame.GameInputProcess.CmdBuild(gicBuildRemoveHouse, aLoc);
    fFallen := aLoc;
  end;
end;


function TKMWallTool.DoTile(const aLoc: TKMPoint): Boolean;
begin
  Result := False;
  fLoc := aLoc;

  if (gCursor.Mode = cmWall) and (gCursor.Tag1 = Byte(cfmPlan)) then
    PlanPiece(aLoc)
  else
  if (gCursor.Mode = cmErase) or ((gCursor.Mode = cmWall) and (gCursor.Tag1 = Byte(cfmErase))) then
    Result := ErasePiece(aLoc);
end;


// Finished walls rise above the ground, so the tile that the player means is not always the one under the mouse
procedure TKMWallTool.Locate;
var
  loc: TKMPoint;

  function IsHigh(aX, aY: Integer): Boolean;
  begin
    Result := gTerrain.TileHasHighWall(loc.X + aX, loc.Y + aY);
  end;

  // A breach of one tile in a wall from north to south. The piece south of it hides most of the tile, but whoever touches it there wants to close it
  function IsGap(const aLoc: TKMPoint): Boolean;
  begin
    Result := (WhyNoWall(aLoc) = wtxNone) and not gTerrain.TileHasWall(aLoc.X, aLoc.Y) and HasPiece(KMPointAbove(aLoc)) and HasPiece(KMPointBelow(aLoc));
  end;

begin
  if not (gCursor.Mode in [cmWall, cmErase]) then Exit;

  if gCursor.Mode = cmErase then
    loc := gMySpectator.HitTestCell(fFallen)
  else
  begin
    loc := gMySpectator.WallTopCell;

    // Whoever begins on top of a wall, beside its end or in a breach wants to go on with it, at the height of its top.
    // On the ground there is the tile behind the wall. A piece there looks as if it closed the wall, but only touches it at a corner
    if not fIsDown then
      fIsOnTop := not IsGap(gCursor.Cell)
                  and (IsHigh(0, 0)
                       or ((WhyNoWall(loc) = wtxNone) and not IsPlanned(gCursor.Cell)
                           and (IsHigh(-1, 0) or IsHigh(1, 0) or (IsHigh(0, -1) and IsHigh(0, 1)))));

    if not fIsOnTop then
      loc := gCursor.Cell;
  end;

  gCursor.DragOffset := KMPointSubtract(loc, gCursor.Cell);
end;


function TKMWallTool.Press: Boolean;
begin
  if gGameParams.IsReplayOrSpectate then Exit(False);

  Release; // The last one may have been outside of the window
  Locate;  // The last click may have changed something here

  fIsDown := True;
  fPieceCount := 0;
  fGaps.Clear;
  fMadeSound := False;

  // As with roads whoever starts on a plan erases. But not at once: a wall can be longer than the screen, and he goes on at its end
  fMayGoOn := (gCursor.Mode = cmWall) and IsPlanned(gCursor.AdjustedCell);
  if fMayGoOn then
  begin
    gCursor.Tag1 := Byte(cfmErase);
    fLoc := gCursor.AdjustedCell;
    Exit(False);
  end;

  if gCursor.Mode = cmWall then
    gCursor.Tag1 := Byte(cfmPlan);

  Result := DoTile(gCursor.AdjustedCell);
end;


function TKMWallTool.Drag: Boolean;
var
  from, target, next: TKMPoint;
begin
  Result := False;
  if not fIsDown then Exit;

  fMadeSound := False;
  from := fLoc;
  target := gCursor.AdjustedCell;
  while fLoc <> target do
  begin
    next := NextLoc(from, target);
    if fMayGoOn then
    begin
      fMayGoOn := False;
      if HasPiece(next) then
        ErasePiece(fLoc)
      else
        gCursor.Tag1 := Byte(cfmPlan);
    end;
    if DoTile(next) then
      Result := True;
  end;
end;


procedure TKMWallTool.Release;
begin
  if fMayGoOn and (gCursor.Mode = cmWall) then
    ErasePiece(fLoc); // He only touched the plan
  fMayGoOn := False;
  fIsDown := False;
  fFallen := KMPOINT_ZERO;

  // cfmPlan stays until another tool is chosen, so that the player can read how long the stretch is and why it has gaps
  if (gCursor.Mode = cmWall) and (gCursor.Tag1 = Byte(cfmErase)) then
    gCursor.Tag1 := Byte(cfmNone);
end;


// What the player should know about the tile of the tool and about the stretch that ends there
function TKMWallTool.GetText: UnicodeString;
var
  loc: TKMPoint;
  text: TKMWallText;
  isStretch: Boolean;
begin
  Result := '';
  if gCursor.Tag1 = Byte(cfmErase) then Exit;

  loc := gCursor.AdjustedCell;
  isStretch := (gCursor.Tag1 = Byte(cfmPlan)) and (loc = fLoc);

  text := WhyNoWall(loc);
  if (text = wtxNone) and gTerrain.TileHasRoad(loc) and not gTerrain.TileHasWall(loc.X, loc.Y) then
    text := wtxBecomesGate;
  if (text = wtxNone) and isStretch and (fGaps.Count > 0) then
    text := WhyNoWall(fGaps.Last);

  if text <> wtxNone then
    Result := Format(WallText(text), [WALLS_MAX]);

  if not isStretch or (fPieceCount = 0) then Exit;

  if Result <> '' then
    Result := Result + '|';
  if fPieceCount = 1 then
    Result := Result + Format(WallText(wtxStretchOne), [WALL_STONE_COST])
  else
    Result := Result + Format(WallText(wtxStretch), [fPieceCount, fPieceCount * WALL_STONE_COST]);
end;


procedure TKMWallTool.Paint(aViewport: TKMViewport);

  function ToScreen(const aLoc: TKMPoint): TKMPoint;
  begin
    Result := aViewport.MapToScreen(gTerrain.FlatToHeight(KMPointF(aLoc.X - 0.5, aLoc.Y - 0.5)));
  end;

const
  TEXT_FONT = fntOutline;
  PAD_X = 5;
  PAD_Y = 2;
  ABOVE = 50; // From the middle of the tile, or the finger would cover the text
var
  I: Integer;
  P, size: TKMPoint;
  text: UnicodeString;
begin
  if (gCursor.Mode <> cmWall) or (gCursor.Cell.X * gCursor.Cell.Y = 0) then Exit; // No tile was under the mouse yet

  // Mark the gaps, a quick movement may have left them behind anywhere. Some close while the player looks: the road there gets finished
  if gCursor.Tag1 = Byte(cfmPlan) then
    for I := 0 to fGaps.Count - 1 do
      if WhyNoWall(fGaps[I]) <> wtxNone then
      begin
        P := ToScreen(fGaps[I]);
        TKMRenderUI.WritePicture(P.X, P.Y, 0, 0, [], rxGui, TC_BLOCK);
      end;

  text := GetText;
  if text = '' then Exit;

  // Looks like the hints of the buttons
  size := gRes.Fonts[TEXT_FONT].GetTextSize(text);
  P := ToScreen(gCursor.AdjustedCell);
  P.X := EnsureRange(P.X - size.X div 2, aViewport.ViewRect.Left + PAD_X, aViewport.ViewRect.Right - size.X - PAD_X);
  P.Y := Max(P.Y - ABOVE - size.Y, PAD_Y);
  TKMRenderUI.WriteBevel(P.X - PAD_X, P.Y - PAD_Y, size.X + 2 * PAD_X, size.Y + PAD_Y, 0.5, 0.5);
  TKMRenderUI.WriteText(P.X, P.Y, size.X, text, TEXT_FONT, taCenter);
end;


end.
