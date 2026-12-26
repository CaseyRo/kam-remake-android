unit KM_ResWallTexts;
{$I KaM_Remake.inc}
interface

type
  // The game's text files have no words for walls and gates. They come from the player's own copy of the game, so the few texts are here
  TKMWallText = (
    wtxNone,
    wtxWall,
    wtxGate,
    wtxBuild,         // Name of the tool in the build menu
    wtxBuildHint,
    wtxTask,          // What the labourer is doing
    wtxStretchOne,    // The stretch that is being drawn: one piece and its stones
    wtxStretch,       // The same: how many pieces and stones
    wtxBecomesGate,
    // Why there can be no piece on a tile
    wtxUnexplored,
    wtxRoadFirst,
    wtxOnField,
    wtxInTheWay,
    wtxNobodyWalks,
    wtxEntrance,
    wtxLimit,
    // Panel of a piece
    wtxRepairHint,
    wtxGateAutomatic,
    wtxGateShut,
    wtxGateOpen
  );


function WallText(aText: TKMWallText): UnicodeString;


implementation
uses
  KM_ResLocales;


const
  LANGUAGES: array [0..2] of AnsiString = ('eng', 'dut', 'ger');

  TEXTS: array [TKMWallText, 0..2] of UnicodeString = (
    ('', '', ''),
    ('Wall', 'Muur', 'Mauer'),
    ('Gate', 'Poort', 'Tor'),
    ('Construct wall', 'Muur bouwen', 'Mauer bauen'),
    ('Construct walls|On a road it becomes a gate',
     'Muren bouwen|Op een weg wordt het een poort',
     'Mauerbau|Auf einer Straße wird daraus ein Tor'),
    ('Constructing wall', 'Muur bouwen', 'Baut Mauer'),
    ('1 piece, %d stones', '1 stuk, %d stenen', '1 Stück, %d Steine'),
    ('%d pieces, %d stones', '%d stukken, %d stenen', '%d Stück, %d Steine'),
    ('Becomes a gate', 'Wordt een poort', 'Wird ein Tor'),

    ('Not explored yet', 'Nog niet verkend', 'Noch nicht erkundet'),
    ('The road must be finished first', 'Eerst moet de weg klaar zijn', 'Erst muss die Straße fertig sein'),
    ('Not on a field', 'Niet op een akker of wijngaard', 'Nicht auf Acker oder Weinfeld'),
    ('Something is in the way', 'Er staat iets in de weg', 'Da ist etwas im Weg'),
    ('Nobody can walk here', 'Hier kan niemand lopen', 'Hier kann niemand gehen'),
    ('Not in front of an entrance', 'Niet voor een ingang', 'Nicht vor einem Eingang'),
    ('No more than %d pieces', 'Niet meer dan %d stukken', 'Nicht mehr als %d Stück'),

    ('Switch on/off repair of the whole wall', 'Reparatie van de hele muur in-/uitschakelen', 'Reparatur der ganzen Mauer ein-/ausschalten'),
    ('Automatic:|shuts when enemies come', 'Automatisch:|sluit als de vijand komt', 'Automatisch:|schließt vor Feinden'),
    ('Kept shut:|nobody gets through', 'Blijft dicht:|niemand kan erdoor', 'Bleibt zu:|Niemand kommt durch'),
    ('Held open:|also for enemies', 'Blijft open:|ook voor vijanden', 'Bleibt offen:|auch für Feinde')
  );


// In the language of the game, or else in English
function WallText(aText: TKMWallText): UnicodeString;
var
  I: Integer;
begin
  Result := TEXTS[aText, 0];

  for I := 1 to High(LANGUAGES) do
    if gResLocales.UserLocale = LANGUAGES[I] then
      Result := TEXTS[aText, I];
end;


end.
