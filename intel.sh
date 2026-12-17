#!/system/bin/sh
# NEXUS Stage 4: evidence-based, read-only package intelligence.
MOD=${0%/*}
. "$MOD/lib.sh"
PROTECTED='com.android.systemui com.android.settings com.google.android.gms com.google.android.gsf com.android.vending com.google.android.permissioncontroller com.android.phone com.android.server.telecom com.oplus.ota com.oplus.romupdate com.oplus.upgradeguide com.oplus.launcher com.oplus.safecenter'
KNOWN='com.oplus.statistics.rom com.oplus.gleanerservice com.oplus.logtrial com.oplus.deepthinker com.oplus.dmp com.oplus.appsense com.oplus.matrix com.heytap.openid'
TOKENS='telemetry|analytics|statistic|logtrial|gleaner|dmp|deepthinker|appsense|matrix|onetrace|obrain|diag|report|metrics|feedback|crash|bugreport|usage|collect|track|monitor'
contains() { case " $1 " in *" $2 "*) return 0;; *) return 1;; esac; }
is_protected() { contains "$PROTECTED" "$1"; }
is_known() { contains "$KNOWN" "$1"; }
scan() {
  all=$(pm list packages -U 2>/dev/null) || all=
  disabled=$(pm list packages -d 2>/dev/null) || disabled=
  printf 'PACKAGE\tSCORE\tCLASS\tUID\tSTATE\tEVIDENCE\tACTION\n'
  printf '%s\n' "$all" | while IFS= read -r line; do
    pkg=$(printf '%s\n' "$line" | sed -n 's/^package:\([^ ]*\).*/\1/p')
    uid=$(printf '%s\n' "$line" | sed -n 's/.*uid:\([0-9][0-9]*\).*/\1/p')
    [ -n "$pkg" ] || continue
    state=enabled
    printf '%s\n' "$disabled" | grep -qx "package:$pkg" && state=disabled
    if is_protected "$pkg"; then
      printf '%s\t100\tD\t%s\t%s\t系统/Google/通信保护名单精确命中\tBLOCK\n' "$pkg" "${uid:-?}" "$state"
      continue
    fi
    if is_known "$pkg"; then
      score=85; cls=A; evidence='ColorOS/OPlus 精确规则库命中；仍需人工核验'
    else
      printf '%s\n' "$pkg" | grep -Eqi "$TOKENS" || continue
      score=25; cls=B; evidence='仅包名关键词命中；证据不足，不构成禁用建议'
    fi
    action=REVIEW
    case "$uid" in ''|*[!0-9]*) score=0; action=BLOCK; evidence="$evidence；UID 无法确认";;
      *) [ "$uid" -ge 10000 ] 2>/dev/null || { score=0; action=BLOCK; evidence="$evidence；系统/共享 UID 禁止处理"; } ;;
    esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$pkg" "$score" "$cls" "${uid:-?}" "$state" "$evidence" "$action"
  done
}
case "${1:-scan}" in
  scan) scan;;
  *) echo '用法: intel.sh scan'; exit 2;;
esac
