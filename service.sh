#!/system/bin/sh
# Telemetry Killer v2.3.0 - one-shot safe service; no automatic package changes.
TK_ROOT=${0%/*}
. "$TK_ROOT/lib.sh"
tk_log "========== v2.3.0 service 启动 =========="

if [ "${ENABLE:-1}" != "1" ]; then
    tk_log "ENABLE=0，执行安全回滚"
    tk_rollback
    exit 0
fi

tk_precheck || { tk_log "预检测未通过，停止本次应用"; exit 1; }

# PackageManager is ready later than post-fs-data; apply package layer once.
tk_log "v2.3.0 安全策略：启动流程只读，不自动修改任何应用包状态"

# Adaptive mode never inserts firewall/DNS rules. Manual mode is explicit opt-in.
if [ "${NETWORK_MODE:-adaptive}" = "adaptive" ]; then
    tk_remove_firewall
    rm -f "$TK_ROOT/system/etc/hosts" 2>/dev/null
    tk_log "智能自适应：网络拦截关闭；保留系统 DNS、VPN、Google 与 IPv4/IPv6 路由"
else
    if [ "${LAYER_IPTABLES:-0}" = "1" ]; then
        n=$(tk_rebuild_uid_rules)
        tk_log "手动网络模式：UID 防火墙规则=$n"
    else
        tk_remove_firewall
    fi
    tk_log "手动网络模式：请自行验证 VPN/Google/双栈兼容性"
fi

# No background watcher, periodic pm scan, or notification loop by default.
if [ "${NOTIFY:-0}" = "1" ] && [ "${NETWORK_MODE:-adaptive}" != "adaptive" ]; then
    setsid sh "$TK_ROOT/notify_daemon.sh" </dev/null >/dev/null 2>&1 &
    tk_log "手动模式通知守护已启动"
else
    tk_log "低功耗：不启动常驻通知/OTA轮询/网络扫描进程"
fi
exit 0
