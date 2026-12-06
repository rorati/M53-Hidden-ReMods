#!/system/bin/sh
# =============================================================================
# Configuracao modular do M53 ReHidden Mods v2.0.0 (Galaxy M53 5G - One UI 8)
# =============================================================================
# Perfil projetado especificamente para KernelSU temporario via DFRoot
# no firmware M536BXXSFGZE2 (Android 16 / One UI 8.0, kernel 6.6.82-4k).
#
# Alterar flags: edite 1 (ativado) ou 0 (desativado) e use ctl.sh ou reinicie.
# Nota sobre Grupo A vs Grupo B no DFRoot:
#   - Grupo A altera camera-feature.xml / service-feature.xml: releitura direta
#     ao fechar e reabrir Samsung Camera / SingleTakeService.
#   - Grupo B altera floating_feature.xml + wlan.wfd.hdcp: ideal antes do
#     preload do Zygote (post-fs-data.sh). Por padrao (ALLOW_SYSTEMUI_LATE_FF_MOUNT=1),
#     service.sh aplica Grupo A + Grupo B automaticamente tambem em ativacao
#     DFRoot pos-Zygote; defina 0 para desativar bind tardio de floating_feature.xml.
# =============================================================================

# --- Controle de execucao tardia em service.sh / ctl.sh (DFRoot) ---
# 1 = se post-fs-data nao tiver aplicado, service.sh aplica Grupo A (Camera/
#     SingleTake) + prop runtime wlan.wfd.hdcp de forma segura.
ALLOW_LATE_CAMERA_IN_SERVICE=1
# 1 = padrao automatico: aplica Grupo A + B (floating_feature.xml) tambem
#     quando DFRoot ativa apos o Zygote (defina 0 para limitar ao Grupo A).
ALLOW_SYSTEMUI_LATE_FF_MOUNT=1

# =============================================================================
# GRUPO A - Camera (camera-feature.xml) e Single Take (service-feature.xml)
# Releitura direta ao reabrir o app; seguro para aplicar/reverter via ctl.sh.
# =============================================================================

# --- Ativas por padrao (=1), validadas em SamsungCamera 16.0.00.69 ---

# Controle de entrada de audio no Pro Video + Bluetooth mix mic (novo no One UI 8)
# Habilita SUPPORT_PRO_VIDEO_AUDIO_INPUT_CONTROL + SUPPORT_PRO_VIDEO_AUDIO_BLUETOOTH_MIX_MIC
ENABLE_CAM_PRO_VIDEO_AUDIO_INPUT=1

# Controles Pro: Focus Peaking, Zoom Rocker, Histogram e AE Priority Mode
# Habilita SUPPORT_PRO_VIDEO_FOCUS_PEAKING, SUPPORT_PRO_VIDEO_ZOOM_ROCKER,
#          SUPPORT_HISTOGRAM e SUPPORT_PRO_AE_PRIORITY_MODE
ENABLE_CAM_PRO_CONTROLS=1

# Flash/lanterna no modo Foco Dinamico / Retrato (SUPPORT_LIVE_FOCUS_TORCH_FLASH)
ENABLE_CAM_LIVE_FOCUS_TORCH=1

# Sugestao de modo macro / aproximacao (SUPPORT_MACRO_NUDGE)
ENABLE_CAM_MACRO_NUDGE=1

# --- Opcionais One UI 8 (=1 por padrao; defina 0 para desativar) ---

# Audio Zoom na gravacao (SUPPORT_RECORDING_MULTI_MIC_ZOOM_FOCUS; hw MULTI_MIC=2)
ENABLE_CAM_AUDIO_ZOOM=1

# Recursos extras de beleza One UI 8 presentes no DEX
# (SUPPORT_SELFIE_TONE_MODE, SUPPORT_FRONT_VIDEO_BEAUTY, SUPPORT_BODY_BEAUTY,
#  SUPPORT_SMART_BEAUTY, SUPPORT_NIGHT_BEAUTY)
ENABLE_CAM_BEAUTY_ONEUI8=1

# Recursos extras de Live Focus / Retrato no One UI 8
# (SUPPORT_LIVE_FOCUS_SCENE_DETECTION_MODE, SUPPORT_BOKEH_LIGHTING)
# Nota: nao altera GALLERY_CONFIG_LIVEFOCUS_EFFECT_DUAL_BOKEH para preservar PL_LITE_360.
ENABLE_CAM_LIVE_FOCUS_ONEUI8=1

# Menu Auto HDR em configuracoes (SUPPORT_AUTO_HDR_MENU)
ENABLE_CAM_AUTO_HDR_MENU=1

# Opcoes extras do Hyperlapse (Super Steady, Night, Astrography, UHD)
ENABLE_CAM_HYPERLAPSE_EXTENDED=1

# Zoom no modo Noturno (SUPPORT_NIGHT_MODE_ZOOM)
ENABLE_CAM_NIGHT_ZOOM=1

# Single Take extras em service-feature.xml
# (SUPPORT_PET_DETECTION=true, SUPPORT_AI_FILTER=true; ENABLE_SINGLE_TAKE_LITE permanece stock=true
#  pois false ativa EngineSalientSmartCrop/libengine_salient_smartCrop-jni.so com SIGSEGV double-deinit)
ENABLE_SINGLE_TAKE_ONEUI8=1

# --- Experimentais Camera / Single Take (=1 por padrao; reversiveis via ctl.sh) ---

# VDIS/EIS em gravacao 4K (BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_3840X2160 vdis="true")
ENABLE_CAM_4K_VDIS_EXPERIMENTAL=1

# Video Retrato 4K, VDIS, 30fps e Cinematic (desativado por padrao na v2.0.0:
# M53 sem mapa de resolucao LIVE_FOCUS_VIDEO / sem ToF -> crash Resolution -1)
ENABLE_CAM_PORTRAIT_VIDEO_4K_VDIS=0

# Conversao de cores RGB no modo Pro / Pro RAW only (Grupo B - floating_feature.xml; corrigido na v2.0.0)
ENABLE_CAM_PRO_RGB_CONVERSION=1

# Modo Pro RAW experimental (CAMERA_SUPPORT_PICTURE_FORMAT=true em camera-feature.xml)
ENABLE_CAM_PRO_RAW_EXPERIMENTAL=1

# Colagens automaticas no Single Take (SUPPORT_SINGLE_TAKE_COLLAGES=true)
ENABLE_CAM_SINGLE_TAKE_COLLAGES_EXPERIMENTAL=1

# --- Novos desbloqueios de Camera / Single Take v2.0.0 (hardware M53 verificado) ---
# Nota: High Bitrate e Live Blur excluidos conforme preferencia do usuario.

# Obturador estendido no Modo Pro / Pro Video (SUPPORT_BACK_WIDE_PRO removido na v2.0.0:
# causava crash ZoomLensListView.validateZoomLensDataList por ausencia de lente normal no Pro)
ENABLE_CAM_PRO_ULTRAWIDE=1

# Rastreamento de Foco Automatico (Tracking AF) + Multi-AF + VDIS com Tracking AF
ENABLE_CAM_TRACKING_AF=1

# Camera Assistant extras ocultos (Crop Zoom 2x, Auto Lens Switch, Adaptive Pixel,
# Night Video, Wide Flash Menu + opcoes de som do Motion Photo no floating)
ENABLE_CAM_ASSISTANT_EXTRAS=1

# Recursos extras de Video (Zoom Rocker no Video normal, Video HDR, Auto Framing,
# auto-deteccao Super Slow-Mo; SEM High Bitrate e SEM SUPPORT_SLOW_MOTION_RESOLUTION_MENU,
# que forcava 1080p@120 nao suportado pelo SMVR do S5KHM6 e travava na logo da camera)
ENABLE_CAM_VIDEO_EXTRAS=1

# VDIS em FHD 60fps e 4K/FHD60 Frontal (uw-support em 4K/60fps removido na v2.0.0:
# sensor IMX355 8MP 3264x2448 nao suporta 3840x2160 nem 60fps -> congelava CommonEngine em SHUTDOWN)
ENABLE_CAM_4K_60FPS_VDIS_UW_EXPERIMENTAL=1

# Modo Video Retrato (desativado por padrao na v2.0.0: causa crash
# IllegalArgumentException getResolution(-1) em updateShootingModePortraitVideoDim
# pois o M53 nao tem mapa de resolucao LIVE_FOCUS_VIDEO nem hardware ToF)
ENABLE_CAM_PORTRAIT_VIDEO_MODE=0

# Qualidade de vida e 108MP (Otimizacao Inteligente avancada, Night Stop,
# Photo Night + UW, Zoom Map, Stability Indicator, Quick Shutter, Flash UW,
# Wide Lens Correction, Shape Correction, Sharp Sans Watermark, Motion Photo VDIS/PP,
# Hyperlapse VDIS/Auto/Front Night, Burst=100, Document Scan Object Removal;
# SEM Live Blur e SEM SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM)
ENABLE_CAM_QOL_AND_HIGHRES=1

# Remover travas de gravacao durante Smart View (8 chaves LIMITATION_* -> false)
ENABLE_CAM_SMARTVIEW_RECORDING_UNLOCK=1

# Single Take Full completo (camera-feature.xml + service-feature.xml)
ENABLE_SINGLE_TAKE_FULL_EXTRAS=1

# =============================================================================
# GRUPO B - Sistema (/system/etc/floating_feature.xml + wlan.wfd.hdcp)
# Depende de montagem antes do preload do Zygote (post-fs-data.sh).
# =============================================================================

# --- Ativas por padrao (=1), comprovadas em DEX/XML do M536BXXSFGZE2 ---

# Transicao AOD -> Tela de bloqueio (anexa ,clocktransition preservando aodversion=7)
ENABLE_AOD_CLOCK_TRANSITION=1

# Animacoes High-End no One UI Home (LAUNCHER_CONFIG_ANIMATION_TYPE=HighEnd)
ENABLE_HIGHEND_ANIMATIONS=1

# Modo Entrevista no Gravador de Voz (VOICERECORDER_CONFIG_DEF_MODE=normal,interview,voicememo)
ENABLE_VOICERECORDER_INTERVIEW=1

# Zoom 5K na Galeria Samsung (GALLERY_CONFIG_ZOOM_TYPE=ZOOM_5K)
ENABLE_GALLERY_ZOOM_5K=1

# Efeitos completos de Edge Lighting no SystemUI (frame_effect)
ENABLE_FULL_EDGE_LIGHTING=1

# Smart View / Chromecast com root (SMART_VIEW_APP_CAST_SUPPORTED=TRUE + wlan.wfd.hdcp=disable)
ENABLE_SMARTVIEW_FIX=1

# Desabilitar alertas/banners Samsung Marketing (COMMON_SUPPORT_SAMSUNG_MARKETING_INFO=FALSE)
ENABLE_DISABLE_MARKETING=1

# Flags forcadas a pedido do usuario (mesmo sem decoder DSD / painel HDR10+ reportados no stock)
ENABLE_FORCE_DSD_FORMAT=1
ENABLE_FORCE_HDR10PLUS_PLAYBACK=1

# --- Opcionais / Ensaios Android 16 (=1 por padrao; defina 0 para desativar) ---

# Enhanced Processing no DeviceCare (SYSTEM_SUPPORT_ENHANCED_PROCESSING=TRUE)
ENABLE_ENHANCED_PROCESSING=1

# Enhanced CPU Responsiveness no DeviceCare (SYSTEM_SUPPORT_ENHANCED_CPU_RESPONSIVENESS=TRUE)
ENABLE_ENHANCED_CPU_RESPONSIVENESS=1

# Modo High Performance legado no DeviceCare (COMMON_SUPPORT_HIGH_PERFORMANCE_MODE=TRUE)
ENABLE_HIGH_PERFORMANCE_LEGACY=1

# Compatibilidade com Aparelhos Auditivos (ACCESSIBILITY_SUPPORT_HEARING_AIDS=TRUE)
ENABLE_HEARING_AIDS=1

# Conversor HDR -> SDR na transcodificacao (MMFW_SUPPORT_HDR2SDR=TRUE)
ENABLE_HDR2SDR_TRANSCODE=1

# Camera floating features extras presentes no DEX
ENABLE_CAM_AFSKIP=1
ENABLE_CAM_AI_HIGH_RES=1

# Experimentais extras solicitadas (=1 por padrao; defina 0 para desativar)
# Brilho extra no painel rapido / Configuracoes (LCD_SUPPORT_EXTRA_BRIGHTNESS=TRUE)
ENABLE_EXTRA_BRIGHTNESS=1

# Gama de cores ampla na tela (LCD_SUPPORT_WIDE_COLOR_GAMUT=TRUE)
ENABLE_WIDE_COLOR_GAMUT=1

# Microfone remoto de acessibilidade (AUDIO_CONFIG_REMOTE_MIC=FW)
ENABLE_REMOTE_MIC=1

# Modo de baixo aquecimento no DeviceCare (SYSTEM_SUPPORT_LOW_HEAT_MODE=TRUE)
ENABLE_LOW_HEAT_MODE=1

# Controles do Samsung Music na tela apagada (MUSICPLAYER_SUPPORT_SCREEN_OFF_MUSIC=TRUE)
ENABLE_SCREEN_OFF_MUSIC=1

# Monitoramento de volume via DSP (AUDIO_SUPPORT_VOLUME_MONITOR=DSP; mantem STAGE=2 e GAIN=0)
ENABLE_DSP_VOLUME_MONITOR=1

# --- Novos desbloqueios de Sistema / Tela / Audio / Bateria / Game Booster v2.0.0 ---
# Nota: Live Window Blur e Fullscreen AOD excluidos conforme preferencia do usuario.

# Slider de Vividez + Vivid Plus + Night Dim (Conforto Aprimorado no Protetor Ocular)
ENABLE_DISPLAY_VIVIDNESS_NIGHT_DIM=1

# Modo de Microfone no Painel Rapido + Popup de Gravacao + VoIP Louder/Anti-Howling + Voice Boost
ENABLE_AUDIO_MICMODE_AND_VOIP=1

# Super HDR / Photo HDR (Ultra HDR na Galeria, Captura e Camera JPEG-R)
ENABLE_PHOTO_HDR=1

# Contorno Relumino (Acessibilidade linha S)
ENABLE_RELUMINO_OUTLINE=1

# Device Care extras (App Launch Responsiveness, PSM sem capar CPU por padrao, Longlife Option)
ENABLE_DEVICECARE_EXTRAS=1

# Menu de Saude da Bateria / Contagem de Ciclos (BSOH / SBP / EU Regulatory)
ENABLE_BATTERY_HEALTH_MENU=1

# Game Booster extras (Touch Fast Response, Craft Routine, Auto Control Default)
ENABLE_GAMEBOOSTER_EXTRAS=1

# Wi-Fi Inteligente / Adaptativo
ENABLE_ADAPTIVE_WIFI=1

# Ligar/Desligar Programado (Auto Power On/Off via RTC)
ENABLE_AUTO_POWER_ON_OFF=1

# Melhor Rosto (Best Face GPU) em Motion Photo / Galeria
ENABLE_GALLERY_BEST_FACE=1

# Posicao aleatoria de Video Wallpaper na Tela de Bloqueio
ENABLE_LOCKSCREEN_VIDEO_RANDOM=1

# =============================================================================
# Itens excluidos definitivamente neste port (JA_NO_STOCK / codigo morto /
# risco alto ou bootloop no DFRoot):
# - audio_policy_configuration.xml (speaker_drc_enabled="false" ja e stock)
# - APE, AC-4, AI Upscaler, Color Lens, Enhance Photo / AI Revital 1.7,1,
#   Stack Widget Auto Rotation, Video Auto FPS, Live Focus HDR Capture,
#   Back Video Beauty, Video Stabilisation Menu, Smart Scan, Composition Guide
#   (todos ja existem ativos no firmware stock M536BXXSFGZE2)
# - Battery Pass-Through (pausa USB PD sem no sysfs), Resolucao FHD/HD
#   (DYN_RESOLUTION_CONTROL indisponivel), codigo morto (ADPS, HDR Effect,
#   VoIP Smart Monitor, Weather Detail City View, Review, Camera Debug Info,
#   Rich Tone Menu, 3HDR Recording, Star Burst, Hyperlapse 64x),
#   Lockscreen Wallpaper Style, COMMON_SUPPORT_EVS, S-Pen / Direct Writing,
#   Watch Controller, AppLock/SSecure/SmartWidget/GalleryEraser APKs,
#   ArcSoft 4KB .so, MMFW_SUPPORT_HW_HDR e ro.config.tima=0
# - Excluidos na v2.0.0 por bugs confirmados na Camera Samsung do M53:
#   SUPPORT_BACK_WIDE_PRO (crash Pro/Video Pro em ZoomLensListView),
#   SUPPORT_SLOW_MOTION_RESOLUTION_MENU (trava Slow Motion na logo por err:-22
#   SMVR 1080p@120 inexistente no S5KHM6), SHOOTING_MODE_LIVE_FOCUS_VIDEO +
#   *_PORTRAITVIDEO (crash getResolution(-1) em Video Retrato sem mapa/ToF),
#   uw-support/seamless-zoom em 4K/60fps (IMX355 3264x2448 nao suporta 4K/60fps)
# =============================================================================
