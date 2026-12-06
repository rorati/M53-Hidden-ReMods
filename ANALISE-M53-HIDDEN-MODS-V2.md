# Auditoria e Port v2.1.0 — M53 Hidden Mods (DFRoot + Android 16 / One UI 8.0)

Documento tecnico consolidado das evidencias reais extraidas em leitura do **Galaxy M53 5G (`SM-M536B`, `M536BXXSFGZE2`)** e da arquitetura do modulo **M53 Hidden Mods v2.1.0 (`m53-hidden-mods-v2`)** para **KernelSU temporario via DFRoot**.

---

## 1. Ambiente Real Validado no Aparelho (`RXCW202KS3D`)

| Parametro | Valor observado |
|---|---|
| Modelo / Placa / CSC | `SM-M536B` / MT6877 / `ZTO` |
| Firmware / Android / One UI | `M536BXXSFGZE2` / Android `16` (SDK `36`) / One UI `80000` |
| Kernel / Page Size | `6.6.82-android15-8-abM536BXXSFGZE2-4k` (4096 B) |
| KernelSU / Metamodulo | `ksud samsung-v2.2 (uapi: 5)` / `/data/adb/metamodule` ausente |
| SELinux / Verified Boot | `Enforcing` / `vbmeta=locked`, `verifiedbootstate=green` |
| Alvos XML existentes no aparelho | `/system/etc/floating_feature.xml` (30.365 B, BOM UTF-8 `\xef\xbb\xbf`), `/system/cameradata/camera-feature.xml` (15.376 B), `/system/cameradata/singletake/service-feature.xml` (1.802 B), `/vendor/etc/audio_policy_configuration.xml` (22.718 B) |
| Diretorio `/system/cameradata/M536` | Ausente (`SamsungCamera` cai para `/system/cameradata/camera-feature.xml`) |
| Bateria sysfs (`/sys/class/power_supply/battery/`) | `charger_ic_name=(null)`, `support_functions=SB`, `batt_slate_mode=0`, `store_mode=0`, `pd_disable=0`, `hv_charger_status=0` (sem no `pass_through`) |
| Pacotes ausentes | `com.samsung.android.applock`, `com.sec.android.app.music` |
| Modulos coexistentes | `m53-camera-unlocker` (`1.0.0`), `ViPER4Android-RE-AIDL` (`v2.1.2`), `zygisksu` (`1.5.3`), `zygisk_vector` (`v2.2`) |

Snapshot offline mantido somente leitura em `/home/rorati/Documentos/Projetos/M53/diagnostico-camera/hidden-mods-stock-M536BXXSFGZE2/`.

---

## 2. Arquitetura DFRoot & `SemFloatingFeature`

1. **Cadeia de preload do Zygote**: em `framework.jar` (`classes5.dex` `ZygoteInit.preloadClasses()`), entradas de `/system/etc/preloaded-classes` (`SystemServiceRegistry:950`, `Settings$Global:7006`, `InsetsController:9159`) chamam `SemFloatingFeature.getInstance()` (`classes6.dex`), carregando `/system/etc/floating_feature.xml` antes do `forkSystemServer()`. Apps filhos herdam esse mapa estatico.
2. **Separacao Grupo A vs Grupo B**:
   - **Grupo A (`camera-feature.xml` e `service-feature.xml`)**: `SamsungCamera` (`x1.g.<clinit>`) e `SingleTakeService` (`STPService.onCreate()`) abrem seus XMLs diretamente por leitor proprio, permitindo aplicacao/reversao segura ao vivo (`ctl.sh apply-camera` / `ctl.sh revert`).
   - **Grupo B (`floating_feature.xml` + `wlan.wfd.hdcp`)**: montado em `post-fs-data.sh` (antes do preload) e, com o padrao automatico `ALLOW_SYSTEMUI_LATE_FF_MOUNT=1`, tambem aplicado automaticamente por `service.sh` caso o DFRoot ative apos o preload do Zygote (defina `0` em `config.sh` para limitar `service.sh` ao Grupo A).
3. **5 correcoes estruturais da v2.1.0**:
   - Modo unico `skip_mount` + bind-mount (removido `MOUNT_MODE=metamodule`).
   - `ensure_global_namespace` aborta em falha de `readlink` ou `nsenter` (`-t 1 -m`).
   - Verificacao de `fdinfo` + `mountinfo` (`owned_mount_id`, adaptado de `full-module/common.sh`), desmontagem exclusiva de mounts proprios antes de copiar stock e diretorios imutaveis `generated/gen-<ts>-<pid>/` + trava `state/.lock`.
   - Rotulagem SELinux compativel com Toybox (`ls -Zd` + `chcon "$ctx"` + readback; sem `chcon --reference`), preservando o BOM UTF-8 (`\xef\xbb\xbf`) e validando estrutura no `xml_validate`.
   - `system.prop` vazio: apenas `config.sh` + `common.sh` gerenciam `wlan.wfd.hdcp=disable` com snapshot em `state/prev-props.env`; zero toque em `ro.config.tima`.

---

## 3. Matriz Completa das Funcionalidades (Quote 1, 2, 3 e Upstream)

### 3.1 Implementadas por Padrao (`=1`)

| Flag `config.sh` | Chave / Acao XML / Prop | Grupo | Prova no build `M536BXXSFGZE2` |
|---|---|---|---|
| `ENABLE_CAM_PRO_VIDEO_AUDIO_INPUT=1` | `SUPPORT_PRO_VIDEO_AUDIO_INPUT_CONTROL=true`, `SUPPORT_PRO_VIDEO_AUDIO_BLUETOOTH_MIX_MIC=true` | A (`camera-feature`) | Presentes em `SamsungCamera.apk` (`16.0.00.69`) |
| `ENABLE_CAM_PRO_CONTROLS=1` | `SUPPORT_PRO_VIDEO_FOCUS_PEAKING=true`, `SUPPORT_PRO_VIDEO_ZOOM_ROCKER=true`, `SUPPORT_HISTOGRAM=true`, `SUPPORT_PRO_AE_PRIORITY_MODE=true` | A (`camera-feature`) | Presentes em `SamsungCamera.apk` |
| `ENABLE_CAM_LIVE_FOCUS_TORCH=1` | `SUPPORT_LIVE_FOCUS_TORCH_FLASH=true` | A (`camera-feature`) | Presente em `SamsungCamera.apk` |
| `ENABLE_CAM_MACRO_NUDGE=1` | `SUPPORT_MACRO_NUDGE=true` | A (`camera-feature`) | Presente em `SamsungCamera.apk` |
| `ENABLE_AOD_CLOCK_TRANSITION=1` | Anexa `,clocktransition` em `FRAMEWORK_CONFIG_AOD_ITEM` (`aodversion=7`) | B (`floating_feature`) | `AODService/classes3.dex` (`aod.bB0.<clinit> @0x32b868`) e `SystemUI/classes.dex` (`LsRune.<clinit> @0x5bf858`) |
| `ENABLE_HIGHEND_ANIMATIONS=1` | `LAUNCHER_CONFIG_ANIMATION_TYPE=HighEnd` | B (`floating_feature`) | Stock traz `LowEnd`; `Launcher` `17.0.07.13` |
| `ENABLE_VOICERECORDER_INTERVIEW=1` | `VOICERECORDER_CONFIG_DEF_MODE=normal,interview,voicememo` | B (`floating_feature`) | Stock traz `normal,voicememo`; `VoiceNote` `21.5.86.35` |
| `ENABLE_GALLERY_ZOOM_5K=1` | `GALLERY_CONFIG_ZOOM_TYPE=ZOOM_5K` | B (`floating_feature`) | Stock traz `ZOOM_2K`; Galeria `15.7.03.1` |
| `ENABLE_FULL_EDGE_LIGHTING=1` | `SYSTEMUI_CONFIG_EDGELIGHTING_FRAME_EFFECT=frame_effect` | B (`floating_feature`) | `SystemUI` `edgelighting.Feature.<clinit>` |
| `ENABLE_SMARTVIEW_FIX=1` | `SMART_VIEW_APP_CAST_SUPPORTED=TRUE` + `wlan.wfd.hdcp=disable` | B (`floating` + prop) | `SmartMirroring` `8.2.26.40` + prop gerenciada |
| `ENABLE_DISABLE_MARKETING=1` | `COMMON_SUPPORT_SAMSUNG_MARKETING_INFO=FALSE` | B (`floating_feature`) | Stock traz `TRUE` |
| `ENABLE_FORCE_DSD_FORMAT=1` | `MMFW_SUPPORT_DSD_FORMAT=TRUE` | B (`floating_feature`) | **Forcada a pedido do usuario** (sem decoder DSD declarado no stock) |
| `ENABLE_FORCE_HDR10PLUS_PLAYBACK=1` | `MMFW_SUPPORT_HDR10PLUS_PLAYBACK=TRUE` | B (`floating_feature`) | **Forcada a pedido do usuario** (painel reporta SDR) |

### 3.2 Opcionais / Experimentais (`=1` por padrao; defina `0` para desativar em `config.sh`)

| Flag `config.sh` | Chave / Acao | Nota / Evidencia |
|---|---|---|
| `ENABLE_CAM_AUDIO_ZOOM=1` | `SUPPORT_RECORDING_MULTI_MIC_ZOOM_FOCUS=true` | Chave em DEX + `MULTI_MIC=2` no stock |
| `ENABLE_CAM_BEAUTY_ONEUI8=1` | `SUPPORT_SELFIE_TONE_MODE`, `SUPPORT_FRONT_VIDEO_BEAUTY`, `SUPPORT_BODY_BEAUTY`, `SUPPORT_SMART_BEAUTY`, `SUPPORT_NIGHT_BEAUTY` | Chaves One UI 8 presentes no DEX de Camera |
| `ENABLE_CAM_LIVE_FOCUS_ONEUI8=1` | `SUPPORT_LIVE_FOCUS_SCENE_DETECTION_MODE`, `SUPPORT_BOKEH_LIGHTING` | Preserva `GALLERY_CONFIG_LIVEFOCUS_EFFECT_DUAL_BOKEH` (`PL_LITE_360`) |
| `ENABLE_CAM_AUTO_HDR_MENU=1` | `SUPPORT_AUTO_HDR_MENU=true` | Chave One UI 8 em `SamsungCamera.apk` |
| `ENABLE_CAM_HYPERLAPSE_EXTENDED=1` | `SUPPORT_HYPER_LAPSE_{SUPER_STEADY,NIGHT,ASTROGRAPHY,UHD}=true` | `NIGHT_AUTO` ja stock |
| `ENABLE_CAM_NIGHT_ZOOM=1` | `SUPPORT_NIGHT_MODE_ZOOM=true` | Chave presente no DEX de Camera |
| `ENABLE_SINGLE_TAKE_ONEUI8=1` | `ENABLE_SINGLE_TAKE_LITE=false`, `SUPPORT_PET_DETECTION=true`, `SUPPORT_AI_FILTER=true` | `service-feature.xml` |
| `ENABLE_CAM_4K_VDIS_EXPERIMENTAL=1` | `BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_3840X2160` `vdis="true"` | Experimental Camera (preserva `super-vdis="false"` e demais atributos) |
| `ENABLE_CAM_PORTRAIT_VIDEO_4K_VDIS=1` | `SUPPORT_4K_PORTRAITVIDEO=true`, `SUPPORT_VDIS_PORTRAITVIDEO=true` | Experimental Camera (chaves no DEX; hardware portrait 4K/VDIS nao garantido) |
| `ENABLE_CAM_PRO_RGB_CONVERSION=1` | `SUPPORT_PRO_RGB_CONVERSION=true` | Experimental Camera |
| `ENABLE_CAM_PRO_RAW_EXPERIMENTAL=1` | `CAMERA_SUPPORT_PICTURE_FORMAT=true`, `SUPPORT_PRO_RAW_ONLY_PICTURE_FORMAT=true` | Experimental Camera (Pro RAW no stock depende de chave privada do HAL) |
| `ENABLE_CAM_SINGLE_TAKE_COLLAGES_EXPERIMENTAL=1` | `SUPPORT_SINGLE_TAKE_COLLAGES=true` | Experimental Camera (`false` no stock) |
| `ENABLE_ENHANCED_PROCESSING=1` | `SYSTEM_SUPPORT_ENHANCED_PROCESSING=TRUE` | `DeviceCare` `qe.d.c @0x5f3580` (`Settings.Global.enhanced_processing`) |
| `ENABLE_ENHANCED_CPU_RESPONSIVENESS=1` | `SYSTEM_SUPPORT_ENHANCED_CPU_RESPONSIVENESS=TRUE` | `DeviceCare` `qe.b.c @0x5f3060` |
| `ENABLE_HIGH_PERFORMANCE_LEGACY=1` | `COMMON_SUPPORT_HIGH_PERFORMANCE_MODE=TRUE` | `DeviceCare` `ie.c.h @0x4e19f0`; testar separado de Enhanced Processing |
| `ENABLE_HEARING_AIDS=1` | `ACCESSIBILITY_SUPPORT_HEARING_AIDS=TRUE` | `SecSettings` `SecAccessibilityUtils @0x27c6e8` + `/vendor/etc/hearing_aid_audio_policy_configuration.xml` |
| `ENABLE_HDR2SDR_TRANSCODE=1` | `MMFW_SUPPORT_HDR2SDR=TRUE` | `framework/classes6.dex` `SemVideoTranscoderClient @0x364334` + `EncodeBase @0x3eecf8` |
| `ENABLE_CAM_AFSKIP=1` | `SEC_FLOATING_FEATURE_CAMERA_SUPPORT_AFSKIP=TRUE` | Flag floating de Camera |
| `ENABLE_CAM_AI_HIGH_RES=1` | `SEC_FLOATING_FEATURE_CAMERA_SUPPORT_AI_HIGH_RESOLUTION=TRUE` | Stock ja traz `MAX_CAPTURE=1` e `DRAFT_DOWNSCALE=TRUE` |
| `ENABLE_EXTRA_BRIGHTNESS=1` | `LCD_SUPPORT_EXTRA_BRIGHTNESS=TRUE` | Experimental: `SecSettings`/`SystemUI` criam toggle, sem garantia de ganho no painel |
| `ENABLE_WIDE_COLOR_GAMUT=1` | `LCD_SUPPORT_WIDE_COLOR_GAMUT=TRUE` | Experimental: stock ja usa `NATURAL_SCREEN_MODE=TRUE` |
| `ENABLE_REMOTE_MIC=1` | `AUDIO_CONFIG_REMOTE_MIC=FW` | Experimental: `NONE` no stock |
| `ENABLE_LOW_HEAT_MODE=1` | `SYSTEM_SUPPORT_LOW_HEAT_MODE=TRUE` | Experimental: UI no DeviceCare sem executor termico comprovado |
| `ENABLE_SCREEN_OFF_MUSIC=1` | `MUSICPLAYER_SUPPORT_SCREEN_OFF_MUSIC=TRUE` | Experimental: exige instalar Samsung Music |
| `ENABLE_DSP_VOLUME_MONITOR=1` | `AUDIO_SUPPORT_VOLUME_MONITOR=DSP` | Experimental: substitui `FW` por `DSP` mantendo `STAGE=2` e `GAIN=0` |

### 3.3 Ja Presentes no Firmware Stock (`JA_NO_STOCK` — NAO alteradas)

- **Audio / Codecs / Tela**: `speaker_drc_enabled="false"` + `call_screen_mode_supported="true"` (`audio_policy_configuration.xml:21`), decoders APE (`c2.mtk.ape.decoder`, `c2.sec.ape.decoder`), `MMFW_SUPPORT_AC4_CODEC=TRUE` (`c2.dolby.ac4.decoder`), `MMFW_SUPPORT_AI_UPSCALER=TRUE`, `COMMON_SUPPORT_COLOR_LENS=TRUE`, `AUDIO_SUPPORT_VOIP_VIA_SMART_VIEW=TRUE`, `LCD_SUPPORT_NATURAL_SCREEN_MODE=TRUE`.
- **Galeria / Launcher / SystemUI**: `SAIV_SUPPORT_AI_REVITAL=TRUE` (`1.7,1`, `PHOTOPOLISH`, `UWDC`, `FLARE`), `GENAI_SUPPORT_*=TRUE` (Image Clipper, Erasers, Smart Lasso, Spot Fixer, Style Transfer), `FRAMEWORK_SUPPORT_STACK_WIDGET_AUTO_ROTATION=TRUE`, Blur parcial/capturado e `SUPPORT_BRIEF_NOTIFICATION=TRUE`.
- **Camera / Single Take**: `SUPPORT_VIDEO_AUTO_FPS`, `SUPPORT_LIVE_FOCUS_HDR_CAPTURE`, `SUPPORT_BACK_VIDEO_BEAUTY`, `SUPPORT_VIDEO_STABILISATION_MENU_IN_SETTING`, `SUPPORT_INTELLIGENT_RECOGNITION_TIPS`, `SUPPORT_SMART_SCAN_EXTRACT_TEXT`, `SUPPORT_SMART_SCAN_MANUAL_CROP`, `SUPPORT_ADDITIONAL_SCENE_DOCUMENT_SCAN`, `SUPPORT_COMPOSITION_GUIDE`, `SUPPORT_HYPER_LAPSE_NIGHT_AUTO`, `SUPPORT_CAMERA_ASSISTANT`, `SUPPORT_RECORDING_LENS_CHANGE`, `SUPPORT_SMART_CROP`, `VIDEO_REAR_REVERSE_ENABLE`.

### 3.4 Excluidas / Bloqueadas na Denylist

- **Sistema / Hardware / APKs**: Pausa USB PD (`BATTERY_SUPPORT_PASS_THROUGH`), Resolucao FHD/HD (`COMMON_CONFIG_DYN_RESOLUTION_CONTROL`), codigo morto (`WIFI_SUPPORT_ADPS`, `COMMON_SUPPORT_HDR_EFFECT`, `AUDIO_SUPPORT_VOIP_VIA_SMART_MONITOR`, `WEATHER_SUPPORT_DETAIL_CITY_VIEW`), `LOCKSCREEN_CONFIG_WALLPAPER_STYLE`, `COMMON_SUPPORT_EVS`, S-Pen / `SIP_SUPPORT_DIRECT_WRITING_ENABLE`, `MMFW_SUPPORT_HW_HDR`, `SmartWidget.apk`, `AppLock.apk`, `SSecure.apk`, `Gallery*Eraser.apk`, `libobjectcapture*.arcsoft.so` (4 KB) e `ro.config.tima=0`.
- **Camera removidas / excluidas**: `SUPPORT_REVIEW`, `SUPPORT_CAMERA_DEBUG_INFO`, `SUPPORT_HDR_RICH_TONE_MENU`, `SUPPORT_3HDR_RECORDING`, `SUPPORT_STAR_BURST`, `CAMERA_SUPPORT_CONTROLLING_WATCH`, `SUPPORT_HYPER_LAPSE_RECORDING_MOTION_SPEED_64X`, `CAMERA_CONFIG_VENDOR_LIB_INFO`.

---

## 4. Evolucao v2.0.0 (`versionCode=220`) — Auditoria DEX + Hardware Real

### 4.1 Bugs da v1.0.0 corrigidos via bytecode de `SamsungCamera.apk` (`Lx1/e;`)
- `SUPPORT_4K_PORTRAITVIDEO`, `SUPPORT_VDIS_PORTRAITVIDEO` e `SUPPORT_PRO_RGB_CONVERSION` estavam sendo gravadas em `camera-feature.xml`, mas o `SamsungCamera 16.0.00.69` le todas via `SemFloatingFeature` (`Lx1/m;.a`). Foram movidas para `floating_feature.xml` (`SEC_FLOATING_FEATURE_CAMERA_SUPPORT_*`) junto com `30FPS_ALL_PORTRAITVIDEO` e `CINEMATIC_PORTRAITVIDEO`.
- `SUPPORT_PRO_RAW_ONLY_PICTURE_FORMAT` foi removida de `camera-feature.xml` porque em `Lx1/e;` ela e alimentada diretamente por `SEC_FLOATING_FEATURE_CAMERA_SUPPORT_PRO_RGB_CONVERSION`.

### 4.2 Evidencias de hardware coletadas no aparelho real (`RXCW202KS3D`)
- **Confirmados no hardware/sistema**:
  - Bateria: `/sys/class/power_supply/battery/battery_cycle=2249`, `batt_full_capacity=100`, `charge_full=5000000`, `charge_full_design=5000000` (suporte para `BSOH` / `SBP` / `EU_BATTERY_REGULATORY`).
  - Tela mDNIe: `/sys/class/mdnie/mdnie/night_mode`, `mode`, `scenario`, `hdr` (suporte para `NIGHT_DIM=1` e ensaio `VIVIDNESS=1`/`VIVIDPLUS=1`).
  - RTC: `/sys/class/rtc/rtc0/wakealarm` presente (suporte para `SETTINGS_SUPPORT_AUTO_POWER_ON_OFF`).
  - Camera HAL ID 0: `trackingafAvailableModes`, `availableHdrModesVideo`, `availableMStreamHdrModes`, `availableStaggerHdrModes`, `samsung.android.sensor.info.exposureTimeRange=[166667, 10000000000]` (ate 10 s).
  - Bibliotecas/pacotes presentes: `com.samsung.android.app.cameraassistant`, `/vendor/lib64/libarcsoft_picportrait_video.so`, `libSmartScan.camera.samsung.so`, `libHDRVerifier_v1.camera.samsung.so`, `lib_SoundAlive_SRC192/384`.
- **Excluidos por preferencia do usuario**: High Bitrate (`SUPPORT_VIDEO_HIGH_BITRATE`, `MMFW_SUPPORT_HIERARCHICAL_B_ENCODING`), Fullscreen AOD (`LCD_CONFIG_AOD_FULLSCREEN`, `LCD_CONFIG_AOD_BRIGHTNESS_ANIMATION`) e Live Window Blur (`GRAPHICS_SUPPORT_3D_SURFACE_TRANSITION_FLAG`, `SUPPORT_LIVE_BLUR`).
- **Excluidos por limite real de hardware/ROM**: Dual Recording (`dumpsys media.camera` reportou `Concurrent ID combinations: None`), gravacao 10-bit Log/HLG/HDR10+ (HAL sem `DYNAMIC_RANGE_TEN_BIT` e `c2.mtk.hevc.encoder` sem perfil Main10), Samsung DeX (sem pacote `desktopmode`), `SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM` (denylist — crash em 108 MP: `ZoomPresenter` `minZoomLevel=1000, maxZoomLevel=1000`) e `SUPPORT_LIVE_FOCUS_LENS_TYPE_CHANGE` / `SUPPORT_LIVE_FOCUS_BACK_CAMERA_ANGLE_CHANGE_BY_ZOOM` (denylist — crash no Retrato tentando abrir `CameraId 21` `BACK_TELE_DUAL_PORTRAIT` inexistente no M53).

### 4.3 Novos blocos `config.sh` v2.0.0 (`FF_CHANGED=55`, `CF_CHANGED=90`, `ST_CHANGED=9`)

| Flag `config.sh` | Escopo | Resumo |
|---|---|---|
| `ENABLE_CAM_PRO_ULTRAWIDE=1` | Grupo A (`camera`) | `SUPPORT_BACK_WIDE_PRO`, `SUPPORT_EXPAND_SHUTTER_SPEED` |
| `ENABLE_CAM_TRACKING_AF=1` | Grupo A (`camera`) | `SUPPORT_OBJECT_TRACKING_AF`, `SUPPORT_VIDEO_STABILIZATION_WITH_TRACKING_AF`, `SUPPORT_MULTI_AF`, `object-tracking="true"` nos 4 perfis traseiros |
| `ENABLE_CAM_ASSISTANT_EXTRAS=1` | Grupo A + B | `CROP_ZOOM_X2`, `AUTO_LENS_SWITCHING`, `ADAPTIVE_PIXEL`, `NIGHT_VIDEO`, `WIDE_FLASH_MENU` + Motion Photo sound timing/type |
| `ENABLE_CAM_VIDEO_EXTRAS=1` | Grupo A (`camera`) | `VIDEO_MODE_ZOOM_ROCKER`, `VIDEO_HDR`, `AUTO_FRAMING` (geral/back/front), `SLOW_MOTION_RESOLUTION_MENU`, `SUPER_SLOW_MOTION_AUTO_DETECTION` |
| `ENABLE_CAM_4K_60FPS_VDIS_UW_EXPERIMENTAL=1` | Grupo A (`camera`) | `uw-support` em 4K/FHD60, `vdis` em FHD60 traseiro e 4K/FHD60 frontal, `seamless-zoom-support` em FHD60 |
| `ENABLE_CAM_PORTRAIT_VIDEO_MODE=1` | Grupo A (`camera`) | Insere `SHOOTING_MODE_LIVE_FOCUS_VIDEO` + `LIVE_FOCUS_VIDEO_BEAUTY` |
| `ENABLE_CAM_QOL_AND_HIGHRES=1` | Grupo A + B | `ADVANCED_INTELLIGENT_OPTIONS`, `NIGHT_CAPTURE_STOP`, `PHOTO_NIGHT` (+UW), `ZOOM_MAP_VIEW`, `STABILITY_INDICATOR`, `QUICK_SHUTTER`, `FLASH_IN_WIDE_LENS`, `WIDE_LENS_CORRECTION`, `LIVE_BEAUTY_SHAPE_CORRECTION`, `SHARP_SANS`, `POST_PROCESSING_MOTION_PHOTO`, `HYPER_LAPSE_AUTO`, `FRONT_HYPER_LAPSE_NIGHT`, `MAX_BURST_CAPTURE_COUNT=100` + floating `VDIS_ON_MOTIONPHOTO`, `HYPERLAPSE_VDISONOFF`, `DOCUMENTSCAN_SOLUTIONS+=OBJECT_REMOVAL` |
| `ENABLE_CAM_SMARTVIEW_RECORDING_UNLOCK=1` | Grupo A (`camera`) | 8 chaves `LIMITATION_*_RECORDING_DURING_SMARTVIEW=false` |
| `ENABLE_SINGLE_TAKE_FULL_EXTRAS=1` | Grupo A (`camera` + `singletake`) | Desativa `LOW_PERFORMANCE`/`POLARR_SCENEKIT_LITE_MODE` e libera todos os modos/efeitos de Single Take |
| `ENABLE_DISPLAY_VIVIDNESS_NIGHT_DIM=1` | Grupo B (`floating`) | `VIVIDNESS=1`, `VIVIDPLUS=1`, `NIGHT_DIM=1` |
| `ENABLE_AUDIO_MICMODE_AND_VOIP=1` | Grupo B (`floating`) | `MICMODE_QUICK_PANEL`, `RECORDING_POPUP`, `VOIP_SOUND_LOUDER`, `ANTI_HOWLING`, `SOUNDALIVE_VERSION+=voice_boost` |
| `ENABLE_PHOTO_HDR=1` | Grupo B (`floating`) | `MMFW_SUPPORT_PHOTOHDR=TRUE` |
| `ENABLE_RELUMINO_OUTLINE=1` | Grupo B (`floating`) | `GRAPHICS_SUPPORT_RELUMINO_EFFECT_FLAG=TRUE` |
| `ENABLE_DEVICECARE_EXTRAS=1` | Grupo B (`floating`) | `ENHANCED_APP_LAUNCH_RESPONSIVENESS`, `CPU_LIMIT_DISABLE_PSM`, `BATTERY_SUPPORT_LONGLIFE_OPTION` |
| `ENABLE_BATTERY_HEALTH_MENU=1` | Grupo B (`floating`) | `BSOH_SETTINGS`, `SBP_INFO_SETTINGS`, `EU_BATTERY_REGULATORY` |
| `ENABLE_GAMEBOOSTER_EXTRAS=1` | Grupo B (`floating`) | `TOUCH_FAST_RESPONSE`, `GAMEBOOSTER_CRAFT_ROUTINE`, `AUTO_CONTROL_DEFAULT` |
| `ENABLE_ADAPTIVE_WIFI=1` | Grupo B (`floating`) | `WLAN_SUPPORT_ADAPTIVE_WIFI=TRUE` |
| `ENABLE_AUTO_POWER_ON_OFF=1` | Grupo B (`floating`) | `SETTINGS_SUPPORT_AUTO_POWER_ON_OFF=TRUE` |
| `ENABLE_GALLERY_BEST_FACE=1` | Grupo B (`floating`) | `GALLERY_CONFIG_BEST_FACE_MODE=GPU` |
| `ENABLE_LOCKSCREEN_VIDEO_RANDOM=1` | Grupo B (`floating`) | `LOCKSCREEN_SUPPORT_VIDEO_PLAY_RANDOM_POSITION=TRUE` |

### 4.4 Status de validacao
- **Offline**: `test_patcher.sh` 100% aprovado (`FF_CHANGED=55`, `CF_CHANGED=90`, `ST_CHANGED=9`, idempotencia, preservacao de BOM UTF-8, exclusoes, denylist de `SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM` / `SUPPORT_LIVE_FOCUS_LENS_TYPE_CHANGE` / `SUPPORT_LIVE_FOCUS_BACK_CAMERA_ANGLE_CHANGE_BY_ZOOM` e desativacao seletiva) e ZIP `dist/M53-ReHidden-Mods-v2.0.0-KSU-DFRoot.zip` gerado.
- **Ao vivo no M53 (`RXCW202KS3D`)**: validado em coexistencia com `M53 Camera Unlocker v2.1.0` (`SELinux Enforcing`, `Camera Assistant` com novos toggles ativos, `SamsungCamera` em 108 MP sem crash apos remocao de `SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM`).

## Correções da v2.0.0 revisada (2026-12-06 — Regressão Câmera Samsung)
- **Pro / Vídeo Pro (`ZoomLensListView` crash `I2.b`):** removido `SUPPORT_BACK_WIDE_PRO` de `ENABLE_CAM_PRO_ULTRAWIDE` (mantido `SUPPORT_EXPAND_SHUTTER_SPEED`).
- **Câmera Lenta travada na logo (`SMVRBatch err:-22` para `1920x1080@120`):** removido `SUPPORT_SLOW_MOTION_RESOLUTION_MENU` de `ENABLE_CAM_VIDEO_EXTRAS` (sensor `S5KHM6` suporta SMVR `1280×720@240`).
- **Vídeo Retrato crash (`IllegalArgumentException: getResolution(-1)`):** desativados por padrão `ENABLE_CAM_PORTRAIT_VIDEO_MODE=0` e `ENABLE_CAM_PORTRAIT_VIDEO_4K_VDIS=0` (M53 sem mapa de resolução `LIVE_FOCUS_VIDEO` e sem hardware ToF).
- **Vídeo `0.5×` em 4K UHD / FHD 60fps (`CommonEngine -> SHUTDOWN` / `firstRecorderSurfaceSize(3840x2160) is not available`):** removidos `uw-support=true` em `3840X2160` e `1920X1080_60FPS` (e `seamless-zoom-support=true` em 60fps), pois a ultrawide `IMX355` (8 MP, `3264×2448`) não suporta 4K/60fps; `vdis=true` preservado.
- **Single Take (`tombstone_29` — `SIGSEGV` nativo em `libengine_salient_smartCrop-jni.so`):** removido `ENABLE_SINGLE_TAKE_LITE=false` (e adicionado à denylist em `lib/xml_patch.sh`) e removido no-op `VIDEO_GENERATION_PARALLEL_ENABLE` (0 referências DEX). No `SingleTakeService.apk` stock, `EngineSalientSmartCrop.i()` chama `deinitSalientSmartCrop()` sem verificar `this.b` quando `ENABLE_SINGLE_TAKE_LITE=false`, causando double-free/UAF (`SingleTakeManager: handleSTMessageError : -2`). Mantendo `ENABLE_SINGLE_TAKE_LITE=true` (stock), as demais 7 chaves de `service-feature.xml` continuam ativas com 0 crashes.
- **Validação v2.0.0:** `test_patcher.sh` 7/7 PASS (`FF:51`, `CF:79`, `ST:7`), ZIP `release/M53-ReHidden-Mods-v2.0.0-KSU-DFRoot.zip` sincronizado no M53 e QA completo (estático DEX + ao vivo no dispositivo) **100% PASS** (0 crashes, 0 novos tombstones, provider PID `7224` inalterado, `SELinux Enforcing`).
