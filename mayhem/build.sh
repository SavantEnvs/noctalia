#!/usr/bin/env bash
#
# mayhem/build.sh — builds noctalia's fuzz harnesses and a subset of its own unit tests.
#
# noctalia's meson build links one huge static library (noctalia_core) that needs a live
# Wayland/D-Bus/PipeWire/GL stack to even configure. The parsers we fuzz are self-contained, so this
# script compiles exactly the upstream translation units each harness/test needs (their link
# closure, listed below) with the flags meson uses (-std=c++23, -fno-strict-aliasing,
# -fno-strict-overflow, the NOCTALIA_UI_INSTALL_* defines), against the apt -dev packages the
# Dockerfile installs. Nothing is fetched: re-runnable offline.
#
#   mayhem/build-fuzz/   sanitized + SanCov objects   -> /mayhem/mayhem/out/<fuzzer>{,-standalone}
#   mayhem/build-test/   NORMAL-flag objects + tests   -> /mayhem/mayhem/out/tests/<name>_test, oracle
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${STANDALONE_FUZZ_MAIN:=/opt/mayhem/StandaloneFuzzTargetMain.c}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

SRC="${SRC:-/mayhem}"
cd "$SRC"
OUT="$SRC/mayhem/out"
mkdir -p "$OUT/tests"

PKGS="glib-2.0 gio-2.0 xkbcommon sdbus-c++ libical libwebp libwebpdemux libjxl libjxl_threads tomlplusplus nlohmann_json"
PKG_CFLAGS="$(pkg-config --cflags $PKGS)"
PKG_LIBS="$(pkg-config --libs $PKGS)"
COMMON="-std=c++23 -fno-strict-aliasing -fno-strict-overflow -w \
  -DNOCTALIA_UI_INSTALL_PREFIX=\"/usr/local\" -DNOCTALIA_UI_INSTALL_DATADIR=\"share\" \
  -I$SRC/src -I$SRC/lib -I$SRC -isystem $SRC/lib/third_party/wuffs \
  -isystem $SRC/third_party/material_color_utilities $PKG_CFLAGS"

# ── Link closures (upstream sources) ──────────────────────────────────────────
BASE="lib/core/application_identity.cpp lib/core/log.cpp"
I18N="lib/i18n/i18n.cpp lib/i18n/i18n_service.cpp lib/i18n/language_tag.cpp lib/core/files/resource_paths.cpp"
TIME="src/time/time_format.cpp $I18N"
KEYFILE="src/system/freedesktop_key_file.cpp"
URISTR="lib/util/string_utils.cpp src/net/uri.cpp"
ICAL="src/calendar/ical_parser.cpp src/calendar/calendar_reminders.cpp src/calendar/event_link.cpp
  lib/render/core/color.cpp src/system/day_night_schedule.cpp lib/util/string_utils.cpp"
RASTER="lib/render/codecs/raster_decoder.cpp lib/render/codecs/heif_library.cpp lib/render/core/image_orientation.cpp"
MCU=$(printf 'third_party/material_color_utilities/cpp/%s.cc ' cam/cam cam/hct cam/hct_solver contrast/contrast \
  dislike/dislike dynamiccolor/dynamic_color dynamiccolor/dynamic_scheme dynamiccolor/material_dynamic_colors \
  palettes/tones quantize/lab scheme/scheme_content scheme/scheme_fruit_salad scheme/scheme_monochrome \
  scheme/scheme_rainbow scheme/scheme_tonal_spot temperature/temperature_cache utils/utils)
TEMPLATE="src/theme/template_engine.cpp src/config/atomic_file.cpp src/system/icon_resolver.cpp src/system/process.cpp
  src/theme/color.cpp src/theme/hook_runner.cpp src/theme/kde_color_scheme.cpp src/theme/firefox_theme/css.cpp
  src/theme/firefox_theme/firefox_theme.cpp src/theme/firefox_theme/manifest.cpp
  src/theme/firefox_theme/native_messaging.cpp src/theme/firefox_theme/settings.cpp src/cli/help.cpp src/cli/parse.cpp
  lib/core/inotify/inotify.cpp lib/core/files/resource_paths.cpp $KEYFILE $MCU"
PALETTE="src/theme/fixed_palette_json.cpp"
PLUGIN="src/scripting/plugin_manifest.cpp src/scripting/plugin_layer_config.cpp src/scripting/plugin_panel_shell.cpp
  lib/core/input/key_chord.cpp lib/core/ui_strings.cpp"
PLUGIN_TEST="$PLUGIN src/scripting/plugin_lint.cpp src/scripting/plugin_i18n.cpp src/shell/bar/widget_action.cpp
  src/shell/bar/widget_gesture.cpp src/cli/help.cpp src/cli/parse.cpp $I18N"
SWAY="src/compositors/sway/sway_event_handler.cpp src/compositors/sway/sway_runtime.cpp
  src/compositors/sway/sway_workspace_backend.cpp src/compositors/unix_socket.cpp src/system/process.cpp"

# harness name -> its upstream sources (BASE is added to all)
declare -A FUZZ=(
  [fuzz_time_format]="$TIME"
  [fuzz_key_file]="$KEYFILE"
  [fuzz_uri_string]="$URISTR"
  [fuzz_ical_parser]="$ICAL"
  [fuzz_raster_decode]="$RASTER"
  [fuzz_template_engine]="$TEMPLATE"
  [fuzz_palette_json]="$PALETTE"
  [fuzz_plugin_manifest]="$PLUGIN"
  [fuzz_sway_tree]="$SWAY"
)
# upstream unit test -> its sources
declare -A TESTS=(
  [time_format]="$TIME"
  [freedesktop_key_file]="$KEYFILE"
  [ical_parser]="$ICAL"
  [ico_decoder]="$RASTER"
  [webp_decoder]="$RASTER"
  [string_utils]="lib/util/string_utils.cpp"
  [fixed_palette_json]="$PALETTE"
  [plugin_manifest]="$PLUGIN_TEST"
  [sway_workspace_backend]="$SWAY"
)

obj_of() { echo "$2/$(echo "$1" | tr '/' '_').o"; }

# compile_all <objdir> <flags> <sources...>: every source once, in parallel.
compile_all() {
  local dir=$1 flags=$2; shift 2
  mkdir -p "$dir"
  printf '%s\n' "$@" | sort -u | DIR="$dir" FLAGS="$flags" CXX="$CXX" xargs -P"$MAYHEM_JOBS" -I{} \
    bash -c 'set -e; o="$DIR/$(echo "{}" | tr / _).o"; x=""
      # Vendored Wuffs dispatches through C vtables of type-erased function pointers, which UBSan
      # -fsanitize=function flags on every image decode under C++. Relax only that check, only here.
      [ "{}" != lib/render/codecs/raster_decoder.cpp ] || x="-fno-sanitize=function"
      $CXX $FLAGS $x -c "{}" -o "$o"'
}

# ── 1) Fuzz build: project sources with sanitizers + SanCov, DWARF 3 ─────────────
FUZZ_FLAGS="$COMMON -O1 $SANITIZER_FLAGS -fsanitize=fuzzer-no-link $DEBUG_FLAGS"
FB="$SRC/mayhem/build-fuzz"
all_src="$BASE"
for h in "${!FUZZ[@]}"; do all_src="$all_src ${FUZZ[$h]}"; done
# shellcheck disable=SC2086
compile_all "$FB" "$FUZZ_FLAGS" $all_src
$CXX $FUZZ_FLAGS -c "$SRC/tests/test_identity.cpp" -o "$FB/test_identity.o"
$CXX $FUZZ_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o "$FB/lsan_off.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$FB/standalone_main.o"
# The standalone reproducer has no libFuzzer runtime; with sanitizers on, their runtime supplies the
# SanCov callbacks. With SANITIZER_FLAGS empty, take them from libFuzzer's no-main runtime instead.
STANDALONE_EXTRA=""
[ -n "$SANITIZER_FLAGS" ] || STANDALONE_EXTRA="$($CXX -print-file-name=libclang_rt.fuzzer_no_main-x86_64.a)"
for h in "${!FUZZ[@]}"; do
  objs="$FB/test_identity.o $FB/lsan_off.o"
  for s in $BASE ${FUZZ[$h]}; do objs="$objs $(obj_of "$s" "$FB")"; done
  $CXX $FUZZ_FLAGS -I"$SRC/mayhem/harnesses" -c "$SRC/mayhem/harnesses/$h.cpp" -o "$FB/$h.o"
  # shellcheck disable=SC2086
  $CXX $FUZZ_FLAGS $LIB_FUZZING_ENGINE "$FB/$h.o" $objs $PKG_LIBS -o "$OUT/$h" &
  # shellcheck disable=SC2086
  $CXX $FUZZ_FLAGS "$FB/standalone_main.o" "$FB/$h.o" $objs $STANDALONE_EXTRA $PKG_LIBS -o "$OUT/$h-standalone" &
done
wait
for h in "${!FUZZ[@]}"; do [ -x "$OUT/$h" ] && [ -x "$OUT/$h-standalone" ] || { echo "missing $h" >&2; exit 1; }; done

# ── 2) Test build: NORMAL flags (no sanitizers), upstream unit tests + known-answer oracle ──
TEST_FLAGS="$COMMON -O1 -g $COVERAGE_FLAGS"
TB="$SRC/mayhem/build-test"
all_src="$BASE"
for t in "${!TESTS[@]}"; do all_src="$all_src ${TESTS[$t]}"; done
all_src="$all_src $ICAL $TIME $KEYFILE $RASTER $PALETTE $TEMPLATE"
# shellcheck disable=SC2086
compile_all "$TB" "$TEST_FLAGS" $all_src
$CXX $TEST_FLAGS -c "$SRC/tests/test_identity.cpp" -o "$TB/test_identity.o"
for t in "${!TESTS[@]}"; do
  objs="$TB/test_identity.o"
  for s in $BASE ${TESTS[$t]}; do objs="$objs $(obj_of "$s" "$TB")"; done
  # shellcheck disable=SC2086
  $CXX $TEST_FLAGS "$SRC/tests/${t}_test.cpp" $objs $PKG_LIBS $COVERAGE_FLAGS -o "$OUT/tests/${t}_test" &
done
objs="$TB/test_identity.o"
for s in $(printf '%s\n' $BASE $ICAL $TIME $KEYFILE $RASTER $PALETTE $TEMPLATE | sort -u); do objs="$objs $(obj_of "$s" "$TB")"; done
# shellcheck disable=SC2086
$CXX $TEST_FLAGS "$SRC/mayhem/oracle/noctalia_oracle.cpp" $objs $PKG_LIBS $COVERAGE_FLAGS -o "$OUT/tests/noctalia_oracle" &
wait
for t in "${!TESTS[@]}" ; do [ -x "$OUT/tests/${t}_test" ] || { echo "missing test $t" >&2; exit 1; }; done
[ -x "$OUT/tests/noctalia_oracle" ]
echo "build.sh: OK"
