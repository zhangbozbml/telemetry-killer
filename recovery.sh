#!/system/bin/sh
# NEXUS Stage 4: preserve transaction evidence and invoke existing rollback safely.
MOD=${0%/*}
STATE=/data/adb/telemetry_killer
TX="$STATE/package_state.tsv"
HIST="$STATE/recovery"
mkdir -p "$HIST" 2>/dev/null || exit 1
stamp=$(date '+%Y%m%d-%H%M%S' 2>/dev/null)
case "${1:-status}" in
  snapshot)
    dest="$HIST/snapshot-$stamp"
    mkdir -p "$dest" || exit 1
    [ -f "$TX" ] && cp -p "$TX" "$dest/package_state.tsv" || : > "$dest/package_state.tsv"
    pm list packages -U > "$dest/installed.tsv" 2>/dev/null
    pm list packages -d > "$dest/disabled.tsv" 2>/dev/null
    date '+%Y-%m-%d %H:%M:%S %z' > "$dest/created_at.txt"
    echo "恢复快照已保存: $dest"
    echo "快照仅记录状态，不会改变任何应用。"
    ;;
  status)
    echo "恢复目录: $HIST"
    if [ -f "$TX" ]; then
      echo "待恢复交易记录:"
      cat "$TX"
    else echo "当前没有待恢复交易记录"; fi
    echo "历史快照:"
    ls -1 "$HIST" 2>/dev/null | tail -20
    ;;
  rollback)
    echo '即将恢复 Telemetry Killer 操作记录中的应用原始状态。'
    echo '输入 RESTORE 才会执行；其他输入均取消。'
    printf '> '
    read answer
    [ "$answer" = RESTORE ] || { echo '已取消'; exit 0; }
    # Preserve transaction evidence before invoking rollback.
    [ -f "$TX" ] && cp -p "$TX" "$HIST/pre-rollback-$stamp.tsv"
    sh "$MOD/manage.sh" rollback
    echo "恢复命令已执行。若仍有失败项，manage.sh 会保留未完成记录。"
    ;;
  *) echo '用法: recovery.sh status | snapshot | rollback'; exit 2;;
esac
