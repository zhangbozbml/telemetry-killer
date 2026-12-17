#!/system/bin/sh
# ============================================================
#  Telemetry Killer - 完整回滚
#  顺序很重要：先停进程 → 恢复系统状态 → 清文件
# ============================================================
MODDIR=${0%/*}
CFG="$MODDIR/config.sh"
[ -f "$CFG" ] && . "$CFG"

STATE=/data/adb/telemetry_killer

echo "[卸载] 开始回滚"

# ---------- 1. 停掉守护进程和看门狗 ----------
for f in "$STATE/notify.lock/pid" "$STATE/watchdog.pid"; do
    if [ -f "$f" ]; then
        p=$(cat "$f" 2>/dev/null)
        [ -n "$p" ] && kill -9 "$p" 2>/dev/null && echo "[卸载] 已停进程 $p"
    fi
done
# 兜底：按命令行特征杀残留
pkill -9 -f "notify_daemon.sh" 2>/dev/null
pkill -9 -f "watchdog.sh" 2>/dev/null

# ---------- 2. 按原始状态恢复由模块实际修改的包 ----------
if [ -f "$MODDIR/lib.sh" ]; then
    TK_ROOT="$MODDIR"
    . "$MODDIR/lib.sh"
    tk_restore_managed_packages
fi

# ---------- 3. 清除模块独立防火墙链（IPv4 + IPv6） ----------
for bin in iptables ip6tables; do
    command -v "$bin" >/dev/null 2>&1 || continue
    "$bin" -D OUTPUT -j TK_DENY 2>/dev/null
    "$bin" -F TK_DENY 2>/dev/null
    "$bin" -X TK_DENY 2>/dev/null
done
echo "[卸载] IPv4/IPv6 模块规则已清除"

# ---------- 4. 私人 DNS 未被 v2.0 修改，无需触碰用户设置 ----------
echo "[卸载] 未修改私人 DNS，保留用户原设置"

# ---------- 5. 移除 hosts 覆盖 ----------
# 模块的 system/etc/hosts 由 KSU 挂载到 /system/etc/hosts，
# 删掉模块内文件后需重启才解除映射。这里删文件 + 提示。
rm -f "$MODDIR/system/etc/hosts" 2>/dev/null
rmdir "$MODDIR/system/etc" "$MODDIR/system" 2>/dev/null
echo "[卸载] hosts 覆盖文件已删除（/system/etc/hosts 的映射需重启解除）"

# ---------- 6. 清除状态栏通知 ----------
su 2000 -c 'cmd notification post -t "Telemetry Killer" telemetry-killer "已卸载"' >/dev/null 2>&1

# ---------- 7. 清日志和状态目录（最后做）----------
rm -f /data/adb/telemetry-killer.log /data/adb/telemetry-killer.log.1 2>/dev/null
rm -f /data/adb/telemetry-killer-precheck.log 2>/dev/null
if [ -s "$STATE/package_state.tsv" ] || [ -s "$STATE/pm_changed" ]; then
    echo "[卸载] 部分应用状态未能恢复，保留恢复记录：$STATE"
else
    rm -rf "$STATE" 2>/dev/null
    echo "[卸载] 日志与状态已清理"
fi

echo "[卸载] 完成。如 hosts 仍有屏蔽项，重启一次即可彻底解除。"
exit 0
