#!/system/bin/sh
# ============================================================================
#  Telemetry Killer - daemon 健康检查与自愈
#  用法: watchdog.sh check    只检查，输出状态
#        watchdog.sh restart  检查并重启（若已死）
# ============================================================================
TK_ROOT=${0%/*}
. "$TK_ROOT/lib.sh" 2>/dev/null

ACTION="${1:-check}"
LOCK=/data/adb/telemetry_killer/notify.lock
HB=/data/adb/telemetry_killer/heartbeat

daemon_alive() {
    # 优先看 PID 是否真活着
    if [ -f "$LOCK/pid" ]; then
        p=$(cat "$LOCK/pid" 2>/dev/null)
        if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then return 0; fi
    fi
    return 1
}

case "$ACTION" in
    check)
        age=$(tk_heartbeat_age)
        echo "守护进程: $(daemon_alive && echo 存活 || echo 未运行)"
        echo "心跳时间: $([ "$age" = "-1" ] && echo '从未启动' || echo "${age} 秒前")"
        tk_heartbeat_ok
        case $? in
            0) echo "健康状态: 正常" ;;
            1) echo "健康状态: 超时（可能被系统杀掉，建议 restart）" ;;
            2) echo "健康状态: 未启动" ;;
        esac
        echo "刷新间隔: ${REFRESH_SEC:-120} 秒"
        echo "锁目录: $(ls -d $LOCK 2>/dev/null || echo 无)"
        ;;
    restart)
        if [ "${ENABLE:-1}" != "1" ] || [ "${NOTIFY:-0}" != "1" ]; then
            tk_log "[watchdog] 总开关或通知已关闭，不重启守护"
            echo "通知守护已关闭"
            exit 0
        fi
        # 清掉死锁
        if ! daemon_alive; then
            rm -rf "$LOCK" 2>/dev/null
            setsid sh "$TK_ROOT/notify_daemon.sh" </dev/null >/dev/null 2>&1 &
            sleep 2
            tk_log "[watchdog] 检测到守护已死，已重启"
            echo "已重启守护进程"
        else
            echo "守护进程存活，无需重启"
        fi
        # 顺手重建一次 iptables（防 OTA 后规则丢失）
        n=$(tk_rebuild_uid_rules 2>/dev/null)
        echo "iptables 规则已重建：$n 条"
        ;;
    *)
        echo "用法: watchdog.sh check | restart"
        exit 1
        ;;
esac
