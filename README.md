# EAD (Easy Audio) - Clean Mic Output for Linux

A TUI-controlled reimplementation of a **mic cleanup/"studio sound"** chain with PipeWire

The reference app processes the microphone with a fixed voice-cleanup chain. EAD rebuilds the same topology from free components and exposes the result as a dedicated virtual source called **EAD Mic**, so _OBS_ and _SimpleScreenRecorder_ can select it without changing the system-wide default microphone

```
hardware mic
   │
   ▼
RNNoise  ──►  gate  ──►  80 Hz high-pass  ──►  de-esser  ──►  compressor  ──►  presence EQ  ──►  limiter
   │                                                                                              │
   └──────────────────────────────  EAD Mic (virtual source)  ◄───────────────────────────────┘
```

```mermaid
flowchart LR
    A[Hardware Mic] --> B[RNNoise]
    B --> C[Gate]
    C --> D[80 Hz High-Pass]
    D --> E[De-Esser]
    E --> F[Compressor]
    F --> G[Presence EQ]
    G --> H[Limiter]
    H --> I["EAD Mic<br/>(Virtual Source)"]
```

The hardware mic stays the default input. That is deliberate, if the virtual source were the default, the chain would capture its own output and feed back

## What is and is not identical

Extracted from the reference app's frontend and audio engine:

| Stage | Reference default | Here |
|---|---|---|
| Noise suppression | RNNoise, 100 % wet | RNNoise LADSPA, 100 % wet |
| Gate | −45 dB, 1 ms attack, 100 ms hold, 150 ms release, −90 dB range | LSP Gate, same values (range clamped to −72 dB) |
| High-pass | 80 Hz | 80 Hz biquad |
| De-esser | −28 dB, 6.5 kHz, 6:1, 1 ms / 60 ms | LSP compressor with 24 dB/oct side-chain HPF at 6.5 kHz |
| Compressor | −18 dB, 3:1, 10 ms / 100 ms, 6 dB knee | LSP Compressor, same values |
| Limiter | −1 dB ceiling, 50 ms release | LSP Limiter, −1 dB, 50 ms |
| Presence | proprietary voicing | gentle +1.5 dB @ 3.2 kHz (tunable) |

This reproduces the **topology, order, and published default values**, not a bit-exact impulse response. The result is a clean, denoised, gated, compressed voice with a −1 dB ceiling.

## Requirements

- Debian 13 (tested) with PipeWire 1.x and `pipewire-pulse`
- `wireplumber` running 
- `whiptail` (usually installed, `apt install whiptail` if not)
- No root required for installation

## Install

```sh
cd ead
./install.sh
```

The installer:

1. puts `librnnoise_ladspa.so` in `~/.local/lib/ladspa/`
2. finds LSP LV2, or downloads `lsp-plugins-lv2` and unpacks it into `~/.lv2/` **without sudo**
3. installs `~/.local/bin/ead-tui`
4. installs `~/.config/systemd/user/ead-mic.service`
5. writes presets and a first chain config to `~/.config/ead-mic/`

After installing, `ead/share/check-chain.sh` runs an offline smoke test of the plugin, LV2 bundle, config contents and service state.

If `~/.local/bin` is not on your `PATH`, use the full path or add it to `~/.profile`

## Use

```sh
ead-tui
```

Main menu:

- **Status** - service state, source visibility, input device, current preset
- **Start / restart chain** - generates the config and starts the service
- **Stop chain**
- **Presets** - Studio, Voice, Broadcast, Gentle, Aggressive
- **Input microphone** - pin a mic, or follow the system default
- **Tune** - noise reduction, gate, compressor, de-esser, EQ, output, limiter
- **A/B bypass** - flat, zero-latency passthrough for comparison
- **Test recording** - records 5 s from EAD Mic and plays it back
- **Start at login** - enable/disable the systemd user unit
- **Doctor / logs** - checks and recent service log

CLI equivalents:

```sh
ead-tui --start
ead-tui --stop
ead-tui --status
ead-tui --preset voice
ead-tui --mic alsa_input.pci-0000_00_1f.3.analog-stereo
ead-tui --bypass on  # A/B
ead-tui --bypass off
```

## OBS

1. Start EAD Mic in the TUI
2. OBS -> **Settings -> Audio -> Mic/Auxiliary Audio** -> select **EAD Mic** (Or add an **Audio Input Capture** source and pick **EAD Mic** as its device)
3. Make sure the hardware mic is **not** also captured in another audio source, otherwise you will record the voice twice - once clean and once raw
4. If lip sync is slightly off, add a **Render Delay** to the video, or use the mic's **Sync Offset**. The chain adds about **35 ms** (RNNoise lookahead plus limiter lookahead)

## SimpleScreenRecorder

1. Start EAD Mic in the TUI
2. SimpleScreenRecorder -> **Audio** tab -> enable **PulseAudio** input
3. In the source/device list choose **EAD Mic**
4. Keep the hardware mic out of the recording

SimpleScreenRecorder talks to PipeWire through `pipewire-pulse`, so the source appears exactly like a normal PulseAudio source.

## Verification

The chain was exercised end-to-end on PipeWire 1.4.2 at 48 kHz:

| Signal segment | Bypass | Processed (Studio) |
|---|---|---|
| room noise before speech | 0.072 RMS | 0.000 RMS |
| speech | 0.138 RMS | 0.047 RMS |
| room noise after speech | 0.077 RMS | 0.000 RMS |

The RNNoise stage alone measured noise 0.0040 -> 0.0000 and speech 0.0628 -> 0.0618 RMS, and reported 1440 samples (30 ms) of latency. The remaining ~5 ms comes from the limiter lookahead.

## Presets

| Preset | Character |
|---|---|
| **Studio** | Reference defaults, balanced cleanup |
| **Voice** | Brighter, louder, good for calls and voice-over |
| **Broadcast** | Denser and more controlled for busy rooms |
| **Gentle** | Light touch for good mics and quiet rooms |
| **Aggressive** | Strong denoise + VAD gating for noisy rooms |

Presets are plain files in `~/.config/ead-mic/presets/*.conf`, copy one and edit the values to make your own

## Tuning notes

- **Noise reduction** is the RNNoise wet amount. 100 % is full processing. Lower it if the voice sounds over-processed. `0` makes RNNoise a dry passthrough (still 30 ms latency)
- **Gate threshold**: the gate closes below this level. If word tails vanish, lower it (e.g. −50 dB) or raise **hold**
- **De-esser**: the side-chain high-pass at 6.5 kHz means only sibilance drives gain reduction. Lower the threshold (e.g. −32 dB) for more de-essing
- **Output gain** is applied *before* the limiter, so peaks stay under the ceiling. Raising it makes the voice louder, not clipped.
- **Bypass** is a single flat biquad: no denoise, no dynamics, no added latency. Use it for an honest A/B

## How it works

The chain is a self-contained PipeWire `filter-chain` config:

`~/.config/ead-mic/ead-mic.conf`

It is hosted by a small systemd user service:

`~/.config/systemd/user/ead-mic.service`

```
ExecStart=/usr/bin/pipewire -c %h/.config/ead-mic/ead-mic.conf
```

The filter-chain context connects to the main PipeWire daemon, captures the selected microphone, runs the graph, and publishes `EAD Mic` as `media.class = Audio/Source`.

`priority.session = 0` and `node.dont-fallback = true` keep the virtual source from becoming the system default. Do not override that unless you know what you are doing

## Troubleshooting

```sh
ead-tui --doctor
journalctl --user -u ead-mic -n 50 --no-pager
pactl list short sources | grep ead
pw-link -l | grep ead
```

- **EAD Mic missing** - the service failed to load the graph. Check the journal. The usual causes are a missing `librnnoise_ladspa.so` or a missing LSP LV2 bundle
- **Silent output** - the gate may be closed (raise the threshold) or RNNoise may be gating (set VAD to 0, or use a less aggressive preset). Check that the hardware mic is actually capturing
- **Feedback/howling** - EAD Mic was made the default source. Set the hardware mic back as default
- **Apps see the old default** - some apps cache the device list, restart them

## Uninstall

```sh
systemctl --user disable --now ead-mic.service 2>/dev/null || true
rm -f  ~/.local/bin/ead-tui
rm -f  ~/.local/lib/ladspa/librnnoise_ladspa.so
rm -f  ~/.config/systemd/user/ead-mic.service
rm -rf ~/.config/ead-mic
systemctl --user daemon-reload
```

Remove `~/.lv2/lsp-plugins.lv2` too if the installer put it there and nothing else uses it

## Building the RNNoise plugin yourself

A prebuilt x86-64 `lib/librnnoise_ladspa.so` is included. To rebuild it, or to build on another architecture

```sh
./build-rnnoise.sh
```

This uses plain `gcc`/`g++` (no cmake) and clones [noise-suppression-for-voice](https://github.com/werman/noise-suppression-for-voice) if `NSFV_DIR` is not set

## Licences

EAD (the TUI, installer, presets and documentation) is released under the **MIT License**, see [`LICENSE`](LICENSE)

The bundled plugin is licensed differently:

- `lib/librnnoise_ladspa.so` is built from [noise-suppression-for-voice](https://github.com/werman/noise-suppression-for-voice) (GPL-3.0), which embeds [RNNoise](https://github.com/xiph/rnnoise) (BSD-3-Clause). Full texts: [`licenses/GPL-3.0.txt`](licenses/GPL-3.0.txt) and [`licenses/BSD-3-Clause.txt`](licenses/BSD-3-Clause.txt). The source is rebuilt with `./build-rnnoise.sh`, see [`THIRD-PARTY.md`](THIRD-PARTY.md) for the corresponding-source notes
