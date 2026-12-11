<div align="center">
  <img src="app_files/z_tweaks.png" alt="Z-Tweaks Logo" width="128" height="128" />
  <h1>Z-Tweaks</h1>
  <p><strong>Automated OxygenOS 15+ Transition Player Setup &amp; Android ADB Optimizer for Windows</strong></p>
</div>

---

## Overview

**Z-Tweaks** is a Windows desktop utility and GUI installer that automates **Transition Player** setup (`top.canyie.transitionplayer`) on OxygenOS 15+ devices alongside curated ADB performance, power-saving, Vulkan rendering, and system-wide ART app compilation profiles.

### Key Features

* **Automatic Android Security Patch Guard (June 2026+)**
  * Queries `ro.build.version.security_patch` on device connection and execution.
  * If the security patch is **June 2026 (`2026-06-01`) or newer**, Z-Tweaks automatically blocks Transition Player setup, APK installation, and `tp.sh` / `tp-start.sh` file pushes—leaving only the **ADB Optimizer profiles** and **Compile all system apps** options active.
* **Automated OxygenOS 15+ Transition Player Setup (Pre-June 2026 Patch)**
  * Detects connected device model, OxygenOS version, and Android build via ADB.
  * Installs `Transition Player.apk`, pushes `tp-start.sh` and `tp.sh` with Unix `LF` line endings to `/data/local/tmp/`, launches the background daemon, captures the launcher handle automatically, and enables `persist.sys.oplus.anim_level 1`.
  * Restarts `com.android.launcher` and `com.android.systemui` cleanly and enables Material UI blur (`system_material_blur_enable 1`) and stroke (`system_material_stroke_enable 1`).
* **Curated ADB Optimizer Profiles (5 Selected Modules)**
  * **Balanced (`Balanced.sh`)**: 1,496 scheduler, kernel, `device_config`, audio, graphics, and TCP/Wi-Fi optimization commands.
  * **Qualcomm Only (`Qualcom_only.sh`)**: 11 Snapdragon MDP composition and SSR restart-level tweaks.
  * **Lite Power Saving (`Lite_ps.sh`)**: 85 background app freezer, ADPF power-efficiency, and thermal management tweaks.
  * **Vulkan Renderer (`Vulkan.sh`)**: 13 `skiavkthreaded` HWUI and RenderEngine Vulkan pipeline tweaks.
  * **Full System App Compilation (`Compile.sh`)**: Compiles every system and user app (`pm compile -a -f -m everything` + `pm bg-dexopt-job`), followed by an automatic device reboot.
* **Self-Contained Windows Setup Installer**
  * Automatically checks or installs **Python 3.12 + Tkinter** and downloads **Google Android Platform Tools (`adb.exe`)**.
  * Creates Desktop and Start Menu shortcuts with the custom Z-Tweaks icon, plus an optional one-click standalone `Z-Tweaks.exe` PyInstaller build.

---

## Quick Start (Windows)

1. Download the latest release ZIP (or clone this repository):
   ```bash
   git clone https://github.com/<your-username>/ztweaks.git
   ```
2. Double-click **`Setup_Z-Tweaks.bat`** and click **Install**.
3. Enable **USB Debugging** on your Android device and connect it to your PC via USB.
4. Open **Z-Tweaks** from your Desktop or Start Menu and click **Start Z-Tweaks Automated Setup**.

---

## Repository Structure

```text
ztweaks/
├── Setup_Z-Tweaks.bat             # One-click Windows GUI installer launcher
├── Install.bat                    # Alternate installer entry point
├── Setup_Installer.ps1            # Windows Forms setup wizard UI
├── installer_core.ps1             # Core installer engine (Python, ADB, shortcuts, EXE builder)
├── app_files/
│   ├── main.py                    # Z-Tweaks desktop GUI & ADB automation pipeline
│   ├── tp.sh                      # TransitionPlayer client wrapper script
│   ├── tp-start.sh                # TransitionPlayer background daemon starter
│   ├── Transition Player.apk      # TransitionPlayer companion APK
│   ├── z_tweaks.ico               # Windows application & shortcut icon
│   ├── z_tweaks.png               # High-resolution Z-Tweaks icon
│   ├── z_tweaks_header.png        # UI header emblem
│   └── presets/
│       ├── Balanced.sh            # Balanced performance & network profile (1,496 commands)
│       ├── Qualcom_only.sh        # Qualcomm Snapdragon MDP & SSR profile (11 commands)
│       ├── Lite_ps.sh             # Lite power-saving & background freezer profile (85 commands)
│       ├── Vulkan.sh              # Vulkan skiavkthreaded renderer profile (13 commands)
│       └── Compile.sh             # System-wide ART compilation & bg-dexopt-job
└── .github/
    └── workflows/
        └── build-release.yml      # GitHub Actions workflow to build Z-Tweaks_Installer.zip & Z-Tweaks.exe
```

---

## Automated GitHub Releases

Pushing a version tag (for example `v2.0.0`) automatically triggers `.github/workflows/build-release.yml` on Windows runners to package **`Z-Tweaks_Installer.zip`** and compile a standalone **`Z-Tweaks.exe`** attached to the GitHub Release.
