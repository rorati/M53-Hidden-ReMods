#!/system/bin/sh
# =============================================================================
# M53 ReHidden Mods v2.0.0 - Runtime compartilhado (DFRoot / KernelSU / One UI 8)
# =============================================================================
# Responsabilidades:
#   - Entrada estrita no mount namespace global do PID 1 (aborta em falha)
#   - Trava atomica contra concorrencia e diretorios imutaveis generated/gen-*
#   - Validacao de aparelho/firmware (SM-M536B, SDK>=36, SELinux Enforcing)
#   - Verificacao de mountinfo via fdinfo (portado de full-module/common.sh)
#   - Desmontagem segura apenas de mounts proprios antes de ler stock
#   - Rotulagem SELinux via ls -Z + chcon + verificacao de readback
#   - Aplicacao/reversao atomica de props via resetprop/setprop + prev-props.env
# =============================================================================

PATH="/data/adb/ksu/bin:/data/adb/ap/bin:/system/bin:/vendor/bin:/system/xbin:$PATH"

MODDIR="${MODDIR:-$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)}"
M53_SYSROOT="${M53_SYSROOT:-}"
EXPECTED_MODEL="SM-M536B"
EXPECTED_PDA="M536BXXSFGZE2"
MIN_SDK=36

_resolve_bin() {
    for candidate in "$@"; do
        [ -n "$candidate" ] || continue
        if [ -x "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
        resolved=$(command -v "$candidate" 2>/dev/null || true)
        if [ -n "$resolved" ] && [ -x "$resolved" ]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    done
    return 1
}

init_bins() {
    AWK_BIN="${AWK_BIN:-$(_resolve_bin /system/bin/awk awk || true)}"
    BUSYBOX_BIN="${BUSYBOX_BIN:-$(_resolve_bin /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox busybox || true)}"
    GETPROP_BIN="${GETPROP_BIN:-$(_resolve_bin /system/bin/getprop getprop || true)}"
    SETPROP_BIN="${SETPROP_BIN:-$(_resolve_bin /system/bin/setprop setprop || true)}"
    RESETPROP_BIN="${RESETPROP_BIN:-$(_resolve_bin /data/adb/ksu/bin/resetprop /data/adb/ap/bin/resetprop resetprop || true)}"
    GETENFORCE_BIN="${GETENFORCE_BIN:-$(_resolve_bin /system/bin/getenforce getenforce || true)}"
    CHCON_BIN="${CHCON_BIN:-$(_resolve_bin /system/bin/chcon chcon || true)}"
    CHOWN_BIN="${CHOWN_BIN:-$(_resolve_bin /system/bin/chown chown || true)}"
    CHMOD_BIN="${CHMOD_BIN:-$(_resolve_bin /system/bin/chmod chmod || true)}"
    MOUNT_BIN="${MOUNT_BIN:-$(_resolve_bin /system/bin/mount mount || true)}"
    UMOUNT_BIN="${UMOUNT_BIN:-$(_resolve_bin /system/bin/umount umount || true)}"
    READLINK_BIN="${READLINK_BIN:-$(_resolve_bin /system/bin/readlink readlink || true)}"
    NSENTER_BIN="${NSENTER_BIN:-$(_resolve_bin /system/bin/nsenter /data/adb/ksu/bin/nsenter nsenter || true)}"
    LS_BIN="${LS_BIN:-$(_resolve_bin /system/bin/ls ls || true)}"
    GREP_BIN="${GREP_BIN:-$(_resolve_bin /system/bin/grep grep || true)}"
    SHA256_BIN="${SHA256_BIN:-$(_resolve_bin /system/bin/sha256sum sha256sum || true)}"
    DATE_BIN="${DATE_BIN:-$(_resolve_bin /system/bin/date date || true)}"
    SLEEP_BIN="${SLEEP_BIN:-$(_resolve_bin /system/bin/sleep sleep || true)}"
    PIDOF_BIN="${PIDOF_BIN:-$(_resolve_bin /system/bin/pidof pidof || true)}"
    TR_BIN="${TR_BIN:-$(_resolve_bin /system/bin/tr tr || true)}"

    export AWK_BIN

    if [ -z "$AWK_BIN" ] || [ -z "$LS_BIN" ] || [ -z "$GREP_BIN" ] || [ -z "$CHOWN_BIN" ] || [ -z "$CHMOD_BIN" ]; then
        log_msg "ERRO FATAL: binario basico ausente (awk='$AWK_BIN' ls='$LS_BIN' grep='$GREP_BIN' chown='$CHOWN_BIN' chmod='$CHMOD_BIN')."
        return 1
    fi
    return 0
}

require_runtime_bins() {
    missing=""
    [ -n "$AWK_BIN" ] || missing="$missing awk"
    [ -n "$MOUNT_BIN" ] || missing="$missing mount"
    [ -n "$UMOUNT_BIN" ] || missing="$missing umount"
    [ -n "$CHOWN_BIN" ] || missing="$missing chown"
    [ -n "$CHMOD_BIN" ] || missing="$missing chmod"
    [ -n "$LS_BIN" ] || missing="$missing ls"
    [ -n "$GREP_BIN" ] || missing="$missing grep"
    [ -n "$GETPROP_BIN" ] || missing="$missing getprop"
    if [ -z "$RESETPROP_BIN" ] && [ -z "$SETPROP_BIN" ]; then
        missing="$missing resetprop/setprop"
    fi
    enforce_now=""
    [ -n "$GETENFORCE_BIN" ] && enforce_now=$("$GETENFORCE_BIN" 2>/dev/null || true)
    if [ "$enforce_now" = "Enforcing" ] && [ -z "$CHCON_BIN" ]; then
        missing="$missing chcon"
    fi
    if [ -n "$missing" ]; then
        log_msg "ERRO FATAL: binario obrigatorio ausente:$missing"
        return 1
    fi
    return 0
}

log_msg() {
    ts=""
    if [ -n "${DATE_BIN:-}" ]; then
        ts=$("$DATE_BIN" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || true)
    fi
    if [ -n "$ts" ]; then
        printf '[%s] %s\n' "$ts" "$*" >>"$LOGFILE" 2>/dev/null || true
    else
        printf '%s\n' "$*" >>"$LOGFILE" 2>/dev/null || true
    fi
    if [ "${M53_VERBOSE:-0}" = "1" ]; then
        printf '%s\n' "$*"
    fi
}

setup_paths() {
    LOGDIR="$MODDIR/logs"
    STATEDIR="$MODDIR/state"
    GENBASE="$MODDIR/generated"
    BACKUPDIR="$MODDIR/backup"
    mkdir -p "$LOGDIR" "$STATEDIR" "$GENBASE" "$BACKUPDIR" || return 1

    LOGFILE="${LOGFILE:-$LOGDIR/runtime.log}"
    APPLIED_FILE="$LOGDIR/applied.txt"
    MOUNTS_LIST="$STATEDIR/mounts.list"
    PREV_PROPS_ENV="$STATEDIR/prev-props.env"
    LAST_RUN_ENV="$STATEDIR/last-run.env"
    LOCK_DIR="$STATEDIR/.lock"

    FF_TARGET="${M53_SYSROOT}/system/etc/floating_feature.xml"
    if [ -f "${M53_SYSROOT}/system/cameradata/M536/camera-feature.xml" ]; then
        CF_TARGET="${M53_SYSROOT}/system/cameradata/M536/camera-feature.xml"
    else
        CF_TARGET="${M53_SYSROOT}/system/cameradata/camera-feature.xml"
    fi
    ST_TARGET="${M53_SYSROOT}/system/cameradata/singletake/service-feature.xml"
    return 0
}

current_boot_id() {
    if [ -r /proc/sys/kernel/random/boot_id ]; then
        cat /proc/sys/kernel/random/boot_id 2>/dev/null || true
    fi
}

_exec_nsenter_init() {
    if [ -n "$NSENTER_BIN" ]; then
        "$NSENTER_BIN" -t 1 -m -- "$@"
        return $?
    fi
    if [ -n "$BUSYBOX_BIN" ]; then
        "$BUSYBOX_BIN" nsenter -t 1 -m -- "$@"
        return $?
    fi
    return 127
}

# Garante execucao no mount namespace global do PID 1; falha de readlink ou nsenter aborta.
ensure_global_namespace() {
    script_self="$1"
    shift || true

    [ "$$" -eq 1 ] && return 0

    if [ -z "$READLINK_BIN" ]; then
        log_msg "ERRO FATAL: readlink indisponivel para verificar mount namespace."
        return 1
    fi

    self_ns=$("$READLINK_BIN" /proc/$$/ns/mnt 2>/dev/null || true)
    init_ns=$("$READLINK_BIN" /proc/1/ns/mnt 2>/dev/null || true)
    if [ -z "$self_ns" ] || [ -z "$init_ns" ]; then
        log_msg "ERRO FATAL: falha ao ler /proc/*/ns/mnt (self='$self_ns', init='$init_ns')."
        return 1
    fi

    if [ "$self_ns" = "$init_ns" ]; then
        return 0
    fi

    if [ "${M53_IN_GLOBAL_NS:-0}" = "1" ]; then
        log_msg "ERRO FATAL: nsenter nao alterou namespace (self=$self_ns, init=$init_ns)."
        return 1
    fi

    export M53_IN_GLOBAL_NS=1
    log_msg "Reentrando no mount namespace do PID 1 ($self_ns -> $init_ns)"
    exec_shell="/system/bin/sh"
    [ -x "$exec_shell" ] || exec_shell="sh"
    if [ -n "$NSENTER_BIN" ]; then
        exec "$NSENTER_BIN" -t 1 -m -- "$exec_shell" "$script_self" "$@"
    elif [ -n "$BUSYBOX_BIN" ]; then
        exec "$BUSYBOX_BIN" nsenter -t 1 -m -- "$exec_shell" "$script_self" "$@"
    fi
    log_msg "ERRO FATAL: nsenter indisponivel para migrar para PID 1."
    return 1
}

acquire_lock() {
    attempts=10
    while ! mkdir "$LOCK_DIR" 2>/dev/null; do
        if [ -f "$LOCK_DIR/pid" ]; then
            holder=$(cat "$LOCK_DIR/pid" 2>/dev/null || true)
            if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then
                rm -rf "$LOCK_DIR" 2>/dev/null || true
                continue
            fi
        fi
        attempts=$((attempts - 1))
        [ "$attempts" -gt 0 ] || {
            log_msg "ERRO: timeout aguardando trava $LOCK_DIR"
            return 1
        }
        [ -n "$SLEEP_BIN" ] && "$SLEEP_BIN" 1 || sleep 1
    done
    printf '%s\n' "$$" >"$LOCK_DIR/pid"
    trap 'release_lock' EXIT INT TERM HUP
    return 0
}

release_lock() {
    if [ -f "$LOCK_DIR/pid" ]; then
        holder=$(cat "$LOCK_DIR/pid" 2>/dev/null || true)
        if [ "$holder" = "$$" ] || [ -z "$holder" ]; then
            rm -rf "$LOCK_DIR" 2>/dev/null || true
        fi
    fi
}

match_device() {
    model=$("$GETPROP_BIN" ro.product.model 2>/dev/null || true)
    sdk=$("$GETPROP_BIN" ro.build.version.sdk 2>/dev/null || true)
    pda=$("$GETPROP_BIN" ro.build.PDA 2>/dev/null || true)
    enforce="Unknown"
    if [ -n "$GETENFORCE_BIN" ]; then
        enforce=$("$GETENFORCE_BIN" 2>/dev/null || printf 'Unknown')
    fi

    if [ "$model" != "$EXPECTED_MODEL" ]; then
        log_msg "ABORTADO: modelo '$model' diferente de '$EXPECTED_MODEL'."
        return 1
    fi
    if [ -z "$sdk" ] || [ "$sdk" -lt "$MIN_SDK" ] 2>/dev/null; then
        log_msg "ABORTADO: SDK '$sdk' menor que o minimo exigido ($MIN_SDK / Android 16)."
        return 1
    fi
    if [ "$enforce" != "Enforcing" ]; then
        log_msg "ABORTADO: SELinux esta em '$enforce' (exigido Enforcing)."
        return 1
    fi
    if [ "$pda" != "$EXPECTED_PDA" ]; then
        log_msg "AVISO: PDA '$pda' difere do build auditado '$EXPECTED_PDA'."
    fi
    if [ -d "${M53_SYSROOT}/system/cameradata/M536" ]; then
        log_msg "INFO: diretorio /system/cameradata/M536 presente neste firmware (alvo=$CF_TARGET)."
    fi
    return 0
}

# Portado de full-module/common.sh: identifica mnt_id via /proc/self/fdinfo/9.
file_mount_id() (
    [ -e "$1" ] || return 1
    exec 9<"$1" || return 1
    "$AWK_BIN" '$1 == "mnt_id:" { print $2; exit }' < /proc/self/fdinfo/9
)

# Verifica se target_path esta exatamente montado com origem igual a source_path.
owned_mount_id() {
    source_path="$1"
    target_path="$2"
    source_id=$(file_mount_id "$source_path") || return 1
    target_id=$(file_mount_id "$target_path") || return 1
    [ -n "$source_id" ] && [ -n "$target_id" ] || return 1

    "$AWK_BIN" -v sid="$source_id" -v tid="$target_id" \
        -v source="$source_path" -v target="$target_path" '
        $1 == sid {
            prefix = ($5 == "/" ? "/" : $5 "/")
            if (index(source, prefix) == 1) {
                root = ($4 == "/" ? "/" : $4 "/") substr(source, length(prefix) + 1)
                device = $3
            }
        }
        $5 == target {
            mounts[$3, $4] = 1
            if ($1 == tid) {
                target_root = $4
                target_device = $3
            }
        }
        END {
            if (root == "" || !mounts[device, root]) exit 1
            if (root != target_root || device != target_device) exit 2
            print tid
        }
    ' /proc/self/mountinfo
}

# Retorna 0 se houver qualquer mount com mountpoint exato igual a target_path.
is_target_mounted() {
    target_path="$1"
    "$AWK_BIN" -v target="$target_path" '$5 == target { found = 1; exit } END { exit !found }' /proc/self/mountinfo 2>/dev/null
}

# Retorna 0 se o mount ativo em target_path pertencer a este modulo.
is_own_module_mount() {
    target_path="$1"
    is_target_mounted "$target_path" || return 1

    if [ -f "$MOUNTS_LIST" ]; then
        while IFS='|' read -r rec_target rec_source _rec_id; do
            [ "$rec_target" = "$target_path" ] || continue
            if [ -n "$rec_source" ] && [ -e "$rec_source" ]; then
                if owned_mount_id "$rec_source" "$target_path" >/dev/null 2>&1; then
                    return 0
                fi
            fi
        done <"$MOUNTS_LIST"
    fi

    # Fallback via mountinfo para diretorios generated/ de execucoes anteriores
    mod_id="${MODDIR##*/}"
    "$AWK_BIN" -v target="$target_path" -v mid="$mod_id" '
        $5 == target && (index($4, mid "/generated/") > 0 || index($4, "m53-rehidden-mods/generated/") > 0 || index($4, "m53-hidden-mods-v2/generated/") > 0) { found = 1; exit }
        END { exit !found }
    ' /proc/self/mountinfo 2>/dev/null
}

# Desmonta apenas mounts que pertencem a este modulo em ordem inversa.
unmount_owned_targets() {
    [ -n "$UMOUNT_BIN" ] || { log_msg "ERRO FATAL: umount indisponivel"; return 1; }
    fail=0
    rev_list=""

    if [ -f "$MOUNTS_LIST" ]; then
        while IFS='|' read -r rec_target _rec_source _rec_id; do
            [ -n "$rec_target" ] || continue
            rev_list="$rec_target
$rev_list"
        done <"$MOUNTS_LIST"
    fi

    # Inclui alvos padrao caso mounts.list esteja ausente ou parcial
    for t in "$ST_TARGET" "$CF_TARGET" "$FF_TARGET"; do
        rev_list="$rev_list
$t"
    done

    seen=""
    old_ifs="$IFS"
    IFS='
'
    for target in $rev_list; do
        [ -n "$target" ] || continue
        case " $seen " in
            *" $target "*) continue ;;
        esac
        seen="$seen $target"

        guard=0
        while is_own_module_mount "$target" && [ "$guard" -lt 8 ]; do
            guard=$((guard + 1))
            if "$UMOUNT_BIN" "$target" 2>/dev/null; then
                log_msg "UMOUNT proprio OK: $target"
            else
                log_msg "ERRO ao desmontar $target"
                fail=1
                break
            fi
        done

        if is_target_mounted "$target"; then
            log_msg "AVISO: $target segue montado por terceiros; preservado."
        fi
    done
    IFS="$old_ifs"

    if [ "$fail" -eq 0 ]; then
        rm -f "$MOUNTS_LIST"
    fi
    return "$fail"
}

get_selinux_ctx() {
    target="$1"
    [ -e "$target" ] || return 1
    raw=$("$LS_BIN" -Zd "$target" 2>/dev/null) || return 1
    printf '%s\n' "$raw" | "$AWK_BIN" '{
        for (i = 1; i <= NF; i++) {
            if ($i ~ /^u:object_r:[^:[:space:]]+:s0(:c[0-9,]+)?$/) {
                print $i
                exit
            }
        }
    }'
}

file_sha256() {
    target="$1"
    [ -r "$target" ] && [ -n "$SHA256_BIN" ] || return 1
    "$SHA256_BIN" "$target" 2>/dev/null | "$AWK_BIN" '{ print $1; exit }'
}

# Prepara copia limpa do stock em out_file somente apos confirmar ausencia de mount.
prepare_clean_stock_copy() {
    target="$1"
    out_file="$2"

    [ -f "$target" ] || { log_msg "ERRO: alvo stock inexistente: $target"; return 1; }

    # Limpa mount proprio anterior caso ainda ativo
    if is_own_module_mount "$target"; then
        guard=0
        while is_own_module_mount "$target" && [ "$guard" -lt 8 ]; do
            guard=$((guard + 1))
            "$UMOUNT_BIN" "$target" 2>/dev/null || {
                log_msg "ERRO FATAL: nao foi possivel desmontar mount proprio antigo em $target"
                return 1
            }
        done
    fi

    if is_target_mounted "$target"; then
        log_msg "BLOQUEADO: $target esta montado por outro modulo/overlay; abortando para nao corromper."
        return 1
    fi

    # Registra overlay ancestral apenas informativo (nao bloqueia caso o arquivo nao esteja alterado)
    ancestor_ov=$("$AWK_BIN" -v t="$target" '
        ($3 == "overlay" || $9 == "overlay") && ($5 == "/" || index(t, $5 "/") == 1) {
            print $5
        }
    ' /proc/self/mountinfo 2>/dev/null || true)
    if [ -n "$ancestor_ov" ]; then
        log_msg "INFO: overlay ancestral em $(printf '%s' "$ancestor_ov" | tr '\n' ' ') sobre $target"
    fi

    bname=$(printf '%s' "$target" | "$AWK_BIN" '{ sub(/^\//, ""); gsub(/\//, "__"); print }')
    live_sha=$(file_sha256 "$target" || true)

    if [ ! -f "$BACKUPDIR/$bname" ]; then
        cp -p "$target" "$BACKUPDIR/$bname" || return 1
        [ -n "$live_sha" ] && printf '%s  %s\n' "$live_sha" "$target" >>"$BACKUPDIR/stock.sha256"
    elif [ -n "$live_sha" ] && [ -f "$BACKUPDIR/stock.sha256" ]; then
        recorded_sha=$("$AWK_BIN" -v t="$target" '$2 == t { print $1; exit }' "$BACKUPDIR/stock.sha256" 2>/dev/null || true)
        if [ -n "$recorded_sha" ] && [ "$recorded_sha" != "$live_sha" ]; then
            log_msg "AVISO: hash atual de $target ($live_sha) difere do backup de instalacao ($recorded_sha); usando arquivo real atual do sistema."
        fi
    fi

    cp -f "$target" "$out_file" || return 1
    [ -s "$out_file" ] || return 1
    return 0
}

finalize_and_verify_file() {
    stock_target="$1"
    gen_file="$2"
    root_tag="$3"
    min_lines="$4"

    xml_validate "$gen_file" "$root_tag" "$min_lines" || {
        log_msg "ERRO FATAL: validacao XML falhou em $gen_file (root=$root_tag)"
        return 1
    }

    "$CHOWN_BIN" 0:0 "$gen_file" || { log_msg "ERRO: chown 0:0 falhou em $gen_file"; return 1; }
    "$CHMOD_BIN" 0644 "$gen_file" || { log_msg "ERRO: chmod 0644 falhou em $gen_file"; return 1; }

    enforce="Enforcing"
    [ -n "$GETENFORCE_BIN" ] && enforce=$("$GETENFORCE_BIN" 2>/dev/null || printf 'Unknown')
    if [ "$enforce" = "Enforcing" ]; then
        target_ctx=$(get_selinux_ctx "$stock_target" || true)
        [ -n "$target_ctx" ] || { log_msg "ERRO FATAL: contexto SELinux nao obtido de $stock_target"; return 1; }
        "$CHCON_BIN" "$target_ctx" "$gen_file" || { log_msg "ERRO FATAL: chcon $target_ctx falhou em $gen_file"; return 1; }
        actual_ctx=$(get_selinux_ctx "$gen_file" || true)
        [ "$actual_ctx" = "$target_ctx" ] || { log_msg "ERRO FATAL: readback SELinux ($actual_ctx != $target_ctx)"; return 1; }
    fi
    return 0
}

_record_applied() {
    printf '%s|%s|%s\n' "$1" "$2" "$3" >>"$APPLIED_FILE"
}

_step_ff_set() {
    file="$1"; key="$2"; val="$3"; rc=0
    xml_ff_set "$file" "$key" "$val" || rc=$?
    if [ "$rc" -eq 0 ]; then
        FF_CHANGED=$((FF_CHANGED + 1))
        _record_applied "ALTERADO" "floating" "$key=$val"
        return 0
    elif [ "$rc" -eq 2 ]; then
        FF_STOCK=$((FF_STOCK + 1))
        _record_applied "JA_NO_STOCK" "floating" "$key=$val"
        return 0
    fi
    _record_applied "ERRO" "floating" "$key=$val"
    return 1
}

_step_ff_append() {
    file="$1"; key="$2"; token="$3"; rc=0
    xml_ff_append_token "$file" "$key" "$token" || rc=$?
    if [ "$rc" -eq 0 ]; then
        FF_CHANGED=$((FF_CHANGED + 1))
        _record_applied "ALTERADO" "floating" "$key+=$token"
        return 0
    elif [ "$rc" -eq 2 ]; then
        FF_STOCK=$((FF_STOCK + 1))
        _record_applied "JA_NO_STOCK" "floating" "$key+=$token"
        return 0
    fi
    _record_applied "ERRO" "floating" "$key+=$token"
    return 1
}

_step_cf_val() {
    file="$1"; key="$2"; val="$3"; rc=0
    xml_cf_set_value "$file" "$key" "$val" || rc=$?
    if [ "$rc" -eq 0 ]; then
        CF_CHANGED=$((CF_CHANGED + 1))
        _record_applied "ALTERADO" "camera" "$key=$val"
        return 0
    elif [ "$rc" -eq 2 ]; then
        CF_STOCK=$((CF_STOCK + 1))
        _record_applied "JA_NO_STOCK" "camera" "$key=$val"
        return 0
    fi
    _record_applied "ERRO" "camera" "$key=$val"
    return 1
}

_step_cf_attr() {
    file="$1"; key="$2"; attr="$3"; val="$4"; allow_ins="${5:-0}"; rc=0
    xml_cf_set_attr "$file" "$key" "$attr" "$val" "$allow_ins" || rc=$?
    if [ "$rc" -eq 0 ]; then
        CF_CHANGED=$((CF_CHANGED + 1))
        _record_applied "ALTERADO" "camera" "$key:$attr=$val"
        return 0
    elif [ "$rc" -eq 2 ]; then
        CF_STOCK=$((CF_STOCK + 1))
        _record_applied "JA_NO_STOCK" "camera" "$key:$attr=$val"
        return 0
    fi
    _record_applied "ERRO" "camera" "$key:$attr=$val"
    return 1
}

_step_st_val() {
    file="$1"; key="$2"; val="$3"; rc=0
    xml_cf_set_value "$file" "$key" "$val" || rc=$?
    if [ "$rc" -eq 0 ]; then
        ST_CHANGED=$((ST_CHANGED + 1))
        _record_applied "ALTERADO" "singletake" "$key=$val"
        return 0
    elif [ "$rc" -eq 2 ]; then
        ST_STOCK=$((ST_STOCK + 1))
        _record_applied "JA_NO_STOCK" "singletake" "$key=$val"
        return 0
    fi
    _record_applied "ERRO" "singletake" "$key=$val"
    return 1
}

apply_camera_xml_rules() {
    cf_out="$1"
    if [ "${ENABLE_CAM_PRO_VIDEO_AUDIO_INPUT:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_PRO_VIDEO_AUDIO_INPUT_CONTROL true || return 1
        _step_cf_val "$cf_out" SUPPORT_PRO_VIDEO_AUDIO_BLUETOOTH_MIX_MIC true || return 1
    fi
    if [ "${ENABLE_CAM_PRO_CONTROLS:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_PRO_VIDEO_FOCUS_PEAKING true || return 1
        _step_cf_val "$cf_out" SUPPORT_PRO_VIDEO_ZOOM_ROCKER true || return 1
        _step_cf_val "$cf_out" SUPPORT_HISTOGRAM true || return 1
        _step_cf_val "$cf_out" SUPPORT_PRO_AE_PRIORITY_MODE true || return 1
    fi
    if [ "${ENABLE_CAM_LIVE_FOCUS_TORCH:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_LIVE_FOCUS_TORCH_FLASH true || return 1
    fi
    if [ "${ENABLE_CAM_MACRO_NUDGE:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_MACRO_NUDGE true || return 1
    fi
    if [ "${ENABLE_CAM_AUDIO_ZOOM:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_RECORDING_MULTI_MIC_ZOOM_FOCUS true || return 1
    fi
    if [ "${ENABLE_CAM_BEAUTY_ONEUI8:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_SELFIE_TONE_MODE true || return 1
        _step_cf_val "$cf_out" SUPPORT_FRONT_VIDEO_BEAUTY true || return 1
        _step_cf_val "$cf_out" SUPPORT_BODY_BEAUTY true || return 1
        _step_cf_val "$cf_out" SUPPORT_SMART_BEAUTY true || return 1
        _step_cf_val "$cf_out" SUPPORT_NIGHT_BEAUTY true || return 1
    fi
    if [ "${ENABLE_CAM_LIVE_FOCUS_ONEUI8:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_LIVE_FOCUS_SCENE_DETECTION_MODE true || return 1
        _step_cf_val "$cf_out" SUPPORT_BOKEH_LIGHTING true || return 1
    fi
    if [ "${ENABLE_CAM_AUTO_HDR_MENU:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_AUTO_HDR_MENU true || return 1
    fi
    if [ "${ENABLE_CAM_HYPERLAPSE_EXTENDED:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_HYPER_LAPSE_SUPER_STEADY true || return 1
        _step_cf_val "$cf_out" SUPPORT_HYPER_LAPSE_NIGHT true || return 1
        _step_cf_val "$cf_out" SUPPORT_HYPER_LAPSE_ASTROGRAPHY true || return 1
        _step_cf_val "$cf_out" SUPPORT_HYPER_LAPSE_UHD true || return 1
    fi
    if [ "${ENABLE_CAM_NIGHT_ZOOM:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_NIGHT_MODE_ZOOM true || return 1
    fi
    if [ "${ENABLE_CAM_4K_VDIS_EXPERIMENTAL:-1}" = "1" ]; then
        _step_cf_attr "$cf_out" BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_3840X2160 vdis true 0 || return 1
    fi
    if [ "${ENABLE_CAM_PRO_RAW_EXPERIMENTAL:-1}" = "1" ]; then
        _step_cf_val "$cf_out" CAMERA_SUPPORT_PICTURE_FORMAT true || return 1
    fi
    if [ "${ENABLE_CAM_SINGLE_TAKE_COLLAGES_EXPERIMENTAL:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_SINGLE_TAKE_COLLAGES true || return 1
    fi
    if [ "${ENABLE_CAM_PRO_ULTRAWIDE:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_EXPAND_SHUTTER_SPEED true || return 1
    fi
    if [ "${ENABLE_CAM_TRACKING_AF:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_OBJECT_TRACKING_AF true || return 1
        _step_cf_val "$cf_out" SUPPORT_VIDEO_STABILIZATION_WITH_TRACKING_AF true || return 1
        _step_cf_val "$cf_out" SUPPORT_MULTI_AF true || return 1
        _step_cf_attr "$cf_out" BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080 object-tracking true 0 || return 1
        _step_cf_attr "$cf_out" BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1280X720 object-tracking true 0 || return 1
        _step_cf_attr "$cf_out" BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_3840X2160 object-tracking true 0 || return 1
        _step_cf_attr "$cf_out" BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080_60FPS object-tracking true 0 || return 1
    fi
    if [ "${ENABLE_CAM_ASSISTANT_EXTRAS:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_CAMERA_ASSISTANT_CROP_ZOOM_X2 true || return 1
        _step_cf_val "$cf_out" SUPPORT_CAMERA_ASSISTANT_AUTO_LENS_SWITCHING true || return 1
        _step_cf_val "$cf_out" SUPPORT_CAMERA_ASSISTANT_ADAPTIVE_PIXEL true || return 1
        _step_cf_val "$cf_out" SUPPORT_CAMERA_ASSISTANT_NIGHT_VIDEO true || return 1
        _step_cf_val "$cf_out" SUPPORT_CAMERA_ASSISTANT_WIDE_FLASH_MENU true || return 1
    fi
    if [ "${ENABLE_CAM_VIDEO_EXTRAS:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_VIDEO_MODE_ZOOM_ROCKER true || return 1
        _step_cf_val "$cf_out" SUPPORT_VIDEO_HDR true || return 1
        _step_cf_val "$cf_out" SUPPORT_VIDEO_AUTO_FRAMING true || return 1
        _step_cf_val "$cf_out" SUPPORT_BACK_VIDEO_AUTO_FRAMING true || return 1
        _step_cf_val "$cf_out" SUPPORT_FRONT_VIDEO_AUTO_FRAMING true || return 1
        _step_cf_val "$cf_out" SUPPORT_SUPER_SLOW_MOTION_AUTO_DETECTION true || return 1
    fi
    if [ "${ENABLE_CAM_4K_60FPS_VDIS_UW_EXPERIMENTAL:-1}" = "1" ]; then
        _step_cf_attr "$cf_out" BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080_60FPS vdis true 0 || return 1
        _step_cf_attr "$cf_out" FRONT_CAMCORDER_RESOLUTION_FEATURE_MAP_3840X2160 vdis true 0 || return 1
        _step_cf_attr "$cf_out" FRONT_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080_60FPS vdis true 0 || return 1
    fi
    if [ "${ENABLE_CAM_PORTRAIT_VIDEO_MODE:-0}" = "1" ]; then
        _step_cf_attr "$cf_out" SHOOTING_MODE_LIVE_FOCUS_VIDEO back LIVE_FOCUS_VIDEO 1 || return 1
        _step_cf_attr "$cf_out" SHOOTING_MODE_LIVE_FOCUS_VIDEO front LIVE_FOCUS_VIDEO 0 || return 1
        _step_cf_attr "$cf_out" SHOOTING_MODE_LIVE_FOCUS_VIDEO enable true 0 || return 1
        _step_cf_attr "$cf_out" SHOOTING_MODE_LIVE_FOCUS_VIDEO more true 0 || return 1
        _step_cf_attr "$cf_out" SHOOTING_MODE_LIVE_FOCUS_VIDEO order 15 0 || return 1
        _step_cf_val "$cf_out" SUPPORT_LIVE_FOCUS_VIDEO_BEAUTY true || return 1
    fi
    if [ "${ENABLE_CAM_QOL_AND_HIGHRES:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SUPPORT_ADVANCED_INTELLIGENT_OPTIONS true || return 1
        _step_cf_val "$cf_out" SUPPORT_NIGHT_CAPTURE_STOP true || return 1
        _step_cf_val "$cf_out" SUPPORT_PHOTO_NIGHT true || return 1
        _step_cf_val "$cf_out" SUPPORT_PHOTO_NIGHT_IN_WIDE_LENS true || return 1
        _step_cf_val "$cf_out" SUPPORT_ZOOM_MAP_VIEW true || return 1
        _step_cf_val "$cf_out" SUPPORT_STABILITY_INDICATOR true || return 1
        _step_cf_val "$cf_out" SUPPORT_QUICK_SHUTTER true || return 1
        _step_cf_val "$cf_out" SUPPORT_FLASH_IN_WIDE_LENS true || return 1
        _step_cf_val "$cf_out" SUPPORT_WIDE_LENS_CORRECTION true || return 1
        _step_cf_val "$cf_out" SUPPORT_LIVE_BEAUTY_SHAPE_CORRECTION true || return 1
        _step_cf_val "$cf_out" SUPPORT_WATERMARK_FONT_SAMSUNG_SHARP_SANS true || return 1
        _step_cf_val "$cf_out" SUPPORT_POST_PROCESSING_MOTION_PHOTO true || return 1
        _step_cf_val "$cf_out" SUPPORT_HYPER_LAPSE_AUTO true || return 1
        _step_cf_val "$cf_out" SUPPORT_FRONT_HYPER_LAPSE_NIGHT true || return 1
        _step_cf_val "$cf_out" MAX_BURST_CAPTURE_COUNT 100 || return 1
    fi
    if [ "${ENABLE_CAM_SMARTVIEW_RECORDING_UNLOCK:-1}" = "1" ]; then
        _step_cf_val "$cf_out" LIMITATION_VIDEO_RECORDING_DURING_SMARTVIEW false || return 1
        _step_cf_val "$cf_out" LIMITATION_1BY1_RECORDING_DURING_SMARTVIEW false || return 1
        _step_cf_val "$cf_out" LIMITATION_FHD_60FPS_RECORDING_DURING_SMARTVIEW false || return 1
        _step_cf_val "$cf_out" LIMITATION_FHD_RECORDING_DURING_SMARTVIEW false || return 1
        _step_cf_val "$cf_out" LIMITATION_FULL_RECORDING_DURING_SMARTVIEW false || return 1
        _step_cf_val "$cf_out" LIMITATION_UHD_RECORDING_DURING_SMARTVIEW false || return 1
        _step_cf_val "$cf_out" LIMITATION_SLOWMOTION_DURING_SMARTVIEW false || return 1
        _step_cf_val "$cf_out" LIMITATION_SUPER_SLOWMOTION_DURING_SMARTVIEW false || return 1
    fi
    if [ "${ENABLE_SINGLE_TAKE_FULL_EXTRAS:-1}" = "1" ]; then
        _step_cf_val "$cf_out" SINGLE_TAKE_PHOTO_LOW_PERFORMANCE false || return 1
        _step_cf_val "$cf_out" SINGLE_TAKE_USING_BEAUTY true || return 1
        _step_cf_val "$cf_out" SINGLE_TAKE_USING_SCENE_OPTIMIZER true || return 1
        _step_cf_val "$cf_out" SINGLE_TAKE_FRONT_CAMERA_DYNAMIC_FOV true || return 1
        _step_cf_val "$cf_out" SUPPORT_SINGLE_TAKE_EXTENDED_CAPTURE true || return 1
        _step_cf_val "$cf_out" SUPPORT_SINGLE_TAKE_DYNAMIC_SLOW_MO true || return 1
        _step_cf_val "$cf_out" SUPPORT_SINGLE_TAKE_BURST_CAPTURE true || return 1
        _step_cf_val "$cf_out" SUPPORT_SINGLE_TAKE_HIGHLIGHT_VIDEOS true || return 1
        _step_cf_val "$cf_out" SUPPORT_VDIS_IN_SINGLE_TAKE true || return 1
    fi
    return 0
}

apply_singletake_xml_rules() {
    st_out="$1"
    if [ "${ENABLE_SINGLE_TAKE_ONEUI8:-1}" = "1" ]; then
        # ENABLE_SINGLE_TAKE_LITE mantido stock ("true") — false ativa libengine_salient_smartCrop-jni.so
        # que sofre double-deinit SIGSEGV em EngineSalientSmartCrop.i() (tombstone_29).
        _step_st_val "$st_out" SUPPORT_PET_DETECTION true || return 1
        _step_st_val "$st_out" SUPPORT_AI_FILTER true || return 1
    fi
    if [ "${ENABLE_SINGLE_TAKE_FULL_EXTRAS:-1}" = "1" ]; then
        _step_st_val "$st_out" POLARR_SCENEKIT_LITE_MODE false || return 1
        _step_st_val "$st_out" SUPPORT_SINGLE_BOKEH_PROCESSING true || return 1
        _step_st_val "$st_out" SUPPORT_BEAUTY_PROCESSING true || return 1
        _step_st_val "$st_out" SUPPORT_RAPID_MOMENT true || return 1
        _step_st_val "$st_out" VIDEO_FRONT_REVERSE_ENABLE true || return 1
    fi
    return 0
}

apply_floating_xml_rules() {
    ff_out="$1"
    if [ "${ENABLE_AOD_CLOCK_TRANSITION:-1}" = "1" ]; then
        _step_ff_append "$ff_out" SEC_FLOATING_FEATURE_FRAMEWORK_CONFIG_AOD_ITEM clocktransition || return 1
    fi
    if [ "${ENABLE_HIGHEND_ANIMATIONS:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE HighEnd || return 1
    fi
    if [ "${ENABLE_VOICERECORDER_INTERVIEW:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_VOICERECORDER_CONFIG_DEF_MODE normal,interview,voicememo || return 1
    fi
    if [ "${ENABLE_GALLERY_ZOOM_5K:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_GALLERY_CONFIG_ZOOM_TYPE ZOOM_5K || return 1
    fi
    if [ "${ENABLE_FULL_EDGE_LIGHTING:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SYSTEMUI_CONFIG_EDGELIGHTING_FRAME_EFFECT frame_effect || return 1
    fi
    if [ "${ENABLE_SMARTVIEW_FIX:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SMART_VIEW_APP_CAST_SUPPORTED TRUE || return 1
    fi
    if [ "${ENABLE_DISABLE_MARKETING:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_COMMON_SUPPORT_SAMSUNG_MARKETING_INFO FALSE || return 1
    fi
    if [ "${ENABLE_FORCE_DSD_FORMAT:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_MMFW_SUPPORT_DSD_FORMAT TRUE || return 1
    fi
    if [ "${ENABLE_FORCE_HDR10PLUS_PLAYBACK:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_MMFW_SUPPORT_HDR10PLUS_PLAYBACK TRUE || return 1
    fi
    if [ "${ENABLE_ENHANCED_PROCESSING:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_ENHANCED_PROCESSING TRUE || return 1
    fi
    if [ "${ENABLE_ENHANCED_CPU_RESPONSIVENESS:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_ENHANCED_CPU_RESPONSIVENESS TRUE || return 1
    fi
    if [ "${ENABLE_HIGH_PERFORMANCE_LEGACY:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_COMMON_SUPPORT_HIGH_PERFORMANCE_MODE TRUE || return 1
    fi
    if [ "${ENABLE_HEARING_AIDS:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_ACCESSIBILITY_SUPPORT_HEARING_AIDS TRUE || return 1
    fi
    if [ "${ENABLE_HDR2SDR_TRANSCODE:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_MMFW_SUPPORT_HDR2SDR TRUE || return 1
    fi
    if [ "${ENABLE_CAM_AFSKIP:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_AFSKIP TRUE || return 1
    fi
    if [ "${ENABLE_CAM_AI_HIGH_RES:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_AI_HIGH_RESOLUTION TRUE || return 1
    fi
    if [ "${ENABLE_EXTRA_BRIGHTNESS:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_LCD_SUPPORT_EXTRA_BRIGHTNESS TRUE || return 1
    fi
    if [ "${ENABLE_WIDE_COLOR_GAMUT:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_LCD_SUPPORT_WIDE_COLOR_GAMUT TRUE || return 1
    fi
    if [ "${ENABLE_REMOTE_MIC:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_AUDIO_CONFIG_REMOTE_MIC FW || return 1
    fi
    if [ "${ENABLE_LOW_HEAT_MODE:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_LOW_HEAT_MODE TRUE || return 1
    fi
    if [ "${ENABLE_SCREEN_OFF_MUSIC:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_MUSICPLAYER_SUPPORT_SCREEN_OFF_MUSIC TRUE || return 1
    fi
    if [ "${ENABLE_DSP_VOLUME_MONITOR:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_AUDIO_SUPPORT_VOLUME_MONITOR DSP || return 1
    fi
    # --- Correcoes de chaves floating de Camera (v2.0.0) ---
    if [ "${ENABLE_CAM_PORTRAIT_VIDEO_4K_VDIS:-0}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_4K_PORTRAITVIDEO TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_VDIS_PORTRAITVIDEO TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_30FPS_ALL_PORTRAITVIDEO TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_CINEMATIC_PORTRAITVIDEO TRUE || return 1
    fi
    if [ "${ENABLE_CAM_PRO_RGB_CONVERSION:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_PRO_RGB_CONVERSION TRUE || return 1
    fi
    if [ "${ENABLE_CAM_ASSISTANT_EXTRAS:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_MOTIONPHOTO_SOUND_TIMING TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_MOTIONPHOTO_SOUND_TYPE TRUE || return 1
    fi
    if [ "${ENABLE_CAM_QOL_AND_HIGHRES:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_VDIS_ON_MOTIONPHOTO TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_CAMERA_SUPPORT_HYPERLAPSE_VDISONOFF TRUE || return 1
        _step_ff_append "$ff_out" SEC_FLOATING_FEATURE_CAMERA_DOCUMENTSCAN_SOLUTIONS OBJECT_REMOVAL || return 1
    fi
    # --- Novos desbloqueios de Sistema / Tela / Audio / Bateria / Game Booster (v2.0.0) ---
    if [ "${ENABLE_DISPLAY_VIVIDNESS_NIGHT_DIM:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_LCD_CONFIG_VIVIDNESS 1 || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_LCD_CONFIG_VIVIDPLUS 1 || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_LCD_CONFIG_NIGHT_DIM 1 || return 1
    fi
    if [ "${ENABLE_AUDIO_MICMODE_AND_VOIP:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_AUDIO_SUPPORT_MICMODE_QUICK_PANEL TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_AUDIO_SUPPORT_RECORDING_POPUP TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_AUDIO_SUPPORT_VOIP_SOUND_LOUDER TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_AUDIO_SUPPORT_ANTI_HOWLING TRUE || return 1
        _step_ff_append "$ff_out" SEC_FLOATING_FEATURE_AUDIO_CONFIG_SOUNDALIVE_VERSION voice_boost || return 1
    fi
    if [ "${ENABLE_PHOTO_HDR:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_MMFW_SUPPORT_PHOTOHDR TRUE || return 1
    fi
    if [ "${ENABLE_RELUMINO_OUTLINE:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_RELUMINO_EFFECT_FLAG TRUE || return 1
    fi
    if [ "${ENABLE_DEVICECARE_EXTRAS:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_ENHANCED_APP_LAUNCH_RESPONSIVENESS TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_CPU_LIMIT_DISABLE_PSM TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_BATTERY_SUPPORT_LONGLIFE_OPTION TRUE || return 1
    fi
    if [ "${ENABLE_BATTERY_HEALTH_MENU:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_BATTERY_SUPPORT_BSOH_SETTINGS TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_BATTERY_SUPPORT_SBP_INFO_SETTINGS TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SETTINGS_ENABLE_EU_BATTERY_REGULATORY TRUE || return 1
    fi
    if [ "${ENABLE_GAMEBOOSTER_EXTRAS:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_TOUCH_FAST_RESPONSE TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_GAMEBOOSTER_CRAFT_ROUTINE TRUE || return 1
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_AUTO_CONTROL_DEFAULT TRUE || return 1
    fi
    if [ "${ENABLE_ADAPTIVE_WIFI:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_WLAN_SUPPORT_ADAPTIVE_WIFI TRUE || return 1
    fi
    if [ "${ENABLE_AUTO_POWER_ON_OFF:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_SETTINGS_SUPPORT_AUTO_POWER_ON_OFF TRUE || return 1
    fi
    if [ "${ENABLE_GALLERY_BEST_FACE:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_GALLERY_CONFIG_BEST_FACE_MODE GPU || return 1
    fi
    if [ "${ENABLE_LOCKSCREEN_VIDEO_RANDOM:-1}" = "1" ]; then
        _step_ff_set "$ff_out" SEC_FLOATING_FEATURE_LOCKSCREEN_SUPPORT_VIDEO_PLAY_RANDOM_POSITION TRUE || return 1
    fi
    return 0
}

_set_prop_safe() {
    name="$1"
    val="$2"
    case "$name" in
        ro.*)
            log_msg "BLOQUEADO: $name e propriedade ro.* (proibida no perfil DFRoot)."
            return 1
            ;;
    esac
    if [ -n "$RESETPROP_BIN" ]; then
        "$RESETPROP_BIN" -n "$name" "$val" 2>/dev/null || "$RESETPROP_BIN" "$name" "$val" 2>/dev/null || "$SETPROP_BIN" "$name" "$val" 2>/dev/null || return 1
    else
        "$SETPROP_BIN" "$name" "$val" 2>/dev/null || return 1
    fi
    actual=$("$GETPROP_BIN" "$name" 2>/dev/null || true)
    if [ "$actual" != "$val" ]; then
        log_msg "ERRO: readback de $name falhou (esperado='$val', atual='$actual')"
        return 1
    fi
    log_msg "PROP_VERIFICADA: $name=$actual"
    _record_applied "PROP_OK" "prop" "$name=$actual"
    return 0
}

_clear_hdcp_prop() {
    if [ -n "$RESETPROP_BIN" ]; then
        "$RESETPROP_BIN" --delete wlan.wfd.hdcp 2>/dev/null || "$SETPROP_BIN" wlan.wfd.hdcp "" 2>/dev/null || true
    elif [ -n "$SETPROP_BIN" ]; then
        "$SETPROP_BIN" wlan.wfd.hdcp "" 2>/dev/null || true
    fi
}

apply_managed_props() {
    boot_now=$(current_boot_id)
    need_capture=1
    if [ -f "$PREV_PROPS_ENV" ]; then
        PREV_BOOT_ID=""
        PREV_WLAN_WFD_HDCP_SET=0
        PREV_WLAN_WFD_HDCP_VAL=""
        . "$PREV_PROPS_ENV"
        if [ -n "$boot_now" ] && [ "$PREV_BOOT_ID" = "$boot_now" ]; then
            need_capture=0
        elif [ -z "$boot_now" ] && [ -z "$PREV_BOOT_ID" ]; then
            need_capture=0
        fi
    fi

    # Snapshot associado ao boot_id atual
    if [ "$need_capture" -eq 1 ]; then
        prev_hdcp=$("$GETPROP_BIN" wlan.wfd.hdcp 2>/dev/null || true)
        {
            printf 'PREV_BOOT_ID="%s"\n' "$boot_now"
            if [ -n "$prev_hdcp" ]; then
                printf 'PREV_WLAN_WFD_HDCP_SET=1\n'
                printf 'PREV_WLAN_WFD_HDCP_VAL="%s"\n' "$prev_hdcp"
            else
                printf 'PREV_WLAN_WFD_HDCP_SET=0\n'
                printf 'PREV_WLAN_WFD_HDCP_VAL=""\n'
            fi
        } >"$PREV_PROPS_ENV" || return 1
    fi

    if [ "${ENABLE_SMARTVIEW_FIX:-1}" = "1" ]; then
        _set_prop_safe wlan.wfd.hdcp disable || return 1
    else
        revert_managed_props || return 1
    fi
    return 0
}

revert_managed_props() {
    boot_now=$(current_boot_id)
    [ -f "$PREV_PROPS_ENV" ] || {
        cur=$("$GETPROP_BIN" wlan.wfd.hdcp 2>/dev/null || true)
        if [ "$cur" = "disable" ]; then
            _clear_hdcp_prop
            _record_applied "PROP_REVERTIDA" "prop" "wlan.wfd.hdcp=cleared"
        fi
        return 0
    }

    PREV_BOOT_ID=""
    PREV_WLAN_WFD_HDCP_SET=0
    PREV_WLAN_WFD_HDCP_VAL=""
    . "$PREV_PROPS_ENV"

    if [ -n "$boot_now" ] && [ "$PREV_BOOT_ID" != "$boot_now" ]; then
        log_msg "AVISO: snapshot de props pertence a boot anterior (prev='$PREV_BOOT_ID' atual='$boot_now'); descartando snapshot obsoleto."
        cur=$("$GETPROP_BIN" wlan.wfd.hdcp 2>/dev/null || true)
        if [ "$cur" = "disable" ]; then
            _clear_hdcp_prop
            _record_applied "PROP_REVERTIDA" "prop" "wlan.wfd.hdcp=cleared"
        fi
        rm -f "$PREV_PROPS_ENV"
        return 0
    fi

    if [ "$PREV_WLAN_WFD_HDCP_SET" = "1" ] && [ -n "$PREV_WLAN_WFD_HDCP_VAL" ]; then
        _set_prop_safe wlan.wfd.hdcp "$PREV_WLAN_WFD_HDCP_VAL" || return 1
    else
        _clear_hdcp_prop
        actual=$("$GETPROP_BIN" wlan.wfd.hdcp 2>/dev/null || true)
        if [ -n "$actual" ]; then
            log_msg "AVISO: wlan.wfd.hdcp apos reversao='$actual'"
        else
            log_msg "PROP_REVERTIDA: wlan.wfd.hdcp removida"
        fi
    fi
    rm -f "$PREV_PROPS_ENV"
    return 0
}

cleanup_stale_generations() {
    active_gen="$1"
    for d in "$GENBASE"/gen-*; do
        [ -d "$d" ] || continue
        [ "$d" = "$active_gen" ] && continue
        # Nunca remove um diretorio que ainda possua qualquer arquivo referenciado no mountinfo
        in_use=$("$AWK_BIN" -v gname="${d##*/}" 'index($4, gname) > 0 { print 1; exit }' /proc/self/mountinfo 2>/dev/null || true)
        if [ -z "$in_use" ]; then
            rm -rf "$d" 2>/dev/null || true
        fi
    done
}

_bind_and_verify_one() {
    src="$1"
    dst="$2"
    tag="$3"

    "$MOUNT_BIN" -o bind "$src" "$dst" || {
        log_msg "ERRO: mount -o bind falhou: $src -> $dst"
        return 1
    }
    mnt_id=$(owned_mount_id "$src" "$dst" || true)
    if [ -z "$mnt_id" ]; then
        log_msg "ERRO: verificacao fdinfo/mountinfo falhou para $dst"
        "$UMOUNT_BIN" "$dst" 2>/dev/null || true
        return 1
    fi
    sha=$(file_sha256 "$src" || printf 'unknown')
    printf '%s|%s|%s\n' "$dst" "$src" "$mnt_id" >>"$MOUNTS_LIST"
    _record_applied "MONTADO_VERIFICADO" "$tag" "$dst (mnt_id=$mnt_id sha256=$sha)"
    log_msg "MONTADO_VERIFICADO: $dst <- $src (mnt_id=$mnt_id)"
    return 0
}

# Aplica patches no modo "all" (post-fs-data / pre-Zygote) ou "camera" (tardio/ctl.sh).
apply_patches_mode() {
    mode="${1:-all}"
    require_runtime_bins || return 1
    ts_tag=$("$DATE_BIN" '+%Y%m%d%H%M%S' 2>/dev/null || printf '0')
    gen_dir="$GENBASE/gen-${ts_tag}-$$"
    mkdir -p "$gen_dir" || return 1

    : >"$APPLIED_FILE"
    log_msg "=== Iniciando apply_patches_mode=$mode (gen=${gen_dir##*/}) ==="

    # Preserva mounts proprios fora do escopo do modo 'camera' se floating ja estiver montado?
    # Nao: no modo 'camera' nunca tocamos floating_feature.xml; no modo 'all' desmontamos apenas nossos mounts.
    if [ "$mode" = "all" ]; then
        unmount_owned_targets || { rm -rf "$gen_dir"; return 1; }
    else
        # Modo camera: desmonta apenas mounts proprios de camera e singletake
        for t in "$ST_TARGET" "$CF_TARGET"; do
            if is_own_module_mount "$t"; then
                "$UMOUNT_BIN" "$t" 2>/dev/null || {
                    log_msg "ERRO: falha ao desmontar $t no modo camera"
                    rm -rf "$gen_dir"
                    return 1
                }
            fi
        done
    fi

    FF_CHANGED=0; FF_STOCK=0
    CF_CHANGED=0; CF_STOCK=0
    ST_CHANGED=0; ST_STOCK=0

    cf_out="$gen_dir/camera-feature.xml"
    st_out="$gen_dir/service-feature.xml"
    ff_out="$gen_dir/floating_feature.xml"

    mount_cf=0; mount_st=0; mount_ff=0

    # 1. Prepara e valida Camera XML
    prepare_clean_stock_copy "$CF_TARGET" "$cf_out" || { rm -rf "$gen_dir"; return 1; }
    apply_camera_xml_rules "$cf_out" || { rm -rf "$gen_dir"; return 1; }
    if [ "$CF_CHANGED" -gt 0 ]; then
        finalize_and_verify_file "$CF_TARGET" "$cf_out" "resources" 10 || { rm -rf "$gen_dir"; return 1; }
        mount_cf=1
    else
        rm -f "$cf_out"
        _record_applied "SEM_MUDANCAS" "camera" "$CF_TARGET"
    fi

    # 2. Prepara e valida SingleTake XML (somente se alguma flag solicitar mudanca)
    prepare_clean_stock_copy "$ST_TARGET" "$st_out" || { rm -rf "$gen_dir"; return 1; }
    apply_singletake_xml_rules "$st_out" || { rm -rf "$gen_dir"; return 1; }
    if [ "$ST_CHANGED" -gt 0 ]; then
        finalize_and_verify_file "$ST_TARGET" "$st_out" "resources" 5 || { rm -rf "$gen_dir"; return 1; }
        mount_st=1
    else
        rm -f "$st_out"
        _record_applied "SEM_MUDANCAS" "singletake" "$ST_TARGET"
    fi

    # 3. Prepara e valida Floating Feature XML (apenas no modo all)
    if [ "$mode" = "all" ]; then
        prepare_clean_stock_copy "$FF_TARGET" "$ff_out" || { rm -rf "$gen_dir"; return 1; }
        apply_floating_xml_rules "$ff_out" || { rm -rf "$gen_dir"; return 1; }
        if [ "$FF_CHANGED" -gt 0 ]; then
            finalize_and_verify_file "$FF_TARGET" "$ff_out" "SecFloatingFeatureSet" 20 || { rm -rf "$gen_dir"; return 1; }
            mount_ff=1
        else
            rm -f "$ff_out"
            _record_applied "SEM_MUDANCAS" "floating" "$FF_TARGET"
        fi
    fi

    # 4. Bind-mount com rollback em ordem inversa em caso de erro
    mounted_now=""
    if [ "$mode" = "all" ]; then
        : >"$MOUNTS_LIST"
    elif [ -f "$MOUNTS_LIST" ]; then
        "$AWK_BIN" -F'|' -v cf="$CF_TARGET" -v st="$ST_TARGET" \
            '$1 != cf && $1 != st { print }' "$MOUNTS_LIST" >"${MOUNTS_LIST}.tmp.$$" 2>/dev/null && \
            mv -f "${MOUNTS_LIST}.tmp.$$" "$MOUNTS_LIST" || rm -f "${MOUNTS_LIST}.tmp.$$"
    fi

    _rollback_batch() {
        old_ifs="$IFS"
        IFS='
'
        for r in $mounted_now; do
            [ -n "$r" ] && "$UMOUNT_BIN" "$r" 2>/dev/null || true
        done
        IFS="$old_ifs"
        if [ "$mode" = "all" ]; then
            rm -f "$MOUNTS_LIST"
        elif [ -f "$MOUNTS_LIST" ]; then
            "$AWK_BIN" -F'|' -v cf="$CF_TARGET" -v st="$ST_TARGET" \
                '$1 != cf && $1 != st { print }' "$MOUNTS_LIST" >"${MOUNTS_LIST}.tmp.$$" 2>/dev/null && \
                mv -f "${MOUNTS_LIST}.tmp.$$" "$MOUNTS_LIST" || rm -f "${MOUNTS_LIST}.tmp.$$"
        fi
        rm -rf "$gen_dir"
    }

    if [ "$mount_ff" -eq 1 ]; then
        if _bind_and_verify_one "$ff_out" "$FF_TARGET" "floating"; then
            mounted_now="$FF_TARGET
$mounted_now"
        else
            _rollback_batch
            return 1
        fi
    fi

    if [ "$mount_cf" -eq 1 ]; then
        if _bind_and_verify_one "$cf_out" "$CF_TARGET" "camera"; then
            mounted_now="$CF_TARGET
$mounted_now"
        else
            _rollback_batch
            return 1
        fi
    fi

    if [ "$mount_st" -eq 1 ]; then
        if _bind_and_verify_one "$st_out" "$ST_TARGET" "singletake"; then
            mounted_now="$ST_TARGET
$mounted_now"
        else
            _rollback_batch
            return 1
        fi
    fi

    # Se nada montou neste gen_dir, remove gen_dir vazio
    if [ "$mount_ff" -eq 0 ] && [ "$mount_cf" -eq 0 ] && [ "$mount_st" -eq 0 ]; then
        rmdir "$gen_dir" 2>/dev/null || true
    fi

    # 5. Aplica/reverte propriedades runtime gerenciadas
    apply_managed_props || log_msg "AVISO: falha ao aplicar propriedades runtime gerenciadas."

    cleanup_stale_generations "$gen_dir"

    {
        printf 'BOOT_ID=%s\n' "$(current_boot_id)"
        printf 'MODE=%s\n' "$mode"
        printf 'GEN_DIR=%s\n' "$gen_dir"
        printf 'CF_CHANGED=%s\nCF_STOCK=%s\n' "$CF_CHANGED" "$CF_STOCK"
        printf 'ST_CHANGED=%s\nST_STOCK=%s\n' "$ST_CHANGED" "$ST_STOCK"
        printf 'FF_CHANGED=%s\nFF_STOCK=%s\n' "$FF_CHANGED" "$FF_STOCK"
    } >"$LAST_RUN_ENV"

    log_msg "=== Concluido mode=$mode (CF:$CF_CHANGED ST:$ST_CHANGED FF:$FF_CHANGED) ==="
    return 0
}
