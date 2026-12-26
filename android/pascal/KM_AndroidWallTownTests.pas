unit KM_AndroidWallTownTests;
{$I KaM_Remake.inc}
// The mode "walls" of the self-test (KM_AndroidSelfTest): the four enemy towns that start with a wall, against Docs/walls.md
interface
uses
  KM_Defaults, KM_Points;

type
  TKMWalledTown = record
    Mission: Byte;
    Hand: TKMHandID;      // Whose wall it is
    Army: TKMHandID;      // Whose soldiers attack from behind it
    Walls, Gates: string; // Every tile of the line
    Inside: string;       // Before the doors of houses that have to fall. The line is between them and the player
    Outside: string;      // Before each gate, for soldiers of the player
    Camp: TKMPoint;       // Where the player gathers his army, out of reach of the towers
  end;

const
  TOWNS: array [0..3] of TKMWalledTown = (
    (Mission: 12; Hand: 2; Army: 2;
     Walls: '97:108 98:108 99:108 100:108 102:106 105:106 106:106 106:105 109:104 110:104'; Gates: '103:106 104:106';
     Inside: '111:124 113:119 118:119'; Outside: '103:102'; Camp: (X: 93; Y: 97)),
    // The fort of hand 3 also closes the town of hand 2 behind it, who has the soldiers
    (Mission: 15; Hand: 3; Army: 2;
     Walls: '137:89 137:90 138:90 139:90 143:90 144:90 145:90 150:99 150:100'; Gates: '140:90 141:90 142:90';
     Inside: '155:62 145:25'; Outside: '141:94'; Camp: (X: 134; Y: 104)),
    (Mission: 18; Hand: 1; Army: 1;
     Walls: '60:26 118:20 119:20 119:28 119:29 119:30'; Gates: '60:23 60:24 60:25 119:23 119:24 119:25';
     Inside: '89:27 89:33 90:21'; Outside: '56:24 123:24'; Camp: (X: 118; Y: 52)),
    (Mission: 20; Hand: 5; Army: 5;
     Walls: '86:22 87:22'; Gates: '88:22 89:22';
     Inside: '92:8 95:13 100:13'; Outside: '89:26'; Camp: (X: 88; Y: 38))
  );
  WIDE_BREACH = 3; // Pieces that fall before the player sends everybody in

function Tiles(const aText: string): TKMPointArray;
procedure StartTown(const aTown: TKMWalledTown);
// Which tiles are behind the line. The gates have to be open
procedure FindInside(const aTown: TKMWalledTown);
function IsInside(const aLoc: TKMPoint): Boolean;
// Soldiers in all posts of the back line, who attack at once
procedure SendArmy(const aTown: TKMWalledTown);
// Soldiers of this army behind the line who have a house to attack
function CountAttackersInside(const aTown: TKMWalledTown): Integer;
// Living soldiers of the player of this type, within so many tiles
function CountOwn(aType: TKMUnitType; const aNear: TKMPoint; aRadius: Integer): Integer;
// The neighbours of the town have no soldiers any more
procedure BeatNeighbours(const aTown: TKMWalledTown);
// The army of the player in his camp: swords, crossbows and catapults, as many as it had at first when less than half of the men are left
procedure AddArmy(const aTown: TKMWalledTown; aCatapults: Integer);
// Now and then the player gives orders: every group with swords attacks another piece, or they only protect the catapults, crossbowmen shoot over the
// wall, catapults open it. Through a wide breach, or an open gate, everybody goes in
procedure LeadArmy(const aTown: TKMWalledTown; aSwordsBreakWall: Boolean);

implementation
uses
  Classes, Math, StrUtils, SysUtils,
  KM_AIAttacks, KM_AIDefensePos, KM_AITypes, KM_AndroidSelfTest, KM_AndroidWallTests, KM_CommonUtils, KM_Game, KM_GameApp, KM_GameInputProcess, KM_GameTypes,
  KM_Hand, KM_HandsCollection, KM_HandTypes, KM_Houses, KM_HouseWall, KM_MapTypes, KM_ResHouses, KM_ResTypes, KM_Terrain, KM_UnitGroup,
  KM_UnitGroupTypes, KM_Units, KM_UnitWarrior;

const
  SAVE_NAME = 'walltowns'; // Folder in Saves

var
  gInside: array [1..MAX_MAP_SIZE, 1..MAX_MAP_SIZE] of Boolean; // Behind the line, see FindInside


function Tiles(const aText: string): TKMPointArray;
var
  I: Integer;
  list: TStringList;
begin
  list := TStringList.Create;
  try
    list.Delimiter := ' ';
    list.DelimitedText := aText;
    SetLength(Result, list.Count);
    for I := 0 to list.Count - 1 do
      Result[I] := KMPoint(StrToInt(Copy(list[I], 1, Pos(':', list[I]) - 1)), StrToInt(Copy(list[I], Pos(':', list[I]) + 1, MaxInt)));
  finally
    list.Free;
  end;
end;


function MissionFile(aMission: Byte): string;
begin
  Result := gGameApp.Campaigns.CampaignById('TSK').GetMissionFile(aMission - 1);
end;


procedure StartTown(const aTown: TKMWalledTown);
begin
  gGameApp.NewGameCampaignMap('TSK', aTown.Mission - 1);
  Check(gGame <> nil, 'TSK %d does not start', [aTown.Mission]);
end;


// For comparison: the same game, but without the wall. Only the road in the gates stays
procedure RemoveWall(const aTown: TKMWalledTown);
var
  P: TKMPoint;
begin
  for P in Tiles(aTown.Walls + ' ' + aTown.Gates) do
    WallAt(P.X, P.Y).Demolish(HAND_NONE, True);
end;


function PlayerHome: TKMPoint;
begin
  Result := gHands[0].FindHouse(htStore).PointBelowEntrance;
end;


// Exactly these pieces, whole and with open gates, and no others
procedure CheckPieces(const aTown: TKMWalledTown; const aGame: string);
var
  gate: Boolean;
  P: TKMPoint;
begin
  Check(gTerrain.WallCount = Length(Tiles(aTown.Walls)) + Length(Tiles(aTown.Gates)), 'TSK %d, %s: %d pieces', [aTown.Mission, aGame, gTerrain.WallCount]);
  for gate := False to True do
    for P in Tiles(IfThen(gate, aTown.Gates, aTown.Walls)) do
      Check((WallAt(P.X, P.Y).Owner = aTown.Hand) and (WallAt(P.X, P.Y).IsGate = gate) and (WallAt(P.X, P.Y).IsShut <> gate) and not WallAt(P.X, P.Y).IsDamaged,
            'TSK %d, %s: wrong piece at %s', [aTown.Mission, aGame, P.ToString]);
end;


procedure CloseGates(const aTown: TKMWalledTown; aShut: Boolean);
const
  LOCKS: array [Boolean] of TKMTileLock = (tlGate, tlWall);
var
  P: TKMPoint;
begin
  for P in Tiles(aTown.Gates) do
    gTerrain.SetWallLock(P, LOCKS[aShut]);
end;


procedure FindInside(const aTown: TKMWalledTown);
var
  X, Y: Integer;
begin
  CloseGates(aTown, True);
  for Y := 1 to gTerrain.MapY - 1 do
    for X := 1 to gTerrain.MapX - 1 do
      gInside[Y, X] := gTerrain.CheckPassability(KMPoint(X, Y), tpWalk) and not CanWalk(PlayerHome, KMPoint(X, Y));
  CloseGates(aTown, False);
end;


function IsInside(const aLoc: TKMPoint): Boolean;
begin
  Result := gInside[aLoc.Y, aLoc.X];
end;


// Exactly the pieces of the design, on the ground as the mission has it. Closed with the gates shut and joined with the gates open,
// nobody and no guard post on the line, and no door behind a piece
procedure TownsStart;
var
  T, I, K, N, X, Y: Integer;
  P, loc: TKMPoint;
  heights: array [1..MAX_MAP_SIZE, 1..MAX_MAP_SIZE] of Byte;
  post: TAIDefencePosition;
  formation: TKMFormation;
  fits: Boolean;
begin
  for T := Low(TOWNS) to High(TOWNS) do
  begin
    // The same map, but not in the campaign, has no wall
    gGameApp.NewGameSingleMap(UnicodeString(MissionFile(TOWNS[T].Mission)), 'towns');
    Check(gTerrain.WallCount = 0, 'a wall in a single map', []);
    for Y := 1 to gTerrain.MapY do
      for X := 1 to gTerrain.MapX do
        heights[Y, X] := gTerrain.Land^[Y, X].Height;

    StartTown(TOWNS[T]);
    CheckPieces(TOWNS[T], 'new game');
    for P in Tiles(TOWNS[T].Walls + ' ' + TOWNS[T].Gates) do
      for Y := P.Y - 1 to P.Y + 2 do
        for X := P.X - 1 to P.X + 2 do
          Check(heights[Y, X] = gTerrain.Land^[Y, X].Height, 'TSK %d: other ground at %d:%d', [TOWNS[T].Mission, X, Y]);

    for I := 0 to gHands.Count - 1 do
    begin
      for K := 0 to gHands[I].Units.Count - 1 do
      begin
        P := gHands[I].Units[K].Position;
        Check(not gTerrain.TileHasWall(P.X, P.Y), 'TSK %d: somebody in the wall at %s', [TOWNS[T].Mission, P.ToString]);
      end;
      for K := 0 to gHands[I].Houses.Count - 1 do
      begin
        P := gHands[I].Houses[K].PointBelowEntrance;
        Check((gHands[I].Houses[K].HouseType = htWall) or not gTerrain.TileHasWall(P.X, P.Y), 'TSK %d: a wall before the door at %s', [TOWNS[T].Mission, P.ToString]);
      end;
    end;

    for P in Tiles(TOWNS[T].Inside) do
      Check(CanWalk(PlayerHome, P), 'TSK %d: no way to %s through the open gates', [TOWNS[T].Mission, P.ToString]);
    CloseGates(TOWNS[T], True);
    for P in Tiles(TOWNS[T].Inside) do
      Check(not CanWalk(PlayerHome, P), 'TSK %d: a way to %s round the wall', [TOWNS[T].Mission, P.ToString]);

    // The men of a post have to be on the same side
    for I := 1 to gHands.Count - 1 do
      for K := 0 to gHands[I].AI.General.DefencePositions.Count - 1 do
      begin
        post := gHands[I].AI.General.DefencePositions[K];
        formation := gHands[I].AI.General.DefencePositions.TroopFormations[post.GroupType];
        for N := 0 to formation.NumUnits - 1 do
        begin
          loc := GetPositionInGroup2(post.Position.Loc.X, post.Position.Loc.Y, post.Position.Dir, N, formation.UnitsPerRow, gTerrain.MapX, gTerrain.MapY, fits);
          if fits then
            Check(not gTerrain.TileHasWall(loc.X, loc.Y) and (not gTerrain.CheckPassability(loc, tpWalk) or CanWalk(post.Position.Loc, loc)),
                  'TSK %d: the wall goes through the post at %s', [TOWNS[T].Mission, post.Position.Loc.ToString]);
        end;
      end;
    TestMeasure('TSK %d: %d pieces', [TOWNS[T].Mission, gTerrain.WallCount]);
  end;
end;


// The wall is only placed in a new game: not again in a save or a replay, and a piece that fell stays away.
// The map editor and the other missions have none
procedure TownsSaves;
const
  TICKS = 1000;
var
  T, M: Integer;
  state: Cardinal;
begin
  for T := Low(TOWNS) to High(TOWNS) do
  begin
    StartTown(TOWNS[T]);
    gGame.SaveAndWait(SAVE_NAME);
    LoadSave(SAVE_NAME);
    CheckPieces(TOWNS[T], 'save at the start');

    StartTown(TOWNS[T]);
    TestPlay(TICKS);
    state := GameChecksum;
    gGame.SaveAndWait(SAVE_NAME);
    LoadSave(SAVE_NAME);
    CheckPieces(TOWNS[T], 'save');
    Check(state = GameChecksum, 'TSK %d is different after loading', [TOWNS[T].Mission]);
    StartReplay(SAVE_NAME);
    CheckPieces(TOWNS[T], 'replay');
    TestPlay(TICKS);
    Check(state = GameChecksum, 'the replay of TSK %d is different after %d ticks', [TOWNS[T].Mission, TICKS]);

    StartTown(TOWNS[T]);
    RemoveWall(TOWNS[T]);
    gGame.SaveAndWait(SAVE_NAME);
    LoadSave(SAVE_NAME);
    Check(gTerrain.WallCount = 0, 'TSK %d: the wall is back after loading', [TOWNS[T].Mission]);

    gGameApp.NewGameMapEditor(UnicodeString(MissionFile(TOWNS[T].Mission)));
    Check((gGame <> nil) and (gTerrain.WallCount = 0), 'TSK %d: a wall in the map editor', [TOWNS[T].Mission]);
  end;

  for M := 1 to 20 do
    if not (M in [12, 15, 18, 20]) then
    begin
      gGameApp.NewGameCampaignMap('TSK', M - 1);
      Check(gTerrain.WallCount = 0, 'a wall in TSK %d', [M]);
    end;
  TestMeasure('the same pieces after loading and in the replay, none in the map editor and in the other 16 missions', []);
end;


// With somebody on the last tile of the line there is no wall at all
procedure TownsRefused;
const
  TOWN = 0;
  LAST_TILE: TKMPoint = (X: 110; Y: 104);

  procedure StartChanged(const aCommands: string);
  var
    path: string;
    map: TMemoryStream;
    mission: TStringList;
  begin
    path := SAVES_FOLDER_NAME + PathDelim + SAVE_NAME;
    ForceDirectories(ExeDir + path);
    path := path + PathDelim + 'mission';
    map := TMemoryStream.Create;
    mission := TStringList.Create;
    try
      map.LoadFromFile(ChangeFileExt(MissionFile(TOWNS[TOWN].Mission), '.map'));
      map.SaveToFile(ExeDir + path + '.map');
      mission.LoadFromFile(MissionFile(TOWNS[TOWN].Mission));
      mission.Add(aCommands);
      mission.SaveToFile(ExeDir + path + '.dat');
    finally
      map.Free;
      mission.Free;
    end;
    gGameApp.NewGameRestartLast('towns', UnicodeString(path + '.dat'), '', gmCampaign, gGameApp.Campaigns.CampaignById('TSK').Spec.CampaignId,
                                TOWNS[TOWN].Mission - 1, 0, NO_OVERWRITE_COLOR);
    Check(gGame <> nil, 'the changed mission does not start', []);
  end;

var
  P: TKMPoint;
begin
  StartChanged('');
  CheckPieces(TOWNS[TOWN], 'copy of the mission');

  StartChanged(Format('!SET_CURR_PLAYER %d'#10'!SET_UNIT 0 %d %d', [TOWNS[TOWN].Hand, LAST_TILE.X - 1, LAST_TILE.Y - 1])); // Missions count tiles from 0
  Check(gTerrain.UnitsHitTest(LAST_TILE.X, LAST_TILE.Y) <> nil, 'nobody at %s', [LAST_TILE.ToString]);
  Check(gTerrain.WallCount = 0, '%d pieces although somebody is in the way', [gTerrain.WallCount]);
  for P in Tiles(TOWNS[TOWN].Gates) do
    Check(not gTerrain.TileHasRoad(P), 'a road at %s, but no gate', [P.ToString]);
  TestMeasure('TSK %d: no piece when somebody stands on one of the tiles', [TOWNS[TOWN].Mission]);
end;


// While nobody is before the gates they stay open, and the towns work as if there were no wall
procedure TownsWork;
const
  TICKS = 6000;
  TOLERANCE = 0.1;
  TOLERANCE_MIN = 5;
var
  T, I, passed: Integer;
  walled: Boolean;
  P: TKMPoint;
  ware: TKMWareType;
  made: array [Boolean, 0..MAX_HANDS - 1] of Integer;
begin
  for T := Low(TOWNS) to High(TOWNS) do
  begin
    FillChar(made, SizeOf(made), #0);
    passed := 0;
    for walled := False to True do
    begin
      StartTown(TOWNS[T]);
      if not walled then
        RemoveWall(TOWNS[T]);
      for I := 1 to TICKS do
      begin
        TestPlay(1);
        if walled then
          for P in Tiles(TOWNS[T].Gates) do
          begin
            Check(not WallAt(P.X, P.Y).IsShut, 'TSK %d: the gate at %s is shut in tick %d', [TOWNS[T].Mission, P.ToString, Tick]);
            Inc(passed, Ord(gTerrain.Land^[P.Y, P.X].IsUnit <> nil));
          end;
      end;
      for I := 1 to gHands.Count - 1 do
        for ware := WARE_MIN to WARE_MAX do
          Inc(made[walled, I], gHands[I].Stats.GetWaresProduced(ware));
    end;
    for I := 1 to gHands.Count - 1 do
      Check(Abs(made[True, I] - made[False, I]) <= Max(TOLERANCE * made[False, I], TOLERANCE_MIN), 'TSK %d: player %d made %d wares, %d without the wall',
            [TOWNS[T].Mission, I, made[True, I], made[False, I]]);
    TestMeasure('TSK %d: %d wares in %d ticks, %d without the wall, somebody in the gates for %d ticks',
                [TOWNS[T].Mission, Integer(SumInt(made[True])), TICKS, Integer(SumInt(made[False])), passed]);
  end;
end;


procedure SendArmy(const aTown: TKMWalledTown);
const
  SOLDIERS: array [GROUP_TYPE_MIN..GROUP_TYPE_MAX] of TKMUnitType = (utSwordFighter, utPikeman, utCrossbowman, utKnight);
var
  I: Integer;
  positions: TAIDefencePositions;
  attack: TKMAIAttack;
begin
  TestPlay(100); // The soldiers of the mission take their posts

  positions := gHands[aTown.Army].AI.General.DefencePositions;
  for I := 0 to positions.Count - 1 do
    if (positions[I].DefenceType = dtBackLine) and (positions[I].CurrentGroup = nil) then
      gHands[aTown.Army].AddUnitGroup(SOLDIERS[positions[I].GroupType], positions[I].Position.Loc, positions[I].Position.Dir,
                                      positions.TroopFormations[positions[I].GroupType].UnitsPerRow, positions.TroopFormations[positions[I].GroupType].NumUnits);
  for I := 0 to gHands[aTown.Army].AI.General.Attacks.Count - 1 do
  begin
    attack := gHands[aTown.Army].AI.General.Attacks[I];
    attack.Delay := 0;
    gHands[aTown.Army].AI.General.Attacks[I] := attack;
  end;
end;


function CountAttackersInside(const aTown: TKMWalledTown): Integer;
var
  I, K: Integer;
  G: TKMUnitGroup;
begin
  Result := 0;
  for I := 0 to gHands[aTown.Army].UnitGroups.Count - 1 do
  begin
    G := gHands[aTown.Army].UnitGroups[I];
    if not G.IsDead and (G.Order = goAttackHouse) then
      for K := 0 to G.Count - 1 do
        Inc(Result, Ord(IsInside(G.Members[K].Position)));
  end;
end;


// An army that attacks gets out through the gates about as fast as without a wall
procedure TownsAttack;
const
  MAX_TICKS_START = 1000;
  MAX_TICKS_OUT = 3000;
  SLACK = 600;

var
  T, start, men: Integer;
  walled: Boolean;
  ticksOut: array [Boolean] of Integer;
begin
  for T := Low(TOWNS) to High(TOWNS) do
  begin
    men := 0;
    for walled := False to True do
    begin
      StartTown(TOWNS[T]);
      FindInside(TOWNS[T]);
      if not walled then
        RemoveWall(TOWNS[T]);
      SendArmy(TOWNS[T]);

      start := Tick;
      while CountAttackersInside(TOWNS[T]) = 0 do
      begin
        Check(Tick - start < MAX_TICKS_START, 'TSK %d: nobody attacks', [TOWNS[T].Mission]);
        TestPlay(1);
      end;
      start := Tick;
      while CountAttackersInside(TOWNS[T]) > 0 do
      begin
        men := Max(men, CountAttackersInside(TOWNS[T]));
        Check(Tick - start < MAX_TICKS_OUT, 'TSK %d: %d men are still inside', [TOWNS[T].Mission, CountAttackersInside(TOWNS[T])]);
        TestPlay(1);
      end;
      ticksOut[walled] := Tick - start;
    end;
    TestMeasure('TSK %d: %d men out after %d ticks, %d without the wall', [TOWNS[T].Mission, men, ticksOut[True], ticksOut[False]]);
    Check(ticksOut[True] <= ticksOut[False] + SLACK, 'too slow', []);
  end;
end;


function CountOwn(aType: TKMUnitType; const aNear: TKMPoint; aRadius: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to gHands[0].Units.Count - 1 do
    Inc(Result, Ord((gHands[0].Units[I].UnitType = aType) and not gHands[0].Units[I].IsDeadOrDying and (KMLength(gHands[0].Units[I].Position, aNear) <= aRadius)));
end;


// Riders of the player before every gate, who get replaced when they fall: it shuts, and opens again when they are gone.
// In TSK 18 goods go through the gates, then again
procedure TownsBesieged;
const
  RIDERS = 12;
  RADIUS = 8;
  PACE = 100;
  TICKS = 3000;
var
  T, I, start, passed: Integer;
  P: TKMPoint;
  shutTicks: array of Integer;
begin
  for T := Low(TOWNS) to High(TOWNS) do
  begin
    StartTown(TOWNS[T]);
    shutTicks := nil;
    SetLength(shutTicks, Length(Tiles(TOWNS[T].Gates)));
    while Tick < TICKS do
    begin
      if Tick mod PACE = 0 then
        for P in Tiles(TOWNS[T].Outside) do
          if CountOwn(utKnight, P, RADIUS) < RIDERS then
            gHands[0].AddUnitGroup(utKnight, P, dirN, 4, RIDERS - CountOwn(utKnight, P, RADIUS));
      PlayOn;
      for I := 0 to High(shutTicks) do
        Inc(shutTicks[I], Ord(WallAt(Tiles(TOWNS[T].Gates)[I].X, Tiles(TOWNS[T].Gates)[I].Y).IsShut));
    end;
    for I := 0 to High(shutTicks) do
      Check(shutTicks[I] > 0, 'TSK %d: gate %d never shuts', [TOWNS[T].Mission, I]);

    for I := gHands[0].Units.Count - 1 downto 0 do
      if (gHands[0].Units[I].UnitType = utKnight) and not gHands[0].Units[I].IsDeadOrDying then
        gHands[0].Units[I].Kill(HAND_NONE, False, False);
    start := Tick;
    for P in Tiles(TOWNS[T].Gates) do
      while WallAt(P.X, P.Y).IsShut do
      begin
        Check(Tick - start < 2 * GATE_OPEN_DELAY, 'TSK %d: the gate at %s stays shut', [TOWNS[T].Mission, P.ToString]);
        PlayOn;
      end;
    TestMeasure('TSK %d: gates shut for %d%% of %d ticks, open %d after the last rider', [TOWNS[T].Mission, 100 * MinIntValue(shutTicks) div TICKS, TICKS, Tick - start]);

    passed := 0;
    for I := 1 to TICKS do
    begin
      PlayOn;
      for P in Tiles(TOWNS[T].Gates) do
        Inc(passed, Ord(gTerrain.Land^[P.Y, P.X].IsUnit <> nil));
    end;
    Check((passed > 0) or (TOWNS[T].Mission <> 18), 'TSK 18: nobody goes through the gates any more', []);
  end;
end;


// Two of the towns have labourers and orders to repair, which costs nothing. In the others damage stays. What fell never comes back
procedure TownsRepair;
const
  TICKS = 6000;
var
  T, pieces, repaired: Integer;
  P, fallen: TKMPoint;
begin
  for T := Low(TOWNS) to High(TOWNS) do
  begin
    StartTown(TOWNS[T]);
    pieces := gTerrain.WallCount;
    fallen := Tiles(TOWNS[T].Walls)[0];
    WallAt(fallen.X, fallen.Y).Demolish(HAND_NONE);
    for P in Tiles(TOWNS[T].Walls + ' ' + TOWNS[T].Gates) do
      if P <> fallen then
        WallAt(P.X, P.Y).AddDamage(WALL_HEALTH div 2, nil);
    TestPlay(TICKS);
    repaired := 0;
    for P in Tiles(TOWNS[T].Walls + ' ' + TOWNS[T].Gates) do
      Inc(repaired, Ord((P <> fallen) and not WallAt(P.X, P.Y).IsDamaged));
    TestMeasure('TSK %d: %d of %d pieces repaired', [TOWNS[T].Mission, repaired, pieces - 1]);
    Check((repaired > 0) = (TOWNS[T].Mission in [12, 15]), 'should be repaired in TSK 12 and 15', []);
    Check(gTerrain.WallCount = pieces - 1, 'TSK %d: %d pieces', [TOWNS[T].Mission, gTerrain.WallCount]);
  end;
end;


// The closest house that has to fall and to which there is a way
function GetGoal(const aTown: TKMWalledTown; const aFrom: TKMPoint): TKMHouse;
var
  I: Integer;
  H: TKMHouse;
begin
  Result := nil;
  for I := 0 to gHands[aTown.Hand].Houses.Count - 1 do
  begin
    H := gHands[aTown.Hand].Houses[I];
    if not H.IsDestroyed and (H.HouseType in [htStore, htSchool, htBarracks, htTownHall]) and CanWalk(aFrom, H.PointBelowEntrance)
    and ((Result = nil) or (H.GetDistance(aFrom) < Result.GetDistance(aFrom))) then
      Result := H;
  end;
end;


// The closest piece of this entrance that no other group attacks yet
function GetPiece(const aTown: TKMWalledTown; aGroup: TKMUnitGroup): TKMHouse;
const
  REACH = 40; // TSK 18 has two entrances, farther away from each other
var
  I, K: Integer;
  H: TKMHouse;
  taken: Boolean;
begin
  Result := nil;
  for I := 0 to gHands[aTown.Hand].Houses.Count - 1 do
  begin
    H := gHands[aTown.Hand].Houses[I];
    if H.IsDestroyed or (H.HouseType <> htWall) or (H.GetDistance(aGroup.Position) > REACH) then Continue;
    taken := False;
    for K := 0 to gHands[0].UnitGroups.Count - 1 do
      taken := taken or ((gHands[0].UnitGroups[K] <> aGroup) and (gHands[0].UnitGroups[K].OrderTargetHouse = H));
    if not taken and ((Result = nil) or (H.GetDistance(aGroup.Position) < Result.GetDistance(aGroup.Position))) then
      Result := H;
  end;
end;


const
  SIGHT = 9; // The player sends his soldiers against everybody who comes so close


// Somebody to fight: whoever is near, and in the end everybody who is left
function GetEnemy(const aTown: TKMWalledTown; const aFrom: TKMPoint): TKMUnit;
var
  I: Integer;
  U: TKMUnit;
begin
  Result := gTerrain.UnitsHitTestWithinRad(aFrom, 0, SIGHT, 0, atEnemy, dirNA, False, False);
  if (Result is TKMUnitWarrior) and CanWalk(aFrom, Result.Position) then Exit;

  Result := nil;
  if gHands[aTown.Hand].Stats.GetHouseQty(GOAL_BUILDINGS_HOUSES) = 0 then
    for I := 0 to gHands[aTown.Hand].Units.Count - 1 do
    begin
      U := gHands[aTown.Hand].Units[I];
      if (U is TKMUnitWarrior) and U.Visible and not U.IsDeadOrDying and CanWalk(aFrom, U.Position)
      and ((Result = nil) or (KMLength(aFrom, U.Position) < KMLength(aFrom, Result.Position))) then
        Result := U;
    end;
end;


procedure GiveOrder(const aTown: TKMWalledTown; aGroup: TKMUnitGroup; aSwordsBreakWall: Boolean);

  function GetCatapults: TKMUnitGroup;
  var
    I: Integer;
  begin
    Result := nil;
    for I := 0 to gHands[0].UnitGroups.Count - 1 do
      if not gHands[0].UnitGroups[I].IsDead and (gHands[0].UnitGroups[I].UnitType = utCatapult) then
        Exit(gHands[0].UnitGroups[I]);
  end;

var
  fallen: Integer;
  P, spot: TKMPoint;
  goal, piece: TKMHouse;
  enemy: TKMUnit;
begin
  fallen := Length(Tiles(aTown.Walls)) + Length(Tiles(aTown.Gates)) - gHands[aTown.Hand].Stats.GetHouseQty(htWall);
  goal := GetGoal(aTown, aGroup.Position);
  if InRange(fallen, 1, WIDE_BREACH - 1) and not IsInside(aGroup.Position) then
    goal := nil; // Do not go in one by one
  enemy := GetEnemy(aTown, aGroup.Position);
  piece := GetPiece(aTown, aGroup);

  if aGroup.UnitType = utCatapult then
  begin
    if aGroup.Order = goNone then
      if (fallen < WIDE_BREACH) and (piece <> nil) then
        gGame.GameInputProcess.CmdArmy(gicArmyAttackHouse, aGroup, piece)
      else
      if goal <> nil then
        gGame.GameInputProcess.CmdArmy(gicArmyAttackHouse, aGroup, goal);
  end
  else
  if enemy <> nil then
  begin
    if aGroup.Order <> goAttackUnit then
      gGame.GameInputProcess.CmdArmy(gicArmyAttackUnit, aGroup, enemy);
  end
  else
  if goal <> nil then
  begin
    if aGroup.OrderTargetHouse <> goal then
      gGame.GameInputProcess.CmdArmy(gicArmyAttackHouse, aGroup, goal);
  end
  else
  if aGroup.IsRanged then
  begin
    spot := Tiles(aTown.Outside)[0];
    for P in Tiles(aTown.Outside) do
      if KMLength(aGroup.Position, P) < KMLength(aGroup.Position, spot) then
        spot := P;
    if (aGroup.Order <> goWalkTo) and (KMLength(aGroup.Position, spot) > SIGHT) then
      gGame.GameInputProcess.CmdArmy(gicArmyWalk, aGroup, spot, dirNA);
  end
  else
  if aSwordsBreakWall then
  begin
    if (piece <> nil) and ((aGroup.OrderTargetHouse = nil) or (aGroup.OrderTargetHouse.HouseType <> htWall)) then
      gGame.GameInputProcess.CmdArmy(gicArmyAttackHouse, aGroup, piece);
  end
  else
  if (GetCatapults <> nil) and (aGroup.Order <> goWalkTo) and (KMLength(aGroup.Position, GetCatapults.Position) > SIGHT) then
    gGame.GameInputProcess.CmdArmy(gicArmyWalk, aGroup, GetCatapults.Position, dirN);
end;


procedure LeadArmy(const aTown: TKMWalledTown; aSwordsBreakWall: Boolean);
const
  PACE = 25;
var
  I: Integer;
  G: TKMUnitGroup;
begin
  if Tick mod PACE <> 0 then Exit;

  for I := 0 to gHands[0].UnitGroups.Count - 1 do
  begin
    G := gHands[0].UnitGroups[I];
    if not G.IsDead and not G.InFight and (G.UnitType in [utSwordFighter, utCrossbowman, utCatapult]) then
      GiveOrder(aTown, G, aSwordsBreakWall);
  end;
end;


procedure AddArmy(const aTown: TKMWalledTown; aCatapults: Integer);
const
  SWORDS = 8; // Groups
  CROSSBOWS = 4;
  MEN = 12;

  procedure AddGroups(aType: TKMUnitType; aGroups, aMen, aRow: Integer);
  var
    I, have: Integer;
  begin
    have := 0;
    for I := 0 to gHands[0].UnitGroups.Count - 1 do
      Inc(have, Ord(not gHands[0].UnitGroups[I].IsDead and (gHands[0].UnitGroups[I].UnitType = aType)));
    for I := have to aGroups - 1 do
      gHands[0].AddUnitGroup(aType, KMPoint(aTown.Camp.X - 6 + 5 * (I mod 4), aTown.Camp.Y + 3 * (aRow + I div 4)), dirN, 4, aMen);
  end;

begin
  if gHands[0].Stats.GetUnitQty(utSwordFighter) + gHands[0].Stats.GetUnitQty(utCrossbowman) >= (SWORDS + CROSSBOWS) * MEN div 2 then Exit;

  AddGroups(utSwordFighter, SWORDS, MEN, 0);
  AddGroups(utCrossbowman, CROSSBOWS, MEN, 2);
  AddGroups(utCatapult, Ord(aCatapults > 0), aCatapults, 3);
end;


procedure BeatNeighbours(const aTown: TKMWalledTown);
var
  I, K: Integer;
begin
  for I := 1 to gHands.Count - 1 do
    if not (I in [aTown.Hand, aTown.Army]) and (gHands[0].Alliances[I] = atEnemy) then
      for K := gHands[I].Units.Count - 1 downto 0 do
        if gHands[I].Units[K] is TKMUnitWarrior then
          gHands[I].Units[K].Kill(HAND_NONE, False, False);
end;


// The player gathers an army and takes the town, see LeadArmy. When half of the army has fallen it is filled up, so he wins in the end.
// What counts is the time and the losses
procedure TakeTown(const aTown: TKMWalledTown; aCatapults: Integer);
const
  PACE = 25;
  MAX_TICKS = 20000;
var
  pieces, firstBreach, machinesLost: Integer;
begin
  StartTown(aTown);
  if gTerrain.WallCount > 0 then
    FindInside(aTown);
  BeatNeighbours(aTown);
  pieces := gTerrain.WallCount;
  firstBreach := 0;

  while (gHands[aTown.Hand].Stats.GetHouseQty(GOAL_BUILDINGS_HOUSES) > 0) or (gHands[aTown.Hand].Stats.GetArmyCount > 0) do
  begin
    Check(Tick < MAX_TICKS, 'TSK %d: %d houses and %d soldiers left, %d of %d pieces', [aTown.Mission, gHands[aTown.Hand].Stats.GetHouseQty(GOAL_BUILDINGS_HOUSES),
          gHands[aTown.Hand].Stats.GetArmyCount, gTerrain.WallCount, pieces]);
    if Tick mod PACE = 0 then
      AddArmy(aTown, aCatapults);
    LeadArmy(aTown, True);
    TestPlay(1);
    if (firstBreach = 0) and (gTerrain.WallCount < pieces) then
      firstBreach := Tick;
  end;
  machinesLost := gHands[0].Stats.GetUnitLostQty(utCatapult);
  TestMeasure('TSK %d: breach after %d ticks, taken after %d, %d soldiers and %d catapults lost',
              [aTown.Mission, firstBreach, Tick, Integer(gHands[0].Stats.GetWarriorsLost) - machinesLost, machinesLost]);

  if aTown.Mission = 18 then // The only enemy
  begin
    TestPlay(200);
    Check(gHands[0].AI.HasWon, 'TSK 18 is not won', []);
  end;
end;


procedure TownsTakenWithSwords;
var
  T: Integer;
begin
  for T := Low(TOWNS) to High(TOWNS) do
    TakeTown(TOWNS[T], 0);
end;


procedure TownsTakenWithCatapults;
var
  T: Integer;
begin
  for T := Low(TOWNS) to High(TOWNS) do
    TakeTown(TOWNS[T], 3);
end;


// To play and to take pictures: everything revealed, the player before the wall with 3 catapults and 72 soldiers
procedure StartScene(const aTown: TKMWalledTown);
var
  gate: TKMPoint;
begin
  StartTown(aTown);
  gHands[0].FogOfWar.RevealEverything;
  gHands[0].AddUnitGroup(utSwordFighter, aTown.Camp, dirN, 12, 48);
  gHands[0].AddUnitGroup(utCrossbowman, KMPoint(aTown.Camp.X, aTown.Camp.Y + 5), dirN, 12, 24);
  gHands[0].AddUnitGroup(utCatapult, KMPoint(aTown.Camp.X, aTown.Camp.Y + 8), dirN, 3, 3);
  gate := Tiles(aTown.Gates)[High(Tiles(aTown.Gates))];
  gGame.ActiveInterface.Viewport.Position := KMPointF((gate.X + aTown.Camp.X) / 2, (gate.Y + aTown.Camp.Y) / 2);
end;


procedure StartScene12;
begin
  StartScene(TOWNS[0]);
end;


procedure StartScene15;
begin
  StartScene(TOWNS[1]);
end;


procedure StartScene18;
begin
  StartScene(TOWNS[2]);
end;


procedure StartScene20;
begin
  StartScene(TOWNS[3]);
end;


initialization
  AddTest('walls towns at the start', TownsStart);
  AddTest('walls towns saves', TownsSaves);
  AddTest('walls towns refused', TownsRefused);
  AddTest('walls towns at work', TownsWork);
  AddTest('walls towns attack', TownsAttack);
  AddTest('walls towns besieged', TownsBesieged);
  AddTest('walls towns repair', TownsRepair);
  AddTest('walls towns taken with swords', TownsTakenWithSwords);
  AddTest('walls towns taken with catapults', TownsTakenWithCatapults);
  AddTest('scene town 12', StartScene12);
  AddTest('scene town 15', StartScene15);
  AddTest('scene town 18', StartScene18);
  AddTest('scene town 20', StartScene20);


end.
