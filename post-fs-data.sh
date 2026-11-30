#!/system/bin/sh
# =============================================================================
# M53 Hidden Mods v2.1.0 - post-fs-data.sh (KernelSU / DFRoot)
# =============================================================================
# Executa antes do preload de SemFloatingFeature no Zygote (quando DFRoot
# aciona post-fs-data antes de reiniciar/subir o Zygote). Aplica Grupo A e B.
# =============================================================================

MODDIR=${0%/*}

[ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] || exit 0

. "$MODDIR/common.sh" || exit 1
. "$MODDIR/lib/xml_patch.sh" || exit 1

setup_paths || exit 1
init_bins || { log_msg "ERRO FATAL: binarios essenciais (awk/mount/ls/chcon) ausentes."; exit 1; }

ensure_global_namespace "$0" "$@" || exit 1

if [ -f "$MODDIR/config.sh" ]; then
    . "$MODDIR/config.sh"
fi

acquire_lock || exit 1

if ! match_device; then
    exit 1
fi

apply_patches_mode all || exit 1
exit 0
