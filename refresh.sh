#!/system/bin/sh
# ============================================================================
#  手动刷新：改完 config.sh 后执行此脚本，立即重新应用并推状态栏
#  用法：/data/adb/modules/telemetry_killer/refresh.sh
# ============================================================================
TK_ROOT=${0%/*}
. "$TK_ROOT/lib.sh"

tk_log "====== 手动 refresh 触发 ======"

if [ "${ENABLE:-1}" != "1" ]; then
    tk_rollback
    tk_status_push
    echo "已暂停：网络规则已移除，模块修改的应用已恢复；hosts 覆盖需重启解除。"
    exit 0
fi

# 预检测：高危则拒绝刷新
tk_precheck || { echo "预检测未通过，已拒绝刷新，详见 $PRECHECK_LOG"; exit 1; }

# 重新跑第一层（refresh 时 PM 已就绪，用公共函数）
tk_log "========== refresh 重跑第一层 =========="
tk_log "v2.3.0：刷新流程不自动修改应用包状态（仅扫描/诊断）"

# 重新跑第二/三层的一次性部分（不进循环）
. "$CFG"

if [ "${NETWORK_MODE:-adaptive}" = "manual" ] && [ "${LAYER_IPTABLES:-0}" = "1" ]; then
    n=$(tk_rebuild_uid_rules)
    tk_log "[refresh] IPv4/IPv6 动态 UID 规则已重建，IPv4 规则数=$n"
else
    tk_remove_firewall
fi

if [ "${NETWORK_MODE:-adaptive}" = "manual" ] && [ "${LAYER_DNS:-0}" = "1" ]; then
    mkdir -p "$TK_ROOT/system/etc" /data/adb/telemetry_killer 2>/dev/null
    H="$TK_ROOT/system/etc/hosts"
    STATE=/data/adb/telemetry_killer
    [ -s "$STATE/hosts.base" ] || cp /system/etc/hosts "$STATE/hosts.base" 2>/dev/null
    TMP="$H.new"
    if [ -s "$STATE/hosts.base" ]; then cat "$STATE/hosts.base" > "$TMP"; else printf '127.0.0.1 localhost\n::1 ip6-localhost\n' > "$TMP"; fi
    {
        echo ""
        echo "# BEGIN TELEMETRY-KILLER MANAGED BLOCK"
        for d in $HOSTS_BLOCK_LIST; do
            case "$d" in *[!A-Za-z0-9._-]*|'') continue ;; esac
            echo "0.0.0.0 $d"
            echo ":: $d"
        done
        echo "# END TELEMETRY-KILLER MANAGED BLOCK"
    } >> "$TMP"
    chmod 644 "$TMP" 2>/dev/null
    cnt=$(grep -c '0.0.0.0' "$TMP" 2>/dev/null)
    if cmp -s "$H" "$TMP"; then rm -f "$TMP"; else mv -f "$TMP" "$H"; tk_log "[refresh] hosts 已更新（$cnt 域名），需重启后生效"; echo "hosts 清单已变更，需重启后挂载生效"; fi
else
    rm -f "$TK_ROOT/system/etc/hosts" 2>/dev/null
    tk_log "[refresh] DNS 层关闭；hosts 覆盖需重启解除"
fi
if [ "${NETWORK_MODE:-adaptive}" = "adaptive" ]; then
    tk_remove_firewall
    rm -f "$TK_ROOT/system/etc/hosts" 2>/dev/null
    tk_log "[refresh] 智能自适应：强制保持网络层关闭，避免干扰 VPN/Google/双栈"
fi
tk_status_push
echo "已刷新。网络模式=${NETWORK_MODE:-adaptive}。查看日志：cat $LOG_FILE"
