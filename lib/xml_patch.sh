#!/system/bin/sh
# =============================================================================
# Biblioteca de patch cirurgico de XML por chave (POSIX sh + awk portavel)
# =============================================================================
# Contrato de retorno das funcoes de patch (xml_ff_*, xml_cf_*):
#   0 -> XML modificado (ALTERADO)
#   2 -> XML nao modificado: valor/token ja estava presente (JA_NO_STOCK/idempotente)
#        ou chave ausente em operacao apenas-se-existir
#   1 -> Erro (bloqueado pela denylist, argumento invalido, XML corrompido ou I/O)
# =============================================================================

AWK_BIN="${AWK_BIN:-awk}"

_xml_log() {
    if command -v log_msg >/dev/null 2>&1; then
        log_msg "$*"
    else
        printf '%s\n' "$*"
    fi
}

_xml_is_safe_ident() {
    case "$1" in
        ''|*[!A-Za-z0-9_-]*) return 1 ;;
        *) return 0 ;;
    esac
}

_xml_is_safe_val() {
    case "$1" in
        *'<'*|*'>'*|*'&'*|*'"'*) return 1 ;;
        *) return 0 ;;
    esac
}

# Recusa chaves conhecidamente destrutivas, removidas no One UI 8 ou sem hardware no M53.
xml_is_blocked_key() {
    case "$1" in
        SEC_FLOATING_FEATURE_COMMON_SUPPORT_KNOX_DESKTOP) return 0 ;;
        SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_3D_SURFACE_TRANSITION_FLAG) return 0 ;;
        SEC_FLOATING_FEATURE_CAMERA_CONFIG_VENDOR_LIB_INFO) return 0 ;;
        SUPPORT_BACK_TELE_PRO) return 0 ;;
        SEC_FLOATING_FEATURE_LCD_CONFIG_HFR_*) return 0 ;;
        SEC_FLOATING_FEATURE_BATTERY_SUPPORT_WIRELESS_*) return 0 ;;
        *SPEN*|*_BLE_SPEN*|SEC_FLOATING_FEATURE_SIP_SUPPORT_DIRECT_WRITING_ENABLE) return 0 ;;
        # Exclusoes mantidas por auditoria One UI 8 / DFRoot M536BXXSFGZE2
        *DYN_RESOLUTION_CONTROL*) return 0 ;;
        SEC_FLOATING_FEATURE_BATTERY_SUPPORT_PASS_THROUGH|*PASS_THROUGH*) return 0 ;;
        SEC_FLOATING_FEATURE_COMMON_SUPPORT_EVS) return 0 ;;
        SEC_FLOATING_FEATURE_MMFW_SUPPORT_HW_HDR) return 0 ;;
        SEC_FLOATING_FEATURE_WIFI_SUPPORT_ADPS|WIFI_SUPPORT_ADPS) return 0 ;;
        SEC_FLOATING_FEATURE_COMMON_SUPPORT_HDR_EFFECT|COMMON_SUPPORT_HDR_EFFECT) return 0 ;;
        SEC_FLOATING_FEATURE_AUDIO_SUPPORT_VOIP_VIA_SMART_MONITOR) return 0 ;;
        SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_WALLPAPER_STYLE) return 0 ;;
        SEC_FLOATING_FEATURE_WEATHER_SUPPORT_DETAIL_CITY_VIEW) return 0 ;;
        *CONTROLLING_WATCH*) return 0 ;;
        SUPPORT_REVIEW) return 0 ;;
        SUPPORT_CAMERA_DEBUG_INFO) return 0 ;;
        SUPPORT_HDR_RICH_TONE_MENU) return 0 ;;
        SUPPORT_3HDR_RECORDING) return 0 ;;
        SUPPORT_STAR_BURST) return 0 ;;
        SUPPORT_HYPER_LAPSE_RECORDING_MOTION_SPEED_64X) return 0 ;;
        # Crash em modo 108MP na Camera Samsung (ZoomPresenter minZoomLevel=1000, maxZoomLevel=1000)
        SUPPORT_SUPER_LARGE_RESOLUTION_ZOOM) return 0 ;;
        # Crash no Retrato na Camera Samsung (tenta abrir CameraId 21 BACK_TELE_DUAL_PORTRAIT inexistente no M53)
        SUPPORT_LIVE_FOCUS_LENS_TYPE_CHANGE|SUPPORT_LIVE_FOCUS_BACK_CAMERA_ANGLE_CHANGE_BY_ZOOM) return 0 ;;
        # Crash nativo SIGSEGV em SingleTakeService (EngineSalientSmartCrop.i chama deinitSalientSmartCrop sem checar this.b -> double-free/UAF em libengine_salient_smartCrop-jni.so)
        ENABLE_SINGLE_TAKE_LITE) return 0 ;;
        *) return 1 ;;
    esac
}

# Atualiza ou insere <KEY>VALUE</KEY> em floating_feature.xml.
# - Preserva BOM UTF-8 na primeira linha e comentarios (<!-- ... -->).
# - Atualiza a primeira ocorrencia ativa e remove duplicatas subsequentes.
# - Se ja possuir exatamente VALUE e nao houver duplicatas, preserva bytes e retorna 2.
xml_ff_set() {
    target_file="$1"
    key="$2"
    val="$3"

    _xml_is_safe_ident "$key" || { _xml_log "Chave XML invalida: $key"; return 1; }
    _xml_is_safe_val "$val" || { _xml_log "Valor XML inseguro para $key"; return 1; }

    if xml_is_blocked_key "$key"; then
        _xml_log "BLOQUEADO pela denylist de seguranca: $key"
        return 1
    fi
    [ -f "$target_file" ] || { _xml_log "Arquivo ausente: $target_file"; return 1; }

    tmp_file="${target_file}.tmp.$$"
    rc=0
    "$AWK_BIN" -v key="$key" -v val="$val" '
    function trailing_opens_comment(txt,    rem, c_open, c_close) {
        rem = txt
        while (1) {
            c_open = index(rem, "<!--")
            if (c_open == 0) return 0
            rem = substr(rem, c_open + 4)
            c_close = index(rem, "-->")
            if (c_close == 0) return 1
            rem = substr(rem, c_close + 3)
        }
    }
    BEGIN {
        open_tag = "<" key ">"
        close_tag = "</" key ">"
        sc_pat = "^<" key "[ \t]*/>"
        found = 0
        changed = 0
        seen_end = 0
        in_comment = 0
    }
    {
        line = $0
        stripped = line
        gsub(/^[ \t\r]+/, "", stripped)
        gsub(/\r$/, "", stripped)

        if (in_comment) {
            print line
            p_ce = index(line, "-->")
            if (p_ce > 0) {
                in_comment = trailing_opens_comment(substr(line, p_ce + 3))
            }
            next
        }
        if (index(stripped, "<!--") == 1) {
            print line
            in_comment = trailing_opens_comment(line)
            next
        }

        if (stripped ~ sc_pat) {
            p_start = index(line, "<" key)
            prefix = substr(line, 1, p_start - 1)
            rest = substr(line, p_start)
            p_sc = index(rest, "/>")
            suffix = substr(rest, p_sc + 2)
            if (!found) {
                print prefix open_tag val close_tag suffix
                found = 1
                changed = 1
            } else {
                changed = 1
            }
            if (trailing_opens_comment(suffix)) in_comment = 1
            next
        }

        if (index(stripped, open_tag) == 1 && index(stripped, close_tag) > 0) {
            p_open = index(line, open_tag)
            p_close = index(line, close_tag)
            if (p_close >= p_open + length(open_tag)) {
                prefix = substr(line, 1, p_open - 1)
                cur = substr(line, p_open + length(open_tag), p_close - (p_open + length(open_tag)))
                suffix = substr(line, p_close + length(close_tag))
                gsub(/\r$/, "", cur)
                if (!found) {
                    if (cur == val) {
                        print line
                    } else {
                        print prefix open_tag val close_tag suffix
                        changed = 1
                    }
                    found = 1
                } else {
                    changed = 1
                }
                if (trailing_opens_comment(suffix)) in_comment = 1
                next
            }
        }

        if (index(stripped, "</SecFloatingFeatureSet>") > 0) {
            seen_end = 1
            if (!found) {
                print "    " open_tag val close_tag
                found = 1
                changed = 1
            }
            print line
            next
        }

        print line
    }
    END {
        if (!seen_end || in_comment) exit 4
        if (changed) exit 0
        exit 2
    }
    ' "$target_file" >"$tmp_file" || rc=$?

    if [ "$rc" -eq 0 ] && [ -s "$tmp_file" ]; then
        if mv -f "$tmp_file" "$target_file"; then
            return 0
        fi
    fi
    rm -f "$tmp_file"
    if [ "$rc" -eq 2 ]; then
        return 2
    fi
    _xml_log "ERRO ao aplicar xml_ff_set para $key (rc=$rc)"
    return 1
}

# Anexa um token separado por virgula em <KEY>...</KEY> no floating_feature.xml
# SOMENTE se a chave ja existir no arquivo stock (preserva prefixos como aodversion=7).
# Trata chave vazia (<KEY></KEY> ou <KEY/>), remove duplicatas e preserva comentarios inline.
xml_ff_append_token() {
    target_file="$1"
    key="$2"
    token="$3"

    _xml_is_safe_ident "$key" || { _xml_log "Chave XML invalida: $key"; return 1; }
    _xml_is_safe_val "$token" || { _xml_log "Token inseguro para $key"; return 1; }

    if xml_is_blocked_key "$key"; then
        _xml_log "BLOQUEADO pela denylist de seguranca: $key"
        return 1
    fi
    [ -f "$target_file" ] || { _xml_log "Arquivo ausente: $target_file"; return 1; }

    tmp_file="${target_file}.tmp.$$"
    rc=0
    "$AWK_BIN" -v key="$key" -v token="$token" '
    function trailing_opens_comment(txt,    rem, c_open, c_close) {
        rem = txt
        while (1) {
            c_open = index(rem, "<!--")
            if (c_open == 0) return 0
            rem = substr(rem, c_open + 4)
            c_close = index(rem, "-->")
            if (c_close == 0) return 1
            rem = substr(rem, c_close + 3)
        }
    }
    BEGIN {
        open_tag = "<" key ">"
        close_tag = "</" key ">"
        sc_pat = "^<" key "[ \t]*/>"
        updated = 0
        changed = 0
        seen_end = 0
        in_comment = 0
    }
    {
        line = $0
        stripped = line
        gsub(/^[ \t\r]+/, "", stripped)
        gsub(/\r$/, "", stripped)

        if (in_comment) {
            print line
            p_ce = index(line, "-->")
            if (p_ce > 0) {
                in_comment = trailing_opens_comment(substr(line, p_ce + 3))
            }
            next
        }
        if (index(stripped, "<!--") == 1) {
            print line
            in_comment = trailing_opens_comment(line)
            next
        }

        if (stripped ~ sc_pat) {
            p_start = index(line, "<" key)
            prefix = substr(line, 1, p_start - 1)
            rest = substr(line, p_start)
            p_sc = index(rest, "/>")
            suffix = substr(rest, p_sc + 2)
            if (!updated) {
                print prefix open_tag token close_tag suffix
                updated = 1
                changed = 1
            } else {
                changed = 1
            }
            if (trailing_opens_comment(suffix)) in_comment = 1
            next
        }

        if (index(stripped, open_tag) == 1 && index(stripped, close_tag) > 0) {
            p_open = index(line, open_tag)
            p_close = index(line, close_tag)
            if (p_close >= p_open + length(open_tag)) {
                prefix = substr(line, 1, p_open - 1)
                cur = substr(line, p_open + length(open_tag), p_close - (p_open + length(open_tag)))
                suffix = substr(line, p_close + length(close_tag))
                gsub(/\r$/, "", cur)
                if (!updated) {
                    trim_cur = cur
                    gsub(/^[ \t]+|[ \t]+$/, "", trim_cur)
                    if (trim_cur == "") {
                        print prefix open_tag token close_tag suffix
                        changed = 1
                    } else {
                        n = split(cur, parts, ",")
                        has = 0
                        for (i = 1; i <= n; i++) {
                            p = parts[i]
                            gsub(/^[ \t]+|[ \t]+$/, "", p)
                            if (p == token) { has = 1; break }
                        }
                        if (!has) {
                            print prefix open_tag cur "," token close_tag suffix
                            changed = 1
                        } else {
                            print line
                        }
                    }
                    updated = 1
                } else {
                    # Remove duplicata subsequente
                    changed = 1
                }
                if (trailing_opens_comment(suffix)) in_comment = 1
                next
            }
        }

        if (index(stripped, "</SecFloatingFeatureSet>") > 0) {
            seen_end = 1
        }
        print line
    }
    END {
        if (!seen_end || in_comment) exit 4
        if (!updated) exit 3
        if (changed) exit 0
        exit 2
    }
    ' "$target_file" >"$tmp_file" || rc=$?

    if [ "$rc" -eq 0 ] && [ -s "$tmp_file" ]; then
        if mv -f "$tmp_file" "$target_file"; then
            return 0
        fi
    fi
    rm -f "$tmp_file"
    if [ "$rc" -eq 2 ]; then
        return 2
    fi
    if [ "$rc" -eq 3 ]; then
        _xml_log "Aviso: chave $key ausente no stock; token $token nao foi inserido."
        return 2
    fi
    _xml_log "ERRO ao aplicar xml_ff_append_token para $key (rc=$rc)"
    return 1
}

# Atualiza value="..." em <local name="NAME" .../> (camera-feature.xml / service-feature.xml)
xml_cf_set_value() {
    xml_cf_set_attr "$1" "$2" "value" "$3" "1"
}

# Atualiza um atributo especifico em <local name="NAME" .../>.
# Se allow_insert=1 e a chave nao existir, insere <local name="NAME" attr="val"/>.
# Se allow_insert=0 e a chave nao existir, preserva XML e retorna 2.
xml_cf_set_attr() {
    target_file="$1"
    key="$2"
    attr="$3"
    val="$4"
    allow_insert="${5:-0}"

    _xml_is_safe_ident "$key" || { _xml_log "Chave local invalida: $key"; return 1; }
    _xml_is_safe_ident "$attr" || { _xml_log "Atributo invalido: $attr"; return 1; }
    _xml_is_safe_val "$val" || { _xml_log "Valor XML inseguro para $key/$attr"; return 1; }

    if xml_is_blocked_key "$key"; then
        _xml_log "BLOQUEADO pela denylist de seguranca: $key"
        return 1
    fi
    [ -f "$target_file" ] || { _xml_log "Arquivo ausente: $target_file"; return 1; }

    tmp_file="${target_file}.tmp.$$"
    rc=0
    "$AWK_BIN" -v key="$key" -v attr="$attr" -v val="$val" -v allow_ins="$allow_insert" '
    function trailing_opens_comment(txt,    rem, c_open, c_close) {
        rem = txt
        while (1) {
            c_open = index(rem, "<!--")
            if (c_open == 0) return 0
            rem = substr(rem, c_open + 4)
            c_close = index(rem, "-->")
            if (c_close == 0) return 1
            rem = substr(rem, c_close + 3)
        }
    }
    function process_tag(raw_tag,    gt, tag_part, trailing, check, m, lead_ws, q1, cur_val, pre, post, before_close, close_seq, new_tp) {
        gt = index(raw_tag, ">")
        if (gt == 0) {
            print raw_tag
            return
        }
        tag_part = substr(raw_tag, 1, gt)
        trailing = substr(raw_tag, gt + 1)
        if (trailing_opens_comment(trailing)) {
            in_comment = 1
        }

        check = tag_part
        gsub(/[\r\n\t]+/, " ", check)
        if (index(check, " name=\"" key "\"") == 0) {
            print raw_tag
            return
        }
        if (found) {
            # Remove duplicata subsequente do mesmo <local name="KEY" .../>
            changed = 1
            return
        }
        found = 1

        if (match(tag_part, "[ \t\n]" attr "=\"[^\"]*\"")) {
            m = substr(tag_part, RSTART, RLENGTH)
            lead_ws = substr(m, 1, 1)
            q1 = index(m, "\"")
            cur_val = substr(m, q1 + 1, length(m) - q1 - 1)
            if (cur_val == val) {
                print raw_tag
                return
            }
            pre = substr(tag_part, 1, RSTART - 1)
            post = substr(tag_part, RSTART + RLENGTH)
            print pre lead_ws attr "=\"" val "\"" post trailing
            changed = 1
        } else {
            if (match(tag_part, /[ \t]*\/>$/)) {
                before_close = substr(tag_part, 1, RSTART - 1)
                close_seq = substr(tag_part, RSTART)
                print before_close " " attr "=\"" val "\"" close_seq trailing
            } else {
                new_tp = tag_part
                sub(/>$/, " " attr "=\"" val "\">", new_tp)
                print new_tp trailing
            }
            changed = 1
        }
    }
    BEGIN {
        found = 0
        changed = 0
        seen_end = 0
        in_comment = 0
        in_tag = 0
        tag_buf = ""
    }
    {
        line = $0
        stripped = line
        gsub(/^[ \t\r]+/, "", stripped)
        gsub(/\r$/, "", stripped)

        if (in_tag) {
            tag_buf = tag_buf "\n" line
            if (index(line, ">") > 0) {
                in_tag = 0
                process_tag(tag_buf)
                tag_buf = ""
            }
            next
        }

        if (in_comment) {
            print line
            p_ce = index(line, "-->")
            if (p_ce > 0) {
                in_comment = trailing_opens_comment(substr(line, p_ce + 3))
            }
            next
        }

        if (index(stripped, "<!--") == 1) {
            print line
            in_comment = trailing_opens_comment(line)
            next
        }

        if (index(stripped, "<local ") == 1 || stripped == "<local") {
            if (index(line, ">") > 0) {
                process_tag(line)
            } else {
                in_tag = 1
                tag_buf = line
            }
            next
        }

        if (index(stripped, "</resources>") > 0) {
            seen_end = 1
            if (!found && allow_ins == "1") {
                print "    <local name=\"" key "\" " attr "=\"" val "\" />"
                found = 1
                changed = 1
            }
            print line
            next
        }

        print line
    }
    END {
        if (in_tag || in_comment || !seen_end) exit 4
        if (!found && allow_ins != "1") exit 3
        if (changed) exit 0
        exit 2
    }
    ' "$target_file" >"$tmp_file" || rc=$?

    if [ "$rc" -eq 0 ] && [ -s "$tmp_file" ]; then
        if mv -f "$tmp_file" "$target_file"; then
            return 0
        fi
    fi
    rm -f "$tmp_file"
    if [ "$rc" -eq 2 ]; then
        return 2
    fi
    if [ "$rc" -eq 3 ]; then
        _xml_log "Aviso: tag <local name=\"$key\"> ausente no stock; atributo $attr nao alterado."
        return 2
    fi
    _xml_log "ERRO ao aplicar xml_cf_set_attr para $key/$attr (rc=$rc)"
    return 1
}

# Valida estrutura basica do XML gerado antes de aceitar ou montar (compativel com BOM UTF-8).
# Aceita $2 como nome do root (ex: SecFloatingFeatureSet / resources) ou tag de fechamento (</resources>).
xml_validate() {
    target_file="$1"
    root_arg="$2"
    min_lines="${3:-5}"

    [ -s "$target_file" ] || return 1

    root_name="$root_arg"
    root_name="${root_name#</}"
    root_name="${root_name#<}"
    root_name="${root_name%>}"
    [ -n "$root_name" ] || return 1

    "$AWK_BIN" -v root="$root_name" -v min_lines="$min_lines" '
    function ltrim(s) { gsub(/^[ \t\r]+/, "", s); return s }
    function trailing_opens_comment(txt,    rem, c_open, c_close) {
        rem = txt
        while (1) {
            c_open = index(rem, "<!--")
            if (c_open == 0) return 0
            rem = substr(rem, c_open + 4)
            c_close = index(rem, "-->")
            if (c_close == 0) return 1
            rem = substr(rem, c_close + 3)
        }
    }
    function check_local_tag(buf,    gt, tag_only, trailing, tmp_q, dq, scrubbed, tmp_sq, sqc) {
        gt = index(buf, ">")
        if (gt <= 0) { bad = 1; return }
        tag_only = substr(buf, 1, gt)
        trailing = substr(buf, gt + 1)

        # Exige aspas duplas pareadas em tag_only
        tmp_q = tag_only
        dq = gsub(/"/, "\"", tmp_q)
        if ((dq % 2) != 0) { bad = 1; return }

        # Remove literais com aspas duplas antes de validar aspas simples e atributos sem aspas
        scrubbed = tag_only
        gsub(/"[^"]*"/, "\"\"", scrubbed)

        tmp_sq = scrubbed
        sqc = gsub(sq, sq, tmp_sq)
        if ((sqc % 2) != 0) { bad = 1; return }
        gsub(sq "[^" sq "]*" sq, sq sq, scrubbed)

        gsub(/=""/, "", scrubbed)
        gsub("=" sq sq, "", scrubbed)
        if (index(scrubbed, "=") > 0) { bad = 1; return }

        if (!(tag_only ~ /\/>$/ || index(trailing, "</local>") > 0)) {
            bad = 1
            return
        }
        if (trailing_opens_comment(trailing)) {
            in_comment = 1
        }
    }
    BEGIN {
        sq = sprintf("%c", 39)
        decl_count = 0
        root_open = 0
        root_close = 0
        in_comment = 0
        in_local = 0
        local_buf = ""
        first_seen = 0
        bad = 0
    }
    {
        line = $0
        gsub(/\r$/, "", line)
        s = ltrim(line)
        if (!first_seen && s != "") {
            first_seen = 1
            # Aceita declaracao XML no byte 1 ou apos BOM UTF-8 de 3 bytes
            p = index(s, "<?xml")
            if (p < 1 || p > 4) { bad = 1 }
        }

        if (in_comment) {
            p_ce = index(s, "-->")
            if (p_ce > 0) {
                in_comment = trailing_opens_comment(substr(s, p_ce + 3))
            }
            next
        }
        if (in_local) {
            if (index(s, "<local ") == 1 || s == "<local" || index(s, "</" root ">") > 0) {
                bad = 1
                in_local = 0
                local_buf = ""
                next
            }
            local_buf = local_buf "\n" s
            if (index(s, ">") > 0) {
                check_local_tag(local_buf)
                in_local = 0
                local_buf = ""
            }
            next
        }
        if (index(s, "<!--") == 1) {
            in_comment = trailing_opens_comment(s)
            next
        }
        if (s == "") next

        if (index(s, "<?xml") > 0) {
            decl_count++
            if (tolower(s) ~ ("encoding=[\"" sq "]utf-16")) {
                bad = 1
            }
        }

        if (index(s, "<" root ">") == 1 || index(s, "<" root " ") == 1) {
            root_open++
        }
        if (index(s, "</" root ">") > 0) {
            root_close++
        }

        if (root == "SecFloatingFeatureSet" && index(s, "<SEC_FLOATING_FEATURE_") == 1) {
            gt = index(s, ">")
            if (gt <= 2) {
                bad = 1
            } else {
                tag = substr(s, 2, gt - 2)
                sub(/[ \t].*$/, "", tag)
                t_tag = substr(s, 1, gt)
                t_suf = substr(s, gt + 1)
                if (t_tag ~ /\/>$/) {
                    # tag auto-fechada valida
                } else if (index(s, "</" tag ">") == 0) {
                    bad = 1
                }
                if (trailing_opens_comment(t_suf)) {
                    in_comment = 1
                }
            }
        }

        if (root == "resources" && (index(s, "<local ") == 1 || s == "<local")) {
            if (index(s, ">") > 0) {
                check_local_tag(s)
            } else {
                in_local = 1
                local_buf = s
            }
        }
    }
    END {
        if (bad || decl_count != 1 || root_open != 1 || root_close != 1 || in_comment || in_local || NR < min_lines) {
            exit 1
        }
        exit 0
    }
    ' "$target_file" || return 1

    return 0
}
