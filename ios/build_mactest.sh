#!/bin/bash
# Builds the Mac self-test (ios/mactest.c) with the engine as a native macOS library, into ios/build/darwin.
# Needs `brew install fpc cmake ninja libogg libvorbis` and the sources in toolchain/ (see build_deps.sh).
# Run: cd ios/build/darwin && ./mactest <data dir> "only:campaign tpr" 100000   # results: <data dir>/Logs/selftest.txt
set -euo pipefail
IOS_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$IOS_DIR/.." && pwd)"
TC="${KAM_TOOLCHAIN:-$REPO/toolchain}"
OUT="$IOS_DIR/build/darwin"
mkdir -p "$OUT/deps"
if [ ! -d "$TC/fpc-3.2.2/packages/univint/units/aarch64-darwin" ]; then # once, after setup_fpc.sh
  SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"; export SDKROOT
  make -C "$TC/fpc-3.2.2" -j"$(sysctl -n hw.ncpu)" rtl_all packages_all OS_TARGET=darwin CPU_TARGET=aarch64 \
    OPT="-Fl$SDKROOT/usr/lib" PP="$TC/fpc-3.2.2/compiler/ppcrossa64" > "$TC/fpc-darwin.log" 2>&1 || { tail -30 "$TC/fpc-darwin.log"; exit 1; }
fi
if [ ! -f "$OUT/deps/libopenal.dylib" ]; then
  cmake -Wno-dev -G Ninja -S "$TC/openal-soft" -B "$OUT/cmake-openal" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DLIBTYPE=SHARED -DALSOFT_UTILS=OFF -DALSOFT_EXAMPLES=OFF -DALSOFT_TESTS=OFF -DALSOFT_INSTALL=OFF > /dev/null
  ninja -C "$OUT/cmake-openal" > "$OUT/openal.log" || { tail -30 "$OUT/openal.log"; exit 1; }
  cp -fL "$OUT/cmake-openal/libopenal.dylib" "$OUT/deps/"
  install_name_tool -id @rpath/libopenal.dylib "$OUT/deps/libopenal.dylib"
fi
clang -O2 -dynamiclib -fvisibility=hidden -Wall -Wno-unused-function -I"$TC/minimp3" -I"$TC/openal-soft/include" -I/opt/homebrew/include \
  -o "$OUT/deps/libbass.dylib" "$REPO/android/native/bass_android.c" -L"$OUT/deps" -L/opt/homebrew/lib \
  -lopenal -lvorbisfile -lvorbis -logg -install_name @rpath/libbass.dylib
# The engine opens the iPad app's OpenAL framework by name
mkdir -p "$OUT/deps/openal.framework" && ln -sf ../libopenal.dylib "$OUT/deps/openal.framework/openal"
# The engine opens @rpath/libGL.dylib (gl4es on the iPad): on the Mac that forwards to Apple's OpenGL
echo | clang -x c - -dynamiclib -o "$OUT/deps/libGL.dylib" -Wl,-reexport_framework,OpenGL -install_name @rpath/libGL.dylib
KAM_TARGET=darwin "$IOS_DIR/build_engine.sh"
clang -O2 -o "$OUT/mactest" "$IOS_DIR/mactest.c" -L"$OUT/deps" -lkamcore -lbass -lopenal \
  -framework GLUT -framework OpenGL -Wl,-rpath,@executable_path/deps
echo "ready: $OUT/mactest"
