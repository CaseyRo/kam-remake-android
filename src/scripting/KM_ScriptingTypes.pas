unit KM_ScriptingTypes;
{$I KaM_Remake.inc}
interface
uses
  KM_Defaults, KM_AITypes, KM_Points;

type
  TKMScriptEventType = (
    //*Area-Events-Reg*//
    evtBeacon,
    evtFieldBuilt,
    evtGameSpeedChanged,
    evtGroupBeforeOrderSplit,
    evtGroupHungry,
    evtGroupOrderAttackHouse,
    evtGroupOrderAttackUnit,
    evtGroupOrderLink,
    evtGroupOrderMove,
    evtGroupOrderSplit,
    evtHouseAfterDestroyed,
    evtHouseAfterDestroyedEx,
    evtHouseBuilt,
    evtHouseDamaged,
    evtHouseDeliveryModeChanged,
    evtHouseDestroyed,
    evtHouseFlagPointChanged,
    evtHousePlanDigged,
    evtHousePlanPlaced,
    evtHousePlanPlacedEx,
    evtHousePlanRemoved,
    evtHousePlanRemovedEx,
    evtHouseRepaired,
    evtHouseWareCountChanged,
    evtMarketTrade,
    evtMarketTradeEx,
    evtMissionStart,
    evtPeacetimeEnd,
    evtPlanFieldPlaced,
    evtPlanFieldRemoved,
    evtPlanRoadDigged,
    evtPlanRoadPlaced,
    evtPlanRoadRemoved,
    evtPlanWinefieldDigged,
    evtPlanWinefieldPlaced,
    evtPlanWinefieldRemoved,
    evtPlayerDefeated,
    evtPlayerVictory,
    evtRoadBuilt,
    evtTick,
    evtUnitAfterDied,
    evtUnitAfterDiedEx,
    evtUnitAttacked,
    evtUnitDied,
    evtUnitDismissed,
    evtUnitTrained,
    evtUnitWounded,
    evtWareProduced,
    evtWarriorEquipped,
    evtWarriorWalked,
    evtWinefieldBuilt,
    evtWoodcuttersModeChanged
    //*Area-Events-Reg*//
  );


  TKMScriptFileInfo = record
    FullFilePath: UnicodeString;
    FileName: UnicodeString;
    FileText: AnsiString;
  end;

  // Script error message
  TKMScriptErrorMessage = record
    GameMessage: UnicodeString; // Shown in game as Message box
    LogMessage: UnicodeString;  // Printed to Log (could be more detailed)
  end;

  TKMScriptErrorType = (seInvalidParameter, seException, sePreprocessorError, seCompileError, seCompileWarning, seCompileHint, seLog);

  TKMScriptErrorEvent = procedure (aType: TKMScriptErrorType; const aErrorString: UnicodeString; const aDetailedErrorString: UnicodeString = '') of object;

  // Set exported to PascalScript record type as packed.
  // PascalScript use packed records alignment by default,
  // thus without it in Delphi we could get garbage in the fields if they are not aligned same way as in PS
  //* AI defence position setup
  TKMDefencePositionInfo = packed record
    UID: Integer;
    X, Y: Integer;
    Radius: Integer;
    GroupID: Integer;
    Dir: TKMDirection;
    GroupType: TKMGroupType;
    PositionType: TKMAIDefencePosType;
    function ToStr: string;
  end;

  //* AI attack setup
  TKMAIAttackInfo = packed record
    UID: Integer;
    AttackType: TKMAIAttackType;
    HasOccured: Boolean;
    Delay: Cardinal;
    TotalMen: Integer;
    MeleeGroupCount: Integer;
    AntiHorseGroupCount: Integer;
    RangedGroupCount: Integer;
    MountedGroupCount: Integer;
    RandomGroups: Boolean;
    Target: TKMAIAttackTarget;
    CustomPosition: TKMPoint;
    function ToStr: string;
  end;

const
  SCRIPT_LOG_EXT = '.log.txt';


  // In scripts the siege machines come after all other unit types and not between the soldiers and the animals. Some maps (e.g. CiW 1x1) give
  // animals by number, GiveAnimalEx(30, X, Y), and that has to be the same animal as before there were machines
  function UnitTypeFromScript(aType: TKMUnitType): TKMUnitType;
  function UnitTypesFromScript(aTypes: TKMUnitTypeSet): TKMUnitTypeSet;
  function UnitTypeToScript(aType: TKMUnitType): TKMUnitType;


implementation
uses
  SysUtils, TypInfo;


const
  MACHINES_CNT = Ord(utBallista) - Ord(utCatapult) + 1;
  ANIMALS_CNT = Ord(ANIMAL_MAX) - Ord(ANIMAL_MIN) + 1;


function UnitTypeFromScript(aType: TKMUnitType): TKMUnitType;
begin
  Result := aType;
  case Ord(aType) - Ord(utCatapult) of // Any other number is not changed, it could be no unit at all
    0..ANIMALS_CNT - 1:                           Result := TKMUnitType(Ord(aType) + MACHINES_CNT);
    ANIMALS_CNT..ANIMALS_CNT + MACHINES_CNT - 1:  Result := TKMUnitType(Ord(aType) - ANIMALS_CNT);
  end;
end;


function UnitTypesFromScript(aTypes: TKMUnitTypeSet): TKMUnitTypeSet;
var
  UT: TKMUnitType;
begin
  Result := [];
  for UT in aTypes do
    Include(Result, UnitTypeFromScript(UT));
end;


function UnitTypeToScript(aType: TKMUnitType): TKMUnitType;
begin
  Result := aType;
  if aType in UNITS_SIEGE then
    Result := TKMUnitType(Ord(aType) + ANIMALS_CNT);
  if aType in UNITS_ANIMALS then
    Result := TKMUnitType(Ord(aType) - MACHINES_CNT);
end;


{ TKMDefencePositionInfo }
function TKMDefencePositionInfo.ToStr: string;
begin
  Result := Format('[%d:%d R=%d %s %s %s]',
                   [X, Y, Radius,
                    GetEnumName(TypeInfo(TKMDirection), Integer(Dir)),
                    GetEnumName(TypeInfo(TKMGroupType), Integer(GroupType)),
                    GetEnumName(TypeInfo(TKMAIDefencePosType), Integer(PositionType))]);
end;


{ TKMAIAttackInfo }
function TKMAIAttackInfo.ToStr: string;
begin
  Result := Format('[%d: Type=%s Occurred=%s, Delay=%d, TotalMen=%d, GroupsCount: %d, %d, %d, %d, RandomGroups=%s, Target=%s, Pos=%s]',
                   [UID,
                    GetEnumName(TypeInfo(TKMAIAttackType), Integer(AttackType)),
                    BoolToStr(HasOccured), Delay, TotalMen,
                    MeleeGroupCount, AntiHorseGroupCount, RangedGroupCount, MountedGroupCount,
                    BoolToStr(RandomGroups),
                    GetEnumName(TypeInfo(TKMAIAttackTarget), Integer(Target)),
                    CustomPosition.ToString]);
end;


end.

