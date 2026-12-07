# Third-party components

EAD itself `ead-tui`, `install.sh`, `share/check-chain.sh`, `build-rnnoise.sh`, `share/presets/` and this documentation is licensed under the MIT License (see [LICENSE](LICENSE)).

The repository also ships one prebuilt binary under a different licence.

| Component | Licence | Where |
|---|---|---|
| EAD scripts, presets, docs | MIT | `LICENSE` |
| `lib/librnnoise_ladspa.so` | GPL-3.0 | `licenses/GPL-3.0.txt` |
| RNNoise (embedded in the plugin) | BSD-3-Clause | `licenses/BSD-3-Clause.txt` |
| LSP LV2 plugins (not bundled) | LGPL-3.0+ | installed separately by `install.sh` |

## lib/librnnoise_ladspa.so

`lib/librnnoise_ladspa.so` is the LADSPA build of the noise-suppression plugin
from [noise-suppression-for-voice](https://github.com/werman/noise-suppression-for-voice)
(GPL-3.0), which embeds [RNNoise](https://github.com/xiph/rnnoise)
(BSD-3-Clause). It is loaded by PipeWire at runtime as a separate program, it is
not linked into `ead-tui`.

Because the plugin is distributed here as a binary, it is conveyed under
GPL-3.0. The full licence text is in [`licenses/GPL-3.0.txt`](licenses/GPL-3.0.txt).

**Corresponding source.** The plugin is built from upstream sources with
[`build-rnnoise.sh`](build-rnnoise.sh), which clones
`https://github.com/werman/noise-suppression-for-voice` and compiles it
unmodified (plain `gcc`/`g++`, no patches). To obtain and rebuild the exact
source for a given release:

```sh
git clone https://github.com/werman/noise-suppression-for-voice
NSFV_DIR=$PWD/noise-suppression-for-voice ./build-rnnoise.sh
```

If you redistribute this repository, keep `build-rnnoise.sh` and this file
alongside the binary so the source offer and licence notice travel with it.
