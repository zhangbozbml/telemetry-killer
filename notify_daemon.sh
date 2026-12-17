#!/system/bin/sh
# Telemetry Killer - 状态栏常驻刷新守护进程
# 由 service.sh 用 setsid 拉起，独立于模块启动流程，避免被超时杀掉
# 心跳：每轮写时间戳到 heartbeat，供 WebUI/自检判断 daemon 是否活着
TK_ROOT=${0%/*}
. "$TK_ROOT/lib.sh"

LOCK=/data/adb/telemetry_killer/notify.lock
HB=/data/adb/telemetry_killer/heartbeat
mkdir -p /data/adb/telemetry_killer 2>/dev/null

# 文件锁：已有实例在跑就退出（用 mkdir 原子性）
if ! mkdir "$LOCK" 2>/dev/null; then
    # 检查锁内 PID 是否还活着
    if [ -f "$LOCK/pid" ]; then
        oldpid=$(cat "$LOCK/pid" 2>/dev/null)
        if [ -n "$oldpid" ] && kill -0 "$oldpid" 2>/dev/null; then
            exit 0   # 已在运行
        fi
    fi
    rm -rf "$LOCK" 2>/dev/null
    mkdir "$LOCK" 2>/dev/null || exit 0
fi
echo $$ > "$LOCK/pid" 2>/dev/null

tk_log "[daemon] 状态栏守护启动 pid=$$"
echo "$(date +%s)" > "$HB" 2>/dev/null

while :; do
    . "$CFG" 2>/dev/null
    if [ "${ENABLE:-1}" != "1" ]; then
        tk_notify "⏸ 已暂停"
        echo "$(date +%s)" > "$HB" 2>/dev/null
        sleep 30
        continue
    fi
    if [ "${NOTIFY:-0}" != "1" ]; then
        tk_log "[daemon] NOTIFY=0，守护退出"
        break
    fi
    # 心跳：先记时间，再推送（推送失败也不影响心跳）
    echo "$(date +%s)" > "$HB" 2>/dev/null
    tk_status_push
    # 分片睡眠：长间隔时也保持心跳新鲜（每 60 秒至少跳一次）
    left="${REFRESH_SEC:-120}"
    while [ "$left" -gt 0 ]; do
        s=60
        [ "$left" -lt 60 ] && s="$left"
        sleep "$s"
        left=$((left - s))
        echo "$(date +%s)" > "$HB" 2>/dev/null
    done
done

rm -rf "$LOCK" 2>/dev/null
