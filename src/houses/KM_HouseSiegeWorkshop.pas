unit KM_HouseSiegeWorkshop;
{$I KaM_Remake.inc}
interface
uses
  KM_Defaults,
  KM_Houses;

const
  // What WareOrder[1] and WareOrder[2] of the workshop stand for
  SIEGE_WORKSHOP_ORDER: array [1..2] of TKMUnitType = (utCatapult, utBallista);
  // Timber and iron that one machine takes, this many of each
  SIEGE_MACHINE_COST = 5;

type
  // Builds siege machines to order and sends them to its rally point
  // A machine is a unit, not a ware, so the workshop has nothing in its output
  TKMHouseSiegeWorkshop = class(TKMHouseWFlagPoint)
  public
    function PickOrder: Byte; override;
    procedure ReleaseMachine(aUnitType: TKMUnitType);
  end;


implementation
uses
  KM_Hand, KM_HandsCollection,
  KM_UnitWarrior;


{ TKMHouseSiegeWorkshop }
//todo -cPractical: Pick an order and let the worker build it
function TKMHouseSiegeWorkshop.PickOrder: Byte;
begin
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
