#!/system/bin/sh
# NEXUS Stage 4 command entry.
MOD=${0%/*}
case "${1:-help}" in
  intel) exec sh "$MOD/intel.sh" scan;;
  preview) exec sh "$MOD/preview.sh";;
  netdiag) exec sh "$MOD/netdiag.sh";;
  recovery) shift; exec sh "$MOD/recovery.sh" "${1:-status}";;
  help|*)
    echo 'NEXUS Stage 4 commands:'
    echo '  sh nexus.sh intel       # evidence-based package intelligence (read-only)'
    echo '  sh nexus.sh preview     # cleanup dry-run (read-only)'
    echo '  sh nexus.sh netdiag     # VPN/DNS/IPv4/IPv6/firewall read-only diagnosis'
    echo '  sh nexus.sh recovery status|snapshot|rollback'
    ;;
esac
