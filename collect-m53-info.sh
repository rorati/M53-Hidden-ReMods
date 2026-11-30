#!/system/bin/sh
# =============================================================================
# M53 Hidden Mods v2 - Coleta de Diagnostico Read-Only (Entrega E)
# =============================================================================
# Execute no aparelho via ADB shell (com su) ou Termux (com su):
#   su -c "sh /sdcard/Download/collect-m53-info.sh"
#
# Gera a pasta /sdcard/Download/m53-hidden-diag/ (e .tar.gz se tar existir).
# NAO modifica nenhum arquivo do sistema.
# ATENCAO: revise getprop.txt antes de compartilhar publicamente (remova
#   eventuais campos sensiveis como serialno/IMEI, se presentes).
# =============================================================================

OUT_DIR="/sdcard/Download/m53-hidden-diag"
TAR_OUT="/sdcard/Download/m53-hidden-diag.tar.gz"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/xmls" "$OUT_DIR/logs"

echo "[1/6] Coletando informacoes de kernel, sistema e SELinux..."
{
    printf '=== DATE ===\n%s\n' "$(date 2>/dev/null)"
    printf '=== UNAME -A ===\n%s\n' "$(uname -a 2>/dev/null)"
    printf '=== PAGE_SIZE ===\n%s\n' "$(getconf PAGE_SIZE 2>/dev/null || echo 'getconf indisponivel')"
    printf '=== GETENFORCE ===\n%s\n' "$(getenforce 2>/dev/null)"
    printf '=== KEY PROPS ===\n'
    for p in \
        ro.product.model \
        ro.product.device \
        ro.hardware \
        ro.board.platform \
        ro.build.display.id \
        ro.build.PDA \
        ro.build.fingerprint \
        ro.build.version.release \
        ro.build.version.sdk \
        ro.build.version.security_patch \
        ro.build.version.oneui \
        ro.csc.sales_code \
        ro.boot.vbmeta.device_state \
        ro.boot.verifiedbootstate \
        ro.config.tima \
        wlan.wfd.hdcp \
        vendor.camera.unihal.enable; do
        printf '%s=%s\n' "$p" "$(getprop "$p" 2>/dev/null)"
    done
} >"$OUT_DIR/system-info.txt" 2>&1

echo "[2/6] Coletando versao do KernelSU, metamodulo e modulos..."
{
    printf '=== KSUD PATH / VERSION ===\n'
    which ksud 2>/dev/null || true
    for k in /data/adb/ksud /system/bin/ksud /data/adb/ksu/bin/ksud; do
        if [ -x "$k" ]; then
            echo "BIN: $k"
            "$k" --version 2>&1 || "$k" -V 2>&1 || true
            "$k" debug version 2>&1 || true
            "$k" module list 2>&1 || true
        fi
    done

    printf '\n=== RESETPROP CHECK ===\n'
    which resetprop 2>/dev/null || true
    ls -la /data/adb/ksu/bin/ 2>/dev/null || true
    if [ -x /data/adb/ksu/bin/resetprop ]; then
        /data/adb/ksu/bin/resetprop -V 2>&1 || true
    fi

    printf '\n=== /data/adb/metamodule ===\n'
    ls -la /data/adb/metamodule 2>/dev/null || echo "(ausente)"
    cat /data/adb/metamodule/module.prop 2>/dev/null || true

    printf '\n=== /data/adb/modules ===\n'
    ls -la /data/adb/modules 2>/dev/null || echo "(sem acesso ou vazio)"
    for mp in /data/adb/modules/*/module.prop; do
        [ -f "$mp" ] || continue
        echo "--- $mp ---"
        cat "$mp"
    done
} >"$OUT_DIR/kernelsu-info.txt" 2>&1

echo "[3/6] Copiando XMLs e configs stock..."
for f in \
    /system/etc/floating_feature.xml \
    /system/cameradata/camera-feature.xml \
    /system/cameradata/singletake/service-feature.xml \
    /vendor/etc/audio_policy_configuration.xml \
    /system/etc/public.libraries-arcsoft.txt; do
    if [ -f "$f" ]; then
        dest_name=$(echo "$f" | sed 's|^/||; s|/|__|g')
        cp -p "$f" "$OUT_DIR/xmls/$dest_name" 2>/dev/null
        ls -lZ "$f" >>"$OUT_DIR/xmls/permissions-and-contexts.txt" 2>/dev/null
        sha256sum "$f" >>"$OUT_DIR/xmls/sha256.txt" 2>/dev/null
    else
        echo "AUSENTE: $f" >>"$OUT_DIR/xmls/missing.txt"
    fi
done

ls -laZ /system/etc/permissions/*applock* /system/etc/permissions/*sprotect* /system/etc/permissions/*smartwidget* \
    /system/priv-app/AppLock* /system/priv-app/SSecure* /system/priv-app/SmartWidget* \
    /system/app/Gallery*Eraser* /system/lib64/libmpbase.so /system/lib64/libvndksupport.so \
    /system/lib64/libobjectcapture* /vendor/lib64/libmpbase.so 2>&1 >"$OUT_DIR/system-libs-and-apks.txt"

cp -p /system/etc/permissions/*applock* "$OUT_DIR/xmls/" 2>/dev/null || true

echo "[4/6] Coletando versoes dos APKs Samsung, Galeria, Camera, Photo Editor e KSU Manager..."
{
    for pkg in \
        com.sec.android.app.camera \
        com.sec.android.gallery3d \
        com.sec.android.mimage.photoretouching \
        com.sec.android.app.launcher \
        com.samsung.android.smartsuggestions \
        com.samsung.android.app.smartwidget \
        com.samsung.android.applock \
        com.samsung.android.app.sprotect \
        com.samsung.aimodelprovider.objectremovalmodels \
        com.samsung.aimodelprovider.reflectionremovalmodels \
        com.samsung.aimodelprovider.shadowremovalmodels \
        com.sec.android.app.voicenote \
        com.sec.android.app.shealth \
        com.samsung.android.smartmirroring \
        me.weishu.kernelsu \
        com.rifsxd.ksunext \
        com.sukisu.ultra; do
        echo "=== $pkg ==="
        dumpsys package "$pkg" 2>/dev/null | grep -E 'versionCode=|versionName=|codePath=|pkgFlags=|signatures=|userId=' | head -n 8 || echo "(nao encontrado)"
    done
    echo "=== Pacotes extras aimodel / applock / ksu / zygisk ==="
    pm list packages -f 2>/dev/null | grep -iE 'aimodel|applock|sprotect|smartwidget|kernelsu|ksunext|sukisu|photoretouching|gallery3d|shealth|smartsuggestions' || true
} >"$OUT_DIR/packages.txt" 2>&1

echo "[5/6] Coletando getprop completo (filtrando seriais obvios) e mountinfo..."
getprop 2>/dev/null | grep -vE 'serialno|imei|btaddr|macaddr' >"$OUT_DIR/getprop-filtered.txt" 2>&1
grep -E 'floating_feature|camera-feature|service-feature|audio_policy|libcam\.hal3a|libmtkcam_metastore|overlay' /proc/self/mountinfo >"$OUT_DIR/logs/mountinfo.txt" 2>/dev/null || true
dmesg 2>/dev/null | grep -E 'avc:[[:space:]]*denied' | tail -n 50 >"$OUT_DIR/logs/dmesg-avc-tail.txt" 2>/dev/null || true

echo "[6/6] Compactando pacote (se tar disponivel)..."
if command -v tar >/dev/null 2>&1; then
    tar -czf "$TAR_OUT" -C /sdcard/Download m53-hidden-diag 2>/dev/null && echo "Pacote salvo em: $TAR_OUT"
fi
echo "Coleta concluida em: $OUT_DIR"
