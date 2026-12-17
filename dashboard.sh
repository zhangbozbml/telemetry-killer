#!/system/bin/sh
# Telemetry Killer dashboard snapshot: one bounded KSU call, read-only.
MOD=/data/adb/modules/telemetry_killer
CFG="$MOD/config.sh"
LOG=/data/adb/telemetry-killer.log
PRE=/data/adb/telemetry-killer-precheck.log
RK=/data/adb/telemetry_killer
jesc() { printf '%s' "$1" | sed ':a;N;$!ba;s/\\/\\\\/g;s/"/\\"/g;s/\r/\\r/g;s/\n/\\n/g'; }
field() { printf '"%s":"%s"' "$1" "$(jesc "$2")"; }
cfg() {
  awk -v k="$1" '
    index($0, k "=") == 1 {
      v = substr($0, length(k) + 2)
      sub(/^[ \t]+/, "", v)
      if (substr(v, 1, 1) == "\"") { sub(/^"/, "", v); sub(/".*$/, "", v) }
      else { sub(/[ \t#].*$/, "", v) }
      print v; exit
    }' "$CFG" 2>/dev/null
}
# One package-manager snapshot is reused for all dashboard counters.
DISABLED=$(pm list packages -d 2>/dev/null)
TARGETS=$(printf '%s\n' "$DISABLED" | grep -E 'statistics.rom|gleanerservice|logtrial|deepthinker|dmp|appsense|matrix|heytap.openid' | sed 's/^package://')
DISCOUNT=$(printf '%s\n' "$TARGETS" | sed '/^$/d' | wc -l | tr -d ' ')
UIDCOUNT=$(iptables -L TK_DENY -n 2>/dev/null | grep -c 'owner UID match' | tr -d ' ')
HOSTCOUNT=$(grep -c '0.0.0.0' /system/etc/hosts 2>/dev/null | tr -d ' '); [ -n "$HOSTCOUNT" ] || HOSTCOUNT=0
BLOCKED=$(cat "$RK/.precheck_blocked" 2>/dev/null | head -1); [ -n "$BLOCKED" ] || BLOCKED=0
LY2=$(iptables -L TK_DENY -n 2>/dev/null | grep 'owner UID match' | sed -E 's/.*owner UID match ([0-9]+).*/• UID \1  REJECT/' | head -20)
LY3=$(grep '0.0.0.0' /system/etc/hosts 2>/dev/null | awk '{print "  • "$2}' | head -20)
# Read-only inspection only. Kernel-private maps may not be exported as files.
KMAP='未向用户空间导出（无法仅凭此项判断是否拦截）'
for p in /proc/net/app_wlan_socket_uid_limit_map /proc/net/app_qcom_socket_uid_limit_map /sys/kernel/debug/app_wlan_socket_uid_limit_map /sys/kernel/debug/app_qcom_socket_uid_limit_map; do
  if [ -r "$p" ]; then KMAP="$KMAP; $p: $(head -20 "$p" 2>/dev/null | tr '\n' ';')"; fi
done
VPN='未从接口名确认（不代表没有 VPN）'
for n in /sys/class/net/*; do name=${n##*/}; case "$name" in tun*|ppp*|wg*|ipsec*) VPN="发现疑似 VPN 接口: $name"; break;; esac; done
IP4=$(ip -4 route show default 2>/dev/null | head -1)
IP6=$(ip -6 route show default 2>/dev/null | head -1)
DNS=$(for k in net.dns1 net.dns2 net.dns3 net.dns4; do v=$(getprop "$k" 2>/dev/null); [ -n "$v" ] && printf '%s ' "$v"; done | sed 's/[[:space:]]*$//')
VPN_IFACES=$(for n in /sys/class/net/*; do name=${n##*/}; case "$name" in tun*|ppp*|wg*|ipsec*) printf '%s ' "$name" ;; esac; done | sed 's/[[:space:]]*$//')
[ -n "$DNS" ] || DNS='系统未导出 DNS 属性'
[ -n "$VPN_IFACES" ] || VPN_IFACES='未发现常见 VPN 接口名（不代表没有 VPN）'
PRELOG=$(tail -n 35 "$PRE" 2>/dev/null)
LOGTAIL=$(tail -n 45 "$LOG" 2>/dev/null)
DEV=$(getprop ro.product.model); ANDROID=$(getprop ro.build.version.release); API=$(getprop ro.build.version.sdk)
KSU=$(ksud -V 2>/dev/null | head -1); SE=$(getenforce 2>/dev/null)
UP=$(uptime 2>/dev/null | sed 's/.*up/up/' | cut -d, -f1)
EXTRA=$(awk 'NF && $0 !~ /^#/ {n++} END {print n+0}' "$RK/extra_uids" 2>/dev/null); [ -n "$EXTRA" ] || EXTRA=0
# Lightweight, read-only performance snapshot. Values are explicitly instantaneous/sampled.
LOADAVG=$(awk '{print $1" "$2" "$3}' /proc/loadavg 2>/dev/null)
[ -n "$LOADAVG" ] || LOADAVG='不可用'
MEM_TOTAL=$(awk '/MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null)
MEM_AVAIL=$(awk '/MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null)
if [ -n "$MEM_TOTAL" ] && [ "$MEM_TOTAL" -gt 0 ] 2>/dev/null; then
  MEM_USED=$((MEM_TOTAL-MEM_AVAIL)); MEM_PCT=$((MEM_USED*100/MEM_TOTAL))
  MEM_TOTAL_MB=$((MEM_TOTAL/1024)); MEM_USED_MB=$((MEM_USED/1024))
else MEM_PCT=''; MEM_TOTAL_MB=''; MEM_USED_MB=''; fi
STORAGE=$(df -k /data 2>/dev/null | awk 'NR==2 {gsub(/%/,"",$5); print $2" "$3" "$4" "$5}')
set -- $STORAGE
if [ "$#" -ge 4 ]; then DATA_TOTAL_MB=$(($1/1024)); DATA_USED_MB=$(($2/1024)); DATA_AVAIL_MB=$(($3/1024)); DATA_PCT=$4; else DATA_TOTAL_MB=''; DATA_USED_MB=''; DATA_AVAIL_MB=''; DATA_PCT=''; fi
CPU_COUNT=$(getconf _NPROCESSORS_ONLN 2>/dev/null); [ -n "$CPU_COUNT" ] || CPU_COUNT=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null); [ -n "$CPU_COUNT" ] || CPU_COUNT=''
SAMPLED_AT=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)
printf '{'
field ENABLE "$(cfg ENABLE)"; printf ','; field NETWORK_MODE "$(cfg NETWORK_MODE)"; printf ','; field LAYER_PM "$(cfg LAYER_PM)"; printf ','
field LAYER_IPTABLES "$(cfg LAYER_IPTABLES)"; printf ','; field LAYER_DNS "$(cfg LAYER_DNS)"; printf ','
field AGGRESSIVE "$(cfg AGGRESSIVE)"; printf ','; field NOTIFY "$(cfg NOTIFY)"; printf ','
field REFRESH_SEC "$(cfg REFRESH_SEC)"; printf ','; field PRECHECK_MODE "$(cfg PRECHECK_MODE)"; printf ','
field HOSTS_BLOCK_LIST "$(cfg HOSTS_BLOCK_LIST)"; printf ','
field DISCOUNT "$DISCOUNT"; printf ','; field UIDCOUNT "$UIDCOUNT"; printf ','; field HOSTCOUNT "$HOSTCOUNT"; printf ','; field BLOCKED "$BLOCKED"; printf ','
field TARGETS "$TARGETS"; printf ','; field LY2 "$LY2"; printf ','; field LY3 "$LY3"; printf ','
field VPN "$VPN"; printf ','; field VPN_IFACES "$VPN_IFACES"; printf ','; field DNS "$DNS"; printf ','; field IP4 "$IP4"; printf ','; field IP6 "$IP6"; printf ','; field KMAP "$KMAP"; printf ','
field PRELOG "$PRELOG"; printf ','; field LOGTAIL "$LOGTAIL"; printf ','
field DEV "$DEV"; printf ','; field ANDROID "$ANDROID"; printf ','; field API "$API"; printf ','; field KSU "$KSU"; printf ','; field SE "$SE"; printf ','; field UP "$UP"; printf ','; field EXTRA "$EXTRA"; printf ','
field LOADAVG "$LOADAVG"; printf ','; field CPU_COUNT "$CPU_COUNT"; printf ','; field MEM_PCT "$MEM_PCT"; printf ','; field MEM_TOTAL_MB "$MEM_TOTAL_MB"; printf ','; field MEM_USED_MB "$MEM_USED_MB"; printf ','
field DATA_TOTAL_MB "$DATA_TOTAL_MB"; printf ','; field DATA_USED_MB "$DATA_USED_MB"; printf ','; field DATA_AVAIL_MB "$DATA_AVAIL_MB"; printf ','; field DATA_PCT "$DATA_PCT"; printf ','; field SAMPLED_AT "$SAMPLED_AT"
printf '}\n'
