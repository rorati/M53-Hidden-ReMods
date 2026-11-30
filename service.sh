#!/system/bin/sh
# =============================================================================
# M53 Hidden Mods v2.1.0 - service.sh (KernelSU late_start / DFRoot)
# =============================================================================
# 1. Se post-fs-data nao tiver rodado neste boot_id (ativacao DFRoot tardia),
#    NUNCA monta floating_feature.xml sobre um Zygote ja inicializado; apenas
#    aplica Grupo A (Camera/SingleTake) + prop runtime wlan.wfd.hdcp se
#    ALLOW_LATE_CAMERA_IN_SERVICE=1.
# 2. Registra auditoria completa de saude, mounts proprios, coexistencia com
#    Unlocker / ViPER / Zygisk e eventuais AVC denials em logs/service-check.log.
# =============================================================================

MODDIR=${0%/*}

[ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] || exit 0

. "$MODDIR/common.sh" || exit 1
. "$MODDIR/lib/xml_patch.sh" || exit 1

setup_paths || exit 1
init_bins || exit 1

ensure_global_namespace "$0" "$@" || exit 1

if [ -f "$MODDIR/config.sh" ]; then
    . "$MODDIR/config.sh"
fi

# Aguarda boot completo (max 60s)
attempts=60
while [ "$("$GETPROP_BIN" sys.boot_completed 2>/dev/null)" != "1" ] && [ "$attempts" -gt 0 ]; do
    attempts=$((attempts - 1))
    if [ -n "$SLEEP_BIN" ]; then
        "$SLEEP_BIN" 1
    else
        sleep 1
    fi
done

BOOT_ID_NOW=$(current_boot_id)
RAN_PFD=0
if [ -f "$LAST_RUN_ENV" ]; then
    BOOT_ID=""
    . "$LAST_RUN_ENV"
    if [ -n "$BOOT_ID_NOW" ] && [ "$BOOT_ID" = "$BOOT_ID_NOW" ]; then
        RAN_PFD=1
    fi
fi

if [ "$RAN_PFD" -eq 0 ]; then
    acquire_lock || exit 1
    if match_device; then
        log_msg "AVISO DFRoot: post-fs-data.sh nao rodou neste boot_id ($BOOT_ID_NOW). SemFloatingFeature ja carregou no Zygote."
        if [ "${ALLOW_SYSTEMUI_LATE_FF_MOUNT:-1}" = "1" ]; then
            log_msg "AVISO: ALLOW_SYSTEMUI_LATE_FF_MOUNT=1 ativo, aplicando modo all."
            apply_patches_mode all || log_msg "ERRO: apply_patches_mode all falhou em service.sh"
        elif [ "${ALLOW_LATE_CAMERA_IN_SERVICE:-1}" = "1" ]; then
            log_msg "Aplicando apenas Grupo A (Camera/SingleTake + wlan.wfd.hdcp) com seguranca."
            apply_patches_mode camera || log_msg "ERRO: apply_patches_mode camera falhou em service.sh"
        else
            log_msg "ALLOW_LATE_CAMERA_IN_SERVICE=0; nenhuma alteracao aplicada em service.sh."
        fi
    fi
    release_lock
else
    # Garante props runtime mesmo se resetadas tarde pelo init
    acquire_lock || exit 1
    apply_managed_props || true
    release_lock
fi

CHECKLOG="$LOGDIR/service-check.log"
{
    printf '=== M53 Hidden Mods v2.1.0 service-check ===\n'
    printf 'date=%s\n' "$("$DATE_BIN" 2>/dev/null || true)"
    printf 'boot_completed=%s\n' "$("$GETPROP_BIN" sys.boot_completed 2>/dev/null || true)"
    printf 'boot_id=%s\n' "$BOOT_ID_NOW"
    printf 'post_fs_data_this_boot=%s\n' "$RAN_PFD"
    printf 'selinux=%s\n' "$([ -n "$GETENFORCE_BIN" ] && "$GETENFORCE_BIN" 2>/dev/null || echo '?')"
    printf 'pda=%s\n' "$("$GETPROP_BIN" ro.build.PDA 2>/dev/null || true)"
    printf 'sdk=%s\n' "$("$GETPROP_BIN" ro.build.version.sdk 2>/dev/null || true)"
    printf 'wlan.wfd.hdcp=%s\n' "$("$GETPROP_BIN" wlan.wfd.hdcp 2>/dev/null || true)"
    printf 'ro.config.tima=%s\n' "$("$GETPROP_BIN" ro.config.tima 2>/dev/null || true)"

    printf '\n--- Verificacao de ownership (fdinfo/mountinfo) ---\n'
    for t in "$FF_TARGET" "$CF_TARGET" "$ST_TARGET"; do
        if is_own_module_mount "$t"; then
            printf 'MONTADO_PROPRIO: %s\n' "$t"
        elif is_target_mounted "$t"; then
            printf 'MONTADO_TERCEIRO: %s\n' "$t"
        else
            printf 'STOCK_PURO: %s\n' "$t"
        fi
    done

    printf '\n--- Mountinfo dos XMLs alvo ---\n'
    "$GREP_BIN" -E 'floating_feature\.xml|camera-feature\.xml|service-feature\.xml' /proc/self/mountinfo 2>/dev/null || printf '(nenhum bind/overlay em mountinfo)\n'

    printf '\n--- Contextos SELinux atuais ---\n'
    "$LS_BIN" -Z "$FF_TARGET" "$CF_TARGET" "$ST_TARGET" 2>/dev/null || true
    [ -d /system/cameradata/M536 ] && printf 'AVISO: /system/cameradata/M536 existe!\n'

    printf '\n--- Visibilidade nos processos Camera/SingleTake ativos ---\n'
    for pkg in com.sec.android.app.camera com.samsung.android.singletake; do
        pids=""
        if [ -n "${PIDOF_BIN:-}" ]; then
            pids=$("$PIDOF_BIN" "$pkg" 2>/dev/null || true)
        fi
        if [ -z "$pids" ]; then
            for cpath in /proc/[0-9]*/cmdline; do
                [ -r "$cpath" ] || continue
                cmd0=""
                if [ -n "${TR_BIN:-}" ]; then
                    cmd0=$("$TR_BIN" '\0' '\n' < "$cpath" 2>/dev/null | head -n 1 || true)
                else
                    cmd0=$(cat "$cpath" 2>/dev/null || true)
                fi
                case "$cmd0" in
                    "$pkg"|"$pkg":*)
                        pdir=${cpath%/cmdline}
                        pids="${pids:+$pids }${pdir##*/}"
                        ;;
                esac
            done
        fi
        if [ -n "$pids" ]; then
            for pid in $pids; do
                if [ -r "/proc/$pid/mountinfo" ]; then
                    printf 'proc %s (pid=%s):\n' "$pkg" "$pid"
                    "$GREP_BIN" -E 'camera-feature\.xml|service-feature\.xml' "/proc/$pid/mountinfo" 2>/dev/null || printf '  (sem bind visivel nesse pid; reabra app)\n'
                fi
            done
        else
            printf 'proc %s: nao em execucao no momento\n' "$pkg"
        fi
    done

    printf '\n--- Coexistencia (somente leitura) ---\n'
    for uid in m53-camera-unlocker m53-camera2-full-primary; do
        if [ -d "/data/adb/modules/$uid" ]; then
            printf 'Camera Unlocker ativo em %s\n' "$uid"
        fi
        if [ -d "/data/adb/modules_update/$uid" ]; then
            printf 'Camera Unlocker pendente em modules_update/%s\n' "$uid"
        fi
    done
    "$GREP_BIN" -E 'libcam\.hal3a\.v3\.so|libmtkcam_metastore\.so' /proc/self/mountinfo 2>/dev/null || printf '(unlocker sem binds visiveis em mountinfo)\n'

    if [ -d /data/adb/modules/ViPER4Android-RE-AIDL ] || [ -d /data/adb/modules_update/ViPER4Android-RE-AIDL ]; then
        printf 'ViPER4Android-RE-AIDL presente\n'
        "$GREP_BIN" -E 'audio_effects' /proc/self/mountinfo 2>/dev/null || true
    fi
    for zmod in zygisksu zygisk_vector; do
        [ -d "/data/adb/modules/$zmod" ] && printf 'Modulo ativo: %s\n' "$zmod"
    done

    printf '\n--- AVC denials recentes relacionados (dmesg) ---\n'
    if command -v dmesg >/dev/null 2>&1; then
        dmesg 2>/dev/null | "$GREP_BIN" -E 'avc:[[:space:]]*denied' | "$GREP_BIN" -E 'floating_feature|camera-feature|service-feature|m53-rehidden-mods|m53-hidden-mods-v2' | tail -n 30 || true
    fi
} >"$CHECKLOG" 2>&1

exit 0
