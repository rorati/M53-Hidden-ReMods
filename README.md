# M53 ReHidden Mods

A **KernelSU module** for the **Samsung Galaxy M53 5G (`SM-M536B`)** that selectively patches stock system and camera XMLs to bring S-Series and hidden One UI features to **Android 16 / One UI 8**, while keeping SELinux `Enforcing`, stock XML structure (UTF-8 BOM preserved), and coexistence with `m53-camera-unlocker` and `ViPER4Android-RE-AIDL`.

Based on the original [M53-Hidden-Mods](https://github.com/daft-plonker/M53-Hidden-Mods) by `daft-plonker`, rebuilt from scratch as a key-based **KernelSU module** (no full XML replacement, no legacy Magisk `update-binary`, no outdated APKs, and no 4 KB `.so` libraries).

> **Warning:** This module was **entirely developed through vibe coding** and **tested exclusively on KernelSU** (SM-M536B ZTO, firmware `M536BXXSFGZE2`, Android 16 / One UI 8). **Use at your own risk.**

## Features

Items with a ~~strikethrough~~ are from the original Android 13 repository and were **not implemented** here (already present in stock One UI 8, removed from One UI 8 APKs, unsupported by hardware, or excluded to avoid bootloops).

### Added OS Features

- ~~Added Native AppLock (To open the app download Activity Launcher search for applock and open activity .settings.AppLockSettingsActivity)~~ *(not implemented — legacy API 31/30 APK incompatible with Android 16)*
- ~~Higher Audio Quality (Disabled DRC, which deeply compresses audio)~~ *(already disabled in stock One UI 8)*
- Disabled Samsung Marketing
- High-End Animations
- Enhanced CPU Responsiveness
- Added High Performance mode (also known as Enhanced Processing mode)
- Voice Recorder Interview mode
- AOD to Lockscreen Transition *(preserves stock `aodversion=7`)*
- Full Edge Lighting
- Fixed Smart View (Normally broken on rooted devices)
- ~~Enhance Photo Feature in Gallery~~ *(already built into stock One UI 8)*
- ~~S-Series Gallery Object Capture (press and hold part of an image for it to make a cut-out)~~ *(already built into stock One UI 8; legacy 4 KB ArcSoft libs removed)*
- Codec support for APE *(stock)*, DSD and HDR10+ content *(forced)* + HDR-to-SDR transcoding
- ~~Camera Privacy Toggle~~ *(not implemented)*
- ~~ADPS (Wi-Fi Power Saving)~~ *(removed from One UI 8)*
- ~~Enabled Resolution changing (FHD, HD - only visible in Bixby Routines)~~ *(blocked in One UI 8 SecSettings)*
- ~~Smart Widgets~~ *(not implemented — legacy API 30 APK; built into One UI Home)*
- ~~Samsung Smart Suggestions (Smart Calendar, Smart Widgets Auto Rotation, ..)~~ *(already in stock One UI 8 / legacy widget excluded)*
- Low Heat Mode
- ~~Color Lens support~~ *(already enabled in stock One UI 8)*
- ~~HDR Effect support~~ *(removed from One UI 8)*
- DSP Volume Monitoring
- ~~Added Emergency mode to power off menu~~ *(not implemented)*
- Hearing aid compatibility
- ~~S-Pen hovering detachment support~~ *(hardware not present)*

### Added Camera Features

- Extended Pro (video) mode features *(Focus Peaking, Zoom Rocker, Histogram, AE Priority, Pro RGB Conversion, experimental Pro RAW)*
- ~~Unlimited Video File Size~~ *(not implemented)*
- EIS Support / Video stabilization @ 4K *(experimental; disable power saving mode to avoid lag)*
- ~~Object/Shadow/Reflection Eraser~~ *(already built into stock One UI 8; legacy APKs removed)*
- Full Beauty features *(adapted for One UI 8: Selfie Tone Mode, Front Video Beauty, Body Beauty, Smart Beauty, Night Beauty; Back Video Beauty is stock)*
- Torch Flash in Live Focus
- ~~Review feature~~ *(removed from One UI 8 Samsung Camera)*
- Audio Input Control *(plus Bluetooth Mix Mic in Pro Video)*
- Improved Scene Detection *(adapted for One UI 8 Live Focus Scene Detection)*
- S-Series AI-Models & AI Features *(adapted for One UI 8: Single Take Pet Detection & AI Filter, Camera AI High Resolution, Macro Nudge)*
- Video Audio Zoom
- ~~Full Intelligent Recognition (like Smart Scan Text Extraction)~~ *(already enabled in stock One UI 8)*
- Full Live Focus *(adapted for One UI 8: Bokeh Lighting, 4K & VDIS Portrait Video; preserves stock `PL_LITE_360`)*
- ~~Galaxy Watch Camera Controller~~ *(removed from One UI 8 Samsung Camera)*
- Higher Gallery Zoom Quality (`ZOOM_5K`)
- ~~Video Auto FPS~~ *(already enabled in stock One UI 8)*

### Additional One UI 8 Features

- Extra Brightness toggle (`LCD_SUPPORT_EXTRA_BRIGHTNESS`)
- Wide Color Gamut (`LCD_SUPPORT_WIDE_COLOR_GAMUT`)
- Remote Mic accessibility (`AUDIO_CONFIG_REMOTE_MIC=FW`)
- Screen Off Music controls (`MUSICPLAYER_SUPPORT_SCREEN_OFF_MUSIC`)
- Camera extras: Macro Nudge, Auto HDR menu, Extended Hyperlapse (Super Steady, Night, Astrography, UHD), Night Mode Zoom, Single Take Full + Collages, and Camera `AFSKIP`
- Modular per-feature toggles via `config.sh` and live apply/revert control via `ctl.sh`

## Installation

### Requirements

- **KernelSU** (compatible with permanent KernelSU or temporary KernelSU via [DFRoot](https://github.com/diabl0w/DFRoot)).
- No metamodule required (`skip_mount` + verified bind-mounts with SELinux `Enforcing` preserved).

1. Download `M53-ReHidden-Mods-v1.0.0-KSU-DFRoot.zip` from the repository or **Releases**.
2. Install it through **KernelSU Manager** and reboot your device (or re-activate DFRoot).
3. *(Optional)* Edit `/data/adb/modules/m53-rehidden-mods/config.sh` to toggle individual features (`1` / `0`), or manage live without rebooting:
   ```sh
   su -c 'sh /data/adb/modules/m53-rehidden-mods/ctl.sh status'
   su -c 'sh /data/adb/modules/m53-rehidden-mods/ctl.sh apply-camera'
   su -c 'sh /data/adb/modules/m53-rehidden-mods/ctl.sh revert'
   ```

## Uninstallation / Recovery

Remove the module through **KernelSU Manager** and reboot your device (or run `ctl.sh revert` to unmount live). If you encounter any issues, use KernelSU Safe Mode or create the `/data/adb/modules/m53-rehidden-mods/disable` file and reboot.
