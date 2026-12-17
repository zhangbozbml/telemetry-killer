#!/system/bin/sh
# ============================================================================
#  Telemetry Killer - UID 封禁管理
#  用法:
#    uidblock.sh list                 列出当前被封的 UID
#    uidblock.sh add <uid> [备注]     新增封禁（立即生效）
#    uidblock.sh del <uid>            解除封禁（立即生效）
#  封禁名单持久化到 /data/adb/telemetry_killer/extra_uids
#  每次 refresh/开机都会重新应用
# ============================================================================
TK_ROOT=${0%/*}
. "$TK_ROOT/lib.sh" 2>/dev/null

EXTRA=/data/adb/telemetry_killer/extra_uids
mkdir -p /data/adb/telemetry_killer 2>/dev/null
touch "$EXTRA" 2>/dev/null

ACTION="${1:-list}"
UID_ARG="$2"
NOTE="$3"

# Rebuild is delegated to lib.sh so there is exactly one validated
# implementation of the firewall rules (no drift between copies).
rebuild() {
    tk_rebuild_uid_rules
}

case "$ACTION" in
    list)
        echo "=== 内置封禁 UID ==="
        for entry in $UID_BLOCK_TARGETS; do
            pkg="${entry%:*}"
            u=$(tk_resolve_pkg_uid "$pkg" 2>/dev/null)
            if [ -n "$u" ]; then echo "  $u  $pkg"; else echo "  —  $pkg（未安装/共享 UID/已跳过）"; fi
        done
        echo "=== 额外封禁 UID ==="
        if [ -s "$EXTRA" ]; then
            grep -v '^#' "$EXTRA" | grep -v '^$' | while IFS=: read -r u pkg note; do
                echo "  $u  ${pkg:-（旧格式）}  ${note:-（无备注）}"
            done
        else
            echo "  （无）"
        fi
        echo "=== 当前 iptables 实际规则数 ==="
        iptables -L TK_DENY -n 2>/dev/null | grep -c "owner UID match"
        ;;

    add)
        if [ "${NETWORK_MODE:-adaptive}" != "manual" ] || [ "${LAYER_IPTABLES:-0}" != "1" ]; then
            echo "智能自适应模式禁止新增网络封禁。若确有需要，请先在 config.sh 明确切换 NETWORK_MODE=manual。"
            exit 1
        fi
        if [ -z "$UID_ARG" ]; then echo "错误：需要 UID"; exit 1; fi
        case "$UID_ARG" in *[!0-9]*) echo "错误：UID 必须是数字"; exit 1 ;; esac
        if [ "$UID_ARG" -lt 10000 ] 2>/dev/null; then
            echo "拒绝：UID $UID_ARG 不是独立应用 UID（必须 >= 10000），封禁可能影响系统网络"
            exit 1
        fi
        # Unique, non-protected package mapping is required. Shared UIDs are
        # refused outright instead of blocking several packages at once.
        PKG1=$(tk_validate_block_uid "$UID_ARG") || {
            echo "拒绝：UID $UID_ARG 找不到唯一对应的非保护包（可能已卸载、共享 UID、保护组件或 UID 已漂移）"
            exit 1
        }
        echo "目标 UID $UID_ARG 对应包：$PKG1"
        # 已存在则跳过
        if grep -q "^${UID_ARG}:" "$EXTRA" 2>/dev/null; then
            echo "已存在：UID $UID_ARG"
            exit 0
        fi
        # 记录格式：uid:包名:备注  （包名用于日后漂移检测；备注做白名单清洗）
        SAFE_NOTE=$(printf '%s' "${NOTE:-manual}" | tr -cd 'A-Za-z0-9._ -' | cut -c1-64)
        [ -n "$SAFE_NOTE" ] || SAFE_NOTE=manual
        echo "${UID_ARG}:${PKG1}:${SAFE_NOTE}" >> "$EXTRA"
        cnt=$(rebuild)
        tk_log "[uidblock] 新增封禁 UID=$UID_ARG 包=$PKG1 ($SAFE_NOTE)，当前规则数=$cnt"
        echo "已封禁 UID $UID_ARG（$PKG1），当前规则数 $cnt"
        ;;

    del)
        if [ -z "$UID_ARG" ]; then echo "错误：需要 UID"; exit 1; fi
        case "$UID_ARG" in *[!0-9]*) echo "错误：UID 必须是数字"; exit 1 ;; esac
        if ! grep -q "^${UID_ARG}:" "$EXTRA" 2>/dev/null; then
            echo "未找到：UID $UID_ARG 不在额外名单（内置名单需改 config.sh）"
            exit 1
        fi
        grep -v "^${UID_ARG}:" "$EXTRA" > "$EXTRA.tmp" 2>/dev/null
        mv "$EXTRA.tmp" "$EXTRA" 2>/dev/null
        cnt=$(rebuild)
        tk_log "[uidblock] 解除封禁 UID=$UID_ARG，当前规则数=$cnt"
        echo "已解除 UID $UID_ARG，当前规则数 $cnt"
        ;;

    *)
        echo "用法: uidblock.sh list | add <uid> [备注] | del <uid>"
        exit 1
        ;;
esac
