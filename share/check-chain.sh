#!/usr/bin/env bash
# check-chain.sh offline smoke test for a generated EAD chain.
# SPDX-License-Identifier: MIT
# Verifies the RNNoise plugin, LSP LV2, config syntax and service state.
set -uo pipefail
ok() { printf '  ok   %s\n' "$1"; }
bad() { printf '  FAIL %s\n' "$1"; }
fail=0
CONF="${1:-$HOME/.config/ead-mic/ead-mic.conf}"

echo "EAD Mic checks"

if [ -f "$HOME/.local/lib/ladspa/librnnoise_ladspa.so" ]; then ok "RNNoise LADSPA present"; else
	bad "RNNoise LADSPA missing"
	fail=1
fi
sym=""
if command -v nm >/dev/null; then
	sym="$(nm -D --defined-only "$HOME/.local/lib/ladspa/librnnoise_ladspa.so" 2>/dev/null)"
elif command -v readelf >/dev/null; then
	sym="$(readelf --dyn-syms "$HOME/.local/lib/ladspa/librnnoise_ladspa.so" 2>/dev/null)"
fi
if printf '%s' "$sym" | grep -q 'ladspa_descriptor'; then ok "RNNoise exports ladspa_descriptor"; else
	bad "RNNoise descriptor missing"
	fail=1
fi

lsp=""
for d in "$HOME/.lv2/lsp-plugins.lv2" /usr/lib/lv2/lsp-plugins.lv2 /usr/lib/x86_64-linux-gnu/lv2/lsp-plugins.lv2; do
	[ -f "$d/manifest.ttl" ] && lsp="$d" && break
done
[ -n "$lsp" ] && ok "LSP LV2 at $lsp" || {
	bad "LSP LV2 missing"
	fail=1
}

[ -f "$CONF" ] && ok "chain config at $CONF" || {
	bad "chain config missing"
	fail=1
}

for tag in 'name = rnnoise' 'name = gate' 'name = hpf' 'name = deesser' 'name = comp' 'name = limiter' 'media.class = "Audio/Source"'; do
	if grep -qF "$tag" "$CONF" 2>/dev/null; then ok "config contains $tag"; else
		bad "config missing $tag"
		fail=1
	fi
done

if grep -q '^\s*target.object\s*=\s*"ead_mic"' "$CONF" 2>/dev/null; then
	bad "capture target points at EAD Mic (feedback loop)"
	fail=1
fi

if systemctl --user is-active --quiet ead-mic.service 2>/dev/null; then
	ok "ead-mic.service active"
	if pactl list short sources 2>/dev/null | grep -q 'ead_mic'; then ok "EAD Mic source visible"; else
		bad "EAD Mic source not visible"
		fail=1
	fi
else
	echo "  --   ead-mic.service not running (start it in the TUI)"
fi

[ "$fail" = 0 ] && echo "all checks passed" || echo "some checks failed"
exit "$fail"
