#!/system/bin/sh
# =============================================================================
# M53 Hidden Mods v2.1.0 - Instalador KernelSU (customize.sh)
# =============================================================================
# NAO usa META-INF/com/google/android/update-binary do Magisk!
# Executado diretamente pelo instalador integrado do KernelSU (ksud).
# =============================================================================

SKIPUNZIP=0

ui_print "****************************************************"
ui_print " M53 Hidden Mods v2.1.0 - KernelSU / DFRoot (OUI8) "
ui_print "****************************************************"

# 1. Garante execucao via KernelSU
if [ "${KSU:-}" != "true" ]; then
    abort "Este modulo requer KernelSU (KSU=true nao detectado). Nao use instalador Magisk."
fi

ui_print "- KernelSU detectado: KSU_VER=${KSU_VER:-desconhecida} (KSU_VER_CODE=${KSU_VER_CODE:-?})"

# 2. Validacao de aparelho, SDK, SELinux e PDA
MODEL=$(getprop ro.product.model)
DEVICE=$(getprop ro.product.device)
PDA=$(getprop ro.build.PDA)
SDK=$(getprop ro.build.version.sdk)
CSC=$(getprop ro.csc.sales_code)
ENFORCE=$(getenforce 2>/dev/null || echo "desconhecido")
UNAME_INFO=$(uname -a 2>/dev/null)

ui_print "- Aparelho: model=$MODEL device=${DEVICE:-?} CSC=${CSC:-?}"
ui_print "- Firmware: PDA=${PDA:-?} SDK=${SDK:-?} SELinux=${ENFORCE}"
ui_print "- Kernel:   ${UNAME_INFO:-desconhecido}"

if [ "$MODEL" != "SM-M536B" ]; then
    abort "Modelo incompativel ($MODEL). Exclusivo para Galaxy M53 5G (SM-M536B)."
fi

if [ -z "$SDK" ] || [ "$SDK" -lt 36 ] 2>/dev/null; then
    abort "SDK '${SDK:-?}' anterior ao Android 16 (SDK 36). Requer One UI 8.0 / M536BXXSFGZE2."
fi

if [ "$ENFORCE" != "Enforcing" ]; then
    abort "SELinux esta em '$ENFORCE'. Este modulo exige Enforcing e recusa modo Permissive."
fi

if [ "$PDA" != "M536BXXSFGZE2" ]; then
    ui_print "! Aviso: PDA '$PDA' difere da build auditada M536BXXSFGZE2."
    ui_print "! Patches sao seletivos por chave sobre o XML stock, mas valide logs antes de ligar extras."
fi

# 3. Diagnostico de tools, metamodulo e resetprop
if [ -d /data/adb/metamodule ] && [ -f /data/adb/metamodule/module.prop ]; then
    META_FOUND=$(grep '^id=' /data/adb/metamodule/module.prop 2>/dev/null | head -n 1 | cut -d= -f2)
    ui_print "- Metamodulo detectado: ${META_FOUND:-desconhecido} (modulo usa skip_mount + bind proprio)"
else
    ui_print "- Sem metamodulo (esperado no DFRoot: modulo usa skip_mount + bind proprio)."
fi

if [ -x /data/adb/ksu/bin/resetprop ] || command -v resetprop >/dev/null 2>&1; then
    ui_print "- resetprop: disponivel."
else
    ui_print "! resetprop nao encontrado — wlan.wfd.hdcp usara fallback setprop."
fi

# 4. Preserva config.sh v2.1+; avisa caso exista ID legado anterior no aparelho
MOD_ID=$(grep '^id=' "$MODPATH/module.prop" 2>/dev/null | head -n 1 | cut -d= -f2)
MOD_ID="${MOD_ID:-m53-rehidden-mods}"
OLD_MOD="/data/adb/modules/$MOD_ID"
LEGACY_OLD_MOD="/data/adb/modules/m53-hidden-mods-v2"

if [ "$MOD_ID" != "m53-hidden-mods-v2" ] && [ -d "$LEGACY_OLD_MOD" ]; then
    ui_print "! Aviso: modulo antigo ($LEGACY_OLD_MOD) detectado no aparelho."
    ui_print "! Remova m53-hidden-mods-v2 no KernelSU Manager para evitar duplicidade com $MOD_ID."
fi

if [ -f "$OLD_MOD/config.sh" ]; then
    OLD_VER=$(grep '^versionCode=' "$OLD_MOD/module.prop" 2>/dev/null | head -n 1 | cut -d= -f2)
    if [ -n "$OLD_VER" ] && [ "$OLD_VER" -ge 210 ] 2>/dev/null; then
        ui_print "- Preservando config.sh existente (novo template salvo em config.sh.new)"
        cp -f "$MODPATH/config.sh" "$MODPATH/config.sh.new"
        cp -f "$OLD_MOD/config.sh" "$MODPATH/config.sh"
    else
        ui_print "! Atualizacao legada: novo config.sh ativado; antigo salvo em config.sh.v20.bak"
        cp -f "$OLD_MOD/config.sh" "$MODPATH/config.sh.v20.bak"
    fi
elif [ "$MOD_ID" != "m53-hidden-mods-v2" ] && [ -f "$LEGACY_OLD_MOD/config.sh" ]; then
    ui_print "- Migrando backup de referencia: config.sh do modulo antigo salvo em config.sh.old.bak"
    cp -f "$LEGACY_OLD_MOD/config.sh" "$MODPATH/config.sh.old.bak"
fi

# 5. Backup read-only dos XMLs stock alvo (somente se nao houver mount ativo no caminho)
BACKUP_DIR="$MODPATH/backup"
mkdir -p "$BACKUP_DIR" "$MODPATH/logs" "$MODPATH/state" "$MODPATH/generated"

{
    printf 'install_date=%s\n' "$(date 2>/dev/null)"
    printf 'model=%s\n' "$MODEL"
    printf 'pda=%s\n' "$PDA"
    printf 'sdk=%s\n' "$SDK"
    printf 'csc=%s\n' "$CSC"
    printf 'selinux=%s\n' "$ENFORCE"
    printf 'ksu_ver=%s\n' "${KSU_VER:-}"
    printf 'ksu_ver_code=%s\n' "${KSU_VER_CODE:-}"
    printf 'uname=%s\n' "$UNAME_INFO"
} >"$BACKUP_DIR/device-info.txt"

CF_STOCK=/system/cameradata/camera-feature.xml
[ -f /system/cameradata/M536/camera-feature.xml ] && CF_STOCK=/system/cameradata/M536/camera-feature.xml

for stock_file in \
    /system/etc/floating_feature.xml \
    "$CF_STOCK" \
    /system/cameradata/singletake/service-feature.xml; do
    if [ -f "$stock_file" ]; then
        if awk -v t="$stock_file" '$5 == t { found = 1; exit } END { exit !found }' /proc/self/mountinfo 2>/dev/null; then
            ui_print "! Aviso: $stock_file ja estava montado durante instalacao; backup adiado para post-fs-data."
        else
            bname=$(echo "$stock_file" | sed 's|^/||; s|/|__|g')
            cp -p "$stock_file" "$BACKUP_DIR/$bname"
            sha256sum "$stock_file" >>"$BACKUP_DIR/stock.sha256" 2>/dev/null
        fi
    fi
done

# 6. Permissoes padrao
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/ctl.sh" 0 0 0755
[ -f "$MODPATH/collect-m53-info.sh" ] && set_perm "$MODPATH/collect-m53-info.sh" 0 0 0755

ui_print "- Backup dos XMLs stock salvo em $BACKUP_DIR"
ui_print "- Edite config.sh ou use ctl.sh para ensaios DFRoot sem bootloop."
ui_print "- Concluido!"
