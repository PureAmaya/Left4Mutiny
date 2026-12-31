# Left4Mutiny — L4D2 战役反水娱乐插件套件

[简体中文](README.md) | [English](README_EN.md)

> [!IMPORTANT]
> **使用前说明**
> 本插件套件为**纯娱乐向**扩展，并非竞技或平衡对抗类插件。
> **推荐在朋友、群友等彼此熟悉、氛围融洽的开黑房间中使用**，为战役合作增添更多欢乐与互动。
> **不建议在面向陌生人的公共服务器部署**：由于包含反水扮演特感/坦克、友伤播报、甩锅榜单等互动玩法，在缺乏熟人默契的公开环境中，容易引发争执、恶意针对、言语冲突等不良体验。

**Left4Mutiny** 是一套面向《求生之路2》战役（`coop`）与写实（`realism`）模式的临时反水娱乐插件套件。在不改变原版战役基本流程的前提下，玩家可在对局中临时切换至感染者阵营扮演特感或坦克；生命次数用尽、坦克阵亡或全员进入终点安全屋后，玩家会自动返回幸存者阵营，正常完成过关与换图结算。

---

## 实机预览

| 功能总控菜单 (`!mmenu`) | 特感视角与生还者穿墙轮廓 |
| :---: | :---: |
| ![功能总控菜单](docs/screenshots/01-main-menu.png)<br><sub>一站式操作面板，集中提供主动反水、个人意愿、本关投票暂停、甩锅、战绩查询及管理员控制入口</sub> | ![特感视角展示](docs/screenshots/02-infected-view.png)<br><sub>切换至感染者阵营后提供对抗风格 HUD、生还者穿墙轮廓高亮与可攀爬梯子指引</sub> |

| 灵魂态特感选点重生 | Tank 接管与转交 (`!mpasstank`) |
| :---: | :---: |
| ![特感选点重生](docs/screenshots/03-infected-respawn.png)<br><sub>支持 `R` 键切换特感类型、`E` 键一键传送至生还者附近，寻找隐蔽位置左键复活出击</sub> | ![Tank 接管展示](docs/screenshots/04-tank-takeover.png)<br><sub>接管 Tank 后弹出转交菜单，支持指定队友、随机转交或交还给 AI，并带未命中自动交还机制</sub> |

| 黑枪实时记录与排行 (`!mffstats`) | 战役反水战绩结算 (`!mstats`) |
| :---: | :---: |
| ![黑枪记录展示](docs/screenshots/05-ff-stats.png)<br><sub>实时播报友伤武器、命中部位与伤害值，汇总本局黑枪榜单，受击达阈值还可触发反击变身邀请</sub> | ![反水战绩展示](docs/screenshots/06-mutiny-stats.png)<br><sub>随时查看或过关自动结算反水次数、特感伤害、控人、秒妹高手等趣味战绩与称号颁奖</sub> |

---

## 核心玩法与特色

- **功能菜单（`!mmenu`）**：打开菜单即可直接完成申请反水、转交坦克、设置个人意愿、投票开关、向队友甩锅、查看战绩等常用操作；管理员也可在 `!mmenu` 或 SourceMod 原生 **`!admin` 管理菜单**中执行指定变身、召回、开关与重载。
- **个人意愿设置（`!mpref`）**：可分别开关“普通特感参与意愿”与“坦克接管意愿”。设置会自动保存，退出重进或重启服务器后仍可保持，每次进服会在聊天栏提示当前意愿状态。
- **玩家投票临时开关（`!mvotemutiny`）**：遇到高难地图或救援关想专注过关时，玩家可随时发起投票临时暂停本关反水功能（下一关自动恢复），也可再次投票提前恢复。
- **存活主动反水（`!mutiny` / `!mturn`）**：存活幸存者可主动申请变身特感，全房预警倒计时结束后进入灵魂状态自由选点复活（支持左键复活、`E` 键传送至生还者附近、`R` 键切换特感）。
- **坦克接管与转交（`!mpasstank` / `!mtank`）**：坦克出现时向全房预警并自动分配给符合条件的生还者；驾驶期间可随时打开转交菜单（指定玩家 / 随机玩家 / 交给 AI，自动过滤不愿接管坦克的玩家），并支持长时间未命中生还者自动交还给 AI。
- **阵亡客串特感（`!mrevenge`）**：幸存者阵亡等待救援期间，可申请客串特感参与对局，在被队友救活前不限复活次数；若此前被队友误杀，还会触发专属复仇播报。
- **黑枪实时播报、排行与反击邀请（`!mffstats` / `!mffrank`）**：实时播报友军误伤的武器、命中部位与伤害（自动合并连发与火焰伤害减少刷屏），并在过关与战役结局汇总战报；累计承受队友友伤达阈值时还会弹出可选的**黑枪反击变身邀请**（受特感名额与个人意愿限制，成功或失败均清晰通知）。
- **团灭甩锅大会（`!mblame`）**：团灭时自动回顾本局表现并展示各项榜单（惊扰 Witch 仅在实际造成伤害时计入），平时也可输入 `!mblame 玩家名` 进行互动。
- **战役战绩结算（`!mstats`）**：统计本战役反水次数、特感输出、击杀人类特感、驾驶坦克次数及「秒妹高手」（无伤击杀 Witch）等数据。
- **原生三语支持（简中 / 繁中 / 英文）**：全部聊天播报、屏幕提示、菜单与控制台详表均按每位玩家的客户端语言自动切换显示。
- **对局保护与自愈**：
  - 全员进入终点安全屋时自动召回所有反水玩家；换关瞬间若仍有玩家滞留在感染者阵营，下一关加载后自动切回幸存者。
  - 回归幸存者后自动刷新第一人称手臂模型，避免出现武器漂浮无手的问题。
  - Charger 将生还者撞飞出地图时拦截致死，拉回安全位置改为倒地等待救援。
  - 原角色由 AI 托管期间启用辅助解控与智能回血策略，并避开挂机（IDLE）玩家的 Bot。
- **可选新版本更新检测**：若服务器安装了 `SteamWorks` 扩展，开服或换图时会自动检测 GitHub Releases 新版本并向管理员提示（未安装扩展时静默跳过，无额外依赖）。

---

## 常用指令

### 玩家指令

| 指令 | 说明 |
| :--- | :--- |
| `!mmenu` | 打开反水娱乐功能菜单 |
| `!mpref` / `!mutinyopt` | 打开个人意愿设置（独立开关普通特感与坦克） |
| `!mvotemutiny` | 发起投票临时暂停或恢复本关反水功能 |
| `!mutiny` / `!mturn` | 存活状态下申请主动反水 |
| `!mcancel` | 取消反水倒计时，或提前结束反水返回幸存者阵营 |
| `!mback` | 提前结束反水，返回幸存者阵营 |
| `!mpasstank` / `!mtank` | 控制坦克时打开转交菜单（指定玩家 / 随机玩家 / 交给 AI） |
| `!mrevenge` | 阵亡后申请客串特感 |
| `!mffstats` / `!mffrank` | 查看黑枪战绩排行与控制台详表 |
| `!mblame [玩家名]` | 查看甩锅榜单，或向指定队友互动甩锅 |
| `!mstats` | 查看当前战役的反水娱乐战绩 |
| `!mhelp` | 查看玩法说明与指令列表 |

### 灵魂状态操作

- **鼠标左键**：在当前位置复活（需处于生还者视野外且保持安全距离）
- **`E` 键**：传送至生还者附近的隐蔽位置
- **`R` 键**：切换特感类型
- **`!mcancel` / `!mback`**：提前结束反水，返回幸存者阵营

### 管理员指令（同时集成于 `!mmenu` 与 `!admin`）

| 指令 | 说明 |
| :--- | :--- |
| `!mforceturn` / `!mutiny_force_turn [玩家] [特感]` | 打开选人菜单或直接将指定玩家变为特感/坦克 |
| `!mforceback` / `!mutiny_force_back [玩家]` | 召回指定或全部反水玩家 |
| `!mtoggle` / `!mutiny_toggle [0\|1]` | 在线开启或关闭全部反水功能，无需重启服务器 |
| `!mreload` / `!mutiny_reload` | 召回反水玩家并热重载全部模块与配置 |

---

## 兼容性说明

### 运行环境与依赖

| 组件 | 要求 | 说明 |
| :--- | :--- | :--- |
| **SourceMod** | `1.11` / `1.12` | 需启用自带的 `clientprefs`、`sdktools`、`sdkhooks` |
| **Left 4 DHooks Direct** | `1.155` – `1.168+` | 向下兼容旧版；**推荐 `1.168+`**，将自动启用封堵导航网格避让、引擎 PVS 视野初筛、不重置数据复活与地图就绪回调 |
| **Admin Menu (`adminmenu.smx`)** | 可选 | 启用时自动在 `!admin` 中注册「反水娱乐管理」分类 |
| **SteamWorks 扩展** | 可选 | 启用时支持自动检测 GitHub 新版本并提醒管理员；未安装时静默跳过 |

### 常见插件与地图兼容情况

- **多人合作插件**：兼容 `bots(coop)`、`Transition Restore Fix`、`Survivor Chat Select`、`l4d2_more_medical` 等常见多人服组合（全状态按 `MAXPLAYERS + 1` 设计，原地 1:1 保留托管 Bot）。
- **尸潮与辅助插件**：不修改全局尸潮、普感数量或物资类 ConVar，可与 `Common Infected Regulator`、`WeaponHandling`、`Charger_Collision_Patch`、`Witch_Target_Patch`、`Defib_Fix` 等插件共存。
- **第三方战役地图**：自动检测并跳过带剧情命名、自定义模型或挂载通关道具的 Boss 坦克，保障剧情触发与道具正常掉落。
- **指令命名隔离**：全部插件指令统一以 `m` 开头，减少与投票、传送、商店、角色选择等常见插件的指令冲突。

---

## 安装与部署

1. 从 [GitHub Releases](https://github.com/PureAmaya/Left4Mutiny/releases) 下载发布包：
   - **首次安装**：使用 `Left4Mutiny-vX.Y.Z.zip`（含插件、翻译与默认配置）。
   - **升级更新（保留已有配置）**：使用 `Left4Mutiny-vX.Y.Z-nocfg.zip`。
2. 将压缩包内 `Left4Mutiny/left4dead2/` 目录合并上传至服务器的 `left4dead2/` 目录：
   - 插件文件：`addons/sourcemod/plugins/l4d2_mutiny_*.smx`
   - 翻译文件：`addons/sourcemod/translations/l4d2_mutiny.phrases.txt`
   - 配置文件：`cfg/sourcemod/l4d2_mutiny_*.cfg`
3. 重启服务器或切换地图即可生效。

---

## 常用配置项

所有配置项均附带中文注释，可在 `cfg/sourcemod/l4d2_mutiny_*.cfg` 中按需调整：

| 配置文件 | 关键配置项 | 说明 |
| :--- | :--- | :--- |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_enable` | 插件总开关（`1` 开启 / `0` 关闭） |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_player_divisor` | 特感名额除数（默认 `3`，即每 3 人开放 1 个特感名额） |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_tank_min_players` | 允许玩家接管坦克的最低人数门槛 |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_tank_max_active` | 同时允许玩家控制坦克的数量上限（默认 `1`，设为 `0` 关闭玩家接管坦克） |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_tank_bypass_slot_limit` | 坦克是否不受特感名额上限限制且不占用普通特感名额（默认 `1` 允许） |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_max_spawns` | 单次反水允许的最大特感阵亡次数（默认 `4`） |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_vote_enable` / `ratio` / `cooldown` | 玩家投票临时开关反水（`!mvotemutiny`）的开关、通过比例与冷却 |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_update_check` | 是否在安装 SteamWorks 时检测 GitHub 新版本并提醒管理员（默认 `1`） |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_si_hp_mult` / `dmg_mult` | 人类普通特感的血量与伤害倍率 |
| `l4d2_mutiny_core.cfg` | `l4d2_mutiny_tank_hp_mult` / `dmg_mult` | 人类坦克的血量与伤害倍率 |
| `l4d2_mutiny_voluntary.cfg` | `l4d2_mutiny_voluntary_delay` | 主动反水的预警倒计时秒数 |
| `l4d2_mutiny_tank.cfg` | `l4d2_mutiny_tank_frust_time` | 坦克长时间未命中生还者自动交还 AI 的秒数 |
| `l4d2_mutiny_tank.cfg` | `l4d2_mutiny_tank_auto_menu` | 成为坦克后是否自动弹出转交菜单（5 秒无操作自动关闭） |
| `l4d2_mutiny_revenge.cfg` | `l4d2_mutiny_death_tk_only` | 阵亡客串范围（`0` 任意死亡可玩 / `1` 仅被误杀可玩） |
| `l4d2_mutiny_ffking.cfg` | `l4d2_mutiny_ff_summary_mode` | 黑枪汇总模式（`0` 关闭 / `1` 仅结局 / `2` 每关与结局） |
| `l4d2_mutiny_ffking.cfg` | `l4d2_mutiny_ff_revenge_enable` / `threshold` | 被队友黑枪超阈值时的反击变身邀请开关与伤害阈值（默认开启，`50` 伤） |
| `l4d2_mutiny_blame.cfg` | `l4d2_mutiny_blame_on_wipe` | 团灭时是否自动播报本局回顾 |

---

## 本地编译

```bash
bash scripts/setup_deps.sh   # 下载 SourceMod 编译器与最新 left4dhooks 头文件
bash scripts/compile.sh      # 编译全部 7 个插件到 build/plugins/
```

更详细的技术架构与模块说明请参阅 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

---

## 开源许可

本项目采用 **MIT + NO CLAUDE License (MITNC-1.0)** 许可协议，详情请参阅 [LICENSE](LICENSE)。
