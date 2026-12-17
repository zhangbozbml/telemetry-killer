#!/system/bin/sh
# Telemetry Killer - 低开销网络观察
# 只生成一次 UID->包名映射；严禁在每条 socket 上重复调用 pm list packages。
TK_ROOT=${0%/*}
. "$TK_ROOT/lib.sh" 2>/dev/null

MODE="${1:-text}"
STATE=/data/adb/telemetry_killer
EXTRA="$STATE/extra_uids"
PKGMAP="$STATE/uid_pkg_cache"
mkdir -p "$STATE" 2>/dev/null
[ -f "$EXTRA" ] || : > "$EXTRA"

# 10 分钟缓存；临时文件原子替换，避免并发读取半成品。
build_map() {
    now=$(date +%s)
    if [ -s "$PKGMAP" ]; then
        stamp=$(stat -c %Y "$PKGMAP" 2>/dev/null || echo 0)
        age=$((now - stamp))
        [ "$age" -ge 0 ] && [ "$age" -lt 600 ] && return 0
    fi
    tmp="$PKGMAP.tmp.$$"
    pm list packages -U 2>/dev/null | sed 's/^package://; s/ uid:/|/' > "$tmp"
    if [ -s "$tmp" ]; then mv -f "$tmp" "$PKGMAP"; else rm -f "$tmp"; fi
}

uid2pkgs() {
    awk -F'|' -v U="$1" '$2==U{printf "%s%s", sep, $1; sep=","}' "$PKGMAP" 2>/dev/null
}
uid_pkgcount() {
    awk -F'|' -v U="$1" '$2==U{c++}END{print c+0}' "$PKGMAP" 2>/dev/null
}

build_map

# 预先生成已封禁 UID 集合：每个包只查缓存，不再逐 socket 执行 pm。
BLOCKED_UIDS=" "
for entry in $UID_BLOCK_TARGETS; do
    pkg=${entry%:*}
    u=$(awk -F'|' -v P="$pkg" '$1==P{print $2; exit}' "$PKGMAP" 2>/dev/null)
    case "$u" in ''|*[!0-9]*) continue ;; esac
    [ "$(uid_pkgcount "$u")" = 1 ] && BLOCKED_UIDS="$BLOCKED_UIDS$u "
done
while IFS=: read -r u pkg note; do
    [ -n "$u" ] || continue
    case "$u" in \#*|*[!0-9]*) continue ;; esac
    case "$pkg" in ''|*[!A-Za-z0-9._]*)
        # 旧格式 uid:备注：只在当前 UID 唯一映射且为普通应用 UID 时兼容。
        [ "$u" -ge 10000 ] 2>/dev/null && [ "$(uid_pkgcount "$u")" = 1 ] && BLOCKED_UIDS="$BLOCKED_UIDS$u "
        ;;
    *)
        current=$(awk -F'|' -v P="$pkg" '$1==P{print $2; exit}' "$PKGMAP" 2>/dev/null)
        [ "$current" = "$u" ] && BLOCKED_UIDS="$BLOCKED_UIDS$u "
        ;;
    esac
done < "$EXTRA"

is_system_uid() {
    case "$1" in 0|1000|1001|1002|1003|1004|1005|1006|1007|1008|1009|1010|1011|1012|1013|1014|1015|1016|1017|1018|1019|1020|2000) return 0 ;; esac
    return 1
}
is_blocked() { case "$BLOCKED_UIDS" in *" $1 "*) return 0 ;; esac; return 1; }
json_escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/\t/ /g; s/\r/ /g; s/\n/ /g'; }

# 限制最多展示 100 条，防止异常设备上连接数过大拖垮 WebUI。
RAW=$(ss -tunp 2>/dev/null | grep ESTAB | grep -v '127.0.0.1' | grep -v '\[::1\]' | grep -v '::ffff:127' | head -n 100)

if [ "$MODE" = json ]; then
    printf '[\n'
    first=1
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        proto=$(printf '%s\n' "$line" | awk '{print $1}')
        peer=$(printf '%s\n' "$line" | awk '{print $6}')
        proc=$(printf '%s\n' "$line" | grep -oE '"[^"]+"' | head -1 | tr -d '"')
        pid=$(printf '%s\n' "$line" | grep -oE 'pid=[0-9]+' | head -1 | cut -d= -f2)
        [ -n "$proc" ] && [ -n "$pid" ] || continue
        uid=$(awk '/^Uid:/{print $2; exit}' "/proc/$pid/status" 2>/dev/null)
        case "$uid" in ''|*[!0-9]*) uid="" ;; esac
        pkgs=""; cnt=0; state=normal
        if [ -n "$uid" ]; then
            pkgs=$(uid2pkgs "$uid"); cnt=$(uid_pkgcount "$uid")
            if is_blocked "$uid"; then state=blocked
            elif is_system_uid "$uid"; then state=system
            elif [ "$cnt" -gt 1 ] 2>/dev/null; then state=shared
            fi
        fi
        [ "$first" = 1 ] || printf ',\n'
        first=0
        printf '{"proto":"%s","peer":"%s","proc":"%s","uid":"%s","pkgs":"%s","pkgcount":%s,"state":"%s"}' \
            "$(json_escape "$proto")" "$(json_escape "$peer")" "$(json_escape "$proc")" "$uid" "$(json_escape "$pkgs")" "${cnt:-0}" "$state"
    done <<EOF_ROWS
$RAW
EOF_ROWS
    printf '\n]\n'
else
    printf '%-5s %-28s %-24s %-8s %-5s %s\n' '协议' '对端' '进程' 'UID' '包数' '状态'
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        proto=$(printf '%s\n' "$line" | awk '{print $1}')
        peer=$(printf '%s\n' "$line" | awk '{print $6}')
        proc=$(printf '%s\n' "$line" | grep -oE '"[^"]+"' | head -1 | tr -d '"')
        pid=$(printf '%s\n' "$line" | grep -oE 'pid=[0-9]+' | head -1 | cut -d= -f2)
        [ -n "$proc" ] && [ -n "$pid" ] || continue
        uid=$(awk '/^Uid:/{print $2; exit}' "/proc/$pid/status" 2>/dev/null)
        pkgs=""; cnt=0; mark='[未知]'
        if [ -n "$uid" ]; then
            pkgs=$(uid2pkgs "$uid"); cnt=$(uid_pkgcount "$uid")
            if is_blocked "$uid"; then mark='[已封]'
            elif is_system_uid "$uid"; then mark='[系统]'
            elif [ "$cnt" -gt 1 ] 2>/dev/null; then mark='[共享]'
            else mark='[可封]'; fi
        fi
        printf '%-5s %-28s %-24s %-8s %-5s %s\n' "$proto" "$peer" "$proc" "${uid:-?}" "$cnt" "$mark"
        [ -n "$pkgs" ] && printf '      └─ %s\n' "$pkgs"
    done <<EOF_ROWS
$RAW
EOF_ROWS
fi
