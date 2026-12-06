#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UPSTREAM="/home/rorati/Documentos/Projetos/M53/diagnostico-camera/M53-Hidden-Mods-upstream"
STOCK_SNAP="/home/rorati/Documentos/Projetos/M53/diagnostico-camera/hidden-mods-stock-M536BXXSFGZE2/xml"

echo "[1/7] Validando sintaxe POSIX sh de todos os scripts..."
for s in \
    "$ROOT/common.sh" \
    "$ROOT/config.sh" \
    "$ROOT/customize.sh" \
    "$ROOT/post-fs-data.sh" \
    "$ROOT/service.sh" \
    "$ROOT/ctl.sh" \
    "$ROOT/uninstall.sh" \
    "$ROOT/lib/xml_patch.sh" \
    "$ROOT/collect-m53-info.sh"; do
    sh -n "$s"
    echo "  OK sh -n: $(basename "$s")"
done

TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

echo "[2/7] Testando contrato de retornos (0/2/1), BOM UTF-8, denylist e xml_validate..."
cat >"$TMPDIR/ff_bom.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8" ?>
<SecFloatingFeatureSet>
    <SEC_FLOATING_FEATURE_FRAMEWORK_CONFIG_AOD_ITEM>aodversion=7</SEC_FLOATING_FEATURE_FRAMEWORK_CONFIG_AOD_ITEM>
    <SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE>LowEnd</SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE>
    <SEC_FLOATING_FEATURE_COMMON_SUPPORT_COLOR_LENS>TRUE</SEC_FLOATING_FEATURE_COMMON_SUPPORT_COLOR_LENS>
    <!-- <SEC_FLOATING_FEATURE_COMMON_SUPPORT_KNOX_DESKTOP>TRUE</SEC_FLOATING_FEATURE_COMMON_SUPPORT_KNOX_DESKTOP> -->
</SecFloatingFeatureSet>
EOF
# Prefixa UTF-8 BOM real (\xef\xbb\xbf)
python3 - "$TMPDIR/ff_bom.xml" <<'PY'
import sys
from pathlib import Path
p = Path(sys.argv[1])
p.write_bytes(b"\xef\xbb\xbf" + p.read_bytes())
PY

cat >"$TMPDIR/cf_syn.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<resources>
    <local name="SHOOTING_MODE_SINGLE_TAKE_VIDEO" back="SINGLE_TAKE_VIDEO" enable="true" more="true" order="7"/>
    <local name="SUPPORT_VIDEO_AUTO_FPS" value="true" />
    <local name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_3840X2160" value="true" vdis="false" super-vdis="false"/>
</resources>
EOF

cat >"$TMPDIR/bad_unclosed.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8" ?>
<SecFloatingFeatureSet>
    <SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE>LowEnd
</SecFloatingFeatureSet>
EOF

(
    . "$ROOT/lib/xml_patch.sh"

    # Alteracao real retorna 0
    rc=0; xml_ff_set "$TMPDIR/ff_bom.xml" SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE HighEnd || rc=$?
    [ "$rc" -eq 0 ]

    # JA_NO_STOCK retorna 2 e nao altera bytes
    rc=0; xml_ff_set "$TMPDIR/ff_bom.xml" SEC_FLOATING_FEATURE_COMMON_SUPPORT_COLOR_LENS TRUE || rc=$?
    [ "$rc" -eq 2 ]

    # Idempotencia retorna 2
    rc=0; xml_ff_set "$TMPDIR/ff_bom.xml" SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE HighEnd || rc=$?
    [ "$rc" -eq 2 ]

    # Append preserva aodversion=7 (rc=0), segunda chamada retorna 2
    rc=0; xml_ff_append_token "$TMPDIR/ff_bom.xml" SEC_FLOATING_FEATURE_FRAMEWORK_CONFIG_AOD_ITEM clocktransition || rc=$?
    [ "$rc" -eq 0 ]
    rc=0; xml_ff_append_token "$TMPDIR/ff_bom.xml" SEC_FLOATING_FEATURE_FRAMEWORK_CONFIG_AOD_ITEM clocktransition || rc=$?
    [ "$rc" -eq 2 ]

    # Chave ausente em append retorna 2
    rc=0; xml_ff_append_token "$TMPDIR/ff_bom.xml" SEC_FLOATING_FEATURE_INEXISTENTE_TESTE clocktransition || rc=$?
    [ "$rc" -eq 2 ]

    # Denylist obrigatoria (retorna 1)
    for blocked in \
        SEC_FLOATING_FEATURE_COMMON_SUPPORT_KNOX_DESKTOP \
        SEC_FLOATING_FEATURE_COMMON_CONFIG_DYN_RESOLUTION_CONTROL \
        SEC_FLOATING_FEATURE_BATTERY_SUPPORT_PASS_THROUGH \
        SEC_FLOATING_FEATURE_COMMON_SUPPORT_EVS \
        SEC_FLOATING_FEATURE_MMFW_SUPPORT_HW_HDR \
        SEC_FLOATING_FEATURE_WIFI_SUPPORT_ADPS \
        SEC_FLOATING_FEATURE_COMMON_SUPPORT_HDR_EFFECT \
        SEC_FLOATING_FEATURE_AUDIO_SUPPORT_VOIP_VIA_SMART_MONITOR \
        SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_WALLPAPER_STYLE \
        SEC_FLOATING_FEATURE_WEATHER_SUPPORT_DETAIL_CITY_VIEW \
        SEC_FLOATING_FEATURE_SIP_SUPPORT_DIRECT_WRITING_ENABLE \
        SEC_FLOATING_FEATURE_CAMERA_SUPPORT_CONTROLLING_WATCH \
        SUPPORT_REVIEW \
        SUPPORT_CAMERA_DEBUG_INFO \
        SUPPORT_HDR_RICH_TONE_MENU \
        SUPPORT_3HDR_RECORDING \
        SUPPORT_STAR_BURST \
        SUPPORT_HYPER_LAPSE_RECORDING_MOTION_SPEED_64X \
        SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM \
        SUPPORT_LIVE_FOCUS_LENS_TYPE_CHANGE \
        SUPPORT_LIVE_FOCUS_BACK_CAMERA_ANGLE_CHANGE_BY_ZOOM \
        ENABLE_SINGLE_TAKE_LITE; do
        if xml_ff_set "$TMPDIR/ff_bom.xml" "$blocked" TRUE >/dev/null 2>&1; then
            echo "ERRO: denylist deveria bloquear $blocked"
            exit 1
        fi
    done

    # Camera JA_NO_STOCK (rc=2) e novo recurso (rc=0)
    rc=0; xml_cf_set_value "$TMPDIR/cf_syn.xml" SUPPORT_VIDEO_AUTO_FPS true || rc=$?
    [ "$rc" -eq 2 ]
    rc=0; xml_cf_set_value "$TMPDIR/cf_syn.xml" SUPPORT_PRO_VIDEO_AUDIO_INPUT_CONTROL true || rc=$?
    [ "$rc" -eq 0 ]

    xml_validate "$TMPDIR/ff_bom.xml" "</SecFloatingFeatureSet>" 4
    xml_validate "$TMPDIR/cf_syn.xml" "resources" 4
    if xml_validate "$TMPDIR/bad_unclosed.xml" "SecFloatingFeatureSet" 3 >/dev/null 2>&1; then
        echo "ERRO: xml_validate deveria rejeitar XML malformado"
        exit 1
    fi
)

python3 - "$TMPDIR/ff_bom.xml" "$TMPDIR/cf_syn.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
from pathlib import Path
ff_raw = Path(sys.argv[1]).read_bytes()
assert ff_raw.startswith(b"\xef\xbb\xbf<?xml"), "BOM UTF-8 nao foi preservado!"
ff = ET.fromstring(ff_raw)
m = {e.tag: e.text for e in ff}
assert m["SEC_FLOATING_FEATURE_FRAMEWORK_CONFIG_AOD_ITEM"] == "aodversion=7,clocktransition"
assert m["SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE"] == "HighEnd"
cf = ET.parse(sys.argv[2]).getroot()
cm = {e.attrib["name"]: e.attrib["value"] for e in cf.findall("local") if "value" in e.attrib}
assert cm["SUPPORT_VIDEO_AUTO_FPS"] == "true"
assert cm["SUPPORT_PRO_VIDEO_AUDIO_INPUT_CONTROL"] == "true"
print("  OK retornos 0/2/1, preservacao de BOM e denylist completa")
PY

echo "[3/7] Testando defaults e todas as opcoes One UI 8 nos XMLs STOCK REAIS de M536BXXSFGZE2..."
cp "$STOCK_SNAP/floating_feature.xml" "$TMPDIR/real_ff.xml"
cp "$STOCK_SNAP/camera-feature.xml" "$TMPDIR/real_cf.xml"
cp "$STOCK_SNAP/service-feature.xml" "$TMPDIR/real_st.xml"

# Pass 1: preset padrao de config.sh
(
    export AWK_BIN="awk"
    export MODDIR="$TMPDIR/mod_sim"
    . "$ROOT/common.sh"
    . "$ROOT/lib/xml_patch.sh"
    . "$ROOT/config.sh"
    setup_paths

    FF_CHANGED=0; FF_STOCK=0
    CF_CHANGED=0; CF_STOCK=0
    ST_CHANGED=0; ST_STOCK=0

    apply_floating_xml_rules "$TMPDIR/real_ff.xml"
    apply_camera_xml_rules "$TMPDIR/real_cf.xml"
    apply_singletake_xml_rules "$TMPDIR/real_st.xml"

    xml_validate "$TMPDIR/real_ff.xml" "SecFloatingFeatureSet" 20
    xml_validate "$TMPDIR/real_cf.xml" "resources" 20
    xml_validate "$TMPDIR/real_st.xml" "resources" 10

    echo "  Preset padrao -> FF_CHANGED=$FF_CHANGED CF_CHANGED=$CF_CHANGED ST_CHANGED=$ST_CHANGED"
    [ "$FF_CHANGED" -eq 51 ]
    [ "$CF_CHANGED" -eq 79 ]
    [ "$ST_CHANGED" -eq 7 ]
)

python3 - "$TMPDIR/real_ff.xml" "$TMPDIR/real_cf.xml" "$TMPDIR/real_st.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
from pathlib import Path

ff_bytes = Path(sys.argv[1]).read_bytes()
assert ff_bytes.startswith(b"\xef\xbb\xbf<?xml"), "Stock BOM UTF-8 perdido no patch real!"
ff = ET.fromstring(ff_bytes)
ff_map = {el.tag: el.text for el in ff}
assert ff_map["SEC_FLOATING_FEATURE_FRAMEWORK_CONFIG_AOD_ITEM"] == "aodversion=7,clocktransition"
assert ff_map["SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE"] == "HighEnd"
assert ff_map["SEC_FLOATING_FEATURE_VOICERECORDER_CONFIG_DEF_MODE"] == "normal,interview,voicememo"
assert ff_map["SEC_FLOATING_FEATURE_GALLERY_CONFIG_ZOOM_TYPE"] == "ZOOM_5K"
assert ff_map["SEC_FLOATING_FEATURE_SYSTEMUI_CONFIG_EDGELIGHTING_FRAME_EFFECT"] == "frame_effect"
assert ff_map["SEC_FLOATING_FEATURE_SMART_VIEW_APP_CAST_SUPPORTED"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_COMMON_SUPPORT_SAMSUNG_MARKETING_INFO"] == "FALSE"
assert ff_map["SEC_FLOATING_FEATURE_MMFW_SUPPORT_DSD_FORMAT"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_MMFW_SUPPORT_HDR10PLUS_PLAYBACK"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_ENHANCED_PROCESSING"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_ENHANCED_CPU_RESPONSIVENESS"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_COMMON_SUPPORT_HIGH_PERFORMANCE_MODE"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_ACCESSIBILITY_SUPPORT_HEARING_AIDS"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_MMFW_SUPPORT_HDR2SDR"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_CAMERA_SUPPORT_AFSKIP"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_CAMERA_SUPPORT_AI_HIGH_RESOLUTION"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_LCD_SUPPORT_EXTRA_BRIGHTNESS"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_LCD_SUPPORT_WIDE_COLOR_GAMUT"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_AUDIO_CONFIG_REMOTE_MIC"] == "FW"
assert ff_map["SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_LOW_HEAT_MODE"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_MUSICPLAYER_SUPPORT_SCREEN_OFF_MUSIC"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_AUDIO_SUPPORT_VOLUME_MONITOR"] == "DSP"
# Novas chaves v2.0.0 + correcoes de floating de Camera
for absent_ff in (
    "SEC_FLOATING_FEATURE_CAMERA_SUPPORT_4K_PORTRAITVIDEO",
    "SEC_FLOATING_FEATURE_CAMERA_SUPPORT_VDIS_PORTRAITVIDEO",
    "SEC_FLOATING_FEATURE_CAMERA_SUPPORT_30FPS_ALL_PORTRAITVIDEO",
    "SEC_FLOATING_FEATURE_CAMERA_SUPPORT_CINEMATIC_PORTRAITVIDEO",
):
    assert absent_ff not in ff_map, f"{absent_ff} nao deveria estar no preset padrao v2.0.0"
assert ff_map["SEC_FLOATING_FEATURE_CAMERA_SUPPORT_PRO_RGB_CONVERSION"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_CAMERA_SUPPORT_MOTIONPHOTO_SOUND_TIMING"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_CAMERA_SUPPORT_MOTIONPHOTO_SOUND_TYPE"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_CAMERA_SUPPORT_VDIS_ON_MOTIONPHOTO"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_CAMERA_SUPPORT_HYPERLAPSE_VDISONOFF"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_CAMERA_DOCUMENTSCAN_SOLUTIONS"] == "CV_DEWARPING,OBJECT_REMOVAL"
assert ff_map["SEC_FLOATING_FEATURE_LCD_CONFIG_VIVIDNESS"] == "1"
assert ff_map["SEC_FLOATING_FEATURE_LCD_CONFIG_VIVIDPLUS"] == "1"
assert ff_map["SEC_FLOATING_FEATURE_LCD_CONFIG_NIGHT_DIM"] == "1"
assert ff_map["SEC_FLOATING_FEATURE_AUDIO_SUPPORT_MICMODE_QUICK_PANEL"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_AUDIO_SUPPORT_RECORDING_POPUP"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_AUDIO_SUPPORT_VOIP_SOUND_LOUDER"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_AUDIO_SUPPORT_ANTI_HOWLING"] == "TRUE"
assert "voice_boost" in ff_map["SEC_FLOATING_FEATURE_AUDIO_CONFIG_SOUNDALIVE_VERSION"]
assert ff_map["SEC_FLOATING_FEATURE_MMFW_SUPPORT_PHOTOHDR"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_RELUMINO_EFFECT_FLAG"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_ENHANCED_APP_LAUNCH_RESPONSIVENESS"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_CPU_LIMIT_DISABLE_PSM"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_BATTERY_SUPPORT_LONGLIFE_OPTION"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_BATTERY_SUPPORT_BSOH_SETTINGS"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_BATTERY_SUPPORT_SBP_INFO_SETTINGS"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_SETTINGS_ENABLE_EU_BATTERY_REGULATORY"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_TOUCH_FAST_RESPONSE"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_GAMEBOOSTER_CRAFT_ROUTINE"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_AUTO_CONTROL_DEFAULT"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_WLAN_SUPPORT_ADAPTIVE_WIFI"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_SETTINGS_SUPPORT_AUTO_POWER_ON_OFF"] == "TRUE"
assert ff_map["SEC_FLOATING_FEATURE_GALLERY_CONFIG_BEST_FACE_MODE"] == "GPU"
assert ff_map["SEC_FLOATING_FEATURE_LOCKSCREEN_SUPPORT_VIDEO_PLAY_RANDOM_POSITION"] == "TRUE"
# Exclusoes obrigatorias (Live Blur, Fullscreen AOD, High Bitrate)
assert "SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_3D_SURFACE_TRANSITION_FLAG" not in ff_map
assert "SEC_FLOATING_FEATURE_MMFW_SUPPORT_HIERARCHICAL_B_ENCODING" not in ff_map
assert ff_map["SEC_FLOATING_FEATURE_LCD_CONFIG_AOD_FULLSCREEN"] == "0"
assert ff_map["SEC_FLOATING_FEATURE_LCD_CONFIG_AOD_BRIGHTNESS_ANIMATION"] == "0"
# Garante preservacao do stock critico da Galeria (PL_LITE_360 + AI Revital 1.7,1)
assert "PL_LITE_360" in ff_map["SEC_FLOATING_FEATURE_GALLERY_CONFIG_LIVEFOCUS_EFFECT_DUAL_BOKEH"]
assert ff_map["SEC_FLOATING_FEATURE_SAIV_CONFIG_AI_REVITAL_VERSION"] == "1.7,1"

cf = ET.parse(sys.argv[2]).getroot()
cf_by_name = {el.attrib["name"]: el.attrib for el in cf.findall("local")}
cf_vals = {name: attrs["value"] for name, attrs in cf_by_name.items() if "value" in attrs}
for key in (
    "SUPPORT_PRO_VIDEO_AUDIO_INPUT_CONTROL",
    "SUPPORT_PRO_VIDEO_AUDIO_BLUETOOTH_MIX_MIC",
    "SUPPORT_PRO_VIDEO_FOCUS_PEAKING",
    "SUPPORT_PRO_VIDEO_ZOOM_ROCKER",
    "SUPPORT_HISTOGRAM",
    "SUPPORT_PRO_AE_PRIORITY_MODE",
    "SUPPORT_LIVE_FOCUS_TORCH_FLASH",
    "SUPPORT_MACRO_NUDGE",
    "SUPPORT_RECORDING_MULTI_MIC_ZOOM_FOCUS",
    "SUPPORT_SELFIE_TONE_MODE",
    "SUPPORT_FRONT_VIDEO_BEAUTY",
    "SUPPORT_BODY_BEAUTY",
    "SUPPORT_SMART_BEAUTY",
    "SUPPORT_NIGHT_BEAUTY",
    "SUPPORT_LIVE_FOCUS_SCENE_DETECTION_MODE",
    "SUPPORT_BOKEH_LIGHTING",
    "SUPPORT_AUTO_HDR_MENU",
    "SUPPORT_HYPER_LAPSE_SUPER_STEADY",
    "SUPPORT_HYPER_LAPSE_NIGHT",
    "SUPPORT_HYPER_LAPSE_ASTROGRAPHY",
    "SUPPORT_HYPER_LAPSE_UHD",
    "SUPPORT_NIGHT_MODE_ZOOM",
    "CAMERA_SUPPORT_PICTURE_FORMAT",
    "SUPPORT_SINGLE_TAKE_COLLAGES",
    "SUPPORT_EXPAND_SHUTTER_SPEED",
    "SUPPORT_OBJECT_TRACKING_AF",
    "SUPPORT_VIDEO_STABILIZATION_WITH_TRACKING_AF",
    "SUPPORT_MULTI_AF",
    "SUPPORT_CAMERA_ASSISTANT_CROP_ZOOM_X2",
    "SUPPORT_CAMERA_ASSISTANT_AUTO_LENS_SWITCHING",
    "SUPPORT_CAMERA_ASSISTANT_ADAPTIVE_PIXEL",
    "SUPPORT_CAMERA_ASSISTANT_NIGHT_VIDEO",
    "SUPPORT_CAMERA_ASSISTANT_WIDE_FLASH_MENU",
    "SUPPORT_VIDEO_MODE_ZOOM_ROCKER",
    "SUPPORT_VIDEO_HDR",
    "SUPPORT_VIDEO_AUTO_FRAMING",
    "SUPPORT_BACK_VIDEO_AUTO_FRAMING",
    "SUPPORT_FRONT_VIDEO_AUTO_FRAMING",
    "SUPPORT_SUPER_SLOW_MOTION_AUTO_DETECTION",
    "SUPPORT_ADVANCED_INTELLIGENT_OPTIONS",
    "SUPPORT_NIGHT_CAPTURE_STOP",
    "SUPPORT_PHOTO_NIGHT",
    "SUPPORT_PHOTO_NIGHT_IN_WIDE_LENS",
    "SUPPORT_ZOOM_MAP_VIEW",
    "SUPPORT_STABILITY_INDICATOR",
    "SUPPORT_QUICK_SHUTTER",
    "SUPPORT_FLASH_IN_WIDE_LENS",
    "SUPPORT_WIDE_LENS_CORRECTION",
    "SUPPORT_LIVE_BEAUTY_SHAPE_CORRECTION",
    "SUPPORT_WATERMARK_FONT_SAMSUNG_SHARP_SANS",
    "SUPPORT_POST_PROCESSING_MOTION_PHOTO",
    "SUPPORT_HYPER_LAPSE_AUTO",
    "SUPPORT_FRONT_HYPER_LAPSE_NIGHT",
    "SINGLE_TAKE_USING_BEAUTY",
    "SINGLE_TAKE_USING_SCENE_OPTIMIZER",
    "SINGLE_TAKE_FRONT_CAMERA_DYNAMIC_FOV",
    "SUPPORT_SINGLE_TAKE_EXTENDED_CAPTURE",
    "SUPPORT_SINGLE_TAKE_DYNAMIC_SLOW_MO",
    "SUPPORT_SINGLE_TAKE_BURST_CAPTURE",
    "SUPPORT_SINGLE_TAKE_HIGHLIGHT_VIDEOS",
    "SUPPORT_VDIS_IN_SINGLE_TAKE",
):
    assert cf_vals[key] == "true", f"{key} != true"
assert cf_vals["MAX_BURST_CAPTURE_COUNT"] == "100"
assert cf_vals["SINGLE_TAKE_PHOTO_LOW_PERFORMANCE"] == "false"
assert cf_vals["LIMITATION_VIDEO_RECORDING_DURING_SMARTVIEW"] == "false"
# Chaves corrigidas removidas de camera-feature.xml + exclusoes do usuario + bugs v2.0.0
for absent in (
    "SUPPORT_4K_PORTRAITVIDEO",
    "SUPPORT_VDIS_PORTRAITVIDEO",
    "SUPPORT_PRO_RGB_CONVERSION",
    "SUPPORT_PRO_RAW_ONLY_PICTURE_FORMAT",
    "SUPPORT_VIDEO_HIGH_BITRATE",
    "SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM",
    "SUPPORT_LIVE_FOCUS_LENS_TYPE_CHANGE",
    "SUPPORT_LIVE_FOCUS_BACK_CAMERA_ANGLE_CHANGE_BY_ZOOM",
    "SUPPORT_BACK_WIDE_PRO",
    "SUPPORT_SLOW_MOTION_RESOLUTION_MENU",
    "SHOOTING_MODE_LIVE_FOCUS_VIDEO",
    "SUPPORT_LIVE_FOCUS_VIDEO_BEAUTY",
):
    assert absent not in cf_by_name, f"{absent} nao deveria estar em camera-feature.xml"
assert cf_vals["SUPPORT_LIVE_BLUR"] == "false"
f4k = cf_by_name["BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_3840X2160"]
assert f4k["vdis"] == "true"
assert f4k["uw-support"] == "false"
assert f4k["object-tracking"] == "true"
assert f4k["super-vdis"] == "false"
assert f4k["snapshot-size"] == "4000x2252"
f60 = cf_by_name["BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080_60FPS"]
assert f60["vdis"] == "true" and f60["uw-support"] == "false" and f60["seamless-zoom-support"] == "false"

st = ET.parse(sys.argv[3]).getroot()
st_vals = {el.attrib["name"]: el.attrib["value"] for el in st.findall("local") if "value" in el.attrib}
assert st_vals["ENABLE_SINGLE_TAKE_LITE"] == "true"
assert st_vals["VIDEO_GENERATION_PARALLEL_ENABLE"] == "false"
assert st_vals["POLARR_SCENEKIT_LITE_MODE"] == "false"
for sk in ("SUPPORT_PET_DETECTION", "SUPPORT_AI_FILTER", "SUPPORT_SINGLE_BOKEH_PROCESSING", "SUPPORT_BEAUTY_PROCESSING", "SUPPORT_RAPID_MOMENT", "VIDEO_FRONT_REVERSE_ENABLE"):
    assert st_vals[sk] == "true", f"{sk} != true"
print("  OK parsing XML estrito (todas flags=1) e preservacao do stock real M536BXXSFGZE2")
PY

cp "$TMPDIR/real_ff.xml" "$TMPDIR/real_ff.pass1.xml"
cp "$TMPDIR/real_cf.xml" "$TMPDIR/real_cf.pass1.xml"
cp "$TMPDIR/real_st.xml" "$TMPDIR/real_st.pass1.xml"

# Pass 2: idempotencia no preset padrao + JA_NO_STOCK
(
    export AWK_BIN="awk"
    export MODDIR="$TMPDIR/mod_sim"
    . "$ROOT/common.sh"
    . "$ROOT/lib/xml_patch.sh"
    . "$ROOT/config.sh"
    setup_paths

    FF_CHANGED=0; FF_STOCK=0
    CF_CHANGED=0; CF_STOCK=0
    ST_CHANGED=0; ST_STOCK=0

    apply_floating_xml_rules "$TMPDIR/real_ff.xml"
    apply_camera_xml_rules "$TMPDIR/real_cf.xml"
    apply_singletake_xml_rules "$TMPDIR/real_st.xml"

    [ "$FF_CHANGED" -eq 0 ]
    [ "$CF_CHANGED" -eq 0 ]
    [ "$ST_CHANGED" -eq 0 ]

    # Valida JA_NO_STOCK em chaves reais do stock
    rc=0; xml_cf_set_value "$TMPDIR/real_cf.xml" SUPPORT_BACK_VIDEO_BEAUTY true || rc=$?
    [ "$rc" -eq 2 ]
    rc=0; xml_cf_set_value "$TMPDIR/real_cf.xml" SUPPORT_VIDEO_AUTO_FPS true || rc=$?
    [ "$rc" -eq 2 ]
    rc=0; xml_ff_set "$TMPDIR/real_ff.xml" SEC_FLOATING_FEATURE_MMFW_SUPPORT_AC4_CODEC TRUE || rc=$?
    [ "$rc" -eq 2 ]
)

diff -u "$TMPDIR/real_ff.pass1.xml" "$TMPDIR/real_ff.xml"
diff -u "$TMPDIR/real_cf.pass1.xml" "$TMPDIR/real_cf.xml"
diff -u "$TMPDIR/real_st.pass1.xml" "$TMPDIR/real_st.xml"

# Pass 3: desativacao seletiva em copias limpas do stock real
cp "$STOCK_SNAP/camera-feature.xml" "$TMPDIR/real_cf_off.xml"
cp "$STOCK_SNAP/service-feature.xml" "$TMPDIR/real_st_off.xml"
(
    export AWK_BIN="awk"
    export MODDIR="$TMPDIR/mod_sim"
    . "$ROOT/common.sh"
    . "$ROOT/lib/xml_patch.sh"
    . "$ROOT/config.sh"
    setup_paths

    ENABLE_CAM_4K_VDIS_EXPERIMENTAL=0
    ENABLE_CAM_SINGLE_TAKE_COLLAGES_EXPERIMENTAL=0
    ENABLE_SINGLE_TAKE_ONEUI8=0
    ENABLE_SINGLE_TAKE_FULL_EXTRAS=0

    CF_CHANGED=0; CF_STOCK=0
    ST_CHANGED=0; ST_STOCK=0

    apply_camera_xml_rules "$TMPDIR/real_cf_off.xml"
    apply_singletake_xml_rules "$TMPDIR/real_st_off.xml"

    xml_validate "$TMPDIR/real_cf_off.xml" "resources" 20
    xml_validate "$TMPDIR/real_st_off.xml" "resources" 10
    [ "$CF_CHANGED" -eq 68 ]
    [ "$ST_CHANGED" -eq 0 ]
)

python3 - "$TMPDIR/real_cf_off.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
cf = ET.parse(sys.argv[1]).getroot()
cf_by_name = {el.attrib["name"]: el.attrib for el in cf.findall("local")}
assert cf_by_name["BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_3840X2160"]["vdis"] == "false"
assert cf_by_name["SUPPORT_SINGLE_TAKE_COLLAGES"]["value"] == "false"
print("  OK desativacao seletiva preserva chaves stock")
PY

echo "[4/7] Testando dedup e limpeza em copias do upstream legado..."
cp "$UPSTREAM/system/etc/floating_feature.xml" "$TMPDIR/ff_up.xml"
cp "$UPSTREAM/system/cameradata/camera-feature.xml" "$TMPDIR/cf_up.xml"
(
    . "$ROOT/lib/xml_patch.sh"
    rc=0; xml_ff_set "$TMPDIR/ff_up.xml" SEC_FLOATING_FEATURE_COMMON_SUPPORT_COLOR_LENS TRUE || rc=$?
    [ "$rc" -eq 0 ]
    rc=0; xml_cf_set_value "$TMPDIR/cf_up.xml" SUPPORT_PRO_VIDEO_AUDIO_INPUT_CONTROL true || rc=$?
    [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ]
)
python3 - "$TMPDIR/ff_up.xml" "$TMPDIR/cf_up.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
ff = ET.parse(sys.argv[1]).getroot()
color_lens = [e for e in ff if e.tag == "SEC_FLOATING_FEATURE_COMMON_SUPPORT_COLOR_LENS"]
assert len(color_lens) == 1 and color_lens[0].text == "TRUE"
ET.parse(sys.argv[2])
print("  OK deduplicacao no XML upstream")
PY

echo "[5/7] Verificando defaults de config.sh..."
(
    . "$ROOT/config.sh"
    [ "${ALLOW_LATE_CAMERA_IN_SERVICE}" = "1" ]
    [ "${ALLOW_SYSTEMUI_LATE_FF_MOUNT}" = "1" ]
    [ "${ENABLE_CAM_PRO_VIDEO_AUDIO_INPUT}" = "1" ]
    [ "${ENABLE_AOD_CLOCK_TRANSITION}" = "1" ]
    [ "${ENABLE_FORCE_DSD_FORMAT}" = "1" ]
    [ "${ENABLE_FORCE_HDR10PLUS_PLAYBACK}" = "1" ]
    [ "${ENABLE_CAM_AUDIO_ZOOM}" = "1" ]
    [ "${ENABLE_CAM_BEAUTY_ONEUI8}" = "1" ]
    [ "${ENABLE_CAM_LIVE_FOCUS_ONEUI8}" = "1" ]
    [ "${ENABLE_CAM_AUTO_HDR_MENU}" = "1" ]
    [ "${ENABLE_CAM_HYPERLAPSE_EXTENDED}" = "1" ]
    [ "${ENABLE_CAM_NIGHT_ZOOM}" = "1" ]
    [ "${ENABLE_SINGLE_TAKE_ONEUI8}" = "1" ]
    [ "${ENABLE_CAM_4K_VDIS_EXPERIMENTAL}" = "1" ]
    [ "${ENABLE_CAM_PORTRAIT_VIDEO_4K_VDIS}" = "0" ]
    [ "${ENABLE_CAM_PRO_RGB_CONVERSION}" = "1" ]
    [ "${ENABLE_CAM_PRO_RAW_EXPERIMENTAL}" = "1" ]
    [ "${ENABLE_CAM_SINGLE_TAKE_COLLAGES_EXPERIMENTAL}" = "1" ]
    [ "${ENABLE_ENHANCED_PROCESSING}" = "1" ]
    [ "${ENABLE_ENHANCED_CPU_RESPONSIVENESS}" = "1" ]
    [ "${ENABLE_HIGH_PERFORMANCE_LEGACY}" = "1" ]
    [ "${ENABLE_HEARING_AIDS}" = "1" ]
    [ "${ENABLE_HDR2SDR_TRANSCODE}" = "1" ]
    [ "${ENABLE_CAM_AFSKIP}" = "1" ]
    [ "${ENABLE_CAM_AI_HIGH_RES}" = "1" ]
    [ "${ENABLE_EXTRA_BRIGHTNESS}" = "1" ]
    [ "${ENABLE_WIDE_COLOR_GAMUT}" = "1" ]
    [ "${ENABLE_REMOTE_MIC}" = "1" ]
    [ "${ENABLE_LOW_HEAT_MODE}" = "1" ]
    [ "${ENABLE_SCREEN_OFF_MUSIC}" = "1" ]
    [ "${ENABLE_DSP_VOLUME_MONITOR}" = "1" ]
    [ "${ENABLE_CAM_PRO_ULTRAWIDE}" = "1" ]
    [ "${ENABLE_CAM_TRACKING_AF}" = "1" ]
    [ "${ENABLE_CAM_ASSISTANT_EXTRAS}" = "1" ]
    [ "${ENABLE_CAM_VIDEO_EXTRAS}" = "1" ]
    [ "${ENABLE_CAM_4K_60FPS_VDIS_UW_EXPERIMENTAL}" = "1" ]
    [ "${ENABLE_CAM_PORTRAIT_VIDEO_MODE}" = "0" ]
    [ "${ENABLE_CAM_QOL_AND_HIGHRES}" = "1" ]
    [ "${ENABLE_CAM_SMARTVIEW_RECORDING_UNLOCK}" = "1" ]
    [ "${ENABLE_SINGLE_TAKE_FULL_EXTRAS}" = "1" ]
    [ "${ENABLE_DISPLAY_VIVIDNESS_NIGHT_DIM}" = "1" ]
    [ "${ENABLE_AUDIO_MICMODE_AND_VOIP}" = "1" ]
    [ "${ENABLE_PHOTO_HDR}" = "1" ]
    [ "${ENABLE_RELUMINO_OUTLINE}" = "1" ]
    [ "${ENABLE_DEVICECARE_EXTRAS}" = "1" ]
    [ "${ENABLE_BATTERY_HEALTH_MENU}" = "1" ]
    [ "${ENABLE_GAMEBOOSTER_EXTRAS}" = "1" ]
    [ "${ENABLE_ADAPTIVE_WIFI}" = "1" ]
    [ "${ENABLE_AUTO_POWER_ON_OFF}" = "1" ]
    [ "${ENABLE_GALLERY_BEST_FACE}" = "1" ]
    [ "${ENABLE_LOCKSCREEN_VIDEO_RANDOM}" = "1" ]
    [ -z "${ENABLE_AUDIO_DISABLE_DRC:-}" ]
    [ -z "${ENABLE_TIMA_PROP_LEGACY:-}" ]
    [ -z "${MOUNT_MODE:-}" ]
)

echo "[6/7] Verificando module.prop e system.prop..."
grep -Eq '^id=.+$' "$ROOT/module.prop"
grep -Eq '^name=.+$' "$ROOT/module.prop"
grep -Eq '^version=.+$' "$ROOT/module.prop"
grep -Eq '^versionCode=[0-9]+$' "$ROOT/module.prop"
! grep -q 'updateJson=' "$ROOT/module.prop"
! grep -Eq '^[[:space:]]*[^#[:space:]]' "$ROOT/system.prop"

echo "[7/7] Testando casos de borda da revisao Copilot (inline comments, vazios, XML invalidos, boot_id props, require_runtime_bins)..."
cat >"$TMPDIR/edge_ff.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8" ?>
<SecFloatingFeatureSet>
    <SEC_FLOATING_FEATURE_EMPTY_PAIR></SEC_FLOATING_FEATURE_EMPTY_PAIR> <!-- keep pair -->
    <SEC_FLOATING_FEATURE_EMPTY_SELF/> <!-- keep self -->
    <SEC_FLOATING_FEATURE_DUP_TOK>tokA</SEC_FLOATING_FEATURE_DUP_TOK> <!-- keep first -->
    <SEC_FLOATING_FEATURE_DUP_TOK>tok_old</SEC_FLOATING_FEATURE_DUP_TOK>
    <SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE>LowEnd</SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE> <!-- keep anim -->
</SecFloatingFeatureSet>
EOF

cat >"$TMPDIR/edge_cf.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<resources>
    <local name="BACK_CAMCORDER_MULTI"
        value="false"
        preview-size="1920x1080"
        hdr="true" /> <!-- keep ml -->
    <local name="INLINE_CMT" value="false" /> <!-- keep cf -->
</resources>
EOF

cat >"$TMPDIR/bad_local_unclosed.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<resources>
    <local name="BROKEN"
        value="true"
    <local name="NEXT" value="true" />
</resources>
EOF

cat >"$TMPDIR/bad_unquoted.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<resources>
    <local name=FOO value=true/>
</resources>
EOF

cat >"$TMPDIR/bad_utf16.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-16"?>
<resources>
    <local name="FOO" value="true" />
    <local name="BAR" value="true" />
    <local name="BAZ" value="true" />
</resources>
EOF

(
    . "$ROOT/lib/xml_patch.sh"

    # append em <KEY></KEY> e <KEY/>
    rc=0; xml_ff_append_token "$TMPDIR/edge_ff.xml" SEC_FLOATING_FEATURE_EMPTY_PAIR clk || rc=$?
    [ "$rc" -eq 0 ]
    rc=0; xml_ff_append_token "$TMPDIR/edge_ff.xml" SEC_FLOATING_FEATURE_EMPTY_PAIR clk || rc=$?
    [ "$rc" -eq 2 ]

    rc=0; xml_ff_append_token "$TMPDIR/edge_ff.xml" SEC_FLOATING_FEATURE_EMPTY_SELF clk || rc=$?
    [ "$rc" -eq 0 ]
    rc=0; xml_ff_append_token "$TMPDIR/edge_ff.xml" SEC_FLOATING_FEATURE_EMPTY_SELF clk || rc=$?
    [ "$rc" -eq 2 ]

    # dedup em append_token quando primeira ja tem token
    rc=0; xml_ff_append_token "$TMPDIR/edge_ff.xml" SEC_FLOATING_FEATURE_DUP_TOK tokA || rc=$?
    [ "$rc" -eq 0 ]
    rc=0; xml_ff_append_token "$TMPDIR/edge_ff.xml" SEC_FLOATING_FEATURE_DUP_TOK tokA || rc=$?
    [ "$rc" -eq 2 ]

    # preservacao de comentario inline em xml_ff_set
    rc=0; xml_ff_set "$TMPDIR/edge_ff.xml" SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE HighEnd || rc=$?
    [ "$rc" -eq 0 ]

    # preservacao de multiline e comentario inline em xml_cf_set_attr
    rc=0; xml_cf_set_value "$TMPDIR/edge_cf.xml" BACK_CAMCORDER_MULTI true || rc=$?
    [ "$rc" -eq 0 ]
    rc=0; xml_cf_set_value "$TMPDIR/edge_cf.xml" INLINE_CMT true || rc=$?
    [ "$rc" -eq 0 ]

    xml_validate "$TMPDIR/edge_ff.xml" "SecFloatingFeatureSet" 5
    xml_validate "$TMPDIR/edge_cf.xml" "resources" 5

    for bad_xml in "$TMPDIR/bad_local_unclosed.xml" "$TMPDIR/bad_unquoted.xml" "$TMPDIR/bad_utf16.xml"; do
        if xml_validate "$bad_xml" "resources" 3 >/dev/null 2>&1; then
            echo "ERRO: xml_validate deveria rejeitar $bad_xml"
            exit 1
        fi
    done
)

python3 - "$TMPDIR/edge_ff.xml" "$TMPDIR/edge_cf.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
from pathlib import Path

ff_txt = Path(sys.argv[1]).read_text()
assert "<!-- keep pair -->" in ff_txt
assert "<!-- keep self -->" in ff_txt
assert "<!-- keep first -->" in ff_txt
assert "<!-- keep anim -->" in ff_txt
ff = ET.fromstring(ff_txt)
dups = [e for e in ff if e.tag == "SEC_FLOATING_FEATURE_DUP_TOK"]
assert len(dups) == 1 and dups[0].text == "tokA", dups
assert ff.find("SEC_FLOATING_FEATURE_EMPTY_PAIR").text == "clk"
assert ff.find("SEC_FLOATING_FEATURE_EMPTY_SELF").text == "clk"
assert ff.find("SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE").text == "HighEnd"

cf_txt = Path(sys.argv[2]).read_text()
assert "<!-- keep ml -->" in cf_txt
assert "<!-- keep cf -->" in cf_txt
assert 'BACK_CAMCORDER_MULTI"\n        value="true"\n        preview-size="1920x1080"' in cf_txt, cf_txt
cf = ET.fromstring(cf_txt)
locs = {e.attrib["name"]: e.attrib for e in cf.findall("local")}
assert locs["BACK_CAMCORDER_MULTI"]["value"] == "true"
assert locs["BACK_CAMCORDER_MULTI"]["hdr"] == "true"
assert locs["INLINE_CMT"]["value"] == "true"
print("  OK edge cases XML (vazios, dedup append, multilinha, comentarios inline, rejeicoes)")
PY

# Mock de boot_id + props + require_runtime_bins
mkdir -p "$TMPDIR/mock_bin" "$TMPDIR/mock_mod"
: >"$TMPDIR/prop_store"
cat >"$TMPDIR/mock_bin/getprop" <<'EOF'
#!/usr/bin/env bash
store="${M53_TEST_PROP_STORE:?}"
awk -F= -v k="$1" '$1 == k { print $2; exit }' "$store" 2>/dev/null || true
EOF
cat >"$TMPDIR/mock_bin/setprop" <<'EOF'
#!/usr/bin/env bash
store="${M53_TEST_PROP_STORE:?}"
awk -F= -v k="$1" '$1 != k { print }' "$store" >"${store}.tmp" 2>/dev/null || true
if [ -n "$2" ]; then
    printf '%s=%s\n' "$1" "$2" >>"${store}.tmp"
fi
mv -f "${store}.tmp" "$store"
EOF
cat >"$TMPDIR/mock_bin/resetprop" <<'EOF'
#!/usr/bin/env bash
store="${M53_TEST_PROP_STORE:?}"
if [ "${1:-}" = "--delete" ]; then
    awk -F= -v k="$2" '$1 != k { print }' "$store" >"${store}.tmp" 2>/dev/null || true
    mv -f "${store}.tmp" "$store"
    exit 0
fi
[ "${1:-}" = "-n" ] && shift
exec "${0%/*}/setprop" "$1" "$2"
EOF
chmod +x "$TMPDIR/mock_bin/"*

(
    export M53_TEST_PROP_STORE="$TMPDIR/prop_store"
    export MODDIR="$TMPDIR/mock_mod"
    export AWK_BIN="awk"
    export GETPROP_BIN="$TMPDIR/mock_bin/getprop"
    export SETPROP_BIN="$TMPDIR/mock_bin/setprop"
    export RESETPROP_BIN="$TMPDIR/mock_bin/resetprop"
    export LS_BIN="ls"
    export GREP_BIN="grep"
    export CHOWN_BIN="chown"
    export CHMOD_BIN="chmod"
    export MOUNT_BIN="/bin/true"
    export UMOUNT_BIN="/bin/true"
    export GETENFORCE_BIN=""
    export CHCON_BIN=""

    . "$ROOT/common.sh"
    setup_paths
    current_boot_id() { printf '%s\n' "$FAKE_BOOT_ID"; }

    # 1. Falha antecipada quando MOUNT_BIN esta vazio
    MOUNT_BIN=""
    if require_runtime_bins >/dev/null 2>&1; then
        echo "ERRO: require_runtime_bins deveria falhar sem MOUNT_BIN"
        exit 1
    fi
    MOUNT_BIN="/bin/true"
    require_runtime_bins

    # 2. Boot 111: captura enforce_stock -> aplica disable -> reverte enforce_stock
    "$SETPROP_BIN" wlan.wfd.hdcp enforce_stock
    FAKE_BOOT_ID="boot-111"
    ENABLE_SMARTVIEW_FIX=1
    apply_managed_props
    [ "$("$GETPROP_BIN" wlan.wfd.hdcp)" = "disable" ]
    revert_managed_props
    [ "$("$GETPROP_BIN" wlan.wfd.hdcp)" = "enforce_stock" ]

    # 3. Troca de boot para boot-222 recaptura valor do novo boot
    FAKE_BOOT_ID="boot-111"
    "$SETPROP_BIN" wlan.wfd.hdcp old_boot_val
    apply_managed_props
    FAKE_BOOT_ID="boot-222"
    "$SETPROP_BIN" wlan.wfd.hdcp init_boot2
    apply_managed_props
    [ "$("$GETPROP_BIN" wlan.wfd.hdcp)" = "disable" ]
    revert_managed_props
    [ "$("$GETPROP_BIN" wlan.wfd.hdcp)" = "init_boot2" ]

    # 4. Revert em boot-333 com snapshot stale de boot-222 limpa disable sem restaurar init_boot2
    FAKE_BOOT_ID="boot-222"
    apply_managed_props
    FAKE_BOOT_ID="boot-333"
    "$SETPROP_BIN" wlan.wfd.hdcp disable
    revert_managed_props
    [ -z "$("$GETPROP_BIN" wlan.wfd.hdcp)" ]
    [ ! -f "$PREV_PROPS_ENV" ]
    echo "  OK isolamento por boot_id e require_runtime_bins"
)

echo "TODOS OS TESTES PASSARAM."
