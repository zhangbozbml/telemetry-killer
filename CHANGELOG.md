# 更新日志

# Telemetry Killer v2.4.5 — 界面小修

- 顶部诊断横幅：读取成功后自动收起，失败或脚本异常时重新显示；加载中带转圈动画。
- 清理预览：原始文本改为结构化列表（A/B 计数、状态徽章、处理建议），D 类保护组件折叠为一行说明。
- 滚动渐入幅度减小、时长缩短，减轻快速滚动时的残影。
- 不改变任何拦截、禁用或恢复逻辑。

验证：Shell/JavaScript 语法与离线回归测试；未做真机测试。

---

# Telemetry Killer v2.4.4 — WebUI 动效升级

- 开关：弹簧滑块、按压拉伸、开启辉光与 ✓/✕ 状态标记。
- 页面：卡片与指标滚动渐入，指标数字弹出，进度条生长动画。
- Hero：网格流动、轨道旋转、品牌柱呼吸、状态点脉冲。
- 按钮：光泽扫过、弹簧按压；分段筛选与导航有过渡动画。
- 候选卡片：依次入场，勾选后整卡高亮，复选框放大反馈。
- 三层详情展开/收起改为平滑高度动画；Toast 弹簧入场。
- 全部动画只用 transform/opacity，并尊重系统“减少动态效果”设置。
- 不改变任何拦截、禁用或恢复逻辑。

验证：Shell/JavaScript 语法与离线回归测试；未做真机测试。

---

# Telemetry Killer v2.4.3 — WebUI 界面小修

- 候选卡片新增 A/B/D/全部筛选，扫描后默认只看 A 类，避免保护组件刷屏。
- 卡片按 A→B→D、未禁用优先、包名字母序排列。
- 修复顶部横幅与状态栏重叠：页面顶部预留安全区边距。
- 不改变任何拦截、禁用或恢复逻辑。

验证：Shell/JavaScript 语法与离线回归测试；未做真机测试。

---

# Telemetry Killer v2.4.2 — WebUI 升级

本版只升级 WebUI 与其数据接口，不新增拦截能力，默认仍为只读扫描、
智能自适应、不自动禁用应用。

## 变化

- **候选卡片**：扫描改用 Stage 4 情报输出，按 A/B/D 分级渲染卡片，
  显示 UID、状态、置信提示与证据；只有 A 类可勾选禁用，
  B 类明确标注证据不足，D 类保护组件禁止处理。不再手动复制包名。
- **清理预览**：WebUI 内可直接查看只读预览。
- **恢复中心**：可查看恢复状态、手动创建快照、执行回滚并查看结果。
- **网络模式开关**：智能/手动分段切换；切到手动前有风险确认。
  智能模式下第二、三层开关置灰并提示不会执行，避免误以为已生效。
- **激进档**：移除无实际作用的开关，改为“已停用”说明。
- **网络诊断**：WebUI 内可运行只读网络诊断。
- `dashboard.sh` 新增 `NETWORK_MODE` 输出，供 WebUI 正确显示当前模式。

## 验证状态

已做 Shell/JavaScript 语法检查与离线解析测试；未做真机测试。
安装前建议保留上一版 ZIP，先只读扫描确认卡片显示正常再操作。

---

# Telemetry Killer v2.4.1 — NEXUS Stage 4 安全修复版

v2.4.1 只修复 v2.4.0 审查中发现的 P0 安全与正确性问题，不新增拦截能力，
默认行为仍为只读扫描、智能自适应、不自动禁用应用、不插入网络规则。

## 修复内容

- **WebUI 配置解析**：`dashboard.sh` 不再把 `ENABLE=1 # 注释` 的注释读进配置值，
  开关状态与刷新间隔恢复正常；域名列表仍可完整读取。
- **WebUI 输入校验**：域名、刷新间隔、预检测模式和开关值在写入 `config.sh`
  前做白名单校验；网络连接列表删除内联 `onclick`，前端只向后端传数字 UID，
  包名由后端重新解析和校验，避免进程名/包名拼进 Shell 或 JavaScript。
- **hosts 安全门**：`post-fs-data.sh` 只有在
  `NETWORK_MODE=manual` 且 `LAYER_DNS=1` 时才生成 hosts；配置缺失时默认关闭。
  智能模式下不再出现 hosts 已挂载、service 阶段删文件却解除不了的问题。
- **B 类疑似包门槛**：`manage.sh apply` 默认只接受 A 类精确规则候选。
  B 类关键词疑似项必须显式使用 `--allow-suspect`，且首次禁用前必须成功创建
  恢复快照，否则拒绝执行。
- **UID 封禁校验**：新增统一校验。UID 必须是 >=10000 的独立应用 UID，
  只能对应一个非保护包；共享 UID、系统 UID、保护组件和漂移记录全部拒绝。
  `uidblock.sh del` 只接受数字 UID，备注做白名单清洗。
  iptables 重建逻辑合并到 `lib.sh` 一份实现，避免两份代码行为漂移。
- **网络观察顺序**：`netwatch.sh` 先刷新 UID→包名映射，再计算已封集合，
  首次运行或缓存过期时状态不再滞后。
- **恢复记录保护**：无法识别或恢复失败的交易记录会被保留，不再静默丢弃；
  旧版 `pm_changed` 只有全部恢复成功后才删除。
- **安装权限**：新增 `customize.sh`，安装时统一设置目录与脚本权限。

## 行为变化

- 以前能通过 WebUI 或命令行直接禁用的 B 类包，现在会被拒绝；
  人工核实后使用：`sh manage.sh apply --allow-suspect <完整包名>`。
- 以前允许封禁被 2–3 个包共享的 UID，现在一律拒绝。
- `extra_uids` 中的系统 UID、共享 UID、保护包或漂移记录在重建时会被跳过并记日志。

## 验证状态

本构建执行了 Shell 语法检查、WebUI JavaScript 语法检查，以及使用模拟
`pm/iptables` 的离线测试，覆盖配置解析、B 类门槛、UID 校验、hosts 安全门
与网络观察顺序。以上不等于 OnePlus PLQ110 / ColorOS / KernelSU 真机测试；
安装前仍建议保留上一版 ZIP，并先在只读模式确认扫描与预览结果。

---

# Telemetry Killer v2.4.0 — NEXUS Stage 4

## 本阶段目标
在 v2.3.0 Stage 3 的实际模块源码上叠加“智能识别与安全恢复”能力：
- 遥测情报库：精确规则命中与关键词疑似分层。
- 风险评分：A 类精确规则候选 85 分；B 类关键词疑似 25 分；保护组件 100 分并强制 BLOCK。分数是规则置信度提示，不是安全结论。
- 清理预览：只读展示，不执行禁用。
- 恢复中心：记录状态快照；回滚前要求输入 RESTORE，并在回滚前保存交易记录。
- 网络诊断：只读检查接口、VPN 快照、DNS、IPv4/IPv6 默认路由和防火墙链。

## 安全边界
- 默认不禁用任何应用；启动、刷新、扫描、预览均不执行清理。
- 保护名单包含 Google Play 服务、Google 框架、电话/通信、ColorOS OTA/系统核心组件。
- UID 无法确认或 UID < 10000 时强制 BLOCK。
- B 类仅为包名关键词疑似，不建议禁用。
- 本阶段不启用 iptables/ip6tables、DNS/hosts 拦截，不改 VPN、路由、DNS、MTU、TCP。
- 网络诊断输出不等于 VPN 连通性测试；真实连通性仍需设备端网络测试。
- 快照只记录，不保证可恢复系统外部变更；回滚仅恢复模块自身 manage.sh 记录的应用状态。

## 使用
安装前建议在 KernelSU 中保留上一版 ZIP。安装后：

```sh
MOD=/data/adb/modules/telemetry_killer
sh "$MOD/nexus.sh" intel
sh "$MOD/nexus.sh" preview
sh "$MOD/nexus.sh" netdiag
sh "$MOD/nexus.sh" recovery status
sh "$MOD/nexus.sh" recovery snapshot
```

恢复操作需要交互确认：

```sh
sh "$MOD/nexus.sh" recovery rollback
```

输入 `RESTORE` 才执行。也可使用原有：
`sh "$MOD/manage.sh" scan`
`sh "$MOD/manage.sh" apply <完整包名>`
`sh "$MOD/manage.sh" rollback`

`manage.sh apply` 仍会重新扫描、校验 UID 与保护名单；请只对你明确理解且确认的包逐项操作。

## 文件
- `intel.sh`：规则库与风险分层，只读。
- `preview.sh`：清理预览，只读。
- `netdiag.sh`：网络诊断，只读。
- `recovery.sh`：恢复快照与人工确认回滚。
- `nexus.sh`：统一命令入口。

## 验证状态
本构建执行了 Shell 语法检查、规则评分逻辑模拟、预览只读行为检查及 ZIP 完整性检查。
这些测试不等同于 OnePlus PLQ110 / ColorOS / KernelSU 真机测试。WebUI 本阶段尚未接入新的情报/恢复卡片；先提供独立 CLI 入口，避免未经设备验证改动 KSU WebView 命令桥。

---

# Telemetry Killer v2.3.0 NEXUS（科技数据驾驶舱 WebUI）

## 本次 WebUI 更新
- 采用 NEXUS 深空蓝/冰川青视觉体系：网格背景、轨道装饰、数据面板、统一状态色与响应式布局。
- 新增顶部六区锚点导航：总览、遥测情报、智能管理、网络防护、性能实验室、系统档案；导航仅进行页面定位，不增加额外 Root 桥接调用。
- 保留原有 KernelSU `window.ksu.exec` 命令桥、诊断读取、遥测扫描、逐项确认、回滚和网络观察逻辑。
- 移动端优先，宽屏自动扩展；支持 `prefers-reduced-motion`，避免不必要动画。
- 不伪造 CPU/内存/网络实时曲线或健康评分。现有底层未提供的数据不会显示为虚构实时值；性能区域当前主要展示已有系统运行状态。

## 安全原则
- `NETWORK_MODE=adaptive`、`LAYER_PM=0`、`LAYER_IPTABLES=0`、`LAYER_DNS=0` 为默认安全配置。
- 开机、后台服务和普通刷新不会自动禁用应用包。
- 网络防火墙、DNS/hosts 拦截默认关闭；WebUI 网络观察不等于自动封禁。
- 扫描只读；关键词只是初筛线索，不是遥测证据或安全结论。
- 应用禁用需用户明确选择包名并执行，操作可能影响相关功能。
- 静态检查不等于真机验证；KernelSU WebView/不同 ColorOS 版本仍需设备实测。

## 使用
在 KernelSU 模块页安装 ZIP，进入模块 WebUI。首次打开可点击“开始读取”载入诊断数据。

命令行扫描/执行/恢复：

```sh
sh /data/adb/modules/telemetry_killer/manage.sh scan
sh /data/adb/modules/telemetry_killer/manage.sh apply com.example.package
sh /data/adb/modules/telemetry_killer/manage.sh rollback
```

`scan` 只输出候选，不做修改。A 类候选也必须逐项人工确认；B 类关键词疑似项缺少额外证据时不建议禁用。

## NEXUS 第二阶段：设备资源数据面板
- `dashboard.sh` 增加只读资源快照：系统负载（1/5/15 分钟）、在线 CPU 核心数、`/proc/meminfo` 内存占用、`df /data` 存储占用及采样时间。
- WebUI 性能实验室显示内存与 `/data` 使用率进度条和容量数据。
- 所有指标在手动刷新首页时采样一次，不启动常驻轮询；系统负载明确不等同于 CPU 使用率。
- 数据源不可用时显示“不可用”，不使用估算值或虚构实时曲线。

### 第二阶段验证
- Shell `sh -n` 检查通过。
- WebUI 内嵌 JavaScript `node --check` 检查通过。
- 使用模拟 Android 命令环境执行 `dashboard.sh`，并由 Python 成功解析 JSON；资源字段均有返回。
- 上述为静态及模拟环境验证，不代表 ColorOS / KernelSU 真机验证。


## NEXUS 第三阶段：动态数据与网络拓扑
- 性能实验室增加内存、/data 存储和 1 分钟系统负载趋势图。每次用户手动刷新时追加一个采样点，最多保留 20 个点，仅保存在当前 WebUI 页面会话内。
- 不启动后台轮询、不写入持久化历史、不上传数据；关闭或重新打开 WebUI 后趋势重新开始。
- 网络防护增加只读拓扑快照：常见 VPN 虚拟接口名、IPv4/IPv6 默认路由、系统 DNS 属性和采样时间。接口名检测仅为线索，不代表 VPN 连通性验证。
- 网络拓扑只读，不修改 VPN、路由、DNS、MTU、TCP、防火墙或 hosts。
- 保留原有扫描、人工确认、回滚、连接观察和 KSU 命令桥。

### 第三阶段验证
- `sh -n dashboard.sh` 通过。
- 内嵌 JavaScript 语法解析通过。
- ZIP 完整性与模块根目录结构检查通过。
- 尚未在具体 ColorOS / KernelSU 真机上验证 UI 渲染、系统属性可读性及网络状态准确性。

---

# Telemetry Killer v2.2.1 WebUI 入口修复

- 页面先显示静态界面，不在 WebView 刚打开时立即执行 KSU shell 命令。
- 增加“开始读取”按钮，诊断由用户主动触发。
- 捕获前端全局错误与未处理异步异常，尽量避免启动异常无提示。
- 保留 v2.2.0 的批量只读诊断和网络安全默认策略。

安装后建议重启，再从 KernelSU 模块详情页打开 WebUI。若仍然点击完全无反应，问题更可能位于 KernelSU 管理器的 WebUI 调用/模块识别层，需要提供 KernelSU 管理器版本和模块详情页截图；本包无法单方面修复管理器自身故障。

---

# Telemetry Killer v2.2.0（智能自适应 / WebUI 流畅性修复）

## 本版重点
- WebUI 首页由二十多条并发 KSU 命令改为一次只读批量快照，避免命令通道被并发请求挤满。
- 刷新按钮增加防重入和状态反馈；首页读取失败会提示重试，不会假报刷新成功。
- KSU exec 超时器在执行前建立，避免同步回调时遗留超时任务。
- 网络连接列表仍按需采集，不在页面打开时自动执行。
- 诊断快照增加 ColorOS UID 限制表的只读路径探测；如果内核没有向用户空间导出对应文件，会明确显示“无法确认”，不会尝试修改内核表。
- 保留 v2.1 智能自适应安全默认：不创建模块防火墙拦截，不覆盖系统 DNS/hosts，不改 VPN、路由、MTU、TCP 参数；不增加常驻轮询守护。

## 关于截图中的两个内核表
截图提到 `app_wlan_socket_uid_limit_map` 与 `app_qcom_socket_uid_limit_map`。它们是否存在、是否包含 Google UID、是否处于生效状态，必须以本机内核实际导出的诊断信息为准。v2.2 只探测少数常见只读导出路径；“未导出”不代表不存在，也不代表一定在拦截。模块不会清空或篡改这些内核数据结构。

## 安装与回退
1. 在 KernelSU 中安装 ZIP 并重启。
2. 进入模块 WebUI，观察首页是否能快速显示；再点“刷新全部数据”验证不会重复排队。
3. 普通网络、VPN、Google Play 分别测试。
4. 如出现网络异常，先导出 WebUI 的智能自适应诊断内容和 KernelSU 安装/启动日志，不要开启手动防火墙/DNS 层。
5. 保留上一版 v2.1.0 ZIP 作为回退包。

## 验证边界
已进行 Shell 语法、WebUI JavaScript 语法、ZIP 完整性和首页采集路径检查；没有在 OnePlus PLQ110 真机运行，不能据此承诺实测网络速度提升或确认 ColorOS 内核拦截根因。

---

# Telemetry Killer v2.1.0 — 智能自适应

## 默认策略
- `NETWORK_MODE=adaptive`：智能自适应安全模式。
- `LAYER_IPTABLES=0`、`LAYER_DNS=0`：不添加 UID REJECT 规则、不覆盖系统 hosts。
- 保留系统 DNS / Private DNS、VPN、Google Play services、Google Play 商店及 IPv4/IPv6 路由。
- 保留第一层 OPlus 遥测包管理；受保护包仍由保护名单排除。
- 不启动常驻 OTA 轮询、常驻网络扫描或默认通知守护，减少唤醒和 CPU 开销。
- UID->包名映射使用 10 分钟缓存，减少重复调用 Package Manager。

## 智能诊断
执行：`sh /data/adb/modules/telemetry_killer/adaptive.sh status`
只读取 VPN/省电/路由/防火墙状态，不修改任何网络参数。

## 重要说明
本版本优化的是模块自身的后台开销与兼容性，不会凭空提高运营商/路由器带宽，也不承诺固定降低 ping。TCP、MTU、DNS、拥塞控制等参数保持系统默认，避免设备/网络差异导致倒退。

## 高级手动网络拦截
只有用户明确把 `NETWORK_MODE=manual`，并单独打开 `LAYER_IPTABLES=1` 或 `LAYER_DNS=1` 才允许网络层动作。手动模式可能影响 VPN、Google、私人 DNS 和 IPv4/IPv6；默认不推荐。

## 升级与回滚
升级前建议在 KernelSU 中保留旧版 ZIP。升级后重启，先验证普通网络、VPN、Google Play 服务、IPv4/IPv6。若异常，停用模块并重启。hosts systemless 覆盖解除也需要重启。

---

# Telemetry Killer v2.0.2（OnePlus / ColorOS 优先）

> **v2.0.2 网络安全默认配置：** IPv4/IPv6 UID 防火墙层（LAYER_IPTABLES）和 hosts 屏蔽层（LAYER_DNS）默认关闭。此版本优先保证 VPN、Google 服务及系统网络可用；请勿在未验证前开启这两层。Google Mainline Telemetry 不再由第一层禁用。


## 默认策略
- 默认仅保留应用包级禁用层；网络防火墙层与 hosts 层默认关闭，避免在未验证的 ROM 上影响 VPN、Google 服务和系统网络。
- 预检测默认 warn：不因某个预设包缺失或 OTA 后 UID 变化而阻断全部功能。
- 默认关闭常驻状态栏通知，减少后台唤醒；网络规则和防护不依赖通知守护。
- 如用户手动开启网络层，脚本才会尝试创建 IPv4/IPv6 UID 规则；本版本不建议在完成 VPN/Google 回归测试前开启。
- OTA 检查每 30 分钟读取 build fingerprint；变化后刷新动态 UID 映射与网络规则。
- 暂停/卸载仅恢复模块自己实际禁用的应用，并清理 TK_DENY 独立链。
- 默认不生成 hosts 覆盖文件；如手动开启 DNS 层，hosts 覆盖的挂载/解除需要重启生效。

## 安装
1. 在 KernelSU 管理器中安装本 ZIP。
2. 重启。
3. 打开模块 WebUI，先运行预检测，检查日志。
4. 保持网络层和 hosts 层关闭，先验证 VPN、Google Play 服务及普通网络；暂不建议开启这两层。

## 暂停与卸载
- 推荐先在 WebUI 将总开关设为关闭并点击“应用”，或将 config.sh 的 ENABLE 改为 0 后执行 refresh.sh。
- 不建议直接在 KernelSU 管理器中禁用模块来代替暂停：被禁用的模块不会再运行脚本，因此无法主动恢复之前已禁用的应用；请先执行模块内暂停/回滚，再在管理器中禁用。
- 暂停会立即清理模块防火墙链、恢复模块自己禁用的应用；hosts systemless 覆盖解除需要重启。
- 卸载脚本不修改私人 DNS，也不会启用安装前已由用户禁用的应用。

## 重要限制
- 仅按上传源码及静态检查构建；未在真实 OnePlus PLQ110 / ColorOS / KernelSU 设备上运行验证。
- netwatch 基于 `ss` 的可见连接，不能完整观测短连接、所有 UDP、DNS 查询或加密应用层遥测。
- IPv6 规则的可用性取决于 ROM 的 ip6tables/iptables-nft 环境；请用设备实际流量验证。
- hosts overlay 首次备份取决于 KernelSU 启动挂载时序；若设备已有其他 hosts 模块，建议先检查合并结果。
- 预设遥测包名单及域名并非对所有 ColorOS 版本通用；“遥测”判定需要结合具体设备日志验证。

---

