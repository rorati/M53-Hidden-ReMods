# M53 ReHidden Mods v2.0.0

Major One UI 8 / Android 16 update for the **Samsung Galaxy M53 5G (`SM-M536B`, `M536BXXSFGZE2`)**, built from a full DEX bytecode + live hardware audit (`KernelSU` / `DFRoot`, `SELinux Enforcing`).

## Bugfixes (over v1.0.0)

- **Fixed misplaced Samsung Camera keys (`SamsungCamera 16.0.00.69` `Lx1/e;`):**
  - Moved `PRO_RGB_CONVERSION` from `camera-feature.xml` to `floating_feature.xml` (`SEC_FLOATING_FEATURE_CAMERA_SUPPORT_PRO_RGB_CONVERSION`), where `SamsungCamera` actually reads it.
  - Removed dead `SUPPORT_PRO_RAW_ONLY_PICTURE_FORMAT` from `camera-feature.xml` (internally driven by `SEC_FLOATING_FEATURE_CAMERA_SUPPORT_PRO_RGB_CONVERSION`).
  - Excluded incompatible camera & Single Take flags confirmed during live QA on M53 (`SUPPORT_BACK_WIDE_PRO`, `SUPPORT_SLOW_MOTION_RESOLUTION_MENU`, `SHOOTING_MODE_LIVE_FOCUS_VIDEO` / `*_PORTRAITVIDEO`, `uw-support` / `seamless-zoom-support` on 4K & FHD 60fps, and `ENABLE_SINGLE_TAKE_LITE=false` which triggered a native double-deinit `SIGSEGV` in `EngineSalientSmartCrop`).

## What's New in v2.0.0

### Camera, Camera Assistant & Single Take (`CF_CHANGED=79`, `ST_CHANGED=7`)
- **Pro Shutter:** `SUPPORT_EXPAND_SHUTTER_SPEED` (expanded shutter speed in Pro / Pro Video).
- **Tracking Auto-Focus & Multi-AF:** `SUPPORT_OBJECT_TRACKING_AF`, `SUPPORT_VIDEO_STABILIZATION_WITH_TRACKING_AF`, `SUPPORT_MULTI_AF`, and `object-tracking="true"` across rear video profiles (`trackingafAvailableModes` verified in Camera 0 HAL).
- **Hidden Camera Assistant Toggles:** `CROP_ZOOM_X2`, `AUTO_LENS_SWITCHING`, `ADAPTIVE_PIXEL`, `NIGHT_VIDEO`, `WIDE_FLASH_MENU`, plus Motion Photo shutter sound timing & type.
- **Video & Stabilization Extras:** Zoom Rocker in standard Video, Video HDR (`availableHdrModesVideo` in HAL), Auto Framing (general/rear/front), Super Slow-Mo auto-detection, plus VDIS on rear 4K/FHD 60fps and front 4K/FHD 60fps.
- **108 MP & Camera QoL:** Advanced Intelligent Options, Night Capture Stop, Photo Night (+ UW), Zoom Map View, Stability Indicator, Quick Shutter, Wide Flash, Wide Lens Correction, Live Beauty Shape Correction, Sharp Sans Watermark, Motion Photo VDIS/Post-Processing, Hyperlapse VDIS/Auto/Front Night, Burst `100`, and Document Scan Object Removal (`CV_DEWARPING,OBJECT_REMOVAL`).
- **Smart View Recording Unlock:** Removed all 8 `LIMITATION_*_RECORDING_DURING_SMARTVIEW` blocks.
- **Single Take Extras:** Disabled `SINGLE_TAKE_PHOTO_LOW_PERFORMANCE` and `POLARR_SCENEKIT_LITE_MODE`, unlocking Beauty, Scene Optimizer, Dynamic FOV, Extended Capture (15s), Dynamic Slow-Mo, Burst, Highlight Videos, VDIS, Pet Detection, AI Filter, Single Bokeh Processing, Rapid Moment, and Front Reverse (while preserving stock `ENABLE_SINGLE_TAKE_LITE=true` to avoid `EngineSalientSmartCrop` native `SIGSEGV`).

### OS, Display, Audio, Battery & Game Booster (`FF_CHANGED=51`)
- **Display (mDNIe):** Vividness (`=1`), Vivid Plus (`=1`), and Enhanced Comfort / Night Dim (`=1`, backed by `/sys/class/mdnie/mdnie/night_mode`).
- **Audio & Mic:** Mic Mode in Quick Panel (Voice Focus / All Sound), Recording Popup, VoIP Sound Louder, Anti-Howling, and SoundAlive `voice_boost`.
- **Super HDR / Photo HDR:** `SEC_FLOATING_FEATURE_MMFW_SUPPORT_PHOTOHDR=TRUE` (Gallery, HDR Screenshots, and Camera JPEG-R / Ultra HDR).
- **Accessibility:** Relumino Outline (`GRAPHICS_SUPPORT_RELUMINO_EFFECT_FLAG=TRUE`).
- **Device Care & Battery Health:** Enhanced App Launch Responsiveness, Power Saving Mode without default CPU limit (`SYSTEM_SUPPORT_CPU_LIMIT_DISABLE_PSM`), extended battery protection (`BATTERY_SUPPORT_LONGLIFE_OPTION`), and Battery Health / Cycle Count menu (`BSOH`, `SBP`, `EU_BATTERY_REGULATORY` — backed by real `/sys/class/power_supply/battery/battery_cycle`).
- **Game Booster:** Touch Fast Response, Craft Routine, and Auto Control Default.
- **System Extras:** Adaptive / Intelligent Wi-Fi, Scheduled Auto Power On/Off (`/sys/class/rtc/rtc0/wakealarm`), Gallery Best Face (`GPU`), and random lockscreen video position.

## Intentionally Excluded
- **User-excluded:** High Bitrate video (`SUPPORT_VIDEO_HIGH_BITRATE`, `MMFW_SUPPORT_HIERARCHICAL_B_ENCODING`), Fullscreen AOD (`LCD_CONFIG_AOD_FULLSCREEN`, `LCD_CONFIG_AOD_BRIGHTNESS_ANIMATION`), and Live Window Blur (`GRAPHICS_SUPPORT_3D_SURFACE_TRANSITION_FLAG`, `SUPPORT_LIVE_BLUR`).
- **Hardware/ROM-unsupported on M53:** Dual Recording (HAL reports `Concurrent ID combinations: None`), 10-bit Log/HLG/HDR10+ recording (no `DYNAMIC_RANGE_TEN_BIT` / Main10 encoder), High-Res 108 MP Zoom (`SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM` — `ZoomPresenter` crash in 108 MP mode), Portrait Lens Switch / 2× Crop (`SUPPORT_LIVE_FOCUS_LENS_TYPE_CHANGE`, `SUPPORT_LIVE_FOCUS_BACK_CAMERA_ANGLE_CHANGE_BY_ZOOM` — requests non-existent `CameraId 21`), Pro Ultrawide (`SUPPORT_BACK_WIDE_PRO` — `ZoomLensListView.validateZoomLensDataList` crash in Pro / Pro Video), Slow Motion Resolution Menu (`SUPPORT_SLOW_MOTION_RESOLUTION_MENU` — triggers `SMVRBatch err:-22` for `1920x1080@120` on `S5KHM6`), Portrait Video (`SHOOTING_MODE_LIVE_FOCUS_VIDEO` / `*_PORTRAITVIDEO` — `IllegalArgumentException: getResolution(-1)` and no ToF hardware), 4K/60fps Ultrawide Video (`uw-support` / `seamless-zoom-support` on `3840X2160` and `1920X1080_60FPS` — `IMX355` max `3264x2448` triggers `CommonEngine -> SHUTDOWN`), Single Take Lite disable (`ENABLE_SINGLE_TAKE_LITE=false` — triggers native double-deinit `SIGSEGV` in `EngineSalientSmartCrop.i()`), and Samsung DeX (no `desktopmode` package).

## Coexistence with M53 Camera Unlocker v2.1.0 & ViPER4Android
- **Zero file, mount, property, or SELinux conflicts** with `M53 Camera Unlocker v2.1.0` (`/vendor/lib64/*.so`) and `ViPER4Android-RE-AIDL`.
- **Direct synergies** with `M53 Camera Unlocker v2.1.0`: Expanded Shutter Speed (`10 s` on `id=0`), Front 4K VDIS, Pro RAW + RAW10/RAW16, and 108 MP / 32 MP native Remosaic.
- **Live QA verified (11/11 modes PASS):** Photo (`1×`/`0.5×`), Portrait (`ID 23`), Video (`UHD 4K 1×`, `FHD 30 0.5×/1×`, `FHD 60 1×`), Pro, Pro Video, Slow Motion (`720p@240`), Super Slow Motion, Night, Macro, and Front (Photo + Video) with 0 crashes and 0 tombstones.

## Installation / Upgrade
1. Flash `M53-ReHidden-Mods-v2.0.0-KSU-DFRoot.zip` directly over `v1.0.0` in **KernelSU Manager** and reboot (or re-activate DFRoot).
2. *(Optional)* Customize any feature flag (`1` / `0`) in `/data/adb/modules/m53-rehidden-mods/config.sh` and run `ctl.sh apply-camera` / `ctl.sh apply-all`.
