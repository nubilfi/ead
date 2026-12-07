#!/usr/bin/env bash
# build-rnnoise.sh: build librnnoise_ladspa.so without cmake
# SPDX-License-Identifier: MIT
#
# The RNNoise LADSPA plugin from noise-suppression-for-voice is small and self contained
# This script compiles it with plain gcc/g++ so that no cmake or root access is needed
# Output: linux/lib/librnnoise_ladspa.so
#
# Source is taken from $NSFV_DIR when set, otherwise cloned to a temp dir

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
OUT_DIR="$SCRIPT_DIR/lib"
OUT="$OUT_DIR/librnnoise_ladspa.so"
TMP=""
cleanup() { if [ -n "${TMP:-}" ]; then rm -rf "$TMP"; fi; }
trap cleanup EXIT

command -v gcc >/dev/null || {
	echo "gcc is required" >&2
	exit 1
}
command -v g++ >/dev/null || {
	echo "g++ is required" >&2
	exit 1
}

if [ -n "${NSFV_DIR:-}" ] && [ -d "$NSFV_DIR/external/rnnoise/src" ]; then
	SRC="$NSFV_DIR"
else
	command -v git >/dev/null || {
		echo "git is required (or set NSFV_DIR)" >&2
		exit 1
	}
	TMP="$(mktemp -d)"
	echo "Cloning noise-suppression-for-voice..."
	git clone --depth 1 https://github.com/werman/noise-suppression-for-voice.git "$TMP/nsfv" >/dev/null
	SRC="$TMP/nsfv"
fi

RNN="$SRC/external/rnnoise"
OBJ="$SRC/build_manual/obj"
rm -rf "$OBJ"
mkdir -p "$OBJ" "$OUT_DIR"

echo "Compiling RNNoise core..."
for f in celt_lpc denoise kiss_fft nnet nnet_default parse_lpcnet_weights pitch rnn rnnoise_tables rnnoise_data; do
	gcc -O3 -fPIC -w -DDISABLE_DEBUG_FLOAT \
		-I"$RNN/include" -I"$RNN/src" \
		-c "$RNN/src/$f.c" -o "$OBJ/$f.o"
done

echo "Compiling plugin..."
g++ -O3 -fPIC -std=c++14 -w \
	-I"$RNN/include" -I"$SRC/src/common/include" -I"$SRC/src/ladspa_plugin" \
	-c "$SRC/src/common/src/RnNoiseCommonPlugin.cpp" -o "$OBJ/RnNoiseCommonPlugin.o"
g++ -O3 -fPIC -std=c++14 -w \
	-I"$RNN/include" -I"$SRC/src/common/include" -I"$SRC/src/ladspa_plugin" \
	-c "$SRC/src/ladspa_plugin/RnNoiseLadspaPlugin.cpp" -o "$OBJ/RnNoiseLadspaPlugin.o"

echo "Linking $OUT"
g++ -shared -Wl,-Bsymbolic -o "$OUT" "$OBJ"/*.o -lm -lpthread -latomic
strip "$OUT" 2>/dev/null || true
ls -lh "$OUT"
