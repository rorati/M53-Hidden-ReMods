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
- Vividness & Vivid Plus screen mode controls (`LCD_CONFIG_VIVIDNESS=1`, `LCD_CONFIG_VIVIDPLUS=1`) + Enhanced Comfort / Night Dim (`LCD_CONFIG_NIGHT_DIM=1`)
- Mic Mode in Quick Panel (`AUDIO_SUPPORT_MICMODE_QUICK_PANEL`), Recording Popup, VoIP Sound Louder / Anti-Howling & SoundAlive `voice_boost`
- Remote Mic accessibility (`AUDIO_CONFIG_REMOTE_MIC=FW`)
- Super HDR / Photo HDR (`MMFW_SUPPORT_PHOTOHDR`)
- Relumino Outline accessibility effect (`GRAPHICS_SUPPORT_RELUMINO_EFFECT_FLAG`)
- Device Care extras: Enhanced App Launch Responsiveness, Power Saving Mode without default CPU limit (`SYSTEM_SUPPORT_CPU_LIMIT_DISABLE_PSM`), and extended battery protection (`BATTERY_SUPPORT_LONGLIFE_OPTION`)
- Battery Health / Cycle Count info menu (`BATTERY_SUPPORT_BSOH_SETTINGS`, `BATTERY_SUPPORT_SBP_INFO_SETTINGS`, `SETTINGS_ENABLE_EU_BATTERY_REGULATORY`)
- Game Booster extras: Touch Fast Response, Craft Routine & Auto Control Default
- Adaptive / Intelligent Wi-Fi (`WLAN_SUPPORT_ADAPTIVE_WIFI`), Scheduled Auto Power On/Off (`SETTINGS_SUPPORT_AUTO_POWER_ON_OFF`), Gallery Best Face GPU (`GALLERY_CONFIG_BEST_FACE_MODE=GPU`), Screen Off Music controls (`MUSICPLAYER_SUPPORT_SCREEN_OFF_MUSIC`), and random lockscreen video position
- Camera & Single Take extras (`v2.0.0`):
  - **Bugfixes**: `PRO_RGB_CONVERSION` moved to `floating_feature.xml` (where `SamsungCamera 16.0.00.69` actually reads it); incompatible M53 camera/Single Take keys excluded (`SUPPORT_BACK_WIDE_PRO`, `SUPPORT_SLOW_MOTION_RESOLUTION_MENU`, `SHOOTING_MODE_LIVE_FOCUS_VIDEO`, `uw-support` on 4K/60fps, and `ENABLE_SINGLE_TAKE_LITE=false` which caused native `SIGSEGV` in `EngineSalientSmartCrop`)
  - Pro Expanded Shutter Speed (`SUPPORT_EXPAND_SHUTTER_SPEED`)
  - Tracking Auto-Focus (`SUPPORT_OBJECT_TRACKING_AF`, `SUPPORT_VIDEO_STABILIZATION_WITH_TRACKING_AF`, `SUPPORT_MULTI_AF`, plus `object-tracking="true"` on rear video profiles)
  - Hidden Camera Assistant toggles (`CROP_ZOOM_X2`, `AUTO_LENS_SWITCHING`, `ADAPTIVE_PIXEL`, `NIGHT_VIDEO`, `WIDE_FLASH_MENU`, Motion Photo shutter sound timing/type)
  - Video extras: Zoom Rocker in standard Video, Video HDR, Auto Framing, Super Slow-Mo auto-detection, plus VDIS on rear & front 4K / FHD 60fps
  - 108MP & QoL: Advanced Intelligent Options, Night Capture Stop, Photo Night (+ UW), Zoom Map, Stability Indicator, Quick Shutter, Wide Flash, Wide Lens Correction, Live Beauty Shape Correction, Sharp Sans Watermark, Motion Photo VDIS/Post-Processing, Hyperlapse VDIS/Auto/Front Night, Burst `100`, Document Scan Object Removal, Macro Nudge, Auto HDR menu, Extended Hyperlapse, Night Mode Zoom, and Camera `AFSKIP`
  - Smart View recording restrictions removed (`LIMITATION_*_RECORDING_DURING_SMARTVIEW=false`)
  - Single Take extras (`camera-feature.xml` + `service-feature.xml`: `POLARR_SCENEKIT_LITE_MODE=false`, Pet Detection, AI Filter, Rapid Moment, Bokeh/Beauty processing, Front Reverse, Extended Capture, Dynamic Slow-Mo, Highlight Videos, VDIS — preserving `ENABLE_SINGLE_TAKE_LITE=true` to avoid `EngineSalientSmartCrop` native crash)
- **Intentionally excluded**: High Bitrate video (`SUPPORT_VIDEO_HIGH_BITRATE`, `MMFW_SUPPORT_HIERARCHICAL_B_ENCODING`), Fullscreen AOD (`LCD_CONFIG_AOD_FULLSCREEN`, `LCD_CONFIG_AOD_BRIGHTNESS_ANIMATION`), Live Window Blur (`GRAPHICS_SUPPORT_3D_SURFACE_TRANSITION_FLAG`, `SUPPORT_LIVE_BLUR`), High-Res 108MP Zoom (`SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM` — causes `ZoomPresenter` crash in 108MP mode on M53), Portrait Lens Switch / 2x Crop (`SUPPORT_LIVE_FOCUS_LENS_TYPE_CHANGE`, `SUPPORT_LIVE_FOCUS_BACK_CAMERA_ANGLE_CHANGE_BY_ZOOM` — requests non-existent `CameraId 21` on M53), Single Take Lite disable (`ENABLE_SINGLE_TAKE_LITE` — triggers `EngineSalientSmartCrop` double-deinit `SIGSEGV`), and hardware-unsupported modes (Dual Recording, 10-bit Log/HLG/HDR10+ recording, Samsung DeX)
- Modular per-feature toggles via `config.sh` and live apply/revert control via `ctl.sh`

## Installation

### Requirements

- **KernelSU** (compatible with permanent KernelSU or temporary KernelSU via [DFRoot](https://github.com/diabl0w/DFRoot)).
- No metamodule required (`skip_mount` + verified bind-mounts with SELinux `Enforcing` preserved).

1. Download `M53-ReHidden-Mods-v2.0.0-KSU-DFRoot.zip` from the repository or **Releases**.
2. Install it through **KernelSU Manager** and reboot your device (or re-activate DFRoot).
3. *(Optional)* Edit `/data/adb/modules/m53-rehidden-mods/config.sh` to toggle individual features (`1` / `0`), or manage live without rebooting:
   ```sh
   su -c 'sh /data/adb/modules/m53-rehidden-mods/ctl.sh status'
   su -c 'sh /data/adb/modules/m53-rehidden-mods/ctl.sh apply-camera'
   su -c 'sh /data/adb/modules/m53-rehidden-mods/ctl.sh revert'
   ```

## Uninstallation / Recovery

Remove the module through **KernelSU Manager** and reboot your device (or run `ctl.sh revert` to unmount live). If you encounter any issues, use KernelSU Safe Mode or create the `/data/adb/modules/m53-rehidden-mods/disable` file and reboot.
