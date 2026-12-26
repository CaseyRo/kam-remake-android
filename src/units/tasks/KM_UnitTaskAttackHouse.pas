unit KM_UnitTaskAttackHouse;
{$I KaM_Remake.inc}
interface
uses
  Classes, SysUtils, Math,
  KM_CommonClasses, KM_Defaults, KM_Houses, KM_Units, KM_UnitWarrior, KM_Points;


type
  // Attack a house
  TKMTaskAttackHouse = class(TKMUnitTask)
  private
    fOrderHouse: TKMHouse; // What we were sent against
    fHouse: TKMHouse; // What we attack: the same, or another piece of that wall
    function SpreadsAlongWall: Boolean;
    function FindPieceOfWall: Boolean;
  public
    constructor Create(aWarrior: TKMUnitWarrior; aHouse: TKMHouse);
    constructor Load(LoadStream: TKMemoryStream); override;
    procedure SyncLoad; override;
    destructor Destroy; override;

    property House: TKMHouse read fOrderHouse;

    function WalkShouldAbandon: Boolean; override;
    function Execute: TKMTaskResult; override;
    procedure Save(SaveStream: TKMemoryStream); override;
  end;


implementation
uses
  KM_Entity,
  KM_HandsCollection, KM_HouseWall,
  KM_Resource, KM_ResSound, KM_ResTypes, KM_ResUnits, KM_Terrain,
  KM_Sound, KM_Projectiles, KM_GameParams, KM_UnitGroup;


const
  MeleeSoundsHouse: array [0..12] of TKMSoundEffectOriginal = (
    sfxMelee37, sfxMelee38, sfxMelee39, sfxMelee40, sfxMelee41,
    sfxMelee42, sfxMelee43, sfxMelee47, sfxMelee51, sfxMelee52,
    sfxMelee53, sfxMelee54, sfxMelee57
  );


{ TKMTaskAttackHouse }
constructor TKMTaskAttackHouse.Create(aWarrior: TKMUnitWarrior; aHouse: TKMHouse);
begin
  inherited Create(aWarrior);
  fType := uttAttackHouse;
  fOrderHouse := aHouse.GetPointer;
  fHouse := aHouse.GetPointer;
end;


constructor TKMTaskAttackHouse.Load(LoadStream: TKMemoryStream);
begin
  inherited;
  LoadStream.CheckMarker('TaskAttackHouse');
  LoadStream.Read(fOrderHouse, 4);
  LoadStream.Read(fHouse, 4);
end;


procedure TKMTaskAttackHouse.SyncLoad;
begin
  inherited;
  fOrderHouse := gHands.GetHouseByUID(Integer(fOrderHouse));
  fHouse := gHands.GetHouseByUID(Integer(fHouse));
end;


destructor TKMTaskAttackHouse.Destroy;
begin
  gHands.CleanUpHousePointer(fOrderHouse);
  gHands.CleanUpHousePointer(fHouse);
  inherited;
end;


// Along a straight wall there is only one tile from which a man can hit a piece. So the soldiers of a group spread over the pieces beside the one
// they were sent against. Machines all shoot at the same piece
function TKMTaskAttackHouse.SpreadsAlongWall: Boolean;
begin
  Result := (fOrderHouse.HouseType = htWall) and not TKMUnitWarrior(fUnit).IsRanged;
end;


// The piece that we were sent against if nobody of our group is there, or else the next free one. Rather one on our side of it, so that nobody has to
// cross the way of the others
function TKMTaskAttackHouse.FindPieceOfWall: Boolean;
const
  OCCUPIED_HANDICAP = 100; // The farthest free piece is better than being the second one at a piece

  function GetOthers(aPiece: TKMHouse): Integer;
  var
    I: Integer;
    group: TKMUnitGroup;
    U: TKMUnitWarrior;
  begin
    Result := 0;
    group := TKMUnitGroup(TKMUnitWarrior(fUnit).Group);
    for I := 0 to group.Count - 1 do
    begin
      U := group.Members[I];
      if (U <> fUnit) and (U.Task is TKMTaskAttackHouse) and (U.Task.Phase > 0) // Not when he is still looking for a piece
      and (TKMTaskAttackHouse(U.Task).fHouse = aPiece) then
        Inc(Result);
    end;
  end;

var
  I: Integer;
  bid, bestBid: Single;
  pieces: TKMHouseArray;
  best: TKMHouse;
begin
  best := nil;
  bestBid := MaxSingle;
  pieces := TKMHouseWall(fOrderHouse).GetConnected(False, WALL_ATTACK_RADIUS);
  for I := 0 to High(pieces) do
    if TKMHouseWall(pieces[I]).HasRoomFor(fUnit) then
    begin
      bid := GetOthers(pieces[I]) * OCCUPIED_HANDICAP
             + pieces[I].Position.GetLengthDiag(fOrderHouse.Position) * 2
             + pieces[I].Position.GetLengthDiag(fUnit.Position);
      if bid < bestBid then
      begin
        bestBid := bid;
        best := pieces[I];
      end;
    end;

  Result := best <> nil;
  if not Result then
    best := fOrderHouse;

  if fHouse <> best then
  begin
    gHands.CleanUpHousePointer(fHouse);
    fHouse := best.GetPointer;
  end;
end;


function TKMTaskAttackHouse.WalkShouldAbandon: Boolean;
begin
  Result := fHouse.IsDestroyed;
  if Result or not SpreadsAlongWall then Exit;

  if fOrderHouse.IsDestroyed then
    // The job is done, but nobody leaves a piece that he has already broken by half
    Result := (fPhase <= 1) or (2 * fHouse.GetHealth >= fHouse.MaxHealth)
  else
    // On the way: somebody else is in front of the piece now
    Result := (fPhase = 1) and not TKMHouseWall(fHouse).HasRoomFor(fUnit);
end;


function TKMTaskAttackHouse.Execute: TKMTaskResult;
const
  WAIT_FOR_ROOM = 20; //Ticks until he looks again
  PUSHED_AWAY = 5; //Who comes later pushes the others about. If they came back at once, they would never come to rest
  GO_BACK_TRIES = 5; //In a crowd a shooter can end up beside his place again. Until the next shot
var
   AnimLength: Integer;
   Delay, Cycle: Integer;
   closest: TKMPoint;
begin
  Result := trTaskContinues;

  if WalkShouldAbandon then
  begin
    //If the house is destroyed drop the task
    if not SpreadsAlongWall or fOrderHouse.IsDestroyed then
    begin
      Result := trTaskDone;
      Exit;
    end;
    fPhase := 0; //The wall goes on beside our piece
  end;

  if (fPhase = 0) and SpreadsAlongWall and not FindPieceOfWall then
  begin
    //Wait near the wall until a man or a piece falls there
    if fOrderHouse.GetDistance(fUnit.Position) > WALL_ATTACK_RADIUS + PUSHED_AWAY then
      fUnit.SetActionWalkToHouse(fOrderHouse, WALL_ATTACK_RADIUS)
    else
      fUnit.SetActionStay(WAIT_FOR_ROOM, uaWalk);
    Exit;
  end;

  with TKMUnitWarrior(fUnit) do
    case fPhase of
      0:  if IsRanged then
            if fHouse.GetDistance(Position) < GetFightMinRange then
              //Archer is too close, try to step back to the minimum range
              SetActionWalkFromHouse(fHouse, GetFightMinRange)
            else
            if fHouse.GetDistance(Position) > GetFightMaxRange then
              SetActionWalkToHouse(fHouse, GetFightMaxRange)
            else
              SetActionStay(0, uaWalk)
          else
            SetActionWalkToHouse(fHouse, 1);
      1:  begin
            if IsRanged then
            begin
              //Machines go on stepping back until they are far enough
              if (UnitType in UNITS_SIEGE) and (fHouse.GetDistance(Position) < GetFightMinRange) then
              begin
                SetActionStay(0, uaWalk);
                fPhase := 0;
                Exit;
              end;

              //Archers can do nothing to a wall. When they are in a group with machines they come along, and shoot at everybody they see from there
              if (fHouse.HouseType = htWall) and (TKMHouseWall.DamageFactor(UnitType) = 0) then
              begin
                Direction := KMGetDirection(PositionNext, fHouse.Entrance);
                FaceDir := Direction;
                SetActionStay(0, uaWalk);
                Result := trTaskDone;
                Exit;
              end;

              //Check if the walk failed
              if (fHouse.GetDistance(Position) < GetFightMinRange) or (fHouse.GetDistance(Position) > GetFightMaxRange) then
              begin
                SetActionStay(0, uaWalk);
                if fPhase2 > 0 then
                begin
                  //He was in range when he shot, but somebody has pushed him aside while he reloaded. So he goes back
                  Dec(fPhase2);
                  fPhase := 0;
                  Exit;
                end;
                Result := trTaskDone;
                Exit;
              end;

              //Calculate base aiming delay
              Delay := AimingDelay;

              //Prevent rate of fire exploit by making archers pause for longer if they shot recently
              Cycle := Max(gRes.Units[UnitType].UnitAnim[uaWork, Direction].Count, 1) - FiringDelay;
              if NeedsToReload(Cycle) then
                Delay := Delay + Cycle - (gGameParams.Tick - LastShootTime);

              SetActionLockedStay(Delay,uaWork); //Pretend to aim

              if not KMSamePoint(Position, fHouse.GetClosestCell(Position)) then //Unbuilt houses can be attacked from within
                Direction := KMGetDirection(PositionNext, fHouse.Entrance); //Look at house

              if gMySpectator.FogOfWar.CheckTileRevelation(Round(PositionF.X), Round(PositionF.Y)) >= 255 then
              case UnitType of
                utCrossbowman: gSoundPlayer.Play(sfxCrossbowDraw, PositionF); //Aiming
                utBowman:     gSoundPlayer.Play(sfxBowDraw,      PositionF); //Aiming
                utRogue,
                utCatapult,
                utBallista:    ; //They have no aiming sound. The machines are wound up during the animation, see TKMUnitActionStay.MakeSound
                else           raise Exception.Create('Unknown shooter');
              end;
            end
            else
            begin
              //Check if the walk failed
              if fHouse.GetDistance(Position) > GetFightMaxRange then
              begin
                SetActionStay(0, uaWalk);
                Result := trTaskDone;
                Exit;
              end;
              SetActionLockedStay(0,uaWork,False); //Melee units pause after the hit
              closest := fHouse.GetClosestCell(PositionNext);
              if not KMSamePoint(PositionNext, closest) then //Unbuilt houses can be attacked from within
                Direction := KMGetDirection(PositionNext, closest); //Look at house

            end;
          end;
      2:  begin
            // Special case - Rogue, he has AimSoundDelay
            if UnitType = utRogue then
              SetActionLockedStay(AimSoundDelay, uaWork, False) //Start shooting before sound
            else
            begin
              Inc(fPhase); // Skip Rogue special phase
              if IsRanged then
                SetActionLockedStay(FiringDelay, uaWork, False) //Start shooting
              else
                SetActionLockedStay(6, uaWork, False); //Start the hit
            end;
          end;
      3:  begin
            gSoundPlayer.Play(sfxSlingerShoot, PositionF);
            SetActionLockedStay(FiringDelay - AimSoundDelay, uaWork, False, 0, AimSoundDelay) //Start shooting before sound
          end;
      4:  begin
            if IsRanged then
            begin
              // Launch the missile and forget about it
              // Shooting range is not important now, houses don't walk (except Howl's Moving Castle perhaps)
              //todo -cComplicated: Rogue should launch rock part on ROGUE_FIRING_DELAY like they do in ActionFight (animation looks wrong now)
              gProjectiles.AimTargetHouse(PositionF, fHouse, ProjectileType, fUnit, RangeMax, RangeMin);

              SetLastShootTime; //Record last time the warrior shot
              AnimLength := gRes.Units[UnitType].UnitAnim[uaWork, Direction].Count;
              //Reload for next attack. In a breach he would hold up everybody behind him, so where there are walls others can push him aside meanwhile
              if gTerrain.WallCount > 0 then
              begin
                SetActionStay(AnimLength - FiringDelay, uaWork, False, 0, FiringDelay);
                fPhase2 := GO_BACK_TRIES;
              end
              else
                SetActionLockedStay(AnimLength - FiringDelay, uaWork, False, 0, FiringDelay);
              fPhase := 0; //Go for another shot (will be 1 after inc below)
            end
            else
            begin
              SetActionLockedStay(6, uaWork, False, 0, 6); // Pause for next attack

              //All melee units do 2 damage per strike
              fHouse.AddDamage(2, fUnit);

              //Play a sound. We should not use KaMRandom here because sound playback depends on FOW and is individual for each player
              if gMySpectator.FogOfWar.CheckTileRevelation(Position.X, Position.Y) >= 255 then
                gSoundPlayer.Play(MeleeSoundsHouse[Random(Length(MeleeSoundsHouse))], PositionF);

              fPhase := 1; //Go for another hit (will be 2 after inc below)
            end;
          end;
    end;

  Inc(fPhase);
end;


procedure TKMTaskAttackHouse.Save(SaveStream: TKMemoryStream);
begin
  inherited;

  SaveStream.PlaceMarker('TaskAttackHouse');
  SaveStream.Write(fOrderHouse.UID);
  SaveStream.Write(fHouse.UID);
end;


end.
