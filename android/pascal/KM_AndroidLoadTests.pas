unit KM_AndroidLoadTests;
{$I KaM_Remake.inc}
// The mode "loads" of the self-test (KM_AndroidSelfTest): saves, replays and save points that can not be read, because they are cut off, damaged,
// or from a build that wrote something else. None of them may end the app: the player gets to see the reason and is back in the menu,
// the reason is in the log, and the next game plays like the first one of a fresh app.
// The damage is done to the unpacked save. In the file the checksum of zlib would notice most of it, but not a mistake of the build that wrote it.
// KAM_LOADS=5000:200 lets 'loads random' and 'loads header' try the 200 cases from number 5000 on, for each save and each kind of damage
interface

implementation
uses
  Classes, Math, StrUtils, SysUtils,
  KM_AIFields, KM_AndroidExports, KM_AndroidSelfTest, KM_CommonClasses, KM_Controls, KM_ControlsBase, KM_Defaults, KM_Game, KM_GameApp, KM_GameParams,
  KM_GameTypes, KM_GameUIDTracker, KM_HandsCollection, KM_Log, KM_MinimapMission, KM_Projectiles, KM_RenderPool, KM_ResTexts, KM_Saves, KM_ScriptingEvents,
  KM_ScriptSound, KM_Terrain,
  KMAndroidHost, KMAndroidLog;

const
  SAVE_NAME = 'loads'; // Folder in Saves
  MAX_LOAD_TIME_MS = 10000;

type
  TKMSaveParts = record
    Header, Body: TBytes;
  end;

  // Where a section of the save begins, after its marker
  TKMSection = record
    Name: string;
    Position: Integer;
  end;

  TKMSource = record
    Campaign: string;
    Mission: Byte;
    Ticks: Integer;
  end;

const
  SOURCES: array [0..2] of TKMSource = (
    (Campaign: 'TBK'; Mission: 4;  Ticks: 2500),  // Many scripts and kinds of houses
    (Campaign: 'TSK'; Mission: 12; Ticks: 1500),  // Siege weapons and walls
    (Campaign: 'THA'; Mission: 3;  Ticks: 3000)); // The newer AI

var
  fSaves: array [0..High(SOURCES)] of TKMSaveParts;
  fFreshApp: Cardinal; // How the normal game ends when it is the first one
  fReason: string; // What the player saw after the last load
  fRefused, fRead: Integer;


function SaveFile(const aExt: string): string;
begin
  Result := TKMGame.SaveName(SAVE_NAME, aExt, False);
end;


function ToBytes(aStream: TKMemoryStream): TBytes;
begin
  SetLength(Result, aStream.Size);
  if aStream.Size > 0 then
    Move(aStream.Memory^, Result[0], aStream.Size);
end;


function ReadBytes(const aFile: string): TBytes;
var
  S: TKMemoryStreamBinary;
begin
  S := TKMemoryStreamBinary.Create;
  try
    S.LoadFromFile(aFile);
    Result := ToBytes(S);
  finally
    S.Free;
  end;
end;


procedure WriteBytes(const aFile: string; const aBytes: TBytes);
var
  S: TKMemoryStreamBinary;
begin
  S := TKMemoryStreamBinary.Create;
  try
    if Length(aBytes) > 0 then
      S.WriteBuffer(aBytes[0], Length(aBytes));
    S.SaveToFile(aFile);
  finally
    S.Free;
  end;
end;


function ReadSave: TKMSaveParts;
var
  S, header, body: TKMemoryStreamBinary;
  isCompressed: Boolean;
begin
  S := TKMemoryStreamBinary.Create;
  header := TKMemoryStreamBinary.Create;
  body := TKMemoryStreamBinary.Create;
  try
    S.LoadFromFile(SaveFile(EXT_SAVE_MAIN));
    S.Read(isCompressed);
    S.LoadToStreams(header, body, SAVE_HEADER_MARKER, SAVE_BODY_MARKER);
    Result.Header := ToBytes(header);
    Result.Body := ToBytes(body);
  finally
    S.Free;
    header.Free;
    body.Free;
  end;
end;


procedure WriteSave(const aHeader, aBody: TBytes);
var
  S: TKMemoryStreamBinary;

  procedure Append(const aBytes: TBytes; const aMarker: string);
  var
    part: TKMemoryStreamBinary;
  begin
    part := TKMemoryStreamBinary.Create; // Not packed, that is faster
    try
      if Length(aBytes) > 0 then
        part.WriteBuffer(aBytes[0], Length(aBytes));
      S.AppendStream(part, aMarker);
    finally
      part.Free;
    end;
  end;

begin
  S := TKMemoryStreamBinary.Create;
  try
    S.Write(True); // Header and body on their own
    Append(aHeader, SAVE_HEADER_MARKER);
    Append(aBody, SAVE_BODY_MARKER);
    S.SaveToFile(SaveFile(EXT_SAVE_MAIN));
  finally
    S.Free;
  end;
end;


// A game that has nothing to do with saves. All of its state goes into the result, so that shows whatever is left over from before
function NormalGame: Cardinal;
begin
  gGameApp.NewGameCampaignMap('TPR', 2);
  TestPlay(400);
  Result := WholeSaveChecksum;
  gGameApp.StopGame(grSilent);
end;


procedure CheckNextGame;
begin
  Check(NormalGame = fFreshApp, 'the next game goes on differently than in a fresh app, after: %s', [fReason]);
end;


// The first step of every test
function SaveOf(aIndex: Integer): TKMSaveParts;
begin
  if fFreshApp = 0 then
    fFreshApp := NormalGame;

  if fSaves[aIndex].Body = nil then
  begin
    gGameApp.NewGameCampaignMap(UnicodeString(SOURCES[aIndex].Campaign), SOURCES[aIndex].Mission - 1);
    TestPlay(SOURCES[aIndex].Ticks);
    gGame.SaveAndWait(SAVE_NAME);
    gGameApp.StopGame(grSilent);
    fSaves[aIndex] := ReadSave;
  end;
  Result := fSaves[aIndex];
end;


// All files of a save as the game writes them, because the other tests change some
procedure WriteFiles(aIndex: Integer);
begin
  fSaves[aIndex].Body := nil;
  SaveOf(aIndex);
end;


function Leftovers: string;
begin
  Result := IfThen(gGame <> nil, ' gGame') + IfThen(gGameParams <> nil, ' gGameParams') + IfThen(gHands <> nil, ' gHands')
          + IfThen(gMySpectator <> nil, ' gMySpectator') + IfThen(gTerrain <> nil, ' gTerrain') + IfThen(gAIFields <> nil, ' gAIFields')
          + IfThen(gProjectiles <> nil, ' gProjectiles') + IfThen(gScriptEvents <> nil, ' gScriptEvents') + IfThen(gScriptSounds <> nil, ' gScriptSounds')
          + IfThen(gUIDTracker <> nil, ' gUIDTracker') + IfThen(gRenderPool <> nil, ' gRenderPool');
end;


// The text on the page with the error, in the middle of the screen. Empty on other pages
function TextOnScreen: string;
var
  C: TKMControl;
  Y: Integer;
begin
  Result := '';
  for Y := gHostScreenHeight div 2 to gHostScreenHeight div 2 + 40 do
  begin
    C := gGameApp.MainMenuInterface.MyControls.HitControl(gHostScreenWidth div 2, Y, True, True);
    if (C is TKMLabel) and (Pos('||', TKMLabel(C).Caption) > 0) then
      Exit(TKMLabel(C).Caption);
  end;
end;


function EndOfLog: string;
const
  SIZE = 4096;
var
  S: TFileStream;
  text: AnsiString;
begin
  S := TFileStream.Create(gLog.LogPath, fmOpenRead or fmShareDenyNone);
  try
    S.Position := Max(0, S.Size - SIZE);
    SetLength(text, S.Size - S.Position);
    S.ReadBuffer(text[1], Length(text));
  finally
    S.Free;
  end;
  Result := UnicodeString(text);
end;


procedure CheckRefused(const aWhat: string);
begin
  Inc(fRefused);
  Check(gGame = nil, '%s: that can be read', [aWhat]);
  Check(Leftovers = '', '%s: this is left over:%s', [aWhat, Leftovers]);
  fReason := TextOnScreen;
  Check(fReason <> '', '%s: the player does not get to see why', [aWhat]);
  Check(Pos(fReason, EndOfLog) > 0, '%s: the reason is not in the log', [aWhat]);
end;


// Some damage is no reason to refuse the save, someone just has other hit points. How that game goes on is another matter.
// It may stand on wrong numbers, so it can not end in the usual way. A load that fails makes it one that can
procedure DropGame;
var
  S: TKMemoryStreamBinary;
begin
  S := TKMemoryStreamBinary.Create;
  try
    try
      gHands.Load(S);
    except
      on E: Exception do ; // Nothing can be read from nothing
    end;
  finally
    S.Free;
  end;
  gGameApp.StopGame(grSilent);
end;


// Loads the save like the button in the menu. Its line in the output is written at once, so the last one tells which save ended the app
procedure TryLoad(const aWhat: string; aMustFail: Boolean = False);
var
  start: QWord;
begin
  ALog('KAMTEST load: ' + aWhat);
  Flush(StdErr);
  start := GetTickCount64;
  gGameApp.NewGameSingleSave(SAVE_NAME);
  Check(GetTickCount64 - start < MAX_LOAD_TIME_MS, '%s: it took %d ms to find out', [aWhat, GetTickCount64 - start]);

  if (gGame <> nil) and not aMustFail then
  begin
    Inc(fRead);
    DropGame;
  end
  else
    CheckRefused(aWhat);
end;


// All sections of the save. Some names that scripts gave to their procedures look the same, and count as sections too
function FindSections(const aBytes: TBytes): TArray<TKMSection>;
const
  MIN_LENGTH = 4;
  MAX_LENGTH = 40;
var
  I, K, len, count: Integer;
begin
  Result := nil;
  count := 0;
  for I := 0 to High(aBytes) - MIN_LENGTH - 1 do
  begin
    len := aBytes[I];
    if (aBytes[I + 1] <> 0) or not InRange(len, MIN_LENGTH, MAX_LENGTH) or (I + 1 + len > High(aBytes)) or not (Chr(aBytes[I + 2]) in ['A'..'Z']) then Continue;

    K := 1;
    while (K < len) and (Chr(aBytes[I + 2 + K]) in ['A'..'Z', 'a'..'z', '_']) do
      Inc(K);
    if K < len then Continue;

    if count = Length(Result) then
      SetLength(Result, count * 2 + 100);
    Result[count].Name := '';
    for K := 0 to len - 1 do
      Result[count].Name := Result[count].Name + Chr(aBytes[I + 2 + K]);
    Result[count].Position := I + 2 + len;
    Inc(count);
  end;
  SetLength(Result, count);
end;


function GetInt(const aBytes: TBytes; aPos: Integer): Integer;
begin
  Move(aBytes[aPos], Result, SizeOf(Result));
end;


procedure SetInt(var aBytes: TBytes; aPos, aValue: Integer);
begin
  Move(aValue, aBytes[aPos], SizeOf(aValue));
end;


procedure Finish(const aText: string);
begin
  CheckNextGame;
  TestMeasure('%d refused, %d read, %s', [fRefused, fRead, aText]);
  fRefused := 0;
  fRead := 0;
end;


// The first and the last section of each name does not begin as it should. So something goes wrong in every step of loading, and inside of every kind of unit,
// task, action, house and group
procedure LoadsSections;
const
  LEAST = 85; // Kinds of sections in these saves, without the names from scripts
var
  I, K, J, kinds, refusedBefore: Integer;
  good: TKMSaveParts;
  bad: TBytes;
  sections: TArray<TKMSection>;
  seen, seenHere: TStringList;
  isLast: Boolean;
begin
  kinds := 0;
  seen := TStringList.Create;
  seenHere := TStringList.Create;
  try
    for I := 0 to High(SOURCES) do
    begin
      good := SaveOf(I);
      sections := FindSections(good.Body);
      seenHere.Clear;
      for K := 0 to High(sections) do
      begin
        if seen.IndexOf(sections[K].Name) <> -1 then Continue; // Done with another save

        isLast := True;
        for J := K + 1 to High(sections) do
          isLast := isLast and (sections[J].Name <> sections[K].Name);
        if (seenHere.IndexOf(sections[K].Name) <> -1) and not isLast then Continue;

        bad := Copy(good.Body, 0, Length(good.Body));
        bad[sections[K].Position - 1] := Ord('?');
        WriteSave(good.Header, bad);
        refusedBefore := fRefused;
        TryLoad(Format('%s %d, section %s at %d', [SOURCES[I].Campaign, SOURCES[I].Mission, sections[K].Name, sections[K].Position]));

        if seenHere.IndexOf(sections[K].Name) = -1 then
        begin
          seenHere.Add(sections[K].Name);
          Inc(kinds, fRefused - refusedBefore);
        end;
      end;
      seen.AddStrings(seenHere);
      CheckNextGame;
    end;
  finally
    seen.Free;
    seenHere.Free;
  end;

  Check(kinds >= LEAST, 'only %d kinds of sections were refused', [kinds]);
  Finish(Format('%d kinds of sections', [kinds]));
end;


// Everything can be read, but does not fit together. That comes out at the end, when the numbers of units and houses are replaced by pointers
procedure LoadsLinks;

  // Makes the first item of a list a nobody. The number of items comes before it
  procedure Refuse(const aSection: string; aOffset: Integer; const aReason: string);
  var
    I, found: Integer;
    good: TKMSaveParts;
    bad: TBytes;
    section: TKMSection;
  begin
    found := 0;
    for I := 0 to High(SOURCES) do
    begin
      good := SaveOf(I);
      for section in FindSections(good.Body) do
        if (section.Name = aSection) and (GetInt(good.Body, section.Position + aOffset) > 0) then
        begin
          bad := Copy(good.Body, 0, Length(good.Body));
          SetInt(bad, section.Position + aOffset + SizeOf(Integer), UID_NONE);
          WriteSave(good.Header, bad);
          TryLoad(Format('%s %d, a link in %s', [SOURCES[I].Campaign, SOURCES[I].Mission, aSection]), True);
          Check(Pos(aReason, fReason) > 0, '%s: the player sees "%s" and not "%s"', [aSection, fReason, aReason]);
          CheckNextGame;
          Inc(found);
          Break;
        end;
    end;
    Check(found > 0, 'there is no %s with items', [aSection]);
  end;

var
  good: TKMSaveParts;
  bad: TBytes;
  section: TKMSection;
begin
  Refuse('TKMHandLogistics', 0, 'Non-serf in delivery list');
  Refuse('WorkerList', 0, 'Non-worker in build list');
  Refuse('UnitGroup', 1, 'EAccessViolation'); // The group has a member that is nobody. Without HookSignal this ends the app

  // Build 2 for the iPad did not accept the scripts of some missions, and wrote saves without their variables. Build 6 did accept them, and the first such save
  // that was loaded ended the app
  good := SaveOf(0);
  for section in FindSections(good.Body) do
    if section.Name = 'ScriptVars' then
    begin
      bad := Copy(good.Body, 0, Length(good.Body));
      SetInt(bad, section.Position, 0);
      WriteSave(good.Header, bad);
      TryLoad('no script variables', True);
      Check(Pos('Script variable count mismatches', fReason) > 0, 'the player sees "%s"', [fReason]);
    end;

  Finish('the reason was right each time');
end;


// Files that the app did not write to the end
procedure LoadsCutOff;
const
  EXTENSIONS: array [0..2] of string = (EXT_SAVE_MAIN, EXT_SAVE_REPLAY, 'spt');
  PARTS: array [0..5] of Single = (0, 0.02, 0.3, 0.7, 0.98, 1); // The last one lacks a single byte
var
  I, K: Integer;
  whole: TBytes;
begin
  WriteFiles(0);
  for I := 0 to High(EXTENSIONS) do
  begin
    whole := ReadBytes(SaveFile(EXTENSIONS[I]));
    for K := 0 to High(PARTS) do
    begin
      if Odd(K) then
        gGameApp.NewGameCampaignMap('TPR', 0); // The player can also load from the menu in a game
      WriteBytes(SaveFile(EXTENSIONS[I]), Copy(whole, 0, Min(Round(Length(whole) * PARTS[K]), Length(whole) - 1)));
      TryLoad(Format('.%s cut off after %d%%', [EXTENSIONS[I], Round(PARTS[K] * 100)]), True);
    end;
    WriteBytes(SaveFile(EXTENSIONS[I]), whole);
  end;

  Finish('the save, its commands and its save points');
end;


procedure RandomCases(aDefault: Integer; out aFirst, aCount: Integer);
var
  range: string;
begin
  aFirst := 0;
  aCount := aDefault;
  range := GetEnvironmentVariable('KAM_LOADS');
  if range = '' then Exit;

  aFirst := StrToInt(Copy(range, 1, Pos(':', range) - 1));
  aCount := StrToInt(Copy(range, Pos(':', range) + 1, MaxInt));
end;


// Most of a save is terrain and fog. In every second case the damage is at the beginning of a section, whichever kind that is: there are the numbers
// of items, and what tells one kind from another
function RandomPlace(aCase: Integer; const aBytes: TBytes; const aSections: TArray<TKMSection>; aKinds: TStringList): Integer;
const
  BEGINNING = 40; // Bytes
var
  I: Integer;
  name: string;
begin
  if Odd(aCase) then
    Exit(Random(Length(aBytes) - 100));

  name := aKinds[Random(aKinds.Count)];
  I := Random(Length(aSections));
  while aSections[I].Name <> name do
    I := (I + 1) mod Length(aSections);
  Result := Min(aSections[I].Position + Random(BEGINNING), Length(aBytes) - 100);
end;


procedure LoadsRandom;
type
  TKMDamage = (dmBytes, dmNumber, dmZeros, dmShift, dmCut);
const
  DAMAGE_NAME: array [TKMDamage] of string = ('bytes', 'number', 'zeros', 'shift', 'cut off');
  CASES = 40;
var
  I, K, N, place, first, count: Integer;
  D: TKMDamage;
  good: TKMSaveParts;
  bad: TBytes;
  sections: TArray<TKMSection>;
  section: TKMSection;
  kinds: TStringList;
begin
  RandomCases(CASES, first, count);

  for I := 0 to High(SOURCES) do
  begin
    good := SaveOf(I);
    sections := FindSections(good.Body);
    kinds := TStringList.Create;
    for section in sections do
      if kinds.IndexOf(section.Name) = -1 then
        kinds.Add(section.Name);

    for D := Low(TKMDamage) to High(TKMDamage) do
      for K := first to first + count - 1 do
      begin
        RandSeed := K;
        bad := Copy(good.Body, 0, Length(good.Body));
        place := RandomPlace(K, bad, sections, kinds);
        case D of
          dmBytes:  begin
                      bad[place] := Random(256);
                      for N := 1 to Random(5) do
                        bad[Random(Length(bad))] := Random(256);
                    end;
          // As a number of items these ask for everything
          dmNumber: case Random(4) of
                      0: SetInt(bad, place, -1);
                      1: SetInt(bad, place, MaxInt);
                      2: SetInt(bad, place, Random(100000));
                      3: SetInt(bad, place, Random(MaxInt));
                    end;
          dmZeros:  FillChar(bad[place], 1 + Random(100), 0);
          // Something was added to the save, or taken out, and everything after it is in the wrong place
          dmShift:  if Random(2) = 0 then
                      Delete(bad, place, 1 + Random(8))
                    else
                      Insert(Copy(bad, place, 1 + Random(8)), bad, place);
          dmCut:    SetLength(bad, place);
        end;
        WriteSave(good.Header, bad);
        TryLoad(Format('%s %d, %s %d at %d', [SOURCES[I].Campaign, SOURCES[I].Mission, DAMAGE_NAME[D], K, place]), D = dmCut);
      end;
    kinds.Free;
    CheckNextGame;
  end;

  Finish(Format('cases %d to %d', [first, first + count - 1]));
end;


// The part of the save that has no checksum. The menu reads it for every save as soon as it shows the list
procedure LoadsHeader;
const
  CASES = 80;
  WITHOUT_MINIMAP = 300; // Bytes in which most of the values are
var
  I, K, first, count, listed: Integer;
  good: TKMSaveParts;
  bad: TBytes;
  save: TKMSaveInfo;
  minimap: TKMMinimapMission;
begin
  RandomCases(CASES, first, count);

  listed := 0;
  for I := 0 to High(SOURCES) do
  begin
    good := SaveOf(I);
    for K := first to first + count - 1 do
    begin
      RandSeed := K;
      bad := Copy(good.Header, 0, Length(good.Header));
      case K mod 4 of
        0: SetLength(bad, Random(Length(bad)));
        1: bad[Random(Length(bad))] := Random(256);
      else
        bad[Random(WITHOUT_MINIMAP)] := Random(256);
      end;
      WriteSave(bad, good.Body);
      ALog(Format('KAMTEST load: header %d in the list', [K]));
      Flush(StdErr);
      minimap := TKMMinimapMission.Create(True);
      save := nil;
      try
        try
          save := TKMSaveInfo.Create(SAVE_NAME, False);
          save.LoadMinimap(minimap);
          Inc(listed);
        except
          on E: Exception do ; // Like the thread that looks for saves, and the page that shows them
        end;
      finally
        save.Free;
        minimap.Free;
      end;
      TryLoad(Format('%s %d, header %d', [SOURCES[I].Campaign, SOURCES[I].Mission, K]));
    end;
  end;

  Finish(Format('%d in the list of saves', [listed]));
end;


procedure TapButton(const aHint: UnicodeString; aInterface: TKMMasterControl);
const
  STEP = 8;
var
  X, Y: Integer;
  C: TKMControl;
begin
  for Y := 0 to gHostScreenHeight div STEP do
    for X := 0 to gHostScreenWidth div STEP do
    begin
      C := aInterface.HitControl(X * STEP, Y * STEP);
      if (C is TKMButton) and ((C.Hint = aHint) or (TKMButton(C).Caption = aHint)) then
      begin
        kam_touch(TOUCH_DOWN, 1, X * STEP * gHostUIScale, Y * STEP * gHostUIScale, 0, 0);
        kam_touch(TOUCH_UP, 1, X * STEP * gHostUIScale, Y * STEP * gHostUIScale, 0, 0);
        Exit;
      end;
    end;
  Check(False, 'there is no button "%s"', [aHint]);
end;


// Replays, and the save points in them, with the buttons that the player taps
procedure LoadsReplay;
const
  CASES = 6;
var
  I, K: Integer;
  base, bad: TBytes;
  packed_, S: TKMemoryStreamBinary;
begin
  WriteFiles(1);
  base := ReadBytes(SaveFile(EXT_SAVE_BASE));

  for K := 0 to CASES - 1 do
  begin
    WriteBytes(SaveFile(EXT_SAVE_BASE), Copy(base, 0, Length(base) * K div CASES));
    gGameApp.NewGameReplay(SaveFile(EXT_SAVE_BASE));
    CheckRefused(Format('replay, base save cut off %d', [K]));
  end;
  WriteBytes(SaveFile(EXT_SAVE_BASE), base);
  TapButton(gResTexts[TX_MENU_BACK], gGameApp.MainMenuInterface.MyControls);
  Check(TextOnScreen = '', 'the button does not lead back to the menu', []);

  for K := 0 to CASES - 1 do
  begin
    StartReplay(SAVE_NAME);
    TestPlay(50);
    Check(gGame.SavePoints.ContainsTick(1), 'the replay made no save point', []);

    packed_ := gGame.SavePoints[1].StreamCompressed;
    S := TKMemoryStreamBinary.Create;
    try
      packed_.Position := 0;
      S.LoadFromStreamCompressed(packed_);
      bad := ToBytes(S);
      I := Length(bad) * (K + 1) div (CASES + 1);
      Delete(bad, I, 1);
      S.Clear;
      S.WriteBuffer(bad[0], Length(bad));
      packed_.Clear;
      S.SaveToStreamCompressed(packed_);
    finally
      S.Free;
    end;

    TapButton(gResTexts[TX_REPLAY_RESTART], gGame.ActiveInterface.MyControls);
    CheckRefused(Format('save point without byte %d', [I]));
  end;

  Finish('from the menu and in the replay');
end;


initialization
  AddTest('loads sections', LoadsSections);
  AddTest('loads links', LoadsLinks);
  AddTest('loads cut off', LoadsCutOff);
  AddTest('loads random', LoadsRandom);
  AddTest('loads header', LoadsHeader);
  AddTest('loads replay', LoadsReplay);
end.
