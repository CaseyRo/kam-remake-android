# KaM Remake for iPad (and Apple-silicon Macs)

An iOS host for the KaM Remake engine, built on the Android port in this repository: the same Pascal engine
(`android/pascal/kamcore.lpr`, compiled with Free Pascal for `aarch64-ios`) behind a small UIKit app (`host/main.m`).
The engine draws through gl4es into an OpenGL ES view. On an Apple-silicon Mac the same build runs as a
"Designed for iPad" app.

**Game data is not included.** You need your own copy of *Knights and Merchants: The Peasants Rebellion* and the
KaM Remake installer; see `android/README.md` for how the data folders are extracted.

## Build

Needs Xcode, `brew install fpc xcodegen cmake ninja ffmpeg`, and the Lazarus sources in `toolchain/lazarus`
(as for the Android port).

| Step | Command | Notes |
|---|---|---|
| FPC runtime for iOS | `ios/setup_fpc.sh` | once |
| Native libraries | `ios/build_deps.sh` | once: gl4es, OpenAL Soft, ogg/vorbis, BASS shim |
| Signing | copy `ios/local.env.example` to `ios/local.env` | your team ID and bundle ID |
| Engine | `ios/build_engine.sh` | about 90 seconds |
| iPad | `ios/run_ipad.sh [seconds]` | builds, installs, runs with the console in `ios/run-ipad.log` |
| Game data to the iPad | `ios/push_data.sh` | once per install |
| Mac | `ios/run_mac.sh` | bundles the data into the app; `KAM_MOD=../mods/friendly ios/run_mac.sh` also bundles that mod (kept in sync on every start; a plain build removes it) |
| Mac self-test | `ios/build_mactest.sh` | the engine as a macOS library with `ios/mactest.c`; no iPad or signing needed |
| TestFlight | `ios/testflight.sh <build number>` | archives and uploads; see below if the upload fails |

PascalScript on ARM64: the `src/ext/pascalscript_submodule` checkout carries local changes (native aarch64 caller
and script method thunk). They are saved in `ios/patches/pascalscript-aarch64.patch`; on a fresh checkout apply it
inside the submodule with `git apply ../../../ios/patches/pascalscript-aarch64.patch`.

TestFlight upload: give `testflight.sh` an App Store Connect API key (`KAM_ASC_KEY`, `KAM_ASC_KEY_ID`, `KAM_ASC_ISSUER`; build 7 went up that
way). With the account of Xcode the upload can stop with `exportArchive Failed to Use Accounts` ("App Store Connect access ... is required"). Then open
the archive in Xcode (`open -a Xcode ios/build/KaM.xcarchive`) and upload it from the Organizer (Distribute App > TestFlight & App Store), as for build 6.
A group with automatic distribution gets every upload at once, so try a build on an iPad first.

In TestFlight builds every mission on the campaign map is open (`KAM_ALL_MISSIONS`, set by `testflight.sh`), because siege weapons and walls only begin
in mission 11. The progress of the player stays as it is. `KAM_ALL_MISSIONS=1` does the same for `mactest` and `play_mac.sh`.

Before an upload: does this build write something else into a save than the last one, or does it accept other mission scripts? Then raise the number
in `KM_Revision.inc`. The game marks saves with another number as unsupported. Without that it offers saves it can not read: build 6 ended on
saves of build 2, because the scripts of 55 missions compiled for the first time in between.

Videos: the game's `.avi` clips are played from `.mp4` files of the same name next to them (convert with ffmpeg).

App icon: put a 1024 x 1024 `icon-1024.png` into `ios/host/Assets.xcassets/AppIcon.appiconset/` (not tracked).

## Testing

- `cd ios/build/darwin && ./mactest <data dir> "only:campaign tpr" 100000` runs the self-test on the Mac; `maps` runs the
  single maps. Campaigns can run side by side, each with its own data folder: FPC locks every file it opens. Check that
  the log has no "OpenAL could not be initialized": without sound the test skips the script sounds.
- The self-test starts every mission with the same random seed and only counts its own ticks, so it plays the same game every time. Each result
  line ends with the seed after the last tick and a checksum of all units and houses: equal in two builds means that the change between
  them did not alter that mission.
- `ios/selftest_mac.sh <out dir>` runs all of it in parallel, 200 ticks per item. With `long` after the folder it plays 6000 ticks, in which
  the computer players build and fight. Both compare every item with `android/pascal/selftest_base.txt`, the game before the siege weapons,
  and fail when a mission without siege weapons plays differently. After an upstream merge or a change to the simulation, look at
  each difference, then copy `<out dir>/states.txt` of both runs into that file.
- `ios/selftest_mac.sh <out dir> siege` only checks the siege weapons against `Docs/siege-weapons.md` and prints what it measured
  (`"only:siege melee"`: one of the tests). `walls` does the same for walls and gates and `Docs/walls.md`.
- `ios/selftest_mac.sh <out dir> loads` breaks saves in about 1,000 ways and loads each of them. The player always has to end up in the menu with
  the reason, and the next game has to play like in a fresh app. `KAM_LOADS=5000:200` in front, with `"only:loads random"` or
  `"only:loads header"`, tries the 200 random cases from number 5000 on, for each of 3 saves. A refused save keeps 2 to 3 MB of memory, so better
  run many small ranges than a large one.
- `ios/play_mac.sh <dir> start`, then `"tap X Y" "shot name"`, plays and photographs the game. `start scene` begins in front of an enemy
  tower, with catapults, ballistas and a siege workshop at work, `start "scene walls"` in a town that builds walls and gates. `KAM_LANG=ger`
  plays in German.
- `KAM_STDIN=1 ./mactest <data dir>` takes `tap X Y`, `right X Y`, `key VK` and `shot FILE.ppm` from stdin. `down X Y`, `move X Y` and `up X Y`
  drag the mouse, `touch ACTION FINGERS X0 Y0 X1 Y1` are the touches of the iPad (the numbers are in `ios/mactest.c`).
  `KAM_SIZE=2266x1488 KAM_DENSITY=2` gives the interface size and fonts of an iPad mini.
- FPC 3.2.2 has no inline variables and no `System.` unit names; upstream uses both, so check for them after a merge.
- `KAM_SELFTEST=all ios/run_ipad.sh 540` starts every mission and map (see `android/pascal/KM_AndroidSelfTest.pas`).
- `KAM_TAPS="12:548,340;15:300,200"` taps those buffer pixels (native resolution, not UI units) at the given seconds after start.
- `KAM_LOG_INPUT=1` logs hardware key, mouse and wheel events.

## What differs from the Android port

- Game speed button next to the minimap, optional sidebar on the right (Options > Mods).
- Achievements (`src/game/KM_Achievements.pas`), reported to Game Center when the app is signed for it.
  The identifiers and icons are in `ios/gamecenter/`.
- Hardware keyboard and mouse; hold Space and move the pointer to pan the map. Right button: a secondary click
  (two-finger click on a trackpad), or Control/Option-click for a mouse or trackpad without one.
- The view keeps a landscape shape of at most 4:3; windows too small to play in show a hint instead.
  It stays inside the safe area on the left, top and right (Android: clear of a camera cutout).

## Touch and interface size (both ports, `android/pascal/KM_AndroidExports.pas`)

- In game the interface shrinks by up to 20% when that fits the whole sidebar (576 UI units, the desktop
  1024x576 minimum) on screen; otherwise (phones) the sidebar scrolls by drag or wheel and shows a scroll
  indicator on its right edge.
- A touch that lands next to a control (on a background or caption) goes to the nearest control within
  22 pt (iOS) / 24 dp (Android), so every control has a 44 pt / 48 dp touch area.
- Stacked rows cannot borrow space from a neighbour, so they get taller: Options check boxes, radio rows and
  the interface size list are 38 UI units apart (44 pt on an 11-inch iPad at 150%), in-game save/load list
  rows 32. The Options sections then no longer fit one screen: they scroll (drag, wheel or scroll bar) above a
  pinned Back button. Desktop builds keep 20.
- To see the phone-shaped sidebar scroll on a Mac, run the iPad app (`ios/run_mac.sh`), set Options >
  Interface size to 150% and drag the window wide and low, e.g. 1400x640 pt: the in-game UI is then 427 units
  tall, too far below 576 to shrink, and the sidebar scrolls with its indicator.
