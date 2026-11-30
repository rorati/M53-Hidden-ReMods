#!/system/bin/sh
# =============================================================================
# M53 Hidden Mods v2.1.0 - ctl.sh (controle manual DFRoot sem reiniciar)
# =============================================================================
# Uso:
#   sh /data/adb/modules/m53-rehidden-mods/ctl.sh status
#   sh /data/adb/modules/m53-rehidden-mods/ctl.sh apply-camera
#   sh /data/adb/modules/m53-rehidden-mods/ctl.sh apply-all
#   sh /data/adb/modules/m53-rehidden-mods/ctl.sh revert
# =============================================================================

MODDIR=${0%/*}
ACTION="${1:-status}"

. "$MODDIR/common.sh" || exit 1
. "$MODDIR/lib/xml_patch.sh" || exit 1

setup_paths || exit 1
init_bins || { printf 'ERRO: binarios essenciais ausentes.\n'; exit 1; }

M53_VERBOSE=1
export M53_VERBOSE

ensure_global_namespace "$0" "$@" || exit 1

if [ -f "$MODDIR/config.sh" ]; then
    . "$MODDIR/config.sh"
fi

case "$ACTION" in
    status)
        printf '=== M53 Hidden Mods v2.1.0 status ===\n'
        printf 'model=%s pda=%s sdk=%s selinux=%s\n' \
            "$("$GETPROP_BIN" ro.product.model 2>/dev/null || true)" \
            "$("$GETPROP_BIN" ro.build.PDA 2>/dev/null || true)" \
            "$("$GETPROP_BIN" ro.build.version.sdk 2>/dev/null || true)" \
            "$([ -n "$GETENFORCE_BIN" ] && "$GETENFORCE_BIN" 2>/dev/null || echo '?')"
        printf 'wlan.wfd.hdcp=%s ro.config.tima=%s\n' \
            "$("$GETPROP_BIN" wlan.wfd.hdcp 2>/dev/null || true)" \
            "$("$GETPROP_BIN" ro.config.tima 2>/dev/null || true)"
        for t in "$FF_TARGET" "$CF_TARGET" "$ST_TARGET"; do
            if is_own_module_mount "$t"; then
                printf '  [MONTADO PROPRIO] %s\n' "$t"
            elif is_target_mounted "$t"; then
                printf '  [MONTADO TERCEIRO] %s\n' "$t"
            else
                printf '  [STOCK PURO] %s\n' "$t"
            fi
        done
        if [ -f "$APPLIED_FILE" ]; then
            printf '\n--- Ultimo resumo (%s) ---\n' "$APPLIED_FILE"
            cat "$APPLIED_FILE"
        fi
        ;;
    apply-camera)
        acquire_lock || exit 1
        match_device || exit 1
        apply_patches_mode camera || exit 1
        printf 'OK: Grupo A aplicado. Feche e reabra Samsung Camera / Single Take para reler o XML.\n'
        ;;
    apply-all)
        acquire_lock || exit 1
        match_device || exit 1
        if [ "$("$GETPROP_BIN" sys.boot_completed 2>/dev/null)" = "1" ]; then
            printf 'AVISO DFRoot: sistema ja bootado — apps Java herdaram SemFloatingFeature do Zygote.\n'
            printf 'AVISO DFRoot: floating_feature.xml so tera efeito completo se o Zygote reiniciar apos este bind.\n'
        fi
        apply_patches_mode all || exit 1
        ;;
    revert)
        acquire_lock || exit 1
        unmount_owned_targets || exit 1
        revert_managed_props || exit 1
        printf 'OK: binds proprios desmontados e propriedades restauradas.\n'
        ;;
    *)
        printf 'Uso: %s {status|apply-camera|apply-all|revert}\n' "$0"
        exit 2
        ;;
esac
exit 0
