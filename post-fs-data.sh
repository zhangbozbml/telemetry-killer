#!/system/bin/sh
# ============================================================================
#  v2.3.0：启动阶段只读初始化，不自动禁用遥测包
# ============================================================================
TK_ROOT=${0%/*}
. "$TK_ROOT/lib.sh"

tk_log "========== 启动 post-fs-data（第一层：禁用包）=========="

if [ "${ENABLE:-1}" != "1" ]; then
    tk_log "总开关 ENABLE=0，执行安全回滚"
    tk_rollback
    exit 0
fi

# v2.0.2 migration: restore only packages this module recorded as changed by
# the previous version, then let the current safe package list re-apply its
# intended OPlus telemetry disables. This also restores Google Mainline
# Telemetry if an earlier version had disabled it.
MIGRATION_MARK=/data/adb/telemetry_killer/v202_migration_done
if [ ! -f "$MIGRATION_MARK" ]; then
    tk_log "[v2.0.2] 执行旧版本包状态迁移恢复"
    tk_restore_managed_packages
    mkdir -p /data/adb/telemetry_killer 2>/dev/null
    : > "$MIGRATION_MARK"
fi

# ===== 第三层前置：必须在 post-fs-data 生成 hosts，否则 KSU 挂载时文件还不存在 =====
if [ "${NETWORK_MODE:-adaptive}" = "manual" ] && [ "${LAYER_DNS:-0}" = "1" ]; then
    mkdir -p "$TK_ROOT/system/etc" 2>/dev/null
    H="$TK_ROOT/system/etc/hosts"
    # Preserve the base hosts file once, then append only this module's marked block.
    STATE=/data/adb/telemetry_killer
    mkdir -p "$STATE" 2>/dev/null
    if [ ! -s "$STATE/hosts.base" ] && [ -r /system/etc/hosts ]; then
        # On first install, capture existing content before creating our overlay.
        cp /system/etc/hosts "$STATE/hosts.base" 2>/dev/null
    fi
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
    mv -f "$TMP" "$H" 2>/dev/null
    chmod 644 "$H" 2>/dev/null
    tk_log "[post-fs-data] 第三层 hosts 已预生成（$(grep -c '0.0.0.0' "$H" 2>/dev/null) 域名），供本次开机挂载"
else
    rm -f "$TK_ROOT/system/etc/hosts" 2>/dev/null
    tk_log "[post-fs-data] 第三层未启用（需 NETWORK_MODE=manual 且 LAYER_DNS=1），不生成 hosts"
fi

# ===== 预检测：执行前风险扫描，高危则拦截 =====
tk_precheck || { tk_log "预检测未通过，第一层不执行"; exit 1; }

tk_log "v2.3.0 安全策略：post-fs-data 仅执行只读初始化，不自动禁用应用"
exit 0

# Legacy code below is intentionally unreachable in v2.3.0.

# post-fs-data 阶段 PM 通常未就绪。先探测：没就绪就干净跳过，
# 不打印一串"未安装"的误判（那会误导排查），交给 service.sh 补跑。
if ! tk_wait_pm 3; then
    tk_log "[post-fs-data] PM 尚未就绪，第一层推迟到 service 阶段执行（正常现象）"
    exit 0
fi

tk_log "[post-fs-data] PM 已就绪，提前执行第一层"
tk_apply_layer1 1
