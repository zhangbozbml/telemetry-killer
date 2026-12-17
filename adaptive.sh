#!/system/bin/sh
# Read-only adaptive diagnostics. Never changes routes, DNS, TCP, firewall or VPN.
MODE=${1:-status}
case "$MODE" in
  status)
    echo "Telemetry Killer 智能自适应状态"
    echo "设备: $(getprop ro.product.model)"
    echo "Android: $(getprop ro.build.version.release) / API $(getprop ro.build.version.sdk)"
    echo "省电模式: $(settings get global low_power 2>/dev/null)"
    echo "数据节省: $(settings get global restrict_background_data 2>/dev/null)"
    if dumpsys connectivity 2>/dev/null | grep -Eqi 'TRANSPORT_VPN|type: VPN|VPN.*CONNECTED'; then
      echo "VPN: 检测到 VPN 网络（只读检测）"
    else
      echo "VPN: 未能从 Connectivity 快照确认 VPN（不代表没有 VPN）"
    fi
    echo "IPv4: $(ip -4 route show default 2>/dev/null | head -1)"
    echo "IPv6: $(ip -6 route show default 2>/dev/null | head -1)"
    echo "防火墙链: $(iptables -S TK_DENY 2>/dev/null | wc -l | tr -d ' ') 条（智能模式应为 0）"
    echo "DNS/hosts: 智能模式不覆盖系统 hosts"
    echo "策略: 不改 TCP 缓冲区、拥塞控制、DNS、MTU 或路由；只减少模块后台工作"
    ;;
  *) echo "用法: adaptive.sh status"; exit 1 ;;
esac
