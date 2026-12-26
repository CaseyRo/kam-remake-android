unit KM_ResWallSprites;
{$I KaM_Remake.inc}
// The game data has no pictures of the walls and gates that players build (htWall). They are put together when the tileset is loaded,
// from the tiles of which mapmakers build their castles. See Docs/walls.md
interface
uses
  KM_ResTypes;

const
  // As detailed as the ground: 32 pixels for a tile, which is 40 pixels wide on the screen
  WALL_TEX_SIZE = 32;
  WALL_TEX_HEIGHT = 21; // Hides somebody who stands right behind the wall up to his knees
  WALL_HEIGHT = WALL_TEX_HEIGHT / WALL_TEX_SIZE; // In tiles

  // The sides on which the wall goes on. The pictures of the pieces are in this order
  WALL_N = 1;
  WALL_E = 2;
  WALL_S = 4;
  WALL_W = 8;

  // Counted from TKMResSprites.WallSprites. None is larger than a tile: the largest ones are packed first, and that would move all tiles on the texture
  WALL_SPRITE_PIECE     = 0;  // 16 pieces seen from above, then the same 16 broken
  WALL_SPRITE_CORNER    = 32; // The battlement in the inner corner between two arms of the wall: NE, SE, SW, NW
  WALL_SPRITE_GATE      = 36; // Shut gate from above in a wall from west to east, the same broken, then both in a wall from north to south
  WALL_SPRITE_SHADOW    = 40; // On the ground to the east of a wall: along it, at its southern end, and beyond its northern end
  WALL_SPRITE_FACE      = 43; // Southern faces of pieces: +1 if the wall goes on to the east, +2 to the west, +4 broken
  WALL_SPRITE_GATE_FACE = 51; // Southern faces of gates, in the order of WALL_SPRITE_GATE
  WALL_SPRITES_CNT      = 55;

  TILE_PLANKS = 246; // Of a bridge. Shut gates are made of them, and on the road they are an open gate

procedure GenerateWallSprites(aRXData: PRXData; aFirst: Integer);


implementation
uses
  Math, KromUtils,
  KM_CommonUtils;


procedure GenerateWallSprites(aRXData: PRXData; aFirst: Integer);
const
  TEX_LAST = WALL_TEX_SIZE - 1;

  // The tiles of the castles
  TILE_WALKWAY = 215;
  TILE_BATTLEMENT_N = 207; // White stones along the northern edge, below them the inner side of the parapet
  TILE_BATTLEMENT_S = 223; // White stones along the southern edge
  TILE_FACE = 206;         // Arches, and below them courses of stone
  TILE_ROCKS = 24;         // Loose round stones, on which the castles stand

  BATTLEMENT = 7; // White stones and the joint next to them
  PARAPET = 11;   // The same with the inner side of the parapet
  LEAN = 4;       // The walls lean a little, so one sees this much of their western and eastern faces from above

  function Tile(aTile, X, Y: Integer): Cardinal;
  var
    sizeX, sizeY: Integer;
  begin
    // A mod may have tiles with more pixels
    sizeX := aRXData.Size[aTile + 1].X;
    sizeY := aRXData.Size[aTile + 1].Y;
    Result := aRXData.RGBA[aTile + 1, (Y mod WALL_TEX_SIZE * sizeY div WALL_TEX_SIZE) * sizeX + X mod WALL_TEX_SIZE * sizeX div WALL_TEX_SIZE];
  end;


  function Lit(aColor: Cardinal; aLight: Single): Cardinal;
  begin
    Result := ApplyColorCoef(aColor, 1, aLight, aLight, aLight);
  end;


  // The light comes from the south-west. This is what the light of the ground does to the steep sides of a castle
  function SouthFace(X, aRow: Integer): Cardinal;
  const
    // There is no room for all 32: the beam below the battlement, the arches, courses of stone, and the joint at the ground
    ROWS: array [0..WALL_TEX_HEIGHT-1] of Byte = (0, 1, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 21, 22, 27, 28);
    LIGHT_TOP = 1.4;
    LIGHT_BOTTOM = 1.2;
  begin
    Result := Lit(Tile(TILE_FACE, X, ROWS[aRow]), Lerp(LIGHT_TOP, LIGHT_BOTTOM, aRow / (WALL_TEX_HEIGHT - 1)));
  end;


  // From row 32 on this is the southern face
  function Piece(aSides, X, Y: Integer): Cardinal;
  const
    // From the ground to the top
    FACE_ROWS: array [0..LEAN-1] of Byte = (27, 22, 21, 18);
    LIGHT_WEST: array [0..LEAN-1] of Single = (1.15, 1.25, 1.35, 1.45);
    LIGHT_EAST: array [0..LEAN-1] of Single = (0.33, 0.46, 0.59, 0.72);
  var
    west, east, side, ground: Integer;
  begin
    // Distances to those sides where the wall ends
    west := X + WALL_TEX_SIZE * Ord(aSides and WALL_W <> 0);
    east := TEX_LAST - X + WALL_TEX_SIZE * Ord(aSides and WALL_E <> 0);
    side := Min(west, east);

    if side < LEAN then
    begin
      // At an end of the wall this face goes down to the ground at a slant
      ground := (LEAN - side) * WALL_TEX_HEIGHT div LEAN;
      if (aSides and WALL_N = 0) and (Y < ground) then
        Exit(0);
      if (aSides and WALL_S <> 0) or (Y < WALL_TEX_SIZE + ground) then
        Exit(Lit(Tile(TILE_FACE, Y, FACE_ROWS[side]), IfThen(west < east, LIGHT_WEST[side], LIGHT_EAST[side])));
    end;

    if Y >= WALL_TEX_SIZE then
      Result := SouthFace(X, Y - WALL_TEX_SIZE)
    else
    if (aSides and WALL_N = 0) and (Y < BATTLEMENT) then
      Result := Tile(TILE_BATTLEMENT_N, X, Y)
    else
    if (aSides and WALL_S = 0) and (Y > TEX_LAST - BATTLEMENT) then
      Result := Tile(TILE_BATTLEMENT_S, X, Y)
    else
    if side < LEAN + BATTLEMENT then
      Result := Tile(TILE_BATTLEMENT_S, IfThen(west < east, Y, TEX_LAST - Y), TEX_LAST - (side - LEAN))
    else
    if (aSides and WALL_N = 0) and (Y < PARAPET) then
      Result := Tile(TILE_BATTLEMENT_N, X, Y)
    else
      Result := Tile(TILE_WALKWAY, X, Y);
  end;


  function Corner(aCorner, X, Y: Integer): Cardinal;
  begin
    Result := 0;
    if IfThen(aCorner in [0, 1], TEX_LAST - X, X) < LEAN + BATTLEMENT then
      if aCorner in [0, 3] then
      begin
        if Y < BATTLEMENT then
          Result := Tile(TILE_BATTLEMENT_N, X, Y);
      end else
        if Y > TEX_LAST - BATTLEMENT then
          Result := Tile(TILE_BATTLEMENT_S, X, Y);
  end;


  // Planks on top, and to the south a door with two wings and iron bands in an arch of stone
  function Gate(aNorthSouth, aIsBroken: Boolean; X, Y: Integer): Cardinal;
  const
    LIGHT_PLANKS = 0.95;
    LIGHT_DOOR = 0.7;
    LIGHT_SHADE = 0.45;
    LIGHT_GAP = 0.25;
    IRON_LIGHT = $FF50585C;
    IRON_DARK = $FF262A2D;
    FRAME = 4; // Stone on both sides of the door
    ARCH = 8;  // From the middle of the door to where the arch begins to bend

    // Which part of a plank is missing
    PLANK_WIDTH = 6;
    MISSING: array [0..WALL_TEX_SIZE div PLANK_WIDTH, 0..1] of Byte = ((1, 0), (8, 19), (5, 24), (10, 21), (1, 0), (14, 26));
  var
    row, along, across, plank, fromMiddle, top: Integer;
  begin
    row := Y - WALL_TEX_SIZE;
    fromMiddle := Max(X - WALL_TEX_SIZE div 2, TEX_LAST div 2 - X);
    top := 1 + Sqr(Max(0, fromMiddle - ARCH)) div 8;
    if not aNorthSouth and (row >= 0) and ((fromMiddle >= WALL_TEX_SIZE div 2 - FRAME) or (row < top)) then
      Exit(SouthFace(X, row));

    // The planks lie across the wall
    along := IfThen(aNorthSouth, X, Y);
    across := IfThen(aNorthSouth, Y, TEX_LAST - X);
    Result := Tile(TILE_PLANKS, along, across);
    plank := across mod WALL_TEX_SIZE div PLANK_WIDTH;
    if aIsBroken and InRange(along mod WALL_TEX_SIZE - across mod 3, MISSING[plank, 0], MISSING[plank, 1]) then
      Exit(Lit(Result, LIGHT_GAP));

    if row < 0 then
      if (Y in [0, TEX_LAST]) or (aNorthSouth and (X in [LEAN - 1, WALL_TEX_SIZE - LEAN])) then
        Result := Lit(Result, LIGHT_GAP)
      else
        Result := Lit(Result, IfThen(aNorthSouth and (X > WALL_TEX_SIZE - LEAN), LIGHT_SHADE, LIGHT_PLANKS))
    else
    if aNorthSouth then
      Result := Lit(Result, LIGHT_GAP) // Hardly seen, the wall goes on there
    else
    if (row = top) or (fromMiddle in [0, WALL_TEX_SIZE div 2 - FRAME - 1]) then
      Result := Lit(Result, LIGHT_GAP)
    else
    case row of
      6, 14:  Result := IRON_LIGHT;
      7, 15:  Result := IRON_DARK;
    else
      Result := Lit(Result, LIGHT_DOOR);
    end;
  end;


  // A broken piece of wall has lost stones in four places. One sees rubble there
  function BrokenPiece(aSides, X, Y: Integer): Cardinal;
  const
    HOLES: array [0..3] of record X, Y, RadiusX, RadiusY: Integer; end = (
      (X: 16; Y: 33; RadiusX: 11; RadiusY: 13), // The southern battlement and the face below it
      (X:  8; Y:  2; RadiusX:  6; RadiusY:  6),
      (X: 28; Y: 13; RadiusX:  7; RadiusY:  6),
      (X:  3; Y: 20; RadiusX:  6; RadiusY:  5));
    GONE = 0.45; // Closer to the middle of a hole nothing is left of the edge of the wall
  var
    I: Integer;
    distance: Single;
    rock: Cardinal;
  begin
    distance := MaxSingle;
    for I := Low(HOLES) to High(HOLES) do
      distance := Min(distance, Sqr((X + 0.5 - HOLES[I].X) / HOLES[I].RadiusX) + Sqr((Y + 0.5 - HOLES[I].Y) / HOLES[I].RadiusY));

    // The rocks make the edge of the hole irregular
    Result := Piece(aSides, X, Y);
    rock := Tile(TILE_ROCKS, X, Y);
    if (Result = 0) or (distance > 0.86 + 0.35 * GetColorBrightness(rock)) then Exit;

    if (distance < GONE)
    and (((aSides and WALL_N = 0) and (Y < LEAN))
      or ((aSides and WALL_E = 0) and (X > TEX_LAST - LEAN))
      or ((aSides and WALL_W = 0) and (X < LEAN))) then
      Exit(0);

    Result := Lit(rock, 0.62 + 0.45 * Min(distance, 1)); // Darker inside
  end;


  function Shadow(aKind, X, Y: Integer): Cardinal;
  const
    SHADOW_LENGTH = 13;
    SHADOW_ALPHA = 150;
  var
    isShaded: Boolean;
  begin
    // It falls to the north-east, so at the ends of the wall it has a slanted edge
    isShaded := Y < WALL_TEX_SIZE - X * 4 div 5;
    case aKind of
      0: isShaded := True;
      2: isShaded := not isShaded;
    end;

    Result := 0;
    if isShaded and (X < SHADOW_LENGTH) then
      Result := Cardinal(SHADOW_ALPHA * (SHADOW_LENGTH - X) div SHADOW_LENGTH) shl 24;
  end;


  function Pixel(aSprite, X, Y: Integer): Cardinal;
  var
    sides: Integer;
  begin
    case aSprite of
      WALL_SPRITE_PIECE .. WALL_SPRITE_PIECE + 15:
        Result := Piece(aSprite - WALL_SPRITE_PIECE, X, Y);
      WALL_SPRITE_PIECE + 16 .. WALL_SPRITE_CORNER - 1:
        Result := BrokenPiece(aSprite - WALL_SPRITE_PIECE - 16, X, Y);
      WALL_SPRITE_CORNER .. WALL_SPRITE_GATE - 1:
        Result := Corner(aSprite - WALL_SPRITE_CORNER, X, Y);
      WALL_SPRITE_GATE .. WALL_SPRITE_SHADOW - 1:
        Result := Gate(aSprite >= WALL_SPRITE_GATE + 2, Odd(aSprite - WALL_SPRITE_GATE), X, Y);
      WALL_SPRITE_SHADOW .. WALL_SPRITE_FACE - 1:
        Result := Shadow(aSprite - WALL_SPRITE_SHADOW, X, Y);
      WALL_SPRITE_FACE .. WALL_SPRITE_GATE_FACE - 1:
        begin
          sides := WALL_E * Ord(Odd(aSprite - WALL_SPRITE_FACE)) + WALL_W * Ord(Odd((aSprite - WALL_SPRITE_FACE) div 2));
          if aSprite < WALL_SPRITE_FACE + 4 then
            Result := Piece(sides, X, WALL_TEX_SIZE + Y)
          else
            Result := BrokenPiece(sides, X, WALL_TEX_SIZE + Y);
        end;
    else
      Result := Gate(aSprite >= WALL_SPRITE_GATE_FACE + 2, Odd(aSprite - WALL_SPRITE_GATE_FACE), X, WALL_TEX_SIZE + Y);
    end;
  end;

var
  I, id, X, Y: Integer;
begin
  // Without a screen there is no tileset
  if aRXData.Size[TILE_WALKWAY + 1].X = 0 then Exit;

  for I := 0 to WALL_SPRITES_CNT - 1 do
  begin
    id := aFirst + I;
    aRXData.Flag[id] := 1;
    aRXData.Size[id].X := WALL_TEX_SIZE;
    aRXData.Size[id].Y := IfThen(I < WALL_SPRITE_FACE, WALL_TEX_SIZE, WALL_TEX_HEIGHT);
    SetLength(aRXData.RGBA[id], aRXData.Size[id].X * aRXData.Size[id].Y);
    for Y := 0 to aRXData.Size[id].Y - 1 do
      for X := 0 to TEX_LAST do
        aRXData.RGBA[id, Y * WALL_TEX_SIZE + X] := Pixel(I, X, Y);
  end;
end;


end.
