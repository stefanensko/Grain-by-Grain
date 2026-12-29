# AGENTS.md — FONDO Development Guide

This file defines the working rules, technical stack, repository conventions, and build/test commands for **FONDO** (a vertical, one-handed, physics-driven incremental game for mobile).

---

## 1. Working Rules

1. **Plan before coding:** Start in Planning mode. Present the implementation plan and wait for explicit user approval before writing code.
2. **Stage-by-stage delivery:** Proceed strictly one milestone (Tappa) at a time (see Section 5). At the end of each stage, **stop** and report:
   - what was built and verified,
   - how to test it on a real Android phone,
   - what does not work or is still pending.
3. **Never claim unexecuted work as done:** Every build, test, and benchmark reported as passing must have actually been run. If a measurement requires a physical phone (e.g., 60 fps validation, haptics feel, tilt ergonomics), explicitly ask the user to run it and report the numbers.
4. **Verify against official documentation:** Do not rely on memory for APIs, build flags, or engine behavior. Check the official documentation for the exact versions pinned in this project (Godot 4.8, `godot-cpp`, Android NDK, Gradle).
5. **Language & localization:**
   - All **code, identifiers, commit messages, and comments** must be in **English**.
   - All **player-facing game text** must be in **Italian**, stored in localization files (`game/localization/`), never hardcoded in scripts or scenes.
6. **Data-driven content:** Tools, upgrade tree nodes, layers, relics, and balance parameters live in data files (`game/data/`), not hardcoded in GDScript or C++.
7. **Reference prototype:** `reference/fondo-demo.html` is a playable web prototype used **only** for the core game loop and upgrade tree structure (`NODES`, `TOOLS`, `stats`). Do **not** copy its cell-grid physics, graphics, UI, or numbers (the demo is tuned for 10,000 grains; FONDO has 1,000,000 real grains per layer).
8. **No copyrighted assets:** Never pull protected assets from the web. Use original/generated assets or free-licensed assets documented with sources and licenses in `ASSETS.md`.
9. **UI mockups first:** Before implementing game UI (Tappa 2+), produce mockups for every screen (gameplay, upgrade tree, relic discovery, showcase/Bacheca, new layer, offline return, settings) and wait for explicit user approval.
10. **Performance honesty:** Target 60 fps on a mid-range Android phone with 1,000,000 real grains in Layer 1. Never reduce the 1,000,000 grain count without explicit user approval; if targets are missed, report exact numbers and propose a trade-off.

---

## 2. Technical Stack

- **Engine:** Godot **4.8-stable** (Mobile/Vulkan renderer for compute shader capability; Compatibility/GLES3 evaluated only if needed). Android first, iOS-ready architecture.
- **Physics simulation:** **C++17/20 via GDExtension** (`godot-cpp` targeting `api_version=4.8`), with a pure C++ simulation core (`native/core/`) decoupled from Godot for fast native unit tests.
  - Disc-based Position-Based Dynamics (PBD), 2–4 substeps, spatial hashing, static/dynamic friction (angle of repose ~30–35°), sleep/wake propagation, vertical chunking, wave-based avalanche budget (5,000–10,000 awake grains/step).
  - Compute shader (`RenderingDevice`) vs multithreaded C++ evaluated via real device benchmarks in Tappa 1.
- **Rendering:** `MultiMeshInstance2D` per visible chunk + custom 2.5D shaders (grain shapes, normal maps, warm top lighting, contact shadows, depth darkening). Never one Node per grain.
- **Game logic & UI:** GDScript + Material 3 Expressive-inspired custom design system (design tokens in a single resource/data file).
- **Haptics & sensors:** Custom Godot Android Plugin v2 (Kotlin/Gradle) exposing Android `VibrationEffect` (rich waveforms/primitives); accelerometer & gyroscope via Godot `Input` with touch alternatives for every gesture.
- **Save system:** Auto-save, versioned schema, atomic write (write temp file → flush → atomic rename) so force-closing the app never corrupts progress.
- **Economy simulator:** Headless CLI tool (`tools/economy_sim/`) written in Python or C++ reading the same `game/data/` files to output minutes per layer and upgrade pacing.

---

## 3. Repository Layout (Planned)

```text
.
├── AGENTS.md                  # This file
├── ASSETS.md                  # Asset manifest, licenses, and art/audio specs
├── reference/
│   └── fondo-demo.html        # Reference web prototype (loop & tree only)
├── game/                      # Godot 4.8 project root (project.godot)
│   ├── addons/                # Android haptics plugin & editor tools
│   ├── bin/                   # Compiled GDExtension binaries (.so/.dylib/.dll)
│   ├── data/                  # JSON/Resource definitions (tools, nodes, layers, relics)
│   ├── localization/          # Italian translation files (.csv / .po)
│   ├── scenes/                # Godot scenes (.tscn)
│   ├── scripts/               # GDScript gameplay & UI
│   ├── shaders/               # 2.5D grain, rock wall, jar, and VFX shaders
│   └── tests/                 # Headless GDScript tests (save, relics, integration)
├── native/                    # C++ physics engine & GDExtension
│   ├── core/                  # Pure C++ PBD engine (no Godot dependency)
│   ├── gdext/                 # GDExtension bindings (godot-cpp)
│   ├── tests/                 # Deterministic fixed-seed C++ physics unit tests
│   ├── third_party/godot-cpp/ # godot-cpp submodule/checkout
│   └── SConstruct             # SCons build script (Linux, Android, iOS)
├── android_plugin/            # Kotlin Godot Android Plugin v2 (VibrationEffect)
└── tools/
    └── economy_sim/           # Headless economy & pacing simulator
```

---

## 4. Build & Test Commands

> **Note:** Toolchain setup (Godot 4.8 headless/editor binary, export templates, SCons, Android NDK) is performed at the start of Tappa 1. Update exact paths/flags here if any environment-specific adjustment is made.

### Native C++ Unit Tests (Pure Core — Physics & Chunks)
```bash
cmake -S native/core -B build/native-tests -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build/native-tests -j
ctest --test-dir build/native-tests --output-on-failure
```

### Build GDExtension (Linux x86_64 — Desktop / Headless Tests)
```bash
scons -C native platform=linux target=template_debug arch=x86_64 api_version=4.8 -j$(nproc)
scons -C native platform=linux target=template_release arch=x86_64 api_version=4.8 production=yes -j$(nproc)
```

### Build GDExtension (Android arm64)
Requires `ANDROID_HOME` and Android NDK `29.0.14206865` installed.
```bash
scons -C native platform=android target=template_debug arch=arm64 api_version=4.8 ndk_version=29.0.14206865 -j$(nproc)
scons -C native platform=android target=template_release arch=arm64 api_version=4.8 ndk_version=29.0.14206865 production=yes -j$(nproc)
```

### Install Android Updater into Gradle Build Template
```bash
./android_updater/install_template.sh
```

### Build Android Haptics Plugin (Tappa 2+)
```bash
./android_plugin/gradlew -p android_plugin assembleRelease
```

### Export Android APK (Headless)
Set `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `GODOT_ANDROID_KEYSTORE_RELEASE_USER`, and `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD` in the environment (never commit keystores or passwords).
```bash
~/godot/Godot_v4.8-stable_linux.x86_64 --headless --path game --export-release "Android" ../build/fondo.apk
```

### Run Godot Headless Tests (Saves, Relics, Data Validation)
```bash
~/godot/Godot_v4.8-stable_linux.x86_64 --headless --path game -s res://tests/run_tests.gd
```

### Run Economy Simulator (Tappa 2+)
```bash
python3 tools/economy_sim/simulate.py --data game/data
```

---

## 5. Milestones (Tappe)

- **Tappa 0:** Implementation plan and `AGENTS.md`.
- **Tappa 1 — Physics Sandbox:** Sand only, finger pick/push, tilt gravity, vertical scrolling, debug panel, configurable grain count (10,000–1,000,000), Android test APK. **Gate:** Do not advance until all physics acceptance tests pass on the user's phone.
- **Tappa 2 — Layer 1 Complete:** Approved UI mockups, headless economy simulator, full core loop, glass jar, tools (Finger → Bucket + machines), upgrade tree, physical helpers (ants, moles), granular audio, Android haptics, atomic save system.
- **Tappa 3 — Relics:** Buried rigid-body relics (3–5/layer), forming geodes/crystals (60 s growth), rarity & pity system, fullscreen discovery scene, Bacheca (24 relics).
- **Tappa 4 — Layers 2 & 3 + Silo:** Clay (cohesive cutting/breaking chunks), Aquifer/Falda (tilt-driven fluid + wheels), Offline Silo (30 min → 2 h).
- **Tappa 5 — Layers 4–7, Flip Prestige & Ending:** Ice (cracking/shattering), Scrap (magnets), Crystals (light beam + mirrors), The Bottom (full phone gravity), physical flip prestige (fossils), ending sequence & free mode.
- **Tappa 6 — Polish & Release:** Multi-device profiling, onboarding, single €4.99 IAP unlock (Layers 3–7), store page assets & final QA.
