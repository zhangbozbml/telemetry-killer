#!/system/bin/sh
# Telemetry Killer v2.4.1: scan-first package manager. B-class suspects need --allow-suspect.
MOD=${0%/*}
. "$MOD/lib.sh"
STATE=/data/adb/telemetry_killer
TX="$STATE/package_state.tsv"
PROTECTED='com.android.systemui com.android.settings com.google.android.gms com.google.android.gsf com.android.vending com.google.android.permissioncontroller com.android.phone com.android.server.telecom com.oplus.ota com.oplus.romupdate com.oplus.upgradeguide com.oplus.launcher com.oplus.safecenter'
TOKENS='telemetry|analytics|statistic|logtrial|gleaner|dmp|deepthinker|appsense|matrix|onetrace|obrain|diag|report|metrics|feedback|crash|bugreport|usage|collect|track|monitor'

is_protected() { for x in $PROTECTED; do [ "$x" = "$1" ] && return 0; done; return 1; }
valid_pkg() { case "$1" in ''|*[!A-Za-z0-9._]*) return 1;; esac; return 0; }
scan() {
  echo 'Telemetry Killer v2.4.1 · 只读扫描（不会修改应用）'
  echo '风险级别说明：A=规则库候选（仍需人工确认）；B=关键词疑似（证据不足）；D=保护组件'
  echo 'PACKAGE<TAB>LEVEL<TAB>UID<TAB>STATUS<TAB>REASON'
  ALL_PKGS=$(pm list packages -U 2>/dev/null)
  DISABLED_PKGS=$(pm list packages -d 2>/dev/null)
  printf '%s\n' "$ALL_PKGS" | while IFS= read -r line; do
    pkg=$(printf '%s\n' "$line" | sed -n 's/^package:\([^ ]*\).*/\1/p')
    uid=$(printf '%s\n' "$line" | sed -n 's/.*uid:\([0-9]*\).*/\1/p')
    [ -n "$pkg" ] || continue
    if is_protected "$pkg"; then
      printf '%s\tD\t%s\t保护\t核心系统/Google/通信组件保护名单\n' "$pkg" "${uid:-?}"
      continue
    fi
    case "$pkg" in
      com.oplus.statistics.rom|com.oplus.gleanerservice|com.oplus.logtrial|com.oplus.deepthinker|com.oplus.dmp|com.oplus.appsense|com.oplus.matrix|com.heytap.openid)
        level=A; reason='ColorOS/OPlus 规则库命中；仍需逐项确认';;
      *)
        printf '%s\n' "$pkg" | grep -Eqi "$TOKENS" || continue
        level=B; reason='包名关键词命中；仅为疑似遥测，不代表可安全禁用';;
    esac
    if printf '%s\n' "$DISABLED_PKGS" | grep -qx "package:$pkg"; then status=disabled; else status=enabled; fi
    [ "${uid:-0}" -ge 10000 ] 2>/dev/null || { level=B; reason="$reason；系统/共享UID，禁止本工具自动处理"; }
    printf '%s\t%s\t%s\t%s\t%s\n' "$pkg" "$level" "${uid:-?}" "$status" "$reason"
  done
}
apply_one() {
  pkg="$1"; valid_pkg "$pkg" || { echo "拒绝：无效包名 $pkg"; return 1; }
  is_protected "$pkg" && { echo "拒绝：$pkg 属于保护组件"; return 1; }
  # Only act on a package surfaced by the current read-only candidate scan.
  # A-class exact-rule candidates may be applied after user confirmation.
  # B-class keyword suspects are blocked unless --allow-suspect was given.
  level=$(scan | awk -F '\t' -v P="$pkg" '$1==P {print $2; exit}')
  case "$level" in
    A) : ;;
    B)
      if [ "${ALLOW_SUSPECT:-0}" != "1" ]; then
        echo "拒绝：$pkg 只是 B 类关键词疑似项，证据不足。如已人工核实，请使用 manage.sh apply --allow-suspect $pkg"
        return 1
      fi
      echo "警告：$pkg 为 B 类关键词疑似项，已按 --allow-suspect 继续"
      ;;
    *) echo "拒绝：$pkg 不在当前 A/B 遥测候选清单中"; return 1 ;;
  esac
  installed=$(pm list packages -U 2>/dev/null | grep -F "package:$pkg ")
  [ -n "$installed" ] || { echo "拒绝：未找到已安装包 $pkg"; return 1; }
  uid=$(printf '%s\n' "$installed" | sed -n 's/.*uid:\([0-9]*\).*/\1/p' | head -1)
  case "$uid" in ''|*[!0-9]*) echo "拒绝：无法确认 $pkg UID"; return 1;; esac
  [ "$uid" -ge 10000 ] || { echo "拒绝：$pkg UID=$uid，属于系统/共享UID范围"; return 1; }
  pm list packages -d 2>/dev/null | grep -qx "package:$pkg" && { echo "跳过：$pkg 原本已禁用"; return 0; }
  mkdir -p "$STATE" || return 1
  if [ "${SNAPSHOT_DONE:-0}" != "1" ]; then
    sh "$MOD/recovery.sh" snapshot >/dev/null 2>&1 || { echo "拒绝：无法创建恢复快照，未执行禁用"; return 1; }
    SNAPSHOT_DONE=1
  fi
  grep -Fqx "$pkg|enabled" "$TX" 2>/dev/null || printf '%s|enabled\n' "$pkg" >> "$TX"
  if pm disable-user --user 0 "$pkg" >/dev/null 2>&1 && pm list packages -d 2>/dev/null | grep -qx "package:$pkg"; then
    echo "已禁用并记录原始状态：$pkg（可用 manage.sh rollback 恢复）"
    tk_log "[v2.4.1] 用户确认后禁用 $pkg；级别=$level；原状态=enabled"
    return 0
  fi
  echo "失败：$pkg 禁用未通过验证；尝试立即恢复"
  pm enable --user 0 "$pkg" >/dev/null 2>&1
  grep -Fvx "$pkg|enabled" "$TX" > "$TX.tmp.$$" 2>/dev/null && mv -f "$TX.tmp.$$" "$TX" || rm -f "$TX.tmp.$$"
  return 1
}
rollback() {
  [ -f "$TX" ] || { echo '没有本模块操作记录'; return 0; }
  tmp="$TX.tmp.$$"; : > "$tmp"
  while IFS='|' read -r pkg original; do
    if ! valid_pkg "$pkg"; then
      [ -n "$pkg" ] && { echo "$pkg|$original" >> "$tmp"; echo "保留无法识别的恢复记录：$pkg"; }
      continue
    fi
    case "$original" in
      enabled)
        if pm enable --user 0 "$pkg" >/dev/null 2>&1 && ! pm list packages -d 2>/dev/null | grep -qxF "package:$pkg"; then
          echo "已恢复：$pkg"
        else echo "$pkg|$original" >> "$tmp"; echo "恢复失败，保留记录：$pkg"; fi;;
      disabled)
        if pm disable-user --user 0 "$pkg" >/dev/null 2>&1 && pm list packages -d 2>/dev/null | grep -qxF "package:$pkg"; then
          echo "已恢复禁用状态：$pkg"
        else echo "$pkg|$original" >> "$tmp"; echo "恢复失败，保留记录：$pkg"; fi;;
      *) echo "$pkg|$original" >> "$tmp"; echo "保留未知原始状态的恢复记录：$pkg" ;;
    esac
  done < "$TX"
  if [ -s "$tmp" ]; then mv -f "$tmp" "$TX"; else rm -f "$tmp" "$TX"; fi
}
case "${1:-scan}" in
  scan) scan;;
  apply)
    shift; ALLOW_SUSPECT=0; pkgs=""
    for arg in "$@"; do
      case "$arg" in
        --allow-suspect) ALLOW_SUSPECT=1 ;;
        --*) echo "拒绝：未知选项 $arg"; exit 2 ;;
        *) pkgs="$pkgs $arg" ;;
      esac
    done
    [ -n "$pkgs" ] || { echo '用法：manage.sh apply [--allow-suspect] package.name [package.name ...]'; exit 2; }
    rc=0; for p in $pkgs; do apply_one "$p" || rc=1; done; exit "$rc" ;;
  rollback) rollback;;
  *) echo '用法：manage.sh scan | apply [--allow-suspect] package.name [...] | rollback'; exit 2;;
esac
