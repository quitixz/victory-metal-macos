<p align="center"><img src="docs/images/banner.svg" alt="VIctory for macOS"></p>

<h1 align="center">VIctory for macOS (M4 16 GB Metal Edition)</h1>

<p align="center">
An optimized fork of <a href="https://github.com/pragyaangaur/VIctory-macOS">pragyaangaur/VIctory-macOS</a> (built on <a href="https://github.com/Marvisak/VIctory">Marvisak/VIctory</a>) to run your own Xbox Series S copy of GTA VI on Apple Silicon Macs.<br>
Tuned specifically for base <b>16 GB Apple Silicon Macs (M1–M4)</b> without needing Xcode.
</p>

<p align="center">
<img alt="Apple Silicon M1 or newer" src="https://img.shields.io/badge/Apple%20Silicon-M1%2B-555555">
<img alt="macOS 15 or newer" src="https://img.shields.io/badge/macOS-15%2B-blue">
<img alt="No Xcode Required" src="https://img.shields.io/badge/Xcode-Not%20Required-2ea44f">
<img alt="GPL-3.0 licence" src="https://img.shields.io/badge/licence-GPL--3.0-lightgrey">
</p>

<p align="center">
If this fork helps you, please star the repo and <a href="https://github.com/quitixz/victory-metal-macos/issues/new?template=test-report.md">share a test report from your Mac</a>.
</p>

---

## What Makes This Build Better

- **Runs on Apple Metal without Xcode.**  
  Upstream Metal support normally fails unless you install ~15 GB of Xcode. This build compiles its Metal helper kernels and Frame Generation runtime on the fly via macOS's built-in `Metal.framework`, so standard macOS Command Line Tools are all you need.
- **Zero-copy buffers, 16-source indirect clamp groups & 16 GB unified-memory stability.**  
  - Enables `VICTORY_INPLACE_BUFFERS=1` (`OpenExistingHeapFromAddress` + `VICTORY_D3D12_WRITABLE_ALIAS=1` with `VICTORY_INPLACE_MARKED_WIDENED=1` and safe unmap eviction), `VICTORY_GPU_HEAPS=1`, `VICTORY_FLIGHT1=1` GPU overlap, `VICTORY_CORES=auto` P-core pinning, `VICTORY_PIPELINE_POOL=auto`, `VICTORY_PIPELINE_AHEAD=1`, `VICTORY_WRITTEN_CACHE=1`, `VICTORY_PATCH_AMD=1`, `VICTORY_MWAITX_WAKE=1`, `VICTORY_APU_THREAD=1`, `VICTORY_HOST_QOS=1`, `VICTORY_D3D12_ASYNC_PRESENT=1` (1-in-flight async present overlap cutting CPU present wait to `0.1 ms`), `VICTORY_UAV_SIZE_LEVEL0=07f451a14b13fecb` (fixes 16×16-tile blocky beach sun shadows on Metal), `VICTORY_D3D12_ENCODER_ORDER=d3d12` + `VICTORY_D3D12_COPY_ENCODERS=merge` + `VICTORY_D3D12_COMMIT_EVERY=512/64`, persistent `MTLBinaryArchive` (`VICTORY_D3D12_PIPELINE_ARCHIVE`, flushed safely to avoid XPC serialization stalls), `VICTORY_HEAP_WORKER=1`, and `VICTORY_ASYNC_COMPUTE=0` (single GPU queue cuts M4 tail spikes and saves ~750 MB VRAM).
  - **16-source indirect clamp group passes (`GROUP_SOURCES=16`):** doubles the buffers handled per indirect argument clamp pass (`crates/victory-gpu/src/indirect.rs`). In heavy ~3,800–3,900 draw open-world scenes this cuts non-prelude clamp group passes by **`-65%`** (`198 → 67–69`), clamp barriers by **`-52%`** (`515 / 810 → 242–246 / 380–387`), Metal encoders by **`-25–30%`** (`940–974 → 684–725`), fence waits by **`-30–33%`**, and compute-after-render splits by **`-80%`** (`158–166 → 31–35`).
  - **16 GB long-session stability:** calibrated memory thresholds (`VICTORY_GPU_BUDGET_MB=8704`, `VICTORY_EVICT_EVERY=30`, `VICTORY_RAM_LOW=0.10`, `VICTORY_RAM_FREE=0.15`, `VICTORY_IDLE_RELEASE_S=45`, `VICTORY_D3D12_BUFFER_POOL_MB=128`, `VICTORY_D3D12_GPU_KEEP=250`), automatic 15 s idle trim of clean pooled `MTLBuffer`s (`crates/victory-d3d12/src/recycle.rs`), and cooldown on redundant no-op low-RAM eviction scans (`crates/victory-gpu/src/resource.rs`, cutting `evicting` from `6.2 ms → 3.9 ms`).
  - **Visual-preserving detail & shader/descriptor optimizations:** safe shadow/tessellation patches (`crates/victory-loader/src/detail.rs`: `VICTORY_LOW_SHADOWS=1024`, `VICTORY_SHADOW_CASCADES=2`, `VICTORY_GRASS_SHADOWS=0`, `VICTORY_SHADOW_EXTRAS=0`, `VICTORY_TREE_TESS=0`; `--native-detail` opts out), cached shader user-data row loads (`crates/victory-shader/src/emit/{shader,lower}.rs`), `BTreeSet` upload queue indexing (`crates/victory-gpu/src/descriptor/host.rs`), and removal of measured switch regressions (`VICTORY_STALE_LEFT=0`, `VICTORY_SLOT_ONCE=0`) without degrading LODs, characters, or draw distance.
  - **Native 720p default + single-profile Apple MetalFX upscaler & opt-in 2× FrameGen:** runs crisp native `1280×720` out of the box (`VICTORY_METALFX=0`, `VICTORY_UPSCALER=6`, `VICTORY_RENDER_SCALE=1.0`, `VICTORY_FRAMEGEN=0`) with **one single MetalFX Upscaler toggle** in `VIctory Launcher.app` (`Off = Native 720p`, `On = MetalFX 0.70x → 720p`, `VICTORY_UPSCALER=7`) plus separate opt-in **`--framegen`** (`2.00x` `MTLFXFrameInterpolator`) and **`--unlock-fps` / `--fps <hz>`**.
  - **In-Game `F1` Debug HUD (`--hud` / `VICTORY_HUD=1`):** press **`F1`** anytime in game (rendered via a zero-Xcode Metal compute kernel `overlay_hud`) to toggle live FPS / presented FrameGen FPS, frame time (`ms`, `p95`, `1% low`), 60-frame sparkline graph, GPU/CPU prep ms, CPU load %, VRAM usage bar, RAM, draw calls, and active backend badges.
  - **16 GB leak fixes:** avoids `VICTORY_PHYSICAL_TILES=1` on 16 GB Macs (which OOMs Metal in open-world streaming), caps `VIctory Launcher.app`'s live console buffer at 128k chars (preventing multi-GB long-session RAM leaks) with a 16 MB `target/macos/last-run.log` tee and automatic `wineserver -k` cleanup on exit/stop.
- **Ocean/water buoyancy readback ON by default & physics stability.**  
  - `./play-m4.sh` and `VIctory Launcher.app` enable `VICTORY_TEXTURE_BACK=1` by default (`256x256f41,256x256f16,64x64f16,128x128f36` heightmap readback) so boats and characters float properly in water missions (can still be toggled off in Launcher Settings).
  - Preserves GTA VI's native `1/15 s` max physics time-step clamp (removing aggressive `VICTORY_TIME_STEP_MAX=0.25`), preventing physics/buoyancy instability at low FPS.
- **Full native macOS Launcher app (`VIctory Launcher.app`) & fast shader preloading.**  
  - `./setup.sh` (or `tools/macos/build-launcher.sh`) builds **`VIctory Launcher.app`** directly in this folder (no Xcode needed) with a simplified **one-profile MetalFX Upscaler toggle** (`Off = Native 720p`, `On = MetalFX 0.70x → 720p`), **MetalFX Frame Generation (`2.00x`)**, Ocean/Water Buoyancy Readback (`VICTORY_TEXTURE_BACK=1`), Rosetta AMD Patch & Host QoS, P-core pinning, Flight-1, GPU Heaps, MTLBinaryArchive, **Open-World SLOD Presets (Balanced / Turbo / Custom)**, **Preload & Cache management**, and **Live Console**.
  - `./play-m4.sh` runs fast parallel DXIL translation + RAM cache warming before launch using your game's `SplashScreenImage` with a `Skip (Esc)` button, skipping in **`~0.12 s`** when caches are already up to date. Heavy multi-process Metal pipeline warming (`--preload-warm`) and pipeline book recording (`--record-pipelines`) stay opt-in so game startup never stalls on a black screen.
- **Unzip & play in one command.**  
  Drop this repository into your game directory — open **`VIctory Launcher.app`** in Finder or run `./play-m4.sh` to auto-detect `game_scarlett_master.exe` (`GameScarlettMaster.exe`) in **Metal Series S** mode (`1280×720` native by default, or `./play-m4.sh --metalfx` for the single `0.70x → 720p` MetalFX profile, `--framegen` for `2.00x` Frame Generation) and press **`F1`** anytime for the live Debug HUD.

---

## How to Run (3 Simple Steps)

1. **Download / unzip into your game folder**  
   Unpack this repository directly inside your GTA VI folder (next to `game_scarlett_master.exe`, or beside the `Game/` folder).
2. **One-time setup (no Xcode needed):**
   ```sh
   ./setup.sh
   ```
   *(This also builds `VIctory Launcher.app`; you can rebuild it anytime with `tools/macos/build-launcher.sh`.)*
3. **Launch the game (Finder app or CLI):**
   - Double-click **`VIctory Launcher.app`** to tweak Metal settings, render scale, MetalFX/FrameGen, SLOD skips, cache preload, and launch from a native GUI.
   - Or launch from Terminal:
   ```sh
   ./play-m4.sh                 # Native 720p Metal + 16-source clamps + fast shader preload
   ./play-m4.sh --metalfx       # Enable single MetalFX upscaler profile (0.70x -> 720p)
   ./play-m4.sh --framegen      # Enable 2.00x MetalFX FrameGen (opt-in, auto-enables MetalFX)
   ./play-m4.sh --turbo         # 0.5x scale + MetalFX + aggressive shadow/LOD cuts
   ./play-m4.sh --native-detail # Opt out of default shadow/tessellation detail patches
   ./play-m4.sh --unlock-fps    # Uncap frame rate above 30 FPS (or --fps 60 / --fps 120)
   ./play-m4.sh --hud           # Show in-game F1 Debug HUD on startup (or toggle anytime with F1)
   ./play-m4.sh --d3dmetal      # D3DMetal mode (falls back to VICTORY_UPSCALER=6)
   ./play-m4.sh --preload-only  # Run fast DXIL + RAM cache preload without starting the game
   ./play-m4.sh --preload-warm  # Deep Metal pipeline pre-compilation for your recorded progress
   ./play-m4.sh --no-preload    # Launch immediately without checking/warming caches
   ```
   *(If your game lives in another folder, pass `--exe /path/to/game_scarlett_master.exe`.)*

---

## Measured Performance & Community Results

### Open-World Leonida Save (Apple M4 16 GB, Series S 1280×720, 160 warmup + 120 measured frames)

| Configuration | Avg Frame Time | Median (FPS) | p95 / p99 Tail | 1% Low FPS | VRAM Peak | Black / Errors |
| --- | --- | --- | --- | --- | --- | --- |
| Post-merge baseline (`ow0_warm`) | `166.7 ms` | `138.9 ms` (`7.20 FPS`) | `297.1 / 413.8 ms` | `1.52 FPS` | `9102 MB` | `0 / 0` |
| + P-core pinning & `MTLBinaryArchive` (`ow1`) | `158.2 ms` | `131.7 ms` (`7.59 FPS`) | `323.6 / 713.6 ms` | `1.24 FPS` | `8932 MB` | `0 / 0` |
| **New Balanced Default (`+ GPU_HEAPS + FLIGHT1`)** | `161.5 ms` | `144.4 ms` (`6.92 FPS`) | **`274.9 / 362.6 ms`** | **`2.26 FPS`** | `8803 MB` | `0 / 0` |
| `--turbo` (`0.5x` scale + SLOD skips) | `142.5 ms` | `115.1 ms` (`8.69 FPS`) | `275.1 / 507.4 ms` | `1.58 FPS` | `8208 MB` | `0 / 0` |
| **New `--turbo` (`0.5x` + `MetalFX` + SLOD skips)** | `128.5 ms` | `108.7 ms` (`9.20 FPS`) | `264.1 / 387.8 ms` | `2.08 FPS` | `7761 MB` | `0 / 0` |
| Rosetta CPU tuning (`B2`: `PATCH_AMD` + `MWAITX` + `QOS`) | `118.4 ms` | `110.9 ms` (`9.02 FPS`) | `203.5 / 346.6 ms` | `2.07 FPS` | `8447 MB` | `0 / 0` |
| + `VICTORY_ASYNC_COMPUTE=0` (`C1`) | `117.8 ms` | `108.6 ms` (`9.21 FPS`) | `190.4 / 241.9 ms` | **`3.96 FPS`** | `7690 MB` | `0 / 0` |
| **Current Balanced Default (`C2`: `+ ENCODER_ORDER=chain`)** | **`108.5 ms`** | **`98.6 ms` (`10.15 FPS`)** | **`179.2 / 265.3 ms`** | `3.51 FPS` | `7775 MB` | `0 / 0` |
| Opt-in `--framegen` (`F1`: `C2 + UPSCALER=6 + FRAMEGEN=1`)* | `103.7 ms` | `96.3 ms` (`10.38 FPS`) | `149.5 / 251.4 ms` | `3.93 FPS` | `7408 MB` | `0 / 0` |
| **MetalFX + Async Present (`M1`: `UPSCALER=7 + METALFX=1`, ~1,358 draws)** | `108.3 ms` | **`97.2 ms` (`10.29 FPS`)** | `158.2 / 187.7 ms` | **`4.81 FPS`** | `8063 MB` | `0 / 0` |
| **Opt-in `--framegen` (`M2`: `UPSCALER=7 + METALFX + FRAMEGEN=1`, ~1,058 draws)** | **`101.3 ms`** | **`92.1 ms` (`10.85 FPS` → `~19.5–21.7 FPS` @ `2.00x`)** | **`147.1 / 199.2 ms`** | **`4.84 FPS`** | **`7638 MB`** | `0 / 0` |
| **Dense Open World Plain `--release` (`GROUP_SOURCES=16` + 16 GB tuning, Native 720p, `3,881` avg draws)** | `201.7 ms` | **`194.6 ms` (`5.14 FPS`)** | `252.6 / 310.6 ms` | `3.22 FPS` | `9689 MB` | `0 / 0` |

*\*Note: With `VICTORY_UPSCALER=6`, `MTLFXFrameInterpolator` initialized at `1.00x` (`0` interpolated); switching Metal defaults to `VICTORY_UPSCALER=7 + VICTORY_METALFX=1` unlocks live `2.00x` frame interpolation (`50 interpolated + 50 real`, up to `22 presents/s`) in open world with `0` black frames.*

### Prologue Prison Cell (Apple M4 16 GB, Series S 1280×720, ~4,000–4,635 draw calls/frame)

| Configuration / Mac | Speed (Median) | Avg / p95 / Tail | VRAM / RAM Peak | Errors | Notes |
| --- | --- | --- | --- | --- | --- |
| Original `D3DMetal` (M4 16 GB) | `3.32 FPS` (`301.6 ms`) | `3.42 FPS` steady | `6.0 GB` VRAM | `0` | Baseline before Metal & CPU tuning |
| `D3DMetal` + CPU flags (`--d3dmetal`) | `3.75 FPS` (`266.6 ms`) | — | `6.4 GB` VRAM | `0` | Same CPU switches as Metal |
| Pre-merge `Metal` (`M4`, ~4,033 draws) | `4.01 FPS` (`249.2 ms`) | `4.4 FPS` (`226.5 ms`) | `6.75 GB` VRAM | `0` | Early Metal baseline |
| Previous `Metal` default (`M10`: `BUFFER_POOL` + `WRITABLE_ALIAS`, ~4,635 draws) | `3.91 FPS` (`256.0 ms`) | `288.5 ms` / `461.5 ms` / `4.3–5.0 FPS` | `8.64 GB` / `5.26 GB` | `0` | `-1.1 GB` RAM peak vs `M4` |
| `Metal` + `HEAP_WORKER=1` (`M13`, ~4,364 draws) | `4.12 FPS` (`242.6 ms`) | `265.1 ms` / `390.6 ms` | `9.12 GB` / `5.65 GB` | `0` | Moves ~118 ms/frame texture detiling off submit thread |
| **In-Place Zero-Copy + Async Compute (`M17`, ~4,530 draws)** | **`4.55 FPS` (`219.7 ms`)** | **`251.1 ms` / `351.7 ms` / `4.6–5.0 FPS`** | **`9.50 GB` / `5.57 GB`** | **`0`** | **`-70%` copies (`69.3 MB`), `-60%` copy-back (`9.6 ms`), clean visuals** |

> [!NOTE]
> Open-world performance on a base 16 GB M4 at 720p reaches **~10.3 FPS real median (`97.2 ms`, `158.2 ms` p95, `187.7 ms` p99, `4.81 FPS` 1% low, `0` black frames)** at `1,358` draws/frame with **`VICTORY_UPSCALER=7` + Apple MetalFX + Async Present (`0.1 ms` wait)**, and **`2.00x` Frame Generation (`--framegen`) reaches `92.1 ms` (`10.85 FPS`) base → `~19.5–21.7 FPS` presented (peaks up to `22 presents/s`, `147.1 ms` p95, `7.64 GB` VRAM)**. Press **`F1`** anytime for the live Metal Debug HUD. Menus run ~30 FPS. No game files are included or modified.

---

## Help Test on Your Mac & Share Reports

Testing on more Apple Silicon chips (**M1 / M2 / M3 / M4 / M5**, 8 GB–128 GB RAM) helps everyone see what works and where frame time goes.

### Option A: Test with your own copy of the game
Compare **`./play-m4.sh`** (Metal) vs **`./play-m4.sh --d3dmetal`** (D3DMetal) and post your FPS, VRAM/RAM peak, macOS version, and any visual/crash notes in a [Test Report Issue](https://github.com/quitixz/victory-metal-macos/issues/new?template=test-report.md).

### Option B: Run automated tests without any game files (or via AI agent)
You can verify the native and Metal/Wine test suites without owning or touching any game files.

**Using an AI coding agent** (Claude Code, Codex, Cursor, Antigravity — ask before installing or posting):
```text
Clone https://github.com/quitixz/victory-metal-macos, verify cargo xtask policy and run the macOS native and Metal test suites (cargo test --workspace, tools/macos/test-metal.sh victory-dxgi --test present, tools/macos/test-metal.sh victory-d3d12 --test inplace, and tools/macos/test-metal.sh victory-d3d12 --test indirect) without touching any game files. Summarize my Mac chip, RAM, macOS version, and pass/fail counts, and ask me once before opening a Test Report issue on quitixz/victory-metal-macos.
```

**Or run by hand in terminal:**
```bash
cargo test --workspace
VICTORY_METAL_PRESENT=headless tools/macos/test-metal.sh victory-dxgi --test present
tools/macos/test-metal.sh victory-d3d12 --test inplace
tools/macos/test-metal.sh victory-d3d12 --test indirect
```

> **Never post game files, keys, binaries, or screenshots of game content in issues or pull requests.**

---

## Support the Project

If this fork helps you test GTA VI on your Mac and you would like to support further Metal optimizations, fixes, and testing on higher-memory Macs:

**USDT (TRC-20) / TRX (TRON):**
```text
TYAmQTLhEWc6QHbrPsE4kjcaNns5quRJmM
```

---

## Credits & Rules

- Built on [Marvisak/VIctory](https://github.com/Marvisak/VIctory) and [pragyaangaur/VIctory-macOS](https://github.com/pragyaangaur/VIctory-macOS).
- **No game files are ever included** — you need your own legal copy of the game.
- **GPL-3.0 License** ([LICENSE](LICENSE)). Full technical documentation lives in [`docs/`](docs/macos.md) and [`CONTRIBUTING.md`](CONTRIBUTING.md).
