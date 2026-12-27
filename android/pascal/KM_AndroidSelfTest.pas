unit KM_AndroidSelfTest;
{$I KaM_Remake.inc}
// Smoke test of game content on the device: starts missions one by one, simulates some game time with
// rendering, checks for exceptions/error messages and logs results ("KAMTEST ..." lines in logcat and
// <data>/Logs/selftest.txt). Started by the host with the launch parameter kam_selftest=<mode>:
//   campaigns      - first mission of every campaign + tutorials (default, fast)
//   campaigns-all  - every mission of every campaign
//   maps           - every single player map and tutorial
//   all            - campaigns-all + maps
//   only:<text>    - items of 'all' whose name contains <text> (e.g. only:Isles of Sydrian)
//   long:<text>    - the same with 6000 ticks per item, enough for the computer players to build, train and attack
//   siege          - the siege workshop, the catapult and the ballista against Docs/siege-weapons.md; one of them: only:siege melee
//   walls          - walls and gates against Docs/walls.md (KM_AndroidWallTests); one of them: only:walls gate
//   loads          - saves, replays and save points that can not be read (KM_AndroidLoadTests); one of them: only:loads cut off
//   scene          - no test: puts you in front of an enemy tower with a siege workshop and both machines, to play and to take pictures
//   scene walls    - no test: a town with walls and gates, finished and planned ones (KM_AndroidWallTests)
interface

type
  TKMTestProc = procedure;

procedure SelfTestStart(const aMode: string);
function SelfTestActive: Boolean;
// Called every frame before the game frame
procedure SelfTestFrame;

// For the tests in other units. Such a unit adds them in its initialization, and kamcore.lpr has to name it.
// 'walls gate' runs with the modes "walls" and "only:walls gate". A name that begins with 'scene' is no test, but a mode to play
procedure AddTest(const aName: string; aRun: TKMTestProc);

const
  NO_CAMPAIGN = 0;
  SIEGE_MISSION = 11; // The first mission of The Shattered Kingdom with siege weapons and walls

function GameChecksum: Cardinal;
function WholeSaveChecksum: Cardinal;
procedure LoadSave(const aName: string);
procedure StartReplay(const aName: string);
procedure Check(aOk: Boolean; const aText: string; const aArgs: array of const);
procedure StartMission(aNumber: Integer; const aCommands, aScript: string; aMapSize: Integer = 64);
procedure StartArena(aNumber: Integer = SIEGE_MISSION; aMapSize: Integer = 64);
procedure TestPlay(aTicks: Integer);
procedure TestMeasure(const aText: string; const aArgs: array of const);

implementation
uses
  Classes, SysUtils, StrUtils, Math, TypInfo, Controls, KromUtils,
  KM_GameApp, KM_Game, KM_Defaults, KM_Campaigns, KM_CommonClasses, KM_CommonTypes, KM_CommonUtils,
  KM_HandsCollection, KM_UnitsCollection, KM_HouseCollection, KM_ResTypes,
  KM_Hand, KM_HandTypes, KM_ResHouses, KM_Houses, KM_HouseSiegeWorkshop, KM_Units, KM_UnitWarrior, KM_UnitGroup,
  KM_UnitTaskAttackHouse, KM_UnitActionFight, KM_UnitGroupTypes, KM_AITypes,
  KM_GameInputProcess, KM_GameTypes, KM_GameParams, KM_Points, KM_Terrain, KM_Resource, KM_ResUnits,
  KMAndroidHost, KMAndroidLog;

const
  TICKS_PER_ITEM = 200;   // 20 s of game time at normal speed: mission start, AI and scripts run
  TICKS_PER_LONG_ITEM = 6000;
  TICKS_PER_FRAME = 20;   // fast forward, but still render every frame
  MAX_ITEM_TIME_MS = 120000;

  SIEGE_TESTS: array [0..17] of string = (
    'workshop', 'flag', 'catapult at a house', 'ballista at a house', 'next to a house', 'catapult at soldiers', 'ballista at soldiers', 'melee',
    'hunger', 'save and load', 'replay', 'availability', 'scripts', 'map editor', 'TPR 13', 'attack', 'computer player', 'towns');
  SIEGE_SAVE = 'siegetest'; // Folder in Saves for what the siege tests write

type
  TKMTestKind = (tkCampaign, tkMap, tkSiege, tkOther);

  ESiegeTest = class(Exception); // Something is not as Docs/siege-weapons.md or Docs/walls.md has it

  TKMTestItem = record
    Kind: TKMTestKind;
    Name: string;
    CampaignId: string;
    MissionIndex: Integer;
    Path: string;
    Run: TKMTestProc;
  end;

  TKMTestState = (tsIdle, tsScanCampaigns, tsNextItem, tsRunning, tsDone);

  TKMSelfTest = class
  private
    fMode: string;
    fState: TKMTestState;
    fItems: array of TKMTestItem;
    fIndex: Integer;
    fTicksPerItem: Integer;
    fTicksDone: Integer;
    fSeed: Integer;
    fItemStart: QWord;
    fLastProgress: QWord;
    fScanDone: Boolean;
    fError: string;
    fResults: TStringList;
    fPassed, fFailed: Integer;
    fMeasured: string; // Numbers of a siege test for its result line
    procedure CampaignsScanned(Sender: TObject);
    procedure AddCampaignItems(aAllMissions: Boolean);
    procedure AddMapItems(const aFolder: string);
    procedure AddSiegeItems;
    procedure AddOtherItems(const aPrefix: string);
    procedure Measure(const aText: string; const aArgs: array of const);
    procedure Play(aTicks: Integer);
    procedure WaitAtFlag(aMachine: TKMUnitWarrior; const aFlag: TKMPoint);
    procedure SiegeWorkshop;
    procedure SiegeFlag;
    procedure SiegeDamage(aType: TKMUnitType; aOnHouse: Boolean);
    procedure SiegeNextToHouse;
    procedure SiegeMelee;
    procedure SiegeHunger;
    procedure SiegeSaveLoad;
    procedure SiegeReplay;
    procedure SiegeAvailability;
    procedure SiegeScripts;
    procedure SiegeMapEditor;
    procedure SiegeTPR13;
    procedure SiegeAttack;
    procedure SiegeComputerPlayer;
    procedure SiegeTowns;
    procedure RunSiegeTest(aIndex: Integer);
    procedure StartScene;
    procedure FinishItem(aOk: Boolean; const aReason: string);
    procedure Report(const aText: string);
  public
    constructor Create(const aMode: string);
    destructor Destroy; override;
    procedure Frame;
  end;

var
  gSelfTest: TKMSelfTest;
  gOtherTests: array of TKMTestItem;
  fOldShowMessage: TKMHostMessageProc;


procedure AddTest(const aName: string; aRun: TKMTestProc);
begin
  SetLength(gOtherTests, Length(gOtherTests) + 1);
  gOtherTests[High(gOtherTests)].Kind := tkOther;
  gOtherTests[High(gOtherTests)].Name := aName;
  gOtherTests[High(gOtherTests)].Run := aRun;
end;


// Error dialogs of the game are failures during the test
procedure TestShowMessage(const aTitle, aText: UnicodeString);
begin
  ALog('KAMTEST message: ' + string(aText));
  if (gSelfTest <> nil) and (gSelfTest.fError = '') then
    gSelfTest.fError := string(aText);
end;


procedure SelfTestStart(const aMode: string);
begin
  if gSelfTest <> nil then Exit;
  gSelfTest := TKMSelfTest.Create(aMode);
  fOldShowMessage := gHostShowMessage;
  gHostShowMessage := TestShowMessage;
end;


function SelfTestActive: Boolean;
begin
  Result := (gSelfTest <> nil) and (gSelfTest.fState <> tsDone);
end;


procedure SelfTestFrame;
begin
  if gSelfTest <> nil then
    gSelfTest.Frame;
end;


// Checksum of the game in progress: random numbers, units and their health, houses and their stock.
// Types go in by name, because a new unit type renumbers the ones after it and two builds should stay comparable
function GameChecksum: Cardinal;
var
  state: TKMemoryStreamBinary;

  procedure AddUnits(aUnits: TKMUnitsCollection);
  var
    I: Integer;
  begin
    for I := 0 to aUnits.Count - 1 do
    begin
      state.WriteANSI(GetEnumName(TypeInfo(TKMUnitType), Ord(aUnits[I].UnitType)));
      state.Write(aUnits[I].UID);
      state.Write(aUnits[I].PositionF);
      state.Write(aUnits[I].CurrentHitPoints);
      state.Write(aUnits[I].Condition);
    end;
  end;

  procedure AddHouses(aHouses: TKMHousesCollection);
  var
    I: Integer;
    W: TKMWareType;
  begin
    for I := 0 to aHouses.Count - 1 do
    begin
      state.WriteANSI(GetEnumName(TypeInfo(TKMHouseType), Ord(aHouses[I].HouseType)));
      state.Write(aHouses[I].UID);
      state.Write(aHouses[I].Position);
      state.Write(aHouses[I].BuildingProgress);
      state.Write(aHouses[I].GetHealth);
      for W := WARE_MIN to WARE_MAX do
      begin
        state.Write(aHouses[I].CheckWareIn(W));
        state.Write(aHouses[I].CheckWareOut(W));
      end;
    end;
  end;

var
  I: Integer;
begin
  state := TKMemoryStreamBinary.Create;
  try
    state.Write(GetKaMSeed);
    AddUnits(gHands.PlayerAnimals.Units);
    for I := 0 to gHands.Count - 1 do
    begin
      AddUnits(gHands[I].Units);
      AddHouses(gHands[I].Houses);
    end;
    Result := Adler32CRC(state);
  finally
    state.Free;
  end;
end;


{ TKMSelfTest }
constructor TKMSelfTest.Create(const aMode: string);
begin
  inherited Create;
  fMode := LowerCase(aMode);
  fTicksPerItem := IfThen(StartsStr('long:', fMode), TICKS_PER_LONG_ITEM, TICKS_PER_ITEM);
  fResults := TStringList.Create;
  // Same game on every run: compare 'seed' and 'state' in the results of two builds to see if a change altered the simulation
  CUSTOM_SEED_VALUE := 1;
  DBG_SIMPLE_TICK_RATE := True; // DoGameTick is one tick, however long the mission took to load
  fState := tsScanCampaigns;
  Report('KAMTEST BEGIN mode=' + fMode);
  // Rescan campaigns and wait for the scanner thread
  gGameApp.Campaigns.Refresh(nil, nil, CampaignsScanned);
end;


destructor TKMSelfTest.Destroy;
begin
  fResults.Free;
  inherited;
end;


procedure TKMSelfTest.Report(const aText: string);
begin
  ALog(aText);
  fResults.Add(aText);
end;


procedure TKMSelfTest.CampaignsScanned(Sender: TObject);
begin
  fScanDone := True;
end;


procedure TKMSelfTest.AddCampaignItems(aAllMissions: Boolean);
var
  I, K, cnt: Integer;
  C: TKMCampaign;
begin
  for I := 0 to gGameApp.Campaigns.Count - 1 do
  begin
    C := gGameApp.Campaigns[I];
    cnt := IfThen(aAllMissions, C.Spec.MissionsCount, Min(1, C.Spec.MissionsCount));
    for K := 0 to cnt - 1 do
    begin
      SetLength(fItems, Length(fItems) + 1);
      with fItems[High(fItems)] do
      begin
        Kind := tkCampaign;
        CampaignId := string(C.Spec.IdStr);
        MissionIndex := K;
        Name := Format('campaign %s mission %d', [CampaignId, K + 1]);
      end;
    end;
  end;
end;


procedure TKMSelfTest.AddMapItems(const aFolder: string);
var
  sr: TSearchRec;
  dir: string;
begin
  dir := ExeDir + aFolder + PathDelim;
  if FindFirst(dir + '*', faDirectory, sr) = 0 then
  try
    repeat
      if (sr.Name = '.') or (sr.Name = '..') or (sr.Attr and faDirectory = 0) then Continue;
      if FileExists(dir + sr.Name + PathDelim + sr.Name + '.dat') then
      begin
        SetLength(fItems, Length(fItems) + 1);
        with fItems[High(fItems)] do
        begin
          Kind := tkMap;
          Path := dir + sr.Name + PathDelim + sr.Name + '.dat';
          Name := aFolder + '/' + sr.Name;
        end;
      end;
    until FindNext(sr) <> 0;
  finally
    FindClose(sr);
  end;
end;


procedure TKMSelfTest.AddSiegeItems;
var
  I: Integer;
begin
  for I := Low(SIEGE_TESTS) to High(SIEGE_TESTS) do
  begin
    SetLength(fItems, Length(fItems) + 1);
    with fItems[High(fItems)] do
    begin
      Kind := tkSiege;
      MissionIndex := I;
      Name := 'siege ' + SIEGE_TESTS[I];
    end;
  end;
end;


procedure TKMSelfTest.AddOtherItems(const aPrefix: string);
var
  I: Integer;
begin
  for I := 0 to High(gOtherTests) do
    if StartsStr(aPrefix, gOtherTests[I].Name) and not StartsStr('scene', gOtherTests[I].Name) then
    begin
      SetLength(fItems, Length(fItems) + 1);
      fItems[High(fItems)] := gOtherTests[I];
    end;
end;


// Fails a siege or other test
procedure Check(aOk: Boolean; const aText: string; const aArgs: array of const);
begin
  if not aOk then
    raise ESiegeTest.CreateFmt(aText, aArgs);
end;


procedure TKMSelfTest.Measure(const aText: string; const aArgs: array of const);
begin
  fMeasured := fMeasured + '; ' + Format(aText, aArgs);
end;


// The siege tests play their games within one frame, but draw a picture now and then
procedure TKMSelfTest.Play(aTicks: Integer);
var
  I: Integer;
begin
  for I := 1 to aTicks do
  begin
    Check(gGame <> nil, 'the game ended after %d ticks', [fTicksDone]);
    if gGame.IsPaused then // Victory or defeat stop the clock. The test goes on
      gGame.IsPaused := False;
    gGameApp.DoGameTick;
    Inc(fTicksDone);
    if fTicksDone mod TICKS_PER_FRAME = 0 then
      gGameApp.Render;
    Check(fError = '', '%s', [fError]);
    Check(GetTickCount64 - fItemStart < MAX_ITEM_TIME_MS, 'timeout after %d ticks', [fTicksDone]);
  end;
end;


// Starts a small mission on an empty map: a map of its own, or in the place of a mission of The Shattered Kingdom,
// because the campaign decides if there are siege weapons
procedure StartMission(aNumber: Integer; const aCommands, aScript: string; aMapSize: Integer = 64);
var
  path: string;

  procedure Write(const aExt, aText: string);
  var
    lines: TStringList;
  begin
    lines := TStringList.Create;
    try
      lines.Text := aText;
      lines.SaveToFile(ExeDir + path + aExt);
    finally
      lines.Free;
    end;
  end;

begin
  path := SAVES_FOLDER_NAME + PathDelim + SIEGE_SAVE + PathDelim + 'mission' + IntToStr(aMapSize);
  if not FileExists(ExeDir + path + '.map') then
  begin
    gGameApp.NewGameMapEditor('', aMapSize, aMapSize);
    gTerrain.SaveToFile(UnicodeString(ExeDir + path + '.map'));
  end;
  Write('.dat', '!SET_MAX_PLAYER 2'#10'!SET_HUMAN_PLAYER 0'#10 +
                '!SET_CURR_PLAYER 0'#10'!ENABLE_PLAYER 0'#10'!SET_USER_PLAYER'#10'!CENTER_SCREEN 32 32'#10'!CLEAR_UP 255'#10 + aCommands + #10 +
                '!SET_CURR_PLAYER 1'#10'!ENABLE_PLAYER 1'#10 +
                IfThen(Pos('!SET_ADVANCED_AI_PLAYER', aCommands) = 0, '!SET_AI_PLAYER'#10) + '!CENTER_SCREEN 32 32'#10'!CLEAR_UP 255');
  Write('.script', 'procedure OnMissionStart;'#10'begin'#10 + aScript + #10'end;');

  if aNumber = NO_CAMPAIGN then
    gGameApp.NewGameSingleMap(UnicodeString(ExeDir + path + '.dat'), 'siege')
  else
    gGameApp.NewGameRestartLast('siege', UnicodeString(path + '.dat'), '', gmCampaign, gGameApp.Campaigns.CampaignById('TSK').Spec.CampaignId,
                                aNumber - 1, 0, NO_OVERWRITE_COLOR);
end;


// A mission with siege weapons where nobody does anything on his own
procedure StartArena(aNumber: Integer = SIEGE_MISSION; aMapSize: Integer = 64);
var
  I: Integer;
begin
  StartMission(aNumber, '', '', aMapSize);
  Check((gGame <> nil) and (gHands.Count = 2), 'the arena does not start', []);
  // The AI would answer every shot. And one without a town does not continue in the same way after loading a save
  for I := 0 to gHands.Count - 1 do
    gHands[I].HandType := hndHuman;
end;


const
  ARENA_STOCK = 100; // Timber and iron, this much of each


// Siege workshop of the first player with all it needs: a store with timber and iron, a road, serfs and a carpenter
function AddWorkshop: TKMHouse;
var
  I: Integer;
  store: TKMHouse;
begin
  Result := gHands[0].AddHouse(htSiegeWorkshop, 24, 20, False);
  store := gHands[0].AddHouse(htStore, 16, 20, False);
  store.WareAddToIn(wtTimber, ARENA_STOCK);
  store.WareAddToIn(wtIron, ARENA_STOCK);
  for I := 12 to 28 do
    gHands[0].AddRoad(KMPoint(I, 21));
  for I := 1 to 3 do
    gHands[0].AddUnit(utSerf, KMPoint(18 + I, 21));
  gHands[0].AddUnit(utCarpenter, KMPoint(24, 22));
end;


// All of a ware that the player has, in houses and on the backs of serfs
function CountWare(aHand: TKMHand; aWare: TKMWareType): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to aHand.Houses.Count - 1 do
    Inc(Result, aHand.Houses[I].CheckWareIn(aWare) + aHand.Houses[I].CheckWareOut(aWare));
  for I := 0 to aHand.Units.Count - 1 do
    if (aHand.Units[I] is TKMUnitSerf) and (TKMUnitSerf(aHand.Units[I]).Carry = aWare) then
      Inc(Result);
end;


function CountUnits(aHand: TKMHand; aType: TKMUnitType): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to aHand.Units.Count - 1 do
    if (aHand.Units[I].UnitType = aType) and not aHand.Units[I].IsDeadOrDying then
      Inc(Result);
end;


function FindUnit(aHand: TKMHand; aType: TKMUnitType): TKMUnitWarrior;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to aHand.Units.Count - 1 do
    if (aHand.Units[I].UnitType = aType) and not aHand.Units[I].IsDeadOrDying then
      Exit(TKMUnitWarrior(aHand.Units[I]));
end;


// A machine that has fired in this tick
function FindShooter(aHand: TKMHand): TKMUnitWarrior;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to aHand.Units.Count - 1 do
    if (aHand.Units[I].UnitType in UNITS_SIEGE) and (TKMUnitWarrior(aHand.Units[I]).LastShootTime = gGame.Params.Tick) then
      Exit(TKMUnitWarrior(aHand.Units[I]));
end;


function MachineName(aType: TKMUnitType): string;
begin
  Result := IfThen(aType = utCatapult, 'catapult', 'ballista');
end;


// Waits until a machine is at the flag of its workshop
procedure TKMSelfTest.WaitAtFlag(aMachine: TKMUnitWarrior; const aFlag: TKMPoint);
const
  MAX_TICKS = 1500;
  MAX_DISTANCE = 3; // Where one of them stands already, the next one stops nearby
var
  start: Integer;
begin
  start := fTicksDone;
  while KMLength(aMachine.Position, aFlag) > MAX_DISTANCE do
  begin
    Check(fTicksDone - start < MAX_TICKS, 'the %s stays at %s, the flag is at %s',
          [MachineName(aMachine.UnitType), aMachine.Position.ToString, aFlag.ToString]);
    Play(1);
  end;
end;


// The workshop makes what the player orders, for 5 timber and 5 iron each, and the machines go to the flag.
// Where siege weapons are not allowed it does nothing, because many maps have such a house for decoration
procedure TKMSelfTest.SiegeWorkshop;
const
  FLAG: TKMPoint = (X: 38; Y: 34);
  MAX_TICKS_PRODUCTION = 5000;
var
  I, start, timber, iron: Integer;
  workshop: TKMHouse;
  machine: TKMUnitWarrior;
begin
  StartArena(NO_CAMPAIGN);
  gHands[0].Locks.HouseLock[htSiegeWorkshop] := hlGranted; // Like The Cruel King 9
  workshop := AddWorkshop;
  gGame.GameInputProcess.CmdHouse(gicHouseOrderProduct, workshop, 1, 1);
  gGame.GameInputProcess.CmdHouse(gicHouseSiegeWorkshopRally, workshop, FLAG);
  Play(1500);
  Check((workshop.CheckWareIn(wtTimber) = MAX_WARES_IN_HOUSE) and (workshop.CheckWareIn(wtIron) = MAX_WARES_IN_HOUSE),
        '%d timber and %d iron in the workshop, should be %d of each', [workshop.CheckWareIn(wtTimber), workshop.CheckWareIn(wtIron), MAX_WARES_IN_HOUSE]);
  Check((CountWare(gHands[0], wtTimber) = ARENA_STOCK) and (CountWare(gHands[0], wtIron) = ARENA_STOCK), 'the workshop works where it is not allowed', []);
  Check(not TKMHouseSiegeWorkshop(workshop).IsFlagPointSet, 'the workshop has a flag where it is not allowed', []);

  StartArena;
  workshop := AddWorkshop;
  TKMHouseSiegeWorkshop(workshop).FlagPoint := FLAG;
  Play(1500);
  Check((CountWare(gHands[0], wtTimber) = ARENA_STOCK) and (CountWare(gHands[0], wtIron) = ARENA_STOCK), 'the workshop works without an order', []);

  for I := Low(SIEGE_WORKSHOP_ORDER) to High(SIEGE_WORKSHOP_ORDER) do
  begin
    timber := CountWare(gHands[0], wtTimber);
    iron := CountWare(gHands[0], wtIron);
    start := fTicksDone;
    gGame.GameInputProcess.CmdHouse(gicHouseOrderProduct, workshop, I, 1);
    repeat
      Check(fTicksDone - start < MAX_TICKS_PRODUCTION, 'no %s %d ticks after the order; %d timber and %d iron in the workshop, order %d',
            [MachineName(SIEGE_WORKSHOP_ORDER[I]), fTicksDone - start, workshop.CheckWareIn(wtTimber), workshop.CheckWareIn(wtIron), workshop.WareOrder[I]]);
      Play(1);
      machine := FindUnit(gHands[0], SIEGE_WORKSHOP_ORDER[I]);
    until machine <> nil;
    Measure('%s after %d ticks', [MachineName(SIEGE_WORKSHOP_ORDER[I]), fTicksDone - start]);

    Play(1000); // Time to do more than was ordered
    Dec(timber, CountWare(gHands[0], wtTimber));
    Dec(iron, CountWare(gHands[0], wtIron));
    Measure('took %d timber and %d iron', [timber, iron]);
    Check((timber = SIEGE_MACHINE_COST) and (iron = SIEGE_MACHINE_COST), 'wrong cost', []);
  end;

  for I := Low(SIEGE_WORKSHOP_ORDER) to High(SIEGE_WORKSHOP_ORDER) do
  begin
    Check(CountUnits(gHands[0], SIEGE_WORKSHOP_ORDER[I]) = 1, '%d of the %s, 1 was ordered',
          [CountUnits(gHands[0], SIEGE_WORKSHOP_ORDER[I]), MachineName(SIEGE_WORKSHOP_ORDER[I])]);
    WaitAtFlag(FindUnit(gHands[0], SIEGE_WORKSHOP_ORDER[I]), FLAG);
  end;
  Measure('both at the flag', []);
end;


// A machine also goes to the flag when somebody stands in front of the door and it has to leave the workshop to the left or to the right
procedure TKMSelfTest.SiegeFlag;
const
  FLAG: TKMPoint = (X: 34; Y: 34);
var
  toLeft: Boolean;
  workshop: TKMHouse;
  door: TKMPoint;
begin
  for toLeft := False to True do
  begin
    StartArena;
    workshop := gHands[0].AddHouse(htSiegeWorkshop, 24, 20, False);
    TKMHouseSiegeWorkshop(workshop).FlagPoint := FLAG;
    door := workshop.PointBelowEntrance;
    gHands[0].AddUnitGroup(utMilitia, door, dirS, 1, 1);
    gHands[0].AddUnitGroup(utMilitia, KMPoint(door.X + IfThen(toLeft, 1, -1), door.Y), dirS, 1, 1);
    TKMHouseSiegeWorkshop(workshop).ReleaseMachine(utCatapult);
    WaitAtFlag(FindUnit(gHands[0], utCatapult), FLAG);
    Measure('left the workshop to the %s and went to the flag', [IfThen(toLeft, 'left', 'right')]);
  end;
end;


// What a machine does to a store or to a group of soldiers who stand still, over time
procedure TKMSelfTest.SiegeDamage(aType: TKMUnitType; aOnHouse: Boolean);
const
  TICKS = 1800; // 3 min of game time
  STEP = 300;
  SOLDIERS = 16;
  // Docs/siege-weapons.md
  PROJECTILES: array [utCatapult..utBallista] of Integer = (3, 1);
  HOUSE_DAMAGE: array [utCatapult..utBallista] of Integer = (4, 6);
  TICKS_PER_SHOT_MIN = 59;
  TICKS_PER_SHOT_MAX = 64;
var
  I, shots, hits, hitsOfShot, bestShot, gapMin, gapMax, before, damage, killed: Integer;
  lastShot: Cardinal;
  machine: TKMUnitWarrior;
  house: TKMHouse;
  series: string;

  // Hit points that the target has left
  function Left: Integer;
  var
    N: Integer;
  begin
    if aOnHouse then
      Exit(house.GetHealth);
    Result := 0;
    for N := 0 to gHands[1].Units.Count - 1 do
      if not gHands[1].Units[N].IsDeadOrDying then
        Inc(Result, gHands[1].Units[N].CurrentHitPoints);
  end;

begin
  StartArena;
  machine := gHands[0].AddUnitGroup(aType, KMPoint(20, 20), dirE, 1, 1).Members[0];
  house := nil;
  if aOnHouse then
  begin
    house := gHands[1].AddHouse(htStore, 28, 21, False);
    TKMUnitGroup(machine.Group).OrderAttackHouse(house, True);
  end
  else
    TKMUnitGroup(machine.Group).OrderAttackUnit(gHands[1].AddUnitGroup(utSwordFighter, KMPoint(28, 20), dirW, 4, SOLDIERS).FlagBearer, True);

  shots := 0;
  hits := 0;
  hitsOfShot := 0;
  bestShot := 0;
  gapMin := MaxInt;
  gapMax := 0;
  lastShot := 0;
  killed := 0;
  series := '';
  for I := 1 to TICKS do
  begin
    before := Left;
    Play(1);
    damage := Max(before - Left, 0); // Soldiers recover slowly

    if machine.LastShootTime <> lastShot then
    begin
      if shots > 0 then
      begin
        gapMin := Min(gapMin, machine.LastShootTime - lastShot);
        gapMax := Max(gapMax, machine.LastShootTime - lastShot);
      end;
      lastShot := machine.LastShootTime;
      Inc(shots);
      hitsOfShot := 0;
    end;

    if aOnHouse then
    begin
      Check(damage mod HOUSE_DAMAGE[aType] = 0, '%d damage to the house at once, not %d per hit', [damage, HOUSE_DAMAGE[aType]]);
      damage := damage div HOUSE_DAMAGE[aType];
    end
    else
      killed := SOLDIERS - CountUnits(gHands[1], utSwordFighter);

    Inc(hits, damage);
    Inc(hitsOfShot, damage);
    bestShot := Max(bestShot, hitsOfShot);

    if I mod STEP = 0 then
      if aOnHouse then
        series := series + ' ' + IntToStr(house.MaxHealth - Left)
      else
        series := series + ' ' + IntToStr(killed);
  end;

  Measure('%d shots in %d ticks, one every %d to %d', [shots, TICKS, gapMin, gapMax]);
  if aOnHouse then
    Measure('%d hits of %d, at most %d per shot; damage to a store of %d every %d ticks:%s',
            [hits, HOUSE_DAMAGE[aType], bestShot, house.MaxHealth, STEP, series])
  else
    Measure('%d hit points, at most %d per shot; killed of %d sword fighters with %d hit points every %d ticks:%s',
            [hits, bestShot, SOLDIERS, gRes.Units[utSwordFighter].HitPoints, STEP, series]);

  Check((gapMin >= TICKS_PER_SHOT_MIN) and (gapMax <= TICKS_PER_SHOT_MAX), 'should shoot every %d to %d ticks', [TICKS_PER_SHOT_MIN, TICKS_PER_SHOT_MAX]);
  Check(hits > 0, 'no damage', []);
  if aOnHouse then
    Check(bestShot = PROJECTILES[aType], 'a shot should hit the house up to %d times', [PROJECTILES[aType]])
  else
  if aType = utCatapult then
    Check(bestShot > 1, '%d rocks should hit twice at least once in %d shots', [PROJECTILES[aType], shots])
  else
    Check(hits = killed * gRes.Units[utSwordFighter].HitPoints, 'a bolt should kill what it hits, not wound it', []);
end;


// Ordered to attack a house right next to it, a machine goes away from it first. Between two houses no single step leads farther away
procedure TKMSelfTest.SiegeNextToHouse;
const
  MAX_TICKS = 400; // It was 85 to 125
var
  start: Integer;
  inGap: Boolean;
  UT: TKMUnitType;
  machine: TKMUnitWarrior;
  house: TKMHouse;
begin
  for UT := utCatapult to utBallista do
    for inGap := False to True do
    begin
      StartArena;
      house := gHands[1].AddHouse(htStore, 34, 32, True);
      if inGap then
        gHands[0].AddHouse(htStore, 38, 32, True);
      machine := gHands[0].AddUnitGroup(UT, KMPoint(36, 31), dirW, 1, 1).Members[0];
      TKMUnitGroup(machine.Group).OrderAttackHouse(house, True);
      start := fTicksDone;
      repeat
        Check(fTicksDone - start < MAX_TICKS, 'the %s %s does not shoot in %d ticks', [MachineName(UT), IfThen(inGap, 'between two stores', 'next to a store'), MAX_TICKS]);
        Play(1);
      until FindShooter(gHands[0]) <> nil;
      Measure('%s %s shoots after %d ticks from %s', [MachineName(UT), IfThen(inGap, 'between two stores', 'next to a store'), fTicksDone - start, machine.Position.ToString]);
    end;
end;


// A soldier next to a machine destroys it and the machine cannot do anything about it
procedure TKMSelfTest.SiegeMelee;
const
  MAX_TICKS = 3000; // It was 22 to 562 with 10 random seeds
var
  start: Integer;
  UT: TKMUnitType;
  machine, soldier: TKMUnitWarrior;
begin
  for UT := utCatapult to utBallista do
  begin
    StartArena;
    machine := gHands[0].AddUnitGroup(UT, KMPoint(20, 20), dirE, 1, 1).Members[0];
    soldier := gHands[1].AddUnitGroup(utMilitia, KMPoint(21, 20), dirW, 1, 1).Members[0];
    TKMUnitGroup(soldier.Group).OrderAttackUnit(machine, True);
    start := fTicksDone;
    repeat
      Check(fTicksDone - start < MAX_TICKS, 'one militia did not destroy the %s in %d ticks', [MachineName(UT), MAX_TICKS]);
      Play(1);
      Check(not soldier.IsDeadOrDying and (soldier.CurrentHitPoints = soldier.HitPointsMax), 'the %s hurt the militia next to it', [MachineName(UT)]);
    until machine.IsDeadOrDying;
    Measure('one militia destroyed the %s in %d ticks', [MachineName(UT), fTicksDone - start]);
  end;
end;


// Machines do not get hungry in the time in which a soldier starves
procedure TKMSelfTest.SiegeHunger;
const
  TICKS = 28000; // Without food nobody lives longer than UNIT_MAX_CONDITION, 27000 ticks
  STEP = 100;
var
  I, starved: Integer;
  UT: TKMUnitType;
  workshop: TKMHouse;
  U: TKMUnit;
begin
  StartArena;
  workshop := gHands[0].AddHouse(htSiegeWorkshop, 24, 20, False);
  for UT := utCatapult to utBallista do
  begin
    TKMHouseSiegeWorkshop(workshop).ReleaseMachine(UT);
    gHands[0].AddUnitGroup(UT, KMPoint(40, 20 + 10 * Ord(UT = utBallista)), dirE, 1, 1);
  end;
  gHands[0].AddUnitGroup(utMilitia, KMPoint(40, 50), dirE, 3, 3);

  starved := 0;
  while fTicksDone < TICKS do
  begin
    Play(STEP);
    if (starved = 0) and (CountUnits(gHands[0], utMilitia) = 0) then
      starved := fTicksDone;
    for I := 0 to gHands[0].Units.Count - 1 do
    begin
      U := gHands[0].Units[I];
      Check(not (U.UnitType in UNITS_SIEGE) or not (U.IsHungry or (U.Thought in [thEat, thDeath])), 'a %s is hungry after %d ticks',
            [MachineName(U.UnitType), fTicksDone]);
    end;
  end;
  Measure('%d machines not hungry after %d ticks', [CountUnits(gHands[0], utCatapult) + CountUnits(gHands[0], utBallista), fTicksDone]);
  Measure('the militia starved after %d', [starved]);
  Check((CountUnits(gHands[0], utCatapult) = 2) and (CountUnits(gHands[0], utBallista) = 2), 'machines disappeared', []);
  Check(starved > 0, 'the militia should have starved', []);
end;


// Checksum of the complete savegame. It starts with a picture of the minimap, which is not redrawn in every tick
function WholeSaveChecksum: Cardinal;
begin
  gGame.ActiveInterface.Minimap.Update;
  Result := gGame.GetCurrectTickSaveCRC;
end;


procedure LoadSave(const aName: string);
begin
  CUSTOM_SEED_VALUE := 0; // It would replace the seed in the save
  try
    gGameApp.NewGameSingleSave(UnicodeString(aName));
  finally
    CUSTOM_SEED_VALUE := 1;
  end;
  Check(gGame <> nil, 'the save does not load: %s', [gSelfTest.fError]);
end;


procedure StartReplay(const aName: string);
begin
  gGameApp.NewGameReplay(UnicodeString(ExeDir + SAVES_FOLDER_NAME + PathDelim + aName + PathDelim + aName + EXT_SAVE_BASE_DOT));
  Check(gGame <> nil, 'the replay does not start: %s', [gSelfTest.fError]);
end;


// Saved while the workshop builds, machines stand on the map and shots are in the air: the loaded game goes on exactly like the one that was not loaded
procedure TKMSelfTest.SiegeSaveLoad;
const
  MAX_TICKS = 3000;
  TICKS_AFTER = 2000; // The workshop finishes a machine and starts the next one, the machines outside destroy the store

  // Has a machine of this type fired just now? Over 8 tiles a shot takes about 10 ticks
  function InTheAir(aType: TKMUnitType): Boolean;
  var
    N: Integer;
    U: TKMUnit;
  begin
    Result := False;
    for N := 0 to gHands[0].Units.Count - 1 do
    begin
      U := gHands[0].Units[N];
      Result := Result or ((U.UnitType = aType) and InRange(Integer(gGame.Params.Tick - TKMUnitWarrior(U).LastShootTime), 1, 7));
    end;
  end;

var
  I, savedAt: Integer;
  workshop, target: TKMHouse;
  UT: TKMUnitType;
  played: array [0..TICKS_AFTER] of Cardinal;
  whole: Cardinal;
begin
  StartArena;
  workshop := AddWorkshop;
  for I := Low(SIEGE_WORKSHOP_ORDER) to High(SIEGE_WORKSHOP_ORDER) do
    gGame.GameInputProcess.CmdHouse(gicHouseOrderProduct, workshop, I, 5);
  repeat
    Check(fTicksDone < MAX_TICKS, 'the workshop does not work', []);
    Play(1);
  until workshop.GetState = hstWork;

  target := gHands[1].AddHouse(htStore, 48, 41, False);
  for UT := utCatapult to utBallista do
    gHands[0].AddUnitGroup(UT, KMPoint(40, 38 + 4 * Ord(UT = utBallista)), dirE, 1, 3).OrderAttackHouse(target, True);
  repeat
    Check(fTicksDone < MAX_TICKS, 'no rock and bolt in the air while the workshop works', []);
    Play(1);
  until (workshop.GetState = hstWork) and InTheAir(utCatapult) and InTheAir(utBallista);
  savedAt := gGame.Params.Tick;
  gGame.SaveAndWait(SIEGE_SAVE);

  for I := 0 to TICKS_AFTER do
  begin
    played[I] := GameChecksum;
    Play(1);
  end;
  whole := WholeSaveChecksum;

  LoadSave(SIEGE_SAVE);
  Check(Integer(gGame.Params.Tick) = savedAt, 'saved at tick %d, loaded at tick %d', [savedAt, gGame.Params.Tick]);
  for I := 0 to TICKS_AFTER do
  begin
    Check(played[I] = GameChecksum, 'saved at tick %d, other game %d ticks after loading', [savedAt, I]);
    Play(1);
  end;
  Check(whole = WholeSaveChecksum, 'saved at tick %d, units and houses are the same %d ticks after loading, something else in the save is not',
        [savedAt, TICKS_AFTER]);
  Measure('saved at tick %d, same game for %d ticks after loading, then %d catapults, %d ballistas and %s store', [savedAt, TICKS_AFTER,
          CountUnits(gHands[0], utCatapult), CountUnits(gHands[0], utBallista), IfThen(gHands[1].Stats.GetHouseQty(htStore) = 0, 'no', 'a')]);
end;


// The replay of a game with orders to the workshop, its flag and the machines goes exactly like the game
procedure TKMSelfTest.SiegeReplay;
const
  FLAG: TKMPoint = (X: 34; Y: 34);
  TICK_ORDERS = 20;
  TICKS = 2000;
var
  I, K: Integer;
  played: array [0..TICKS] of Cardinal;
begin
  // A replay starts from the mission, so all of it has to be in there: a workshop with wares and a carpenter, both machines, a store of the enemy
  StartMission(SIEGE_MISSION, '!SET_HOUSE 23 23 19 !ADD_WARE_TO_LAST 2 5 !ADD_WARE_TO_LAST 6 5 !SET_UNIT 5 23 21 ' +
               '!SET_GROUP 28 39 37 2 1 3 !SET_GROUP 29 39 41 2 1 3 !SET_CURR_PLAYER 1 !SET_HOUSE 11 47 40 !SET_CURR_PLAYER 0', '');
  Check(gGame <> nil, 'the mission does not start: %s', [fError]);
  for I := 0 to TICKS do
  begin
    if I = TICK_ORDERS then
    begin
      gGame.GameInputProcess.CmdHouse(gicHouseSiegeWorkshopRally, gHands[0].Houses[0], FLAG);
      gGame.GameInputProcess.CmdHouse(gicHouseOrderProduct, gHands[0].Houses[0], 1, 1);
      for K := 0 to gHands[0].UnitGroups.Count - 1 do
        gGame.GameInputProcess.CmdArmy(gicArmyAttackHouse, gHands[0].UnitGroups[K], gHands[1].Houses[0]);
    end;
    played[I] := GameChecksum;
    Play(1);
  end;
  Check((CountUnits(gHands[0], utCatapult) = 4) and (gHands[1].Stats.GetHouseQty(htStore) = 0), 'the orders were not carried out: %d catapults, %d stores',
        [CountUnits(gHands[0], utCatapult), gHands[1].Stats.GetHouseQty(htStore)]);
  gGame.SaveAndWait(SIEGE_SAVE);

  StartReplay(SIEGE_SAVE);
  for I := 0 to TICKS do
  begin
    Check(played[I] = GameChecksum, 'the replay is different after %d ticks', [I]);
    Play(1);
  end;
  Measure('the same for %d ticks, in which a catapult was built and a store destroyed', [TICKS]);
end;


// Where the original game had siege weapons, for everybody in the mission
function SiegeWeaponsIn(const aItem: TKMTestItem): Boolean;
begin
  Result := (aItem.CampaignId = 'TSK') and InRange(aItem.MissionIndex + 1, 11, 20);
end;


// The iron smithy brings the workshop in The Shattered Kingdom 11 to 20 and not before. Such a mission can block it, but no other one can grant it.
// The other campaigns and the maps: FinishItem checks SiegeWeaponsIn for every item of the usual test
procedure TKMSelfTest.SiegeAvailability;

  // The first player after an iron smithy, in a mission where these commands or this script set this permission for the workshop
  procedure CheckMission(aNumber: Integer; const aCommands, aScript: string; aLock: TKMHandHouseLock; aAllowed: Boolean);
  var
    what: string;
  begin
    what := Format('%s with "%s%s"', [IfThen(aNumber = NO_CAMPAIGN, 'a map', 'TSK ' + IntToStr(aNumber)), aCommands, aScript]);
    StartMission(aNumber, aCommands, aScript);
    Check(gGame <> nil, '%s does not start: %s', [what, fError]);
    Check(gHands[0].Locks.HouseLock[htSiegeWorkshop] = aLock, '%s: the permission is %d, not %d', [what, Ord(gHands[0].Locks.HouseLock[htSiegeWorkshop]), Ord(aLock)]);
    gHands[0].Locks.HouseCreated(htIronSmithy);
    Check(gHands[0].Locks.HouseCanBuild(htSiegeWorkshop) = aAllowed, '%s: the workshop should %sbe allowed', [what, IfThen(aAllowed, '', 'not ')]);
    Check(gHands[0].Locks.SiegeAllowed = aAllowed, '%s: the house and the orders do not agree', [what]);
  end;

var
  I, K: Integer;
  smithy: Boolean;
begin
  for K := 1 to 20 do
  begin
    gGameApp.NewGameCampaignMap('TSK', K - 1);
    Check(gGame <> nil, 'TSK %d does not start: %s', [K, fError]);
    for I := 0 to gHands.Count - 1 do
    begin
      smithy := gHands[I].Stats.GetHouseQty(htIronSmithy) > 0;
      Check(gHands[I].Locks.HouseCanBuild(htSiegeWorkshop) = (smithy and (K >= 11)), 'TSK %d, player %d, iron smithy %s: wrong',
            [K, I, BoolToStr(smithy, 'yes', 'no')]);
      gHands[I].Locks.HouseCreated(htIronSmithy);
      Check(gHands[I].Locks.HouseCanBuild(htSiegeWorkshop) = (K >= 11), 'TSK %d, player %d, after an iron smithy: wrong', [K, I]);
    end;
  end;

  CheckMission(NO_CAMPAIGN, '', '', hlDefault, False);
  CheckMission(NO_CAMPAIGN, '!RELEASE_ALL_HOUSES', '', hlGranted, False);
  CheckMission(NO_CAMPAIGN, '!RELEASE_HOUSE 23', '', hlGranted, False);
  CheckMission(NO_CAMPAIGN, '', 'Actions.PlayerHouseTypeLock(0, htSiegeWorkshop, hlGranted);', hlGranted, False);
  CheckMission(NO_CAMPAIGN, '', 'Actions.HouseUnlock(0, 23);', hlGranted, False);
  CheckMission(SIEGE_MISSION - 1, '!RELEASE_HOUSE 23', '', hlGranted, False);
  CheckMission(SIEGE_MISSION, '', '', hlDefault, True);
  CheckMission(SIEGE_MISSION, '!BLOCK_HOUSE 23', '', hlBlocked, False);
  // The scripts of these missions block every house and forget to allow the workshop again, see TKMScriptActions.HouseAllow
  CheckMission(SIEGE_MISSION, '', 'Actions.HouseUnlock(0, 23); Actions.HouseAllow(0, 23, False);', hlGranted, True);
  Measure('20 missions of TSK and 9 other ones as designed', []);
end;


// The number of a unit type in a script means the same unit as before the machines, and their names work in both directions.
// Every wolf stands for one thing that is right
procedure TKMSelfTest.SiegeScripts;
const
  WOLVES = 6;
  SCRIPT = 'Actions.GiveAnimalEx(30, 40, 10);'#10 + // The number of the wolf, in CiW 1x1 and three other maps
           'Actions.GiveGroupEx(0, utCatapult, 20, 20, dirE, 2, 2);'#10 +
           'if States.UnitTypeEx(States.ClosestUnitEx(0, 20, 20, utCatapult)) = utCatapult then Actions.GiveAnimalEx(utWolf, 42, 10);'#10 +
           'if States.UnitTypeEx(States.UnitAt(40, 10)) = utWolf then Actions.GiveAnimalEx(utWolf, 44, 10);'#10 +
           'if States.StatUnitMultipleTypesCountEx(0, [utCatapult, utBallista]) = 2 then Actions.GiveAnimalEx(utWolf, 46, 10);'#10 +
           'if States.StatUnitMultipleTypesCountEx(0, [utVagabond, utWolf, utDuck]) = 0 then Actions.GiveAnimalEx(utWolf, 48, 10);'#10 +
           'end;'#10 +
           'procedure OnUnitAfterDiedEx(aUnitType: TKMUnitType; aOwner, aX, aY: Integer);'#10 +
           'begin'#10 +
           'if aUnitType = utCatapult then Actions.GiveAnimalEx(utWolf, 50, 10);';
var
  I, count: Integer;
begin
  StartMission(NO_CAMPAIGN, '', SCRIPT);
  Check((gGame <> nil) and (fError = ''), 'the mission does not start: %s', [fError]);
  FindUnit(gHands[0], utCatapult).Kill(HAND_NONE, True, False);
  Play(100);
  count := 0;
  for I := 0 to gHands.PlayerAnimals.Units.Count - 1 do
    Inc(count, Ord(gHands.PlayerAnimals.Units[I].UnitType = utWolf));
  Check((count = WOLVES) and (gHands.PlayerAnimals.Units.Count = WOLVES), '%d wolves of %d animals, should be %d', [count, gHands.PlayerAnimals.Units.Count, WOLVES]);
  Measure('%d things as before the machines', [count]);
end;


// The map editor draws the range of towers, machines and defence positions, and a tap on a workshop does not swallow the next one on the sidebar
procedure TKMSelfTest.SiegeMapEditor;
const
  PLACE: TKMPoint = (X: 30; Y: 30);
  SIDEBAR_Y = 100;
var
  house: TKMPoint;
begin
  gGameApp.NewGameMapEditor('', 64, 64);
  Check(gGame <> nil, 'the map editor does not start: %s', [fError]);
  gHands[0].AddHouse(htSiegeWorkshop, PLACE.X, PLACE.Y, True);
  gHands[0].AddHouse(htWatchTower, PLACE.X + 5, PLACE.Y, True);
  gHands[0].AddUnitGroup(utCatapult, KMPoint(PLACE.X, PLACE.Y + 4), dirN, 1, 1);
  gHands[1].AI.General.DefencePositions.Add(KMPointDir(KMPoint(PLACE.X - 6, PLACE.Y), dirN), gtMelee, 10, dtFrontLine);
  gGame.ActiveInterface.Viewport.Position := KMPointF(PLACE.X, PLACE.Y);
  gGameParams.VisibleLayers := gGameParams.VisibleLayers + [mlMiningRadius, mlTowersAttackRadius, mlUnitsAttackRadius, mlDefencesAll];
  gGameApp.Render;

  // A finger only moves the cursor when it touches the screen
  house := gGame.ActiveInterface.Viewport.MapToScreen(KMPointF(PLACE.X - 0.5, gTerrain.RenderFlatToHeight(PLACE.X - 0.5, PLACE.Y - 0.5)));
  gGameApp.MouseMove([], house.X, house.Y);
  gGameApp.MouseDown(mbLeft, [ssLeft], house.X, house.Y);
  gGameApp.MouseUp(mbLeft, [], house.X, house.Y);
  Check(gMySpectator.Selected is TKMHouseSiegeWorkshop, 'the tap at %s did not select the workshop', [house.ToString]);
  gGameApp.MouseMove([], gGame.ActiveInterface.ToolbarWidth div 2, SIDEBAR_Y);
  Check(gGame.ActiveInterface.MyControls.CtrlOver <> nil, 'the next tap on the sidebar is lost', []);
  Measure('ranges drawn, taps on a workshop and on the sidebar arrive', []);
end;


// The Peasants Rebellion 13: catapults and ballistas in the place of 6 of the 21 crossbowmen
procedure TKMSelfTest.SiegeTPR13;
begin
  gGameApp.NewGameCampaignMap('TPR', 12);
  Check(gGame <> nil, 'the mission does not start: %s', [fError]);
  Measure('%d catapults, %d ballistas and %d crossbowmen',
          [CountUnits(gHands[0], utCatapult), CountUnits(gHands[0], utBallista), CountUnits(gHands[0], utCrossbowman)]);
  Check((CountUnits(gHands[0], utCatapult) = 3) and (CountUnits(gHands[0], utBallista) = 3) and (CountUnits(gHands[0], utCrossbowman) = 15),
        'should be 3, 3 and 15', []);
end;


// A computer player attacks a store with soldiers and machines. Other enemies on the way come out to meet them
procedure TKMSelfTest.SiegeAttack;
const
  MAX_TICKS = 2000;
  REACTION = 60; // The computer player thinks every 27 ticks
var
  start: Integer;
  isMet: Boolean;
  soldiers, machines, home, guards, rider: TKMUnitGroup;
  shooter: TKMUnitWarrior;

  // The machines come from the corner of the map, where others stay and hold a position. The soldiers wait for them closer to the enemy
  procedure StartAttack;
  begin
    StartMission(SIEGE_MISSION, '', ''); // Player 1 is a computer player
    gHands[0].AddHouse(htStore, 56, 56, True);
    guards := gHands[0].AddUnitGroup(utSwordFighter, KMPoint(42, 42), dirNW, 4, 8);
    gHands[1].AddHouse(htStore, 8, 8, True);
    home := gHands[1].AddUnitGroup(utMilitia, KMPoint(8, 18), dirSE, 4, 12);
    gHands[1].AI.General.DefencePositions.Add(KMPointDir(home.Position, dirSE), gtMelee, 10, dtFrontLine);
    gHands[1].AI.General.DefencePositions[0].CurrentGroup := home;
    soldiers := gHands[1].AddUnitGroup(utAxeFighter, KMPoint(30, 26), dirSE, 4, 12);
    machines := gHands[1].AddUnitGroup(utCatapult, KMPoint(12, 12), dirSE, 2, 2);
    gHands[1].AI.General.Attacks.AddAttack(aatOnce, 0, 12, 1, 0, 0, 0, False, attClosestBuildingFromArmy, 0, KMPOINT_ZERO);
    start := fTicksDone;
    while machines.Order <> goAttackHouse do
    begin
      Check(fTicksDone - start < REACTION, 'the machines do not leave for the attack', []);
      Play(1);
    end;
    start := fTicksDone;
    Check(soldiers.Order = goNone, 'the soldiers do not wait for the machines', []);
  end;

begin
  // The soldiers are there when the machines meet the first enemies, and the machines shoot at the soldiers who come to destroy them
  StartAttack;
  isMet := False;
  repeat
    Check(fTicksDone - start < MAX_TICKS, 'nobody fights in %d ticks', [MAX_TICKS]);
    Check(CountUnits(gHands[1], utCatapult) > 0, 'the machines were destroyed and never shot at a soldier', []);
    if not isMet and (KMLength(machines.Position, guards.Position) < 16) then
    begin
      Check(soldiers.Order <> goNone, 'the soldiers still wait when the machines meet the first enemies', []);
      guards.OrderAttackUnit(machines.FlagBearer, True);
      isMet := True;
    end;
    Play(1);
    shooter := FindShooter(gHands[1]);
  until (shooter <> nil) and (shooter.Action is TKMUnitActionFight);
  Measure('first shot at a soldier after %d ticks', [fTicksDone - start]);

  // When these are dead, the machines go on to the store as long as the soldiers attack it. A group that has fought gets the order to stand still
  guards.KillGroup;
  soldiers.OrderAttackHouse(gHands[0].FindHouse(htStore), True);
  machines.OrderHalt(True);
  start := fTicksDone;
  while machines.Order <> goAttackHouse do
  begin
    Check(fTicksDone - start < REACTION, 'the machines go home after a fight, although the soldiers still attack', []);
    Play(1);
  end;

  // While the soldiers fight with others on the way, the machines do not turn around
  StartAttack;
  while soldiers.Order <> goAttackHouse do
  begin
    Check(fTicksDone - start < MAX_TICKS, 'the soldiers do not follow the machines', []);
    Play(1);
  end;
  Measure('soldiers left %d ticks after the machines', [fTicksDone - start]);
  soldiers.OrderAttackUnit(guards.FlagBearer, True);
  Play(REACTION);
  Check(machines.Order in [goAttackHouse, goAttackUnit], 'the machines turn around while the soldiers fight', []);

  // They do not go after somebody who rides away
  StartAttack;
  Play(200);
  rider := gHands[0].AddUnitGroup(utScout, KMPoint(machines.Position.X + 8, machines.Position.Y), dirW, 1, 1);
  start := fTicksDone;
  while machines.Order <> goAttackUnit do
  begin
    Check(fTicksDone - start < REACTION, 'the machines do not aim at a rider in range', []);
    Play(1);
  end;
  rider.OrderWalk(KMPoint(60, 4), True, wtokPlayerOrder);
  while (CountUnits(gHands[0], utScout) > 0) and (KMLength(rider.Position, machines.Position) < 12) do
    Play(1);
  start := fTicksDone;
  while machines.Order <> goAttackHouse do
  begin
    Check(fTicksDone - start < REACTION, 'the machines go after a rider', []);
    Play(1);
  end;
  Measure('back to the house %d ticks after a rider was out of range', [fTicksDone - start]);

  // The soldiers do not wait for machines that do not exist any more
  StartAttack;
  machines.KillGroup;
  while soldiers.Order <> goAttackHouse do
  begin
    Check(fTicksDone - start < REACTION, 'the soldiers wait for machines that were destroyed', []);
    Play(1);
  end;
  Measure('soldiers left %d ticks after the last machine was destroyed', [fTicksDone - start]);
end;


// The one computer player of The Shattered Kingdom 11 to 20 that builds its own town makes itself a workshop and both machines and shoots with them
procedure TKMSelfTest.SiegeComputerPlayer;
const
  MISSION = 15;
  COMPUTER = 4;
  MAX_TICKS_WORKSHOP = 40000; // It has a barracks from the start and an iron smithy after 7300 ticks, but makes weapons first
  MAX_TICKS_MACHINES = 25000;
  MAX_TICKS_SHOT = 20000;
var
  I, start: Integer;
  machine: TKMUnitWarrior;
  what: string;
begin
  gGameApp.NewGameCampaignMap('TSK', MISSION - 1);
  Check(gGame <> nil, 'the mission does not start: %s', [fError]);
  // Nobody plays for the human player, so the other three would leave no enemy to use the machines on
  for I := 1 to gHands.Count - 1 do
    if I <> COMPUTER then
      gHands[I].AI.General.Attacks.Clear;

  while gHands[COMPUTER].Stats.GetHouseQty(htSiegeWorkshop) = 0 do
  begin
    Check(fTicksDone < MAX_TICKS_WORKSHOP, 'no workshop after %d ticks, with %d iron smithies and %d barracks',
          [fTicksDone, gHands[COMPUTER].Stats.GetHouseQty(htIronSmithy), gHands[COMPUTER].Stats.GetHouseQty(htBarracks)]);
    Play(10);
  end;
  Measure('workshop after %d ticks', [fTicksDone]);

  start := fTicksDone;
  while (CountUnits(gHands[COMPUTER], utCatapult) = 0) or (CountUnits(gHands[COMPUTER], utBallista) = 0) do
  begin
    Check(fTicksDone - start < MAX_TICKS_MACHINES, '%d catapults and %d ballistas %d ticks later',
          [CountUnits(gHands[COMPUTER], utCatapult), CountUnits(gHands[COMPUTER], utBallista), fTicksDone - start]);
    Play(10);
  end;
  Measure('both machines after %d', [fTicksDone]);

  // The mission lets it train soldiers only after 54000 ticks. Give it now what it needs for the attacks in its mission file
  start := fTicksDone;
  for I := 0 to 5 do
    gHands[COMPUTER].AddUnitGroup(utAxeFighter, KMPoint(98 + 4 * I, 150), dirS, 4, 12);
  for I := 0 to 2 do
    gHands[COMPUTER].AddUnitGroup(utBowman, KMPoint(98 + 4 * I, 154), dirS, 5, 10);
  repeat
    Check(fTicksDone - start < MAX_TICKS_SHOT, 'no shot in %d ticks with an army of %d', [fTicksDone - start, gHands[COMPUTER].Stats.GetArmyCount]);
    Play(1);
    machine := FindShooter(gHands[COMPUTER]);
  until machine <> nil;
  what := 'a soldier or citizen';
  if machine.Task is TKMTaskAttackHouse then
    what := GetEnumName(TypeInfo(TKMHouseType), Ord(TKMTaskAttackHouse(machine.Task).House.HouseType));
  Measure('first shot after %d at %s', [fTicksDone, what]);
end;


// Six enemy towns start with a siege workshop. It is on the road network and at work, and the mission can be won while it stands.
// Only a new game places it, not a save or a replay, and not where something is in the way. The machines arrive in time for an attack
procedure TKMSelfTest.SiegeTowns;
const
  // Docs/siege-weapons.md
  MISSIONS: array [0..3] of Byte = (12, 14, 15, 18);
  TOWNS: array [0..3] of TKMByteSet = ([3], [1, 2], [1, 2], [1]);
  MAX_TICKS_MACHINE = 15000; // It was 1529 to 7304 with 6 random seeds
  MAX_TICKS_ATTACK = 40000; // The first attack of mission 18 is after an hour, 36000 ticks
  EMPTY_MAP = '!SET_CURR_PLAYER 1 !SET_HOUSE 11 15 18 %s !SET_CURR_PLAYER 0'; // Player 1 of mission 15 with a store near the place

  procedure CheckWorkshops(aMission: Byte; const aTowns: TKMByteSet; const aGame: string);
  var
    I: Integer;
  begin
    Check(gGame <> nil, 'the %s of TSK %d does not start: %s', [aGame, aMission, fError]);
    for I := 0 to gHands.Count - 1 do
      Check(gHands[I].Stats.GetHouseQty(htSiegeWorkshop) = Ord(I in aTowns), 'the %s of TSK %d has %d siege workshops for player %d',
            [aGame, aMission, gHands[I].Stats.GetHouseQty(htSiegeWorkshop), I]);
  end;

  procedure SaveAndLoad;
  begin
    gGame.SaveAndWait(SIEGE_SAVE);
    CUSTOM_SEED_VALUE := 0; // It would replace the seed in the save
    try
      gGameApp.NewGameSingleSave(SIEGE_SAVE);
    finally
      CUSTOM_SEED_VALUE := 1;
    end;
  end;

  procedure DemolishEnemyHouses(const aTypes: TKMHouseTypeSet);
  var
    I, K: Integer;
  begin
    for I := 1 to gHands.Count - 1 do
      if gHands[0].Alliances[I] = atEnemy then
        for K := gHands[I].Houses.Count - 1 downto 0 do
          if gHands[I].Houses[K].HouseType in aTypes then
            gHands[I].Houses[K].Demolish(HAND_NONE, True);
  end;

var
  M, I, K, shots: Integer;
  road: Byte;
  waiting: TKMByteSet;
  savedAt, state: Cardinal;
begin
  for M := Low(MISSIONS) to High(MISSIONS) do
  begin
    gGameApp.NewGameCampaignMap('TSK', MISSIONS[M] - 1);
    CheckWorkshops(MISSIONS[M], TOWNS[M], 'new game');
    for I := 1 to gHands.Count - 1 do
      if I in TOWNS[M] then
      begin
        road := gTerrain.GetRoadConnectID(gHands[I].FindHouse(htSiegeWorkshop).PointBelowEntrance);
        Check((road <> 0) and (road = gTerrain.GetRoadConnectID(gHands[I].FindHouse(htStore).PointBelowEntrance)),
              'TSK %d, player %d: no road from the workshop to the store', [MISSIONS[M], I]);
      end;

    waiting := TOWNS[M];
    while waiting <> [] do
    begin
      Check(gGame.Params.Tick < MAX_TICKS_MACHINE, 'TSK %d: a town has no catapult after %d ticks', [MISSIONS[M], gGame.Params.Tick]);
      Play(1);
      for I := 1 to gHands.Count - 1 do
        if (I in waiting) and (CountUnits(gHands[I], utCatapult) > 0) then
        begin
          Exclude(waiting, I);
          Measure('TSK %d, player %d: first catapult after %d ticks', [MISSIONS[M], I, gGame.Params.Tick]);
        end;
    end;

    savedAt := gGame.Params.Tick;
    state := GameChecksum;
    SaveAndLoad;
    CheckWorkshops(MISSIONS[M], TOWNS[M], 'save');
    Check(state = GameChecksum, 'TSK %d is different after loading a save', [MISSIONS[M]]);

    gGameApp.NewGameReplay(UnicodeString(ExeDir + SAVES_FOLDER_NAME + PathDelim + SIEGE_SAVE + PathDelim + SIEGE_SAVE + EXT_SAVE_BASE_DOT));
    CheckWorkshops(MISSIONS[M], TOWNS[M], 'replay');
    Play(savedAt);
    Check(state = GameChecksum, 'the replay of TSK %d is different after %d ticks', [MISSIONS[M], savedAt]);

    // The goals ask for stores, schools, barracks and soldiers
    gGameApp.NewGameCampaignMap('TSK', MISSIONS[M] - 1);
    for I := 1 to gHands.Count - 1 do
      if gHands[0].Alliances[I] = atEnemy then
        for K := gHands[I].Units.Count - 1 downto 0 do
          if gHands[I].Units[K] is TKMUnitWarrior then
            gHands[I].Units[K].Kill(HAND_NONE, False, False);
    DemolishEnemyHouses([htStore, htSchool, htBarracks]);
    Play(TICKS_PER_ITEM);
    CheckWorkshops(MISSIONS[M], TOWNS[M], 'game without soldiers');
    Check(gHands[0].AI.HasWon, 'TSK %d can not be won while a siege workshop stands', [MISSIONS[M]]);

    // What was destroyed does not come back
    gGameApp.NewGameCampaignMap('TSK', MISSIONS[M] - 1);
    DemolishEnemyHouses([htSiegeWorkshop]);
    SaveAndLoad;
    CheckWorkshops(MISSIONS[M], [], 'save without workshops');
  end;
  Measure('no second one after loading or in a replay, all four missions can be won while it stands', []);

  // Riders attack the second store of the player and need less than a minute there. The machines have a head start and shoot at it, too
  gGameApp.NewGameCampaignMap('TSK', 17);
  shots := 0;
  while gHands[0].Stats.GetHouseQty(htStore) = 2 do
  begin
    Check(gGame.Params.Tick < MAX_TICKS_ATTACK, 'TSK 18: no attack after %d ticks', [gGame.Params.Tick]);
    Play(1);
    Inc(shots, Ord(FindShooter(gHands[1]) <> nil));
  end;
  Measure('TSK 18: shots in %d ticks before the store fell after %d', [shots, gGame.Params.Tick]);
  Check(shots > 0, 'the machines of TSK 18 come too late for the attack', []);

  StartMission(15, Format(EMPTY_MAP, ['']), '');
  CheckWorkshops(15, [1], 'empty map');
  StartMission(15, Format(EMPTY_MAP, ['!SET_UNIT 0 23 18']), '');
  CheckWorkshops(15, [], 'map with a serf in the way');
  StartMission(15, Format(EMPTY_MAP, ['!SET_STREET 22 18']), '');
  CheckWorkshops(15, [], 'map with a road in the way');
  Measure('none where a serf or a road is in the way', []);
end;


procedure TKMSelfTest.RunSiegeTest(aIndex: Integer);
begin
  case aIndex of
    0:  SiegeWorkshop;
    1:  SiegeFlag;
    2:  SiegeDamage(utCatapult, True);
    3:  SiegeDamage(utBallista, True);
    4:  SiegeNextToHouse;
    5:  SiegeDamage(utCatapult, False);
    6:  SiegeDamage(utBallista, False);
    7:  SiegeMelee;
    8:  SiegeHunger;
    9:  SiegeSaveLoad;
    10: SiegeReplay;
    11: SiegeAvailability;
    12: SiegeScripts;
    13: SiegeMapEditor;
    14: SiegeTPR13;
    15: SiegeAttack;
    16: SiegeComputerPlayer;
    17: SiegeTowns;
  end;
end;


// The Shattered Kingdom 12 with a siege workshop at work, both machines, and an enemy just out of their range
procedure TKMSelfTest.StartScene;
const
  ENEMY = 2;
var
  I: Integer;
  workshop, tower: TKMHouse;
  UT: TKMUnitType;
begin
  gGameApp.NewGameCampaignMap('TSK', 11);
  gHands[0].FogOfWar.RevealEverything;
  gHands[ENEMY].HandType := hndHuman; // Or its AI would call the soldiers away

  workshop := gHands[0].AddHouse(htSiegeWorkshop, 38, 103, False);
  workshop.WareAddToIn(wtTimber, SIEGE_MACHINE_COST);
  workshop.WareAddToIn(wtIron, SIEGE_MACHINE_COST);
  gHands[0].Houses[0].WareAddToIn(wtTimber, ARENA_STOCK);
  gHands[0].Houses[0].WareAddToIn(wtIron, ARENA_STOCK);
  for I := 30 to 42 do
    gHands[0].AddRoad(KMPoint(I, 104));
  gHands[0].AddUnit(utCarpenter, KMPoint(37, 105));
  for I := Low(SIEGE_WORKSHOP_ORDER) to High(SIEGE_WORKSHOP_ORDER) do
    gGame.GameInputProcess.CmdHouse(gicHouseOrderProduct, workshop, I, 1);
  for UT := utCatapult to utBallista do
    gHands[0].AddUnitGroup(UT, KMPoint(43, 107 + 5 * Ord(UT = utBallista)), dirE, 3, 3);

  tower := gHands[ENEMY].AddHouse(htWatchTower, 54, 107, False);
  tower.WareAddToIn(wtStone, MAX_WARES_IN_HOUSE);
  gHands[ENEMY].AddUnit(utRecruit, tower.PointBelowEntrance);
  gHands[ENEMY].AddHouse(htStore, 53, 112, False);
  gHands[ENEMY].AddUnitGroup(utSwordFighter, KMPoint(55, 101), dirW, 4, 16);

  gGame.ActiveInterface.Viewport.Position := KMPointF(46, 106);
end;


procedure TKMSelfTest.FinishItem(aOk: Boolean; const aReason: string);
var
  I: Integer;
  checksum: Cardinal;
  reason: string;
begin
  checksum := 0;
  reason := aReason;
  try
    if gGame <> nil then
    begin
      if aOk then
        checksum := GameChecksum;
      if not (fItems[fIndex].Kind in [tkSiege, tkOther]) then
        for I := 0 to gHands.Count - 1 do
          if (gHands[I].Locks.SiegeAllowed <> SiegeWeaponsIn(fItems[fIndex]))
          or (gHands[I].Locks.HouseCanBuild(htWall) <> SiegeWeaponsIn(fItems[fIndex])) then
          begin
            aOk := False;
            reason := Format('siege weapons %s, walls %s for player %d. %s', [BoolToStr(gHands[I].Locks.SiegeAllowed, 'allowed', 'not allowed'),
                             BoolToStr(gHands[I].Locks.HouseCanBuild(htWall), 'allowed', 'not allowed'), I, reason]);
          end;
      gGameApp.StopGame(grSilent);
    end;
  except
    on E: Exception do
    begin
      aOk := False;
      Report('KAMTEST exception while stopping: ' + E.Message);
    end;
  end;

  if aOk then
  begin
    Inc(fPassed);
    Report(Format('KAMTEST OK   %d/%d %s%s (%d ticks, %d ms, seed %d, state %.8x)',
                  [fIndex + 1, Length(fItems), fItems[fIndex].Name, fMeasured, fTicksDone, GetTickCount64 - fItemStart, GetKaMSeed, checksum]));
  end else
  begin
    Inc(fFailed);
    Report(Format('KAMTEST FAIL %d/%d %s: %s%s', [fIndex + 1, Length(fItems), fItems[fIndex].Name, reason, fMeasured]));
  end;
  Inc(fIndex);
  fState := tsNextItem;
end;


procedure TKMSelfTest.Frame;
var
  I: Integer;
  item: TKMTestItem;
begin
  case fState of
    tsScanCampaigns:
      if fScanDone and StartsStr('scene', fMode) then
      begin
        if fMode = 'scene' then
          StartScene;
        for I := 0 to High(gOtherTests) do
          if gOtherTests[I].Name = fMode then
            gOtherTests[I].Run();
        gHostShowMessage := fOldShowMessage;
        fState := tsDone; // The game goes on for the player
      end else
      if fScanDone then
      begin
        if (fMode = 'campaigns') or (fMode = 'campaigns-all') or (fMode = 'all') then
          AddCampaignItems(fMode <> 'campaigns');
        if fMode = 'campaigns' then
          AddMapItems('Tutorials');
        if (fMode = 'maps') or (fMode = 'all') then
        begin
          AddMapItems('Tutorials');
          AddMapItems('Maps');
        end;
        if StartsStr('only:', fMode) or StartsStr('long:', fMode) then
        begin
          AddCampaignItems(True);
          AddMapItems('Tutorials');
          AddMapItems('Maps');
          AddSiegeItems;
          AddOtherItems('');
          for I := High(fItems) downto 0 do
            if Pos(Copy(fMode, 6, MaxInt), LowerCase(fItems[I].Name)) = 0 then
              Delete(fItems, I, 1);
        end;
        if fMode = 'siege' then
          AddSiegeItems;
        if fMode = 'walls' then
          AddOtherItems('walls ');
        if fMode = 'loads' then
          AddOtherItems('loads ');
        Report(Format('KAMTEST items=%d', [Length(fItems)]));
        fIndex := 0;
        fState := tsNextItem;
      end;

    tsNextItem:
      if fIndex >= Length(fItems) then
      begin
        Report(Format('KAMTEST DONE passed=%d failed=%d', [fPassed, fFailed]));
        try
          fResults.SaveToFile(ExeDir + 'Logs' + PathDelim + 'selftest.txt');
        except
          on E: Exception do
            ALog('KAMTEST can''t save results: ' + E.Message);
        end;
        gHostShowMessage := fOldShowMessage;
        fState := tsDone;
        if Assigned(gHostQuit) then
          gHostQuit;
      end else
      begin
        item := fItems[fIndex];
        ALog(Format('KAMTEST START %d/%d %s', [fIndex + 1, Length(fItems), item.Name]));
        fError := '';
        fMeasured := '';
        fTicksDone := 0;
        fItemStart := GetTickCount64;
        try
          if item.Kind in [tkSiege, tkOther] then
          begin
            if item.Kind = tkSiege then
              RunSiegeTest(item.MissionIndex)
            else
              item.Run();
            FinishItem(True, '');
            Exit;
          end;
          case item.Kind of
            tkCampaign: gGameApp.NewGameCampaignMap(UnicodeString(item.CampaignId), item.MissionIndex);
            tkMap:      gGameApp.NewGameSingleMap(UnicodeString(item.Path), UnicodeString(ExtractFileName(ChangeFileExt(item.Path, ''))));
          end;
          if gGame = nil then
            FinishItem(False, 'game was not created' + IfThen(fError <> '', ': ' + fError, ''))
          else
          begin
            gGame.IsPaused := True; // Only the test makes ticks, not the clock
            fSeed := GetKaMSeed;
            fState := tsRunning;
          end;
        except
          on E: ESiegeTest do
            FinishItem(False, E.Message);
          on E: Exception do
            FinishItem(False, E.ClassName + ': ' + E.Message);
        end;
      end;

    tsRunning:
      try
        if fError <> '' then
          FinishItem(False, fError)
        else
        if gGame = nil then
          // Mission may end by itself (scripts), which is fine
          FinishItem(True, '')
        else
        begin
          gGame.IsPaused := False;
          // A script sound that ended since the last frame has drawn a random number, because that is a command for the replay.
          // When it ends depends on the clock and not on our ticks, so do as if it had not
          SetKaMSeed(fSeed);
          for I := 1 to TICKS_PER_FRAME do
          begin
            gGameApp.DoGameTick;
            Inc(fTicksDone);
            if (gGame = nil) or (fTicksDone >= fTicksPerItem) then Break;
          end;
          fSeed := GetKaMSeed;
          if gGame <> nil then
            gGame.IsPaused := True;
          if GetTickCount64 - fLastProgress > 5000 then
          begin
            fLastProgress := GetTickCount64;
            ALog(Format('KAMTEST progress %s: %d ticks in %d ms', [fItems[fIndex].Name, fTicksDone, GetTickCount64 - fItemStart]));
          end;
          if fTicksDone >= fTicksPerItem then
            FinishItem(True, '')
          else
          if GetTickCount64 - fItemStart > MAX_ITEM_TIME_MS then
            FinishItem(False, Format('timeout after %d ticks', [fTicksDone]));
        end;
      except
        on E: Exception do
          FinishItem(False, E.ClassName + ': ' + E.Message);
      end;
  end;
end;


procedure TestPlay(aTicks: Integer);
begin
  gSelfTest.Play(aTicks);
end;


procedure TestMeasure(const aText: string; const aArgs: array of const);
begin
  gSelfTest.Measure(aText, aArgs);
end;


end.
