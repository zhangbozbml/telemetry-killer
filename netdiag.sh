#!/system/bin/sh
# NEXUS Stage 4: read-only network diagnostic. No route/DNS/firewall mutation.
echo 'NEXUS Stage 4 · 网络状态只读诊断'
echo "采样时间: $(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
echo "设备: $(getprop ro.product.model 2>/dev/null) | Android $(getprop ro.build.version.release 2>/dev/null) | API $(getprop ro.build.version.sdk 2>/dev/null)"
echo ''
echo '[VPN / 网络接口]'
found=0
for p in /sys/class/net/*; do
  [ -e "$p" ] || continue
  n=${p##*/}
  case "$n" in lo) continue;; esac
  printf '%s ' "$n"
  found=1
done
[ "$found" = 1 ] || echo '接口信息不可用'
echo ''
echo '[Connectivity VPN 快照]'
if command -v dumpsys >/dev/null 2>&1; then
  dumpsys connectivity 2>/dev/null | grep -Ei 'TRANSPORT_VPN|type: VPN|VPN.*(CONNECTED|connected)' | head -12
  [ "${PIPESTATUS:-}" ] >/dev/null 2>&1
else echo 'dumpsys 不可用'; fi
echo ''
echo '[IPv4 默认路由]'
ip -4 route show default 2>/dev/null | head -5
echo '[IPv6 默认路由]'
ip -6 route show default 2>/dev/null | head -5
echo ''
echo '[DNS 属性]'
for k in net.dns1 net.dns2 net.dns3 net.dns4; do v=$(getprop "$k" 2>/dev/null); [ -n "$v" ] && echo "$k=$v"; done
echo ''
echo '[防火墙规则计数（只读）]'
for c in iptables ip6tables; do
  if command -v "$c" >/dev/null 2>&1; then
    n=$("$c" -S TK_DENY 2>/dev/null | wc -l | tr -d ' ')
    echo "$c TK_DENY lines=$n"
  else echo "$c unavailable"; fi
done
echo ''
echo '说明：接口名或路由存在不等于 VPN 已连通；本诊断不修改 VPN、DNS、路由、MTU、TCP、防火墙或 hosts。'
