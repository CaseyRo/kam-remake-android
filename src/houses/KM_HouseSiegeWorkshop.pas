unit KM_HouseSiegeWorkshop;
{$I KaM_Remake.inc}
interface
uses
  KM_Defaults,
  KM_Houses, KM_ResTypes;

const
  // What WareOrder[1] and WareOrder[2] of the workshop stand for
  SIEGE_WORKSHOP_ORDER: array [1..2] of TKMUnitType = (utCatapult, utBallista);
  // Timber and iron that one machine takes, this many of each
  SIEGE_MACHINE_COST = 5;

type
  // Builds siege machines to order and sends them to its rally point
  // A machine is a unit, not a ware, so the workshop has nothing in its output
  TKMHouseSiegeWorkshop = class(TKMHouseWFlagPoint)
  protected
    function CanProduceOrder(aId: Byte): Boolean; override;
  public
    function MachineInWork: TKMUnitType;
    function GetWorkProgress: Single;
    procedure ReleaseMachine(aUnitType: TKMUnitType);
  end;


implementation
uses
  KM_Hand, KM_HandsCollection,
  KM_Units, KM_UnitWarrior, KM_UnitTaskMining;


{ TKMHouseSiegeWorkshop }
function TKMHouseSiegeWorkshop.CanProduceOrder(aId: Byte): Boolean;
begin
  Result := (aId <= High(SIEGE_WORKSHOP_ORDER))
            and (WareOrder[aId] > 0)
            and gHands[Owner].Locks.SiegeAllowed
            and not gHands[Owner].Locks.GetUnitBlocked(SIEGE_WORKSHOP_ORDER[aId])
            // Serfs could carry a ware away before the carpenter gets to take all of them
            and (DeliveryMode <> dmTakeOut)
            and (CheckWareIn(wtTimber) >= SIEGE_MACHINE_COST)
            and (CheckWareIn(wtIron) >= SIEGE_MACHINE_COST);
end;


// The machine that the carpenter is building, if any
function TKMHouseSiegeWorkshop.MachineInWork: TKMUnitType;
begin
  if GetState = hstWork then
    Result := SIEGE_WORKSHOP_ORDER[fLastOrderProduced]
  else
    Result := utNone;
end;


// How far the machine in work is, from 0 to 1
function TKMHouseSiegeWorkshop.GetWorkProgress: Single;
begin
  if HasWorker and (TKMUnit(Worker).Task is TKMTaskMining) then
    Result := TKMTaskMining(TKMUnit(Worker).Task).GetWorkProgress
  else
    Result := 0;
end;


// The machine is finished: create it inside and let it out, it joins a group or goes to the rally point like any new soldier
procedure TKMHouseSiegeWorkshop.ReleaseMachine(aUnitType: TKMUnitType);
var
  machine: TKMUnitWarrior;
begin
  Assert(aUnitType in UNITS_SIEGE);

  machine := TKMUnitWarrior(gHands[Owner].TrainUnit(aUnitType, Self));
  machine.Visible := False; // It is still inside the workshop
  machine.Condition := UNIT_MAX_CONDITION; // Machines do not eat
  machine.SetActionGoIn(uaWalk, gdGoOutside, Self);
  if Assigned(machine.OnUnitTrained) then
    machine.OnUnitTrained(machine);
end;


end.
