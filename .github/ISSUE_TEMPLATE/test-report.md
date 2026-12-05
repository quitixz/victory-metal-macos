---
name: Mac Test Report
about: Share FPS results, test counts, crashes, or visual issues on your Apple Silicon Mac
title: "[Test Report] <Mac chip, RAM>: <short summary>"
labels: []
---

> **Important:** Never attach game executables, `.rpf` files, decrypted assets, keys, or screenshots of copyrighted game content.

### System Info
- **Mac model & Apple Silicon chip:** (e.g., Mac mini M4 / MacBook Pro M1 Max)
- **Unified Memory (RAM):** (e.g., 16 GB / 24 GB / 32 GB)
- **macOS version:** (e.g., 15.x / 26.x)
- **Xcode installed?** Yes / No (Command Line Tools only)
- **Commit / branch tested:** `main` (`opt/metal-host-m4-series-s`)

### Mode Tested
- [ ] `./play-m4.sh` (**Metal**, default)
- [ ] `./play-m4.sh --d3dmetal` (**D3DMetal**)
- [ ] Automated test suite only (no game files)

### Results
- **Menu FPS / ms:**
- **In-world FPS / ms (median or range):**
- **Peak VRAM / RAM (if seen in log):**
- **Test counts (if running tests):** (`cargo test --workspace` / `tools/macos/test-metal.sh`)

### Notes / Issues
Describe any crashes, hangs, `PageFault`s, or visual glitches (you can paste redacted `victory-d3d12` / `victory_gpu::host` timing lines, without game paths or assets):
