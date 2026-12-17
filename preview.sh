#!/system/bin/sh
# NEXUS Stage 4: dry-run only. This script never changes package/network state.
MOD=${0%/*}
echo 'NEXUS Stage 4 · 清理预览（只读，不执行）'
echo '以下仅为候选与风险展示；任何修改仍需用户逐项确认。'
echo 'PACKAGE | SCORE | CLASS | UID | STATE | DECISION'
sh "$MOD/intel.sh" scan | awk -F '\t' 'NR>1 {printf "%s | %s | %s | %s | %s | %s\n",$1,$2,$3,$4,$5,($7=="BLOCK"?"禁止处理":($3=="A"?"可人工复核":"仅供观察"))}'
echo ''
echo '执行边界：预览不会调用 pm disable、iptables、ip6tables、settings 或 hosts 写入。'
echo '若需人工执行，须单独使用 manage.sh apply <完整包名>；建议先确认恢复记录。'
