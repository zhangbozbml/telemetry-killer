#!/system/bin/sh
# ============================================================================
#  Telemetry Killer - 公共函数库
# ============================================================================

# TK_ROOT 解析：脚本直接执行时取自身目录；被 source 时 $0 是 shell 名，
# 需要调用方预先设置 TK_ROOT，或回退到模块标准路径。
if [ -n "$TK_ROOT" ] && [ -f "$TK_ROOT/config.sh" ]; then
    :   # 调用方已指定且有效
elif [ -f "${0%/*}/config.sh" ] && [ "${0%/*}" != "sh" ] && [ "${0%/*}" != "$0" ]; then
    TK_ROOT=${0%/*}
elif [ -f /data/adb/modules/telemetry_killer/config.sh ]; then
    TK_ROOT=/data/adb/modules/telemetry_killer
elif [ -f /data/adb/modules_update/telemetry_killer/config.sh ]; then
    TK_ROOT=/data/adb/modules_update/telemetry_killer
else
    TK_ROOT=/data/adb/modules/telemetry_killer
fi
CFG="$TK_ROOT/config.sh"
[ -f "$CFG" ] && . "$CFG"

# 统一日志：追加一行到日志文件（带时间戳），同时受 LOG_MAX_LINES 限制
tk_log() {
    [ -z "$LOG_FILE" ] && return
    printf '[%s] %s\n' "$(date '+%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE" 2>/dev/null
    # 超长时：旧内容归档到 .1（保留上一轮完整记录，便于回溯开机过程），当前只留尾部
    lines=$(wc -l < "$LOG_FILE" 2>/dev/null)
    if [ -n "$lines" ] && [ "$lines" -gt "${LOG_MAX_LINES:-400}" ]; then
        tail -n "${LOG_MAX_LINES:-400}" "$LOG_FILE" > "$LOG_FILE.tmp" 2>/dev/null
        # 把被截掉的头部存成归档（只在首次截断时保留，避免反复覆盖掉更早的）
        if [ ! -f "$LOG_FILE.1" ]; then
            keep="${LOG_MAX_LINES:-400}"
            headn=$((lines - keep))
            [ "$headn" -gt 0 ] && head -n "$headn" "$LOG_FILE" > "$LOG_FILE.1" 2>/dev/null
        fi
        mv "$LOG_FILE.tmp" "$LOG_FILE" 2>/dev/null
    fi
}

# ============================================================================
#  预检测：执行任何防护层之前的风险扫描
#  返回 0 = 安全可继续；1 = 高危，必须拦截
#  结果写入 $PRECHECK_LOG，并推送到状态栏
# ============================================================================

# 受保护包白名单：这些包永远不允许禁用（禁了会 bootloop / 丢 OTA / 丢网络）
TK_PROTECTED="
com.android.systemui
com.android.settings
com.google.android.gms
com.google.android.gsf
com.android.vending
com.google.android.permissioncontroller
com.oplus.ota
com.oplus.romupdate
com.oplus.upgradeguide
com.android.phone
com.android.server.telecom
com.oplus.launcher
com.oplus.safecenter
"

tk_precheck() {
    local mode="${PRECHECK_MODE:-strict}"
    local report="$PRECHECK_LOG"
    local blocked=0 warned=0 checked=0

    : > "$report" 2>/dev/null || report=/dev/null
    {
        echo "===== Telemetry Killer 预检测 $(date '+%m-%d %H:%M:%S') ====="
        echo "模式: $mode"
        echo "环境: $(id 2>/dev/null) | $(getprop ro.product.model 2>/dev/null) | $(getprop ro.build.version.release 2>/dev/null)"
        echo ""
    } >> "$report"

    # --- 1) 环境自检：必须有 root + pm + iptables + settings ---
    {
        echo "--- [1/5] 环境自检 ---"
    } >> "$report"
    checked=$((checked+1))
    [ "$(id -u 2>/dev/null)" = "0" ] || {
        echo "  [BLOCK] 非 root 环境，pm disable / iptables 不可用" >> "$report"; blocked=$((blocked+1));
    }
    for cmd in pm iptables settings cmd; do
        checked=$((checked+1))
        if command -v "$cmd" >/dev/null 2>&1; then
            echo "  [OK] $cmd 可用" >> "$report"
        else
            echo "  [BLOCK] 缺少命令 $cmd" >> "$report"; blocked=$((blocked+1))
        fi
    done
    # 检查模块目录可写（第三层 hosts 覆盖需要写 module/system/etc/hosts）
    checked=$((checked+1))
    if mkdir -p "$TK_ROOT/system/etc" 2>/dev/null && touch "$TK_ROOT/.wtest" 2>/dev/null; then
        rm -f "$TK_ROOT/.wtest" 2>/dev/null
        echo "  [OK] 模块目录可写（hosts 覆盖可用）" >> "$report"
    else
        echo "  [WARN] 模块目录不可写，第三层 hosts 可能无法生成" >> "$report"; warned=$((warned+1))
    fi

    # --- 2) 动态 UID 检测：按包名解析当前 UID，旧配置 UID 仅作为历史提示 ---
    {
        echo ""
        echo "--- [2/5] 动态 UID 检测（按当前系统实际值解析）---"
    } >> "$report"
    for entry in $UID_BLOCK_TARGETS; do
        pkg="${entry%:*}"
        cur=$(tk_resolve_pkg_uid "$pkg" 2>/dev/null)
        if [ -n "$cur" ]; then
            echo "  [OK] $pkg -> uid=$cur（动态解析且为独立应用 UID）" >> "$report"
        else
            echo "  [SAFE-SKIP] $pkg 未安装或 UID 不满足独立应用条件，不加入网络拦截" >> "$report"
        fi
    done

    # --- 3) 系统 UID 保护：仅允许独立应用 UID 进入 owner 规则 ---
    {
        echo ""
        echo "--- [3/5] 系统/共享 UID 保护 ---"
    } >> "$report"
    echo "  [OK] 动态解析器仅接受 >=10000 且唯一映射的 UID；系统及共享 UID 自动跳过" >> "$report"

    # --- 4) 保护名单检测：禁包列表不得命中系统核心包 ---
    {
        echo ""
        echo "--- [4/5] 保护名单检测（防 bootloop / 丢 OTA）---"
    } >> "$report"
    for p in $DISABLE_SAFE $DISABLE_AGGRESSIVE; do
        checked=$((checked+1))
        for prot in $TK_PROTECTED; do
            if [ "$p" = "$prot" ]; then
                echo "  [BLOCK] 禁用列表含受保护包 $p（禁用会导致系统异常）" >> "$report"
                blocked=$((blocked+1))
            fi
        done
    done
    [ "$blocked" -eq 0 ] && echo "  [OK] 禁用列表未命中保护名单" >> "$report"

    # --- 5) 激进档额外提示 ---
    {
        echo ""
        echo "--- [5/5] 档位评估 ---"
    } >> "$report"
    checked=$((checked+1))
    if [ "${AGGRESSIVE:-0}" = "1" ]; then
        echo "  [WARN] 激进档已开启：将禁用 UID=1000 系统共享包，可能影响推送/云同步/OTA" >> "$report"
        warned=$((warned+1))
    else
        echo "  [OK] 安全档：仅禁用独立 UID 遥测包" >> "$report"
    fi

    # --- 汇总 ---
    {
        echo ""
        echo "===== 汇总: 检测 $checked 项 | 高危 $blocked | 警告 $warned ====="
        if [ "$blocked" -gt 0 ]; then
            echo "结论: BLOCKED —— 存在高危项，已阻止本次防护执行，请按上面提示修 config.sh 后重试"
        elif [ "$warned" -gt 0 ]; then
            echo "结论: PASS_WITH_WARN —— 可继续执行，但有警告项请留意"
        else
            echo "结论: PASS —— 全部安全，继续执行防护"
        fi
    } >> "$report"

    # 写全局结论供脚本判断 + 状态栏显示
    mkdir -p /data/adb/telemetry_killer 2>/dev/null
    echo "$blocked" > /data/adb/telemetry_killer/.precheck_blocked 2>/dev/null
    echo "$warned"  > /data/adb/telemetry_killer/.precheck_warned  2>/dev/null

    if [ "$blocked" -gt 0 ]; then
        tk_log "[预检测] 高危 $blocked 项，已拦截本次执行（详见 $PRECHECK_LOG）"
        tk_notify "⛔ 预检测拦截:$blocked 高危 ($(date '+%H:%M'))"
        [ "$mode" = "off" ] && return 0
        [ "$mode" = "warn" ] && return 0
        return 1
    fi
    if [ "$warned" -gt 0 ]; then
        tk_log "[预检测] 通过，警告 $warned 项（详见 $PRECHECK_LOG）"
    else
        tk_log "[预检测] 全部通过，继续执行"
    fi
    return 0
}

# 等待 PackageManager 就绪（post-fs-data 阶段 PM 尚未启动，pm list 会返回空）
tk_wait_pm() {
    max="${1:-40}"
    i=0
    while [ $i -lt "$max" ]; do
        # PM 就绪的标志：能列出至少一个包
        pm list packages 2>/dev/null | grep -q '^package:' && return 0
        sleep 1
        i=$((i+1))
    done
    return 1
}

# 禁用单个包（公共函数，含 PM 就绪检查）
tk_disable_pkg() {
    p="$1"
    TK_STATE=/data/adb/telemetry_killer
    mkdir -p "$TK_STATE" 2>/dev/null
    # tk_apply_layer1 preloads package lists once; fall back to direct queries only
    # when called independently. This avoids repeated full PackageManager scans.
    if [ "${TK_PKG_CACHE_READY:-0}" = "1" ]; then
        printf '%s\n' "$TK_INSTALLED_PKGS" | grep -qxF "$p" || { tk_log "  [- 未安装] $p"; return; }
        if printf '%s\n' "$TK_DISABLED_PKGS" | grep -qxF "$p"; then
            tk_log "  [已禁用] $p"
            return
        fi
    else
        pm list packages -d 2>/dev/null | grep -q "^package:${p}$" && { tk_log "  [已禁用] $p"; return; }
        pm list packages 2>/dev/null | grep -q "^package:${p}$" || { tk_log "  [- 未安装] $p"; return; }
    fi
    if ! grep -qxF "$p" "$TK_STATE/pm_changed" 2>/dev/null; then
        echo "$p" >> "$TK_STATE/pm_changed"
    fi
    pm disable-user --user 0 "$p" >/dev/null 2>&1
    am force-stop "$p" >/dev/null 2>&1
    if [ "${TK_PKG_CACHE_READY:-0}" = "1" ]; then
        TK_DISABLED_PKGS="${TK_DISABLED_PKGS}
$p"
    fi
    if pm list packages -d 2>/dev/null | grep -q "^package:${p}$"; then
        tk_log "  [✓ 已禁用] $p"
    else
        tk_log "  [✗ 禁用失败] $p"
    fi
}

# 第一层完整逻辑（可由 post-fs-data / service / refresh 复用）
tk_apply_layer1() {
    # v2.3.0 hard safety gate: boot/refresh callers may never mass-disable packages.
    tk_log "v2.3.0：批量自动禁用已停用；请使用 manage.sh scan 后逐项确认"
    return 0
    wait_sec="${1:-40}"
    if [ "${LAYER_PM:-0}" != "1" ]; then
        tk_log "第一层 LAYER_PM=0，跳过禁用包"
        return
    fi
    tk_log "-- 等待 PM 就绪（最多 ${wait_sec}s）--"
    tk_wait_pm "$wait_sec" || { tk_log "  [WARN] PM ${wait_sec} 秒内未就绪，跳过本轮包管理"; return 1; }
    # One installed/disabled snapshot per batch, rather than repeated pm list calls per package.
    TK_INSTALLED_PKGS=$(pm list packages 2>/dev/null | sed 's/^package://')
    TK_DISABLED_PKGS=$(pm list packages -d 2>/dev/null | sed 's/^package://')
    TK_PKG_CACHE_READY=1
    tk_log "-- 安全档 --"
    for pkg in $DISABLE_SAFE; do tk_disable_pkg "$pkg"; done
    if [ "${AGGRESSIVE:-0}" = "1" ]; then
        tk_log "-- 激进档 ON --"
        for pkg in $DISABLE_AGGRESSIVE; do tk_disable_pkg "$pkg"; done
    else
        tk_log "-- 激进档 OFF（未禁系统共享包）--"
    fi
    tk_log "第一层完成"
}

# 统计被禁用的包数量
tk_count_disabled() {
    _state=/data/adb/telemetry_killer/pm_changed
    [ -f "$_state" ] || { echo 0; return; }
    _disabled=$(pm list packages -d 2>/dev/null)
    _n=0
    while IFS= read -r _p; do
        [ -n "$_p" ] || continue
        printf '%s\n' "$_disabled" | grep -q "^package:${_p}$" && _n=$((_n+1))
    done < "$_state"
    echo "$_n"
}

# 统计 iptables 封禁的 UID 数量
tk_count_blocked() {
    iptables -L TK_DENY -n 2>/dev/null | grep -c "owner UID match" || echo 0
}

# Resolve built-in target package names to current app UIDs at runtime.
# Only unique application UIDs (>=10000) are eligible; shared/system UIDs are skipped.
tk_pkgmap_file() {
    _cache=/data/adb/telemetry_killer/uid_pkg_cache
    mkdir -p /data/adb/telemetry_killer 2>/dev/null
    _age=999999
    if [ -s "$_cache" ]; then _age=$(( $(date +%s) - $(stat -c %Y "$_cache" 2>/dev/null || echo 0) )); fi
    if [ "$_age" -ge 600 ] || [ "$_age" -lt 0 ]; then
        _tmp="$_cache.tmp.$$"
        pm list packages -U 2>/dev/null | sed 's/^package://; s/ uid:/|/' > "$_tmp"
        if [ -s "$_tmp" ]; then mv -f "$_tmp" "$_cache"; else rm -f "$_tmp"; fi
    fi
    printf '%s\n' "$_cache"
}

tk_is_protected_pkg() {
    for _prot in $TK_PROTECTED; do
        [ "$_prot" = "$1" ] && return 0
    done
    return 1
}

# Validate a UID before any firewall rule is created for it.
# Requirements: numeric app UID (>=10000), exactly one package maps to it,
# that package is not protected, and it matches the expected package if given.
# Prints the resolved package name on success.
tk_validate_block_uid() {
    _uid="$1"; _expected="${2:-}"
    case "$_uid" in ''|*[!0-9]*) return 1 ;; esac
    [ "$_uid" -ge 10000 ] 2>/dev/null || return 1
    case "$_expected" in *[!A-Za-z0-9._]*) return 1 ;; esac
    _map_file=$(tk_pkgmap_file)
    _pkgs=$(awk -F'|' -v U="$_uid" '$2==U{printf "%s ", $1}' "$_map_file" 2>/dev/null)
    _cnt=$(awk -F'|' -v U="$_uid" '$2==U{n++}END{print n+0}' "$_map_file" 2>/dev/null)
    [ "$_cnt" = 1 ] || return 1
    _pkg=$(printf '%s' "$_pkgs" | awk '{print $1}')
    [ -n "$_pkg" ] || return 1
    if [ -n "$_expected" ] && [ "$_pkg" != "$_expected" ]; then return 1; fi
    tk_is_protected_pkg "$_pkg" && return 1
    printf '%s\n' "$_pkg"
}

tk_resolve_pkg_uid() {
    _pkg="$1"
    case "$_pkg" in ''|*[!A-Za-z0-9._]*) return 1 ;; esac
    tk_is_protected_pkg "$_pkg" && return 1
    _map_file=$(tk_pkgmap_file)
    _map=$(cat "$_map_file" 2>/dev/null)
    _uid=$(printf '%s\n' "$_map" | awk -F'|' -v P="$_pkg" '$1==P{print $2; exit}')
    case "$_uid" in ''|*[!0-9]*) return 1 ;; esac
    [ "$_uid" -ge 10000 ] 2>/dev/null || return 1
    _cnt=$(printf '%s\n' "$_map" | awk -F'|' -v U="$_uid" '$2==U{n++}END{print n+0}')
    [ "$_cnt" = 1 ] || return 1
    printf '%s\n' "$_uid"
}

tk_remove_firewall() {
    for _bin in iptables ip6tables; do
        command -v "$_bin" >/dev/null 2>&1 || continue
        while "$_bin" -D OUTPUT -j TK_DENY 2>/dev/null; do :; done
        "$_bin" -F TK_DENY 2>/dev/null
        "$_bin" -X TK_DENY 2>/dev/null
    done
}

tk_restore_managed_packages() {
    _dir=/data/adb/telemetry_killer
    _tx="$_dir/package_state.tsv"
    _legacy="$_dir/pm_changed"
    if [ -f "$_tx" ]; then
        _tmp="$_tx.tmp.$$"; : > "$_tmp"
        while IFS='|' read -r _pkg _original; do
            case "$_pkg" in
                '') continue ;;
                *[!A-Za-z0-9._]*) echo "$_pkg|$_original" >> "$_tmp"; continue ;;
            esac
            case "$_original" in
                enabled) pm enable --user 0 "$_pkg" >/dev/null 2>&1 && tk_log "[恢复] $_pkg -> enabled" || echo "$_pkg|$_original" >> "$_tmp";;
                disabled) pm disable-user --user 0 "$_pkg" >/dev/null 2>&1 && tk_log "[恢复] $_pkg -> disabled" || echo "$_pkg|$_original" >> "$_tmp";;
                *) echo "$_pkg|$_original" >> "$_tmp" ;;
            esac
        done < "$_tx"
        if [ -s "$_tmp" ]; then mv -f "$_tmp" "$_tx"; else rm -f "$_tmp" "$_tx"; fi
    fi
    # Legacy v2.2 record only contained packages observed enabled before module disable.
    if [ -f "$_legacy" ]; then
        _legacy_failed=0
        while IFS= read -r _pkg; do
            [ -n "$_pkg" ] || continue
            case "$_pkg" in *[!A-Za-z0-9._]*) _legacy_failed=1; continue ;; esac
            if pm enable --user 0 "$_pkg" >/dev/null 2>&1; then
                tk_log "[恢复兼容] 已恢复旧版模块修改的包 $_pkg"
            else
                _legacy_failed=1
            fi
        done < "$_legacy"
        if [ "$_legacy_failed" = 0 ]; then
            rm -f "$_legacy"
        else
            tk_log "[恢复兼容] 部分旧版记录恢复失败，保留 $_legacy"
        fi
    fi
}

# Safe rollback for pause/disable. Hosts overlay removal takes effect after reboot.
tk_rollback() {
    tk_remove_firewall
    tk_restore_managed_packages
    rm -f "$TK_ROOT/system/etc/hosts" 2>/dev/null
    tk_log "[回滚] 已移除模块防火墙规则并恢复模块修改的应用；hosts 覆盖解除需重启"
}

# 重建 TK_DENY 链：内置 UID + 用户额外 UID（/data/adb/telemetry_killer/extra_uids）
# 带漂移保护：若某 UID 现在被别的包占用（原包不在了），跳过并记日志，避免封错人
# 返回实际规则数
tk_rebuild_uid_rules() {
    if [ "${ENABLE:-1}" != "1" ] || [ "${NETWORK_MODE:-adaptive}" != "manual" ] || [ "${LAYER_IPTABLES:-0}" != "1" ]; then
        tk_remove_firewall
        echo 0
        return 0
    fi
    EXTRA=/data/adb/telemetry_killer/extra_uids
    PKGMAP=/data/adb/telemetry_killer/uid_pkg_cache
    mkdir -p /data/adb/telemetry_killer 2>/dev/null
    touch "$EXTRA" 2>/dev/null
    # 刷新 UID->包名 缓存（原子替换，避免并发读到半成品）
    tk_pkgmap_file >/dev/null

    iptables -N TK_DENY 2>/dev/null
    iptables -F TK_DENY 2>/dev/null
    if command -v ip6tables >/dev/null 2>&1; then
        ip6tables -N TK_DENY 2>/dev/null
        ip6tables -F TK_DENY 2>/dev/null
    fi
    n=0
    for entry in $UID_BLOCK_TARGETS; do
        pkg="${entry%:*}"
        u=$(tk_resolve_pkg_uid "$pkg") || { tk_log "[UID] 跳过 $pkg：未安装、UID 非独立应用 UID 或共享 UID"; continue; }
        iptables -A TK_DENY -m owner --uid-owner "$u" -j REJECT 2>/dev/null && n=$((n+1))
        if command -v ip6tables >/dev/null 2>&1; then
            ip6tables -A TK_DENY -m owner --uid-owner "$u" -j REJECT 2>/dev/null
        fi
    done
    # 额外名单：uid:包名:备注（兼容旧格式 uid:备注）。
    # Every entry is revalidated: app UID only, unique package mapping,
    # not protected, and no drift from the recorded package.
    while IFS=: read -r u pkg note; do
        [ -z "$u" ] && continue
        case "$u" in \#*) continue ;; esac
        case "$pkg" in
            ''|*[!0-9]*) : ;;
            *) pkg="" ;;
        esac
        if ! _validated_pkg=$(tk_validate_block_uid "$u" "$pkg"); then
            tk_log "[UID] 跳过额外名单 UID=$u 包=${pkg:-未知}：非独立应用 UID、共享/保护包或已漂移"
            continue
        fi
        iptables -A TK_DENY -m owner --uid-owner "$u" -j REJECT 2>/dev/null && n=$((n+1))
        if command -v ip6tables >/dev/null 2>&1; then
            ip6tables -A TK_DENY -m owner --uid-owner "$u" -j REJECT 2>/dev/null
        fi
    done < "$EXTRA"
    iptables -C OUTPUT -j TK_DENY 2>/dev/null || iptables -I OUTPUT 1 -j TK_DENY 2>/dev/null
    if command -v ip6tables >/dev/null 2>&1; then
        ip6tables -C OUTPUT -j TK_DENY 2>/dev/null || ip6tables -I OUTPUT 1 -j TK_DENY 2>/dev/null
    fi
    echo "$n"
}

# 发状态栏通知（同 tag 覆盖更新）
# 关键：ColorOS 会丢弃 uid=0(root) 发的通知（NameNotFoundException: root），
# 必须降权到 shell(2000) 身份发，否则通知静默丢失。
tk_notify() {
    [ "${NOTIFY:-0}" = "1" ] || return
    body="$1"
    title="${NOTIFY_TITLE:-Telemetry Killer}"
    tag="${NOTIFY_TAG:-telemetry-killer}"
    # 转义双引号，避免命令注入/语法错误
    body=$(printf '%s' "$body" | sed 's/"/\\"/g')
    title=$(printf '%s' "$title" | sed 's/"/\\"/g')
    if command -v su >/dev/null 2>&1; then
        su 2000 -c "cmd notification post -t \"$title\" $tag \"$body\"" >/dev/null 2>&1
    else
        cmd notification post -t "$title" "$tag" "$body" >/dev/null 2>&1
    fi
}

# 检查 daemon 心跳：返回 0=健康 1=超时(可能已死) 2=从未启动
# 阈值 = REFRESH_SEC * 3，最少 180 秒
tk_heartbeat_age() {
    HB=/data/adb/telemetry_killer/heartbeat
    if [ ! -f "$HB" ]; then echo "-1"; return; fi
    last=$(cat "$HB" 2>/dev/null)
    case "$last" in ''|*[!0-9]*) echo "-1"; return ;; esac
    now=$(date +%s)
    echo $((now - last))
}

tk_heartbeat_ok() {
    age=$(tk_heartbeat_age)
    [ "$age" = "-1" ] && return 2
    lim=$(( ${REFRESH_SEC:-120} * 3 ))
    [ "$lim" -lt 180 ] && lim=180
    [ "$age" -le "$lim" ] && return 0
    return 1
}

# 生成并推送当前状态到状态栏
tk_status_push() {
    [ "${ENABLE:-1}" = "1" ] || { tk_notify "⏸ 已暂停（ENABLE=0）"; return; }
    # 预检测高危优先显示
    local blk
    blk=$(cat /data/adb/telemetry_killer/.precheck_blocked 2>/dev/null)
    if [ -n "$blk" ] && [ "$blk" -gt 0 ] 2>/dev/null; then
        tk_notify "⛔ 预检测拦截:$blk 高危 · $(date '+%H:%M')"
        return
    fi
    dis=$(tk_count_disabled)
    blkin=$(tk_count_blocked)
    # 第三层状态：hosts 覆盖文件是否存在且含屏蔽项
    hosts_file="${TK_ROOT}/system/etc/hosts"
    if [ -f "$hosts_file" ] && grep -q '0.0.0.0' "$hosts_file" 2>/dev/null; then
        hn=$(grep -c '0.0.0.0' "$hosts_file" 2>/dev/null)
        dnsok="✓$hn"
    else
        dnsok="✗"
    fi
    local wn
    wn=$(cat /data/adb/telemetry_killer/.precheck_warned 2>/dev/null)
    local wt=""
    [ -n "$wn" ] && [ "$wn" -gt 0 ] 2>/dev/null && wt=" ⚠$wn"
    # daemon 心跳：超时则在状态栏提示（说明刷新循环可能已被系统杀掉）
    local hb=""
    tk_heartbeat_ok
    case $? in
        1) hb=" ⏱失联" ;;
        2) hb="" ;;
    esac
    tk_notify "禁包:$dis 封UID:$blkin hosts:$dnsok$wt$hb · $(date '+%H:%M')"
}
