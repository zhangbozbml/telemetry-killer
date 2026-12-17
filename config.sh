#!/system/bin/sh
# ============================================================================
#  Telemetry Killer - 全局配置（所有开关都在这里改）
#  改完保存，重启手机 或 执行 /data/adb/modules/telemetry_killer/refresh.sh 生效
# ============================================================================

# ---------- 总开关 ----------
ENABLE=1              # 1=启用隐私保护  0=完全停用
NETWORK_MODE=adaptive # adaptive=智能自适应（安全默认）；manual=允许手动启用网络拦截

# ---------- 预检测（执行前风险扫描）----------
# strict = 发现高危项就拦截，不执行任何防护层（默认，推荐）
# warn   = 只记警告，照常执行
# off    = 关闭预检测
PRECHECK_MODE=warn

# 预检测报告路径
PRECHECK_LOG=/data/adb/telemetry-killer-precheck.log

# ---------- 三层开关 ----------
LAYER_PM=0            # v2.3.0：默认只识别/预览，禁止开机自动禁用
LAYER_IPTABLES=0      # 第二层：智能模式强制关闭；仅 NETWORK_MODE=manual 时允许
LAYER_DNS=0           # 第三层：智能模式强制关闭；仅 NETWORK_MODE=manual 时允许

# ---------- 激进档（UID=1000 系统共享包，风险高）----------
AGGRESSIVE=0          # 1=连系统共享遥测包一起禁（可能影响推送/云同步）

# ---------- 通知栏状态 ----------
NOTIFY=0              # 1=状态栏显示防护状态；默认关闭以降低常驻开销
NOTIFY_TAG=telemetry-killer
NOTIFY_TITLE="Telemetry Killer"
REFRESH_SEC=1800      # 手动通知模式刷新间隔（秒）；智能模式不启动常驻通知

# ---------- 第三层：hosts 屏蔽的遥测域名 ----------
# 每行一个域名，模块生成 systemless /system/etc/hosts 指向 0.0.0.0
# 可自行增删；改完执行 refresh.sh 重新生成（重启后挂载生效）
# 来源：本机 APK 实测提取（dmp/OpenID/LogTrial）+ OPlus 公开遥测端点
# 注：statistics.rom 用云端下发动态域名(dcs_dynamic_url)，hosts 拦不住，靠第二层 UID 断网兜底
HOSTS_BLOCK_LIST="applog.oppomobile.com log.oppomobile.com applog.heytapmobi.com log.heytapmobi.com stat.mobiledata.oppo.com data.colorsos.com client.oppomobile.com openid.oppomobile.com sso.oppomobile.com push.oppomobile.com omes-sec.heytapmobi.com u.bot.heytapmobi.com bot-asr-cn.heytapmobi.com speechassist.heytap.com kbd-ime-cn.heytapmobi.com"

# ---------- 日志 ----------
LOG_FILE=/data/adb/telemetry-killer.log
LOG_MAX_LINES=300     # 日志最多保留行数，防止无限增长

# ============================================================================
#  目标包定义
# ============================================================================

# 独立 UID 遥测包 -> 可 pm 禁用 + iptables 按 UID 断网（pkg:uid）
UID_BLOCK_TARGETS="
com.oplus.statistics.rom:10116
com.oplus.gleanerservice:10548
com.oplus.logtrial:10549
com.oplus.deepthinker:10233
com.oplus.dmp:10157
com.oplus.appsense:10282
com.oplus.matrix:10200
com.heytap.openid:10137
"

# 安全禁用档（独立 UID + google mainline telemetry）
DISABLE_SAFE="
com.oplus.statistics.rom
com.oplus.gleanerservice
com.oplus.logtrial
com.oplus.deepthinker
com.oplus.dmp
com.oplus.appsense
com.oplus.matrix
com.heytap.openid
"

# 激进档：UID=1000 系统共享，iptables 无法按 UID 封，只能 pm 禁用
DISABLE_AGGRESSIVE="
com.oplus.onetrace
com.oplus.obrain
com.oplus.sau
com.oplus.sauhelper
com.oplus.postmanservice
com.oplus.trafficmonitor
com.oplus.atlas
com.heytap.mcs
com.oplus.nas
"
