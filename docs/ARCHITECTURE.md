# Left4Mutiny (`l4d2_mutiny`) 技术架构与模块说明

> **核心定位**：面向 **Left 4 Dead 2 战役与写实模式（Coop / Realism）** 的临时反水娱乐插件套件。
> 基于 **SourceMod 1.11 / 1.12** 与 **Left 4 DHooks Direct（兼容 1.155–1.168+）**，采用 **模块化核心（Core + 7 个内聚子文件）+ 6 个独立功能插件** 架构，支持中简/中繁/英三语，兼顾趣味体验、战役稳定性与多人服生态兼容。

---

## 1. 项目目录与模块划分

```text
Left4Mutiny/
├── README.md                                # 中文说明文档（面向服主与玩家）
├── README_EN.md                             # 英文说明文档
├── CHANGELOG.md                             # 版本更新日志
├── AGENTS.md                                # 协作维护与文案/多语言规范
├── LICENSE                                  # MIT + NO CLAUDE License (MITNC-1.0)
├── .github/workflows/
│   ├── build.yml                            # Push / PR 自动编译校验
│   └── release.yml                          # 推送 v* 标签自动打包并发布 GitHub Release
├── docs/
│   └── ARCHITECTURE.md                      # 本文档：架构、状态机与兼容设计
├── addons/sourcemod/
│   ├── scripting/
│   │   ├── include/
│   │   │   └── l4d2_mutiny.inc              # 公共枚举、Native/Forward 契约与三语/颜色封装
│   │   ├── l4d2_mutiny_core.sp              # [核心入口] 生命周期、事件、伤害钩子、主循环
│   │   ├── l4d2_mutiny_core/                # [核心子模块]
│   │   │   ├── menus_admin.inc              #   !mhelp / !mpref / !mmenu / 管理员指令与聊天监听
│   │   │   ├── vote_adminmenu.inc           #   !mvotemutiny 投票开关 & SourceMod !admin 集成
│   │   │   ├── update_check.inc             #   可选 SteamWorks GitHub Releases 新版本检测
│   │   │   ├── spawn_warp.inc               #   NavMesh/PVS/LOS 选点、灵魂态操作与远距离传送
│   │   │   ├── state_return.inc             #   反水状态机、安全回归、手臂刷新与跨关自愈
│   │   │   ├── visuals_glow.inc             #   防判负保护、特感视觉、梯子光束与穿墙发光
│   │   │   └── helpers_natives.inc          #   统计/进度/快照工具与 22 个 Native 实现
│   │   ├── l4d2_mutiny_voluntary.sp         # [子插件1] 存活主动反水 (!mutiny / !mturn / !mcancel)
│   │   ├── l4d2_mutiny_tank.sp              # [子插件2] 坦克接管、预警与转交菜单 (!mpasstank / !mtank)
│   │   ├── l4d2_mutiny_revenge.sp           # [子插件3] 阵亡客串特感与复仇彩蛋 (!mrevenge)
│   │   ├── l4d2_mutiny_ffking.sp            # [子插件4] 黑枪实时播报与战绩排行 (!mffstats / !mffrank)
│   │   ├── l4d2_mutiny_blame.sp             # [子插件5] 团灭甩锅大会与手动互动 (!mblame)
│   │   └── l4d2_mutiny_announcer.sp         # [子插件6] 全房播报、彩蛋提示与战役结算统计 (!mstats)
│   └── translations/
│       └── l4d2_mutiny.phrases.txt          # 完整三语短语文件 (chi / zho / en)
├── cfg/sourcemod/
│   ├── l4d2_mutiny_core.cfg                 # 核心配置
│   ├── l4d2_mutiny_voluntary.cfg            # 主动反水配置
│   ├── l4d2_mutiny_tank.cfg                 # 坦克接管配置
│   ├── l4d2_mutiny_revenge.cfg              # 阵亡客串配置
│   ├── l4d2_mutiny_ffking.cfg               # 黑枪播报与统计配置
│   ├── l4d2_mutiny_blame.cfg                # 团灭甩锅大会配置
│   └── l4d2_mutiny_announcer.cfg            # 娱乐播报与战绩结算配置
└── scripts/
    ├── setup_deps.sh                        # 拉取 SourceMod 编译器与最新 left4dhooks 头文件
    └── compile.sh                           # 一键编译全部 7 个插件至 build/plugins/
```

---

## 2. 动态名额、平衡与战役保护机制

### 2.1 动态并发特感名额、坦克上限与章节投票
- **有效人类玩家总数 `N`**：统计当前参与对局的真人玩家数（Team 2 真人 + 正在反水的 Team 3 真人，排除旁观者），避免玩家切入感染者阵营后分母缩小。
- **普通特感并发上限**：
  $$\text{MaxSlots} = \left\lfloor \frac{N}{\text{l4d2\_mutiny\_player\_divisor}} \right\rfloor$$
- **坦克接管独立约束**：
  - 有效人数需达到 `l4d2_mutiny_tank_min_players`；
  - `l4d2_mutiny_tank_max_active`（默认 `1`，允许设为 `0`）始终限制同时由玩家控制的坦克数量（同时计入预警倒计时中的坦克）；
  - `l4d2_mutiny_tank_bypass_slot_limit`（默认 `1`）控制坦克是否独立于普通特感名额。
- **章节级玩家投票开关（`!mvotemutiny`）**：通过 SourceMod 原生投票机制切换 `g_bChapterVotePaused` 状态；暂停后立即召回所有反水玩家并通知子模块停止触发，进入下一关（`OnMapStart`）自动恢复，也可随时再次投票恢复。

### 2.2 定向数值倍率与对局保护
- 通过 `SDKHook_OnTakeDamage` 仅对反水中的人类特感/坦克应用倍率，不修改全局特感 ConVar；坦克交还 AI 时按剩余血量比例恢复原版上限。
- **Charger 防出界保护**（`l4d2_mutiny_charger_oob_protect`）：拦截被撞飞出地图边界的致死伤害，拉回安全位置设为倒地求助。
- **托管 Bot 辅助**：仅对托管反水玩家的幸存者 Bot 启用解控支援与智能回血策略，不干扰其他玩家的 Bot，并严格跳过挂机（IDLE）玩家绑定的 Bot。
- **安全屋自动召回与换关自愈**：全员进入终点安全屋时自动召回所有反水玩家；若 `map_transition` 瞬间仍有玩家滞留 Team 3，下一关开局、`OnClientPutInServer` 与 `Timer_CoreThink` 三重自愈兜底自动切回幸存者并刷新第一人称手臂模型（`RefreshSurvivorViewModelArms`）。

---

## 3. 核心状态机

```mermaid
stateDiagram-v2
    [*] --> Idle : 玩家在 Team 2 (幸存者)

    Idle --> Validating : 子模块调用 Mutiny_RequestTurn()
    Validating --> Idle : 校验未通过(名额满/冷却/安全屋/投票暂停/意愿关闭)
    Validating --> Switching : 校验通过且 Mutiny_OnStartPre 放行

    state "反水进行中 (ActiveMutiny)" as Active {
        [*] --> AliveBotHosted : 原幸存者存活 (绑定原 Bot 并开启托管辅助)
        [*] --> DeadSurvivorUnrescued : 原幸存者已阵亡 (被救活前不限次数并累计 deathCount)

        DeadSurvivorUnrescued --> DeadSurvivorRescued : 队友救活 -> 原幸存者暂由 AI 托管
        DeadSurvivorRescued --> CheckLimit : 当前特感阵亡 (deathCount++)

        AliveBotHosted --> CheckLimit : 当前特感阵亡 (deathCount++)
        DeadSurvivorUnrescued --> RespawnGhost : 当前特感阵亡 (未救活继续复活)

        CheckLimit --> RespawnGhost : deathCount < MaxSpawns 且未超时
        CheckLimit --> ReturnReady : deathCount >= MaxSpawns
        RespawnGhost --> AliveBotHosted : 灵魂态复活 (原角色存活/已救活)
        RespawnGhost --> DeadSurvivorUnrescued : 灵魂态复活 (尚未被救活)
    }

    Switching --> Active
    Active --> Returning : 达到 ReturnReady / 超时 / !mcancel / !mback / 安全屋 / 投票暂停 / 管理员召回
    Returning --> Restoring : 清理发光挂件 -> 接管原托管 Bot -> 刷新手臂模型 -> 恢复客户端视觉
    Restoring --> Idle : 触发 Mutiny_OnEnd 并按需恢复服务器保护 ConVar
```

---

## 4. 国际化、新版特性与可选扩展架构

1. **客户端感知三语输出**：`l4d2_mutiny.inc` 提供 `Mutiny_PrintToChatTag`、`Mutiny_PrintToChatAllTag`、`Mutiny_PrintHintText`、`Mutiny_PrintCenterTextAll`、`Mutiny_AddMenuItemT` 等封装，将 `{green}` / `{olive}` / `{team}` / `{default}` 颜色标记与 `%t` 结合，按每位接收玩家的客户端语言独立格式化（支持 `chi` / `zho` / `en`）。
2. **Left 4 DHooks Direct 1.155–1.168+ 渐进式增强**：
   - 所有新版特性均通过 `MarkNativeAsOptional` + `GetFeatureStatus` 按需启用：
     - v1.160+：`L4D_RespawnPlayer(client, false)` 兜底复活保留局内数据；
     - v1.166+：`L4D_NavArea_IsBlocked` 避开被门、空气墙或剧情封堵的导航网格；
     - v1.167+：`L4D_IsCompletelyVisibleToTeam` / `L4D_IsPotentiallyVisibleToTeam` 引擎原生 PVS 视野初筛，减少多余射线检测；
     - v1.167+：`L4D_OnLeft4DHooks_OnMapStart` 就绪后立即缓存地图梯子。
3. **SourceMod 原生 `!admin` 菜单集成（可选）**：通过 `#tryinclude <adminmenu>` 可选接入 `TopMenu`，加载 `adminmenu.smx` 时自动注册「反水娱乐管理」分类，卸载时自动清理句柄。
4. **GitHub 新版本检测（可选）**：`update_check.inc` 通过可选 `SteamWorks` HTTP Native 定期查询 GitHub Releases API，按 SemVer 比对版本号并在管理员进服时通知；未安装 `SteamWorks` 扩展时静默跳过，不产生报错。

---

## 5. 六大独立子插件概要

1. **主动反水（`l4d2_mutiny_voluntary.sp`）**：`!mutiny` / `!mturn` 发起主动反水，全房预警倒计时结束后进入灵魂状态；支持 `!mcancel` 取消倒计时或提前回归。
2. **坦克接管（`l4d2_mutiny_tank.sp`）**：监听 `tank_spawn`，自动跳过第三方图剧情/自定义 Boss 坦克；支持全房预警、控制权衰减自动交还 AI 与 `!mpasstank` / `!mtank` 转交菜单（指定玩家 / 随机玩家 / 交给 AI，自动过滤不愿接管坦克的玩家）。
3. **阵亡客串（`l4d2_mutiny_revenge.sp`）**：阵亡后可通过弹窗或 `!mrevenge` 客串特感，名额空出时自动提醒等待中的阵亡玩家，被队友误杀时触发复仇彩蛋。
4. **黑枪播报、统计与反击邀请（`l4d2_mutiny_ffking.sp`）**：实时播报友伤武器、部位与伤害（按接收者语言翻译 38 种武器名与 10 种命中部位，短窗口合并防刷屏），支持每关与战役汇总及 `!mffstats` / `!mffrank`；当玩家累计承受友伤达到 `l4d2_mutiny_ff_revenge_threshold` 且开启 `l4d2_mutiny_ff_revenge_enable` 时，校验名额与意愿后弹出反击变身菜单，并对成功或失败原因给予明确提示。
5. **团灭甩锅大会（`l4d2_mutiny_blame.sp`）**：团灭时自动回顾并评选各项榜单，支持 `!mblame [玩家名]` 手动互动；惊扰 Witch 仅在实际造成伤害时计入。
6. **娱乐播报与战绩结算（`l4d2_mutiny_announcer.sp`）**：负责全房播报、彩蛋提示、每关与救援结局结算及 `!mstats` 查询，含「秒妹高手」无伤击杀 Witch 统计。
