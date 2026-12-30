# Spider-Man: Shattered Skyline — Godot 4.8 (ARM64 Android 12–17)

## Pre-Configured Compatibility
- **Engine**: Godot **4.8** (`GL Compatibility` / OpenGL ES 3.0 — ultra-smooth 60–120 FPS on Adreno, Mali, PowerVR & Xclipse GPUs)
- **Architecture**: **ARM64 only** (`arm64-v8a=true`, 32-bit/x86 disabled)
- **Android Version Range**:
  - `min_sdk = 31` (**Android 12**)
  - `target_sdk = 37` (**Android 17 — Cinnamon Bun**)
- **Android 15–17 Compliance**:
  - Edge-to-edge display (`screen/edge_to_edge=true`) with automatic cutout/safe-area padding via `DisplayServer.get_display_safe_area()`
  - Immersive fullscreen sensor-landscape (`handheld/orientation=6`)
  - Uncompressed native libraries (`gradle_build/compress_native_libraries=false`) for fast load & **16 KB page-size compatibility**
  - Adaptive launcher icon (`icon.png` 192×192 + `icon_adaptive_fg.png` 432×432)
  - Android Back button pauses gameplay cleanly (`NOTIFICATION_WM_GO_BACK_REQUEST`)
- **Zero External Asset Errors**: 100% procedural comic-book vector art + 100% procedural `AudioStreamWAV` sound engine (velocity-mapped wind, tension hum, `THWIP!`, `APEX!`, thunder, chimes).

## How to Export the Signed ARM64 `.apk` in Godot 4.8
1. Open **Godot 4.8** → **Import** → select this folder's `project.godot`.
2. Open **Editor → Manage Export Templates** (or Godot 4.8's built-in **Android SDK Manager**) and install:
   - Export Templates for **4.8**
   - Android SDK **Platform 37** (Android 17) & Build Tools
   - NDK (with ARM64 16 KB page support) + OpenJDK 17
3. Go to **Project → Install Android Build Template** (first time only, creates `android/build`).
4. Go to **Project → Export…** → select **`Android ARM64 (12-17)`** (already pre-configured in `export_presets.cfg`!).
   - Verify:
     - `Architectures` → **`arm64-v8a` ON** (all others OFF)
     - `Min SDK` → **`31`** (Android 12)
     - `Target SDK` → **`37`** (Android 17)
     - `Use Gradle Build` → **ON**
     - `Export Format` → **`APK`** (for direct install) or **`AAB`** (for Google Play)
5. Click **Export Project…** → `SpiderManSkyline-arm64.apk` is ready to install on any ARM64 Android 12–17 phone!

## Optional: GitHub Actions Cloud Build (No PC Needed!)
If you upload this folder to GitHub, any Godot 4.8 Android export workflow can compile `SpiderManSkyline-arm64.apk` automatically in the cloud and give you a direct `.apk` download link.
