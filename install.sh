#!/usr/bin/env bash
# install.sh: install the EAD Mic filter chain for the current user
# SPDX-License-Identifier: MIT
# No root is required: LV2 plugins are unpacked into ~/.lv2 when missing

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"
BIN_DIR="$PREFIX/bin"
# The TUI looks here by default, keep it stable regardless of PREFIX
LADSPA_DIR="$HOME/.local/lib/ladspa"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ead-mic"
LV2_HOME="$HOME/.lv2"
TMP=""

say() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$*" >&2; }
die() {
	printf '\033[1;31m==>\033[0m %s\n' "$*" >&2
	exit 1
}
cleanup() { if [ -n "${TMP:-}" ]; then rm -rf "$TMP"; fi; }
trap cleanup EXIT

# sanity checks
command -v pipewire >/dev/null || die "pipewire is not installed."
command -v pactl >/dev/null || die "pactl (pipewire-pulse) is not installed."
command -v pw-cli >/dev/null || die "pw-cli is not installed."

if ! pgrep -x wireplumber >/dev/null 2>&1 && ! systemctl --user is-active --quiet wireplumber 2>/dev/null; then
	warn "wireplumber is not running. The chain needs a session manager to link the microphone."
	warn "Start it with:  systemctl --user start wireplumber"
fi

say "Installing for user $USER into $PREFIX"

# RNNoise LADSPA plugin
mkdir -p "$LADSPA_DIR"
if [ -f "$SCRIPT_DIR/lib/librnnoise_ladspa.so" ]; then
	install -m755 "$SCRIPT_DIR/lib/librnnoise_ladspa.so" "$LADSPA_DIR/librnnoise_ladspa.so"
	say "RNNoise LADSPA installed from bundle"
elif [ -f "$LADSPA_DIR/librnnoise_ladspa.so" ]; then
	say "RNNoise LADSPA already present"
else
	warn "Bundled RNNoise plugin missing, trying to build it"
	if [ -x "$SCRIPT_DIR/build-rnnoise.sh" ]; then
		"$SCRIPT_DIR/build-rnnoise.sh" || die "RNNoise build failed"
		install -m755 "$SCRIPT_DIR/lib/librnnoise_ladspa.so" "$LADSPA_DIR/librnnoise_ladspa.so"
	else
		die "No RNNoise plugin available. Re-run after restoring lib/librnnoise_ladspa.so."
	fi
fi

# LSP LV2 plugins (gate/de-esser/compressor/limiter/EQ)
find_lsp() {
	local d
	for d in "$LV2_HOME/lsp-plugins.lv2" \
		/usr/lib/lv2/lsp-plugins.lv2 \
		/usr/lib/x86_64-linux-gnu/lv2/lsp-plugins.lv2 \
		/usr/local/lib/lv2/lsp-plugins.lv2; do
		[ -f "$d/manifest.ttl" ] && {
			printf '%s' "$d"
			return 0
		}
	done
	return 1
}

if LSP="$(find_lsp)"; then
	say "LSP LV2 found at $LSP"
else
	say "LSP LV2 not found, downloading lsp-plugins-lv2 (no root needed)"
	TMP="$(mktemp -d)"
	command -v apt-get >/dev/null || die "apt-get is required to fetch lsp-plugins-lv2"
	command -v dpkg-deb >/dev/null || die "dpkg-deb is required to unpack lsp-plugins-lv2"

	if ! (cd "$TMP" && apt-get download lsp-plugins-lv2 >/dev/null 2>&1); then
		warn "apt-get download failed."
		die "Install it manually with:  sudo apt install lsp-plugins-lv2   (then re-run)"
	fi

	mkdir -p "$TMP/root" "$LV2_HOME"
	dpkg-deb -x "$TMP"/*.deb "$TMP/root"
	[ -d "$TMP/root/usr/lib/lv2/lsp-plugins.lv2" ] || die "Unexpected lsp-plugins-lv2 package layout"
	rm -rf "$LV2_HOME/lsp-plugins.lv2"
	cp -a "$TMP/root/usr/lib/lv2/lsp-plugins.lv2" "$LV2_HOME/"
	say "LSP LV2 unpacked to $LV2_HOME/lsp-plugins.lv2"
fi

# TUI + config
mkdir -p "$BIN_DIR" "$CONFIG_DIR/presets"
install -m755 "$SCRIPT_DIR/ead-tui" "$BIN_DIR/ead-tui"
say "TUI installed at $BIN_DIR/ead-tui"

# presets (do not clobber user copies)
for f in "$SCRIPT_DIR"/share/presets/*.conf; do
	[ -e "$f" ] || continue
	base="$(basename "$f")"
	[ -e "$CONFIG_DIR/presets/$base" ] || cp "$f" "$CONFIG_DIR/presets/$base"
done

"$BIN_DIR/ead-tui" --write-defaults >/dev/null
"$BIN_DIR/ead-tui" --install-unit >/dev/null
# Make sure an operational chain exists even before the first Start
"$BIN_DIR/ead-tui" --gen >/dev/null
say "Config written to $CONFIG_DIR"
say "systemd user unit: ${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/ead-mic.service"

# summary
cat <<EOF

$(printf '\033[1mDone.\033[0m')

Next steps:
  1. Start the TUI: ${BIN_DIR}/ead-tui
     (or: ead-tui, if ~/.local/bin is on your PATH)
  2. Choose "Start/restart chain".
  3. In OBS, pick "EAD Mic" as the microphone source.
     In SimpleScreenRecorder, pick "EAD Mic" in the PulseAudio source list.

The hardware mic stays the system default on purpose. Do not make "EAD Mic" the default input: the chain listens to the default mic and would feed itself.

Optional autostart:
  systemctl --user enable --now ead-mic.service

Uninstall:
  systemctl --user disable --now ead-mic.service 2>/dev/null || true
  rm -f ~/.local/bin/ead-tui ~/.local/lib/ladspa/librnnoise_ladspa.so
  rm -rf ~/.config/ead-mic ~/.config/systemd/user/ead-mic.service
EOF

case ":$PATH:" in
*":$BIN_DIR:"*) : ;;
*) warn "$BIN_DIR is not on your PATH. Use the full path above or add it to ~/.profile." ;;
esac
