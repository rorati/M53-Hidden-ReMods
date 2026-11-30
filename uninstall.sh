#!/system/bin/sh
# =============================================================================
# M53 Hidden Mods v2.1.0 - uninstall.sh (KernelSU / DFRoot)
# =============================================================================
# Entra no mount namespace global, desmonta apenas mounts proprios, restaura
# propriedades gerenciadas e remove os artefatos de runtime do modulo.
# =============================================================================

MODDIR=${0%/*}

if [ -f "$MODDIR/common.sh" ]; then
    . "$MODDIR/common.sh"
    if setup_paths && init_bins; then
        ensure_global_namespace "$0" "$@" || true
        if acquire_lock 2>/dev/null; then
            unmount_owned_targets || true
            revert_managed_props || true
            release_lock
        fi
    fi
fi

rm -rf "$MODDIR/generated" "$MODDIR/logs" "$MODDIR/state" "$MODDIR/backup"
exit 0
