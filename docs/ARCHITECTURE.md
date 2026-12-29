# Left4Mutiny (`l4d2_mutiny`) 技术架构与模块说明

> **核心定位**：面向 **Left 4 Dead 2 战役与写实模式（Coop / Realism）** 的临时反水娱乐插件套件。
> 基于 **SourceMod 1.11 / 1.12** 与 **Left 4 DHooks Direct**，采用 **单一核心（Core）+ 六大独立子模块** 架构，兼顾趣味体验、战役公平性与多人服生态兼容。

---

## 1. 项目目录与模块划分

```text
Left4Mutiny/
├── README.md                                # 面向服主与玩家的安装及使用说明
├── AGENTS.md                                # 协作维护与文案规范
├── LICENSE                                  # MIT + NO CLAUDE License (MITNC-1.0)
├── docs/
│   └── ARCHITECTURE.md                      # 本文档：架构、状态机与兼容设计
├── addons/sourcemod/
│   ├── scripting/
│   │   ├── include/
│   │   │   └── l4d2_mutiny.inc              # 公共枚举、Native 与 Forward 接口契约
│   │   ├── l4d2_mutiny_core.sp              # [核心] 状态机、Bot 托管还原、意愿持久化、动态名额、坦克上限、穿墙发光、安全屋召回、防出界保护、总控菜单
│   │   ├── l4d2_mutiny_voluntary.sp         # [子模块1] 存活主动反水 (!mutiny / !mturn / !mcancel)
│   │   ├── l4d2_mutiny_tank.sp              # [子模块2] 坦克接管、预警与转交菜单 (!mpasstank / !mtank)
│   │   ├── l4d2_mutiny_revenge.sp           # [子模块3] 阵亡客串特感与复仇彩蛋 (!mrevenge)
│   │   ├── l4d2_mutiny_ffking.sp            # [子模块4] 黑枪实时播报与战绩排行 (!mffstats / !mffrank)
│   │   ├── l4d2_mutiny_blame.sp             # [子模块5] 团灭甩锅大会与手动互动 (!mblame)
│   │   └── l4d2_mutiny_announcer.sp         # [子模块6] 全房播报、彩蛋提示与战役结算统计 (!mstats，含秒妹高手)
│   └── translations/
│       └── l4d2_mutiny.phrases.txt          # 多语言提示短语
├── cfg/sourcemod/
│   ├── l4d2_mutiny_core.cfg                 # 核心配置
│   ├── l4d2_mutiny_voluntary.cfg            # 主动反水配置
│   ├── l4d2_mutiny_tank.cfg                 # 坦克接管配置
│   ├── l4d2_mutiny_revenge.cfg              # 阵亡客串配置
│   ├── l4d2_mutiny_ffking.cfg               # 黑枪播报与统计配置
│   ├── l4d2_mutiny_blame.cfg                # 团灭甩锅大会配置
│   └── l4d2_mutiny_announcer.cfg            # 娱乐播报与战绩结算配置
└── scripts/
    ├── setup_deps.sh                        # 拉取 SourceMod 编译器与 left4dhooks.inc
    └── compile.sh                           # 一键编译全部插件至 build/plugins/
```

---

## 2. 动态名额、平衡与战役保护机制

### 2.1 动态并发特感名额与坦克上限
- **有效人类玩家总数 `N`**：统计当前参与对局的真人玩家数（Team 2 真人 + 正在反水的 Team 3 真人，排除旁观者），避免玩家切入感染者阵营后分母缩小。
- **普通特感并发上限**：
  $$\text{MaxSlots} = \left\lfloor \frac{N}{\text{l4d2\_mutiny\_player\_divisor}} \right\rfloor$$
  - 默认 `l4d2_mutiny_player_divisor = 3`：3~5 人开放 1 个名额，6~8 人开放 2 个名额，以此类推（支持多人插件自动扩展；人数不足时可通过 `l4d2_mutiny_allow_low_pop_test` 开启单人/双人测试）。
- **坦克接管独立约束**：
  - **人数门槛**：有效人数低于 `l4d2_mutiny_tank_min_players` 时不分配玩家接管坦克。
  - **坦克数量上限**：`l4d2_mutiny_tank_max_active`（默认 `1`，允许设为 `0` 关闭接管）始终限制同时由玩家控制的坦克数量（同时计入待接管倒计时中的坦克），适用于救援关刷出多只坦克的场景。
  - **是否受特感名额限制**：由 `l4d2_mutiny_tank_bypass_slot_limit` 控制（默认 `1`：满足坦克条件后直接交给玩家且不占用普通特感名额；设为 `0` 时坦克同样占用特感名额，名额满时不交给玩家）。

### 2.2 定向数值倍率与对局保护
- 通过 `SDKHook_OnTakeDamage` 仅对反水中的人类特感/人类坦克应用倍率，不修改服务器全局特感 ConVar：
  - 普通人类特感：`l4d2_mutiny_si_hp_mult`（默认 `1.0`）、`l4d2_mutiny_si_dmg_mult`（默认 `1.0`）。
  - 人类坦克：`l4d2_mutiny_tank_hp_mult`（默认 `1.0`）、`l4d2_mutiny_tank_dmg_mult`（默认 `1.0`）；交还给 AI 时按剩余血量比例恢复原版上限。
- **Charger 防出界保护**（`l4d2_mutiny_charger_oob_protect`，默认 `1`）：当生还者被撞飞出地图边界或坠入致死区域时，拦截致死伤害，将其拉回此前记录的安全位置并设为倒地等待救援。
- **托管 Bot 辅助**（`l4d2_mutiny_bot_smart_enable` / `l4d2_mutiny_bot_smart_heal`）：仅对正在托管反水玩家的幸存者 Bot 启用解控支援与回血策略（优先给符合条件的队友打医疗包、红血优先吃药/打针、虚血优先打包），并可按需关闭以适配其他 Bot 增强插件。
- **安全屋自动召回**：当所有存活幸存者（含托管 Bot）均进入终点安全屋时，自动召回所有反水玩家参与结算，避免影响关门过关与换图。

---

## 3. 核心状态机：生命次数与阵亡客串衔接

```mermaid
stateDiagram-v2
    [*] --> Idle : 玩家在 Team 2 (幸存者)

    Idle --> Validating : 子模块调用 Mutiny_RequestTurn()
    Validating --> Idle : 校验未通过(名额满/冷却/终点附近/人数不足/关闭意愿)
    Validating --> Switching : 校验通过且 Mutiny_OnStartPre 放行

    state "反水进行中 (ActiveMutiny)" as Active {
        [*] --> AliveBotHosted : 原幸存者存活 (绑定原 Bot 并开启托管辅助)
        [*] --> DeadSurvivorUnrescued : 原幸存者已阵亡 (被救活前不限次数并累计 deathCount)

        DeadSurvivorUnrescued --> DeadSurvivorRescued : 队友救援/电击器救活 -> 原幸存者暂由 AI 托管
        DeadSurvivorRescued --> CheckLimit : 当前特感阵亡 (deathCount++)

        AliveBotHosted --> CheckLimit : 当前特感阵亡 (deathCount++)
        DeadSurvivorUnrescued --> RespawnGhost : 当前特感阵亡 (deathCount++，未救活继续复活)

        CheckLimit --> RespawnGhost : deathCount < MaxSpawns 且未超时
        CheckLimit --> ReturnReady : deathCount >= MaxSpawns
        RespawnGhost --> AliveBotHosted : 进入灵魂状态 (原角色存活/已救活)
        RespawnGhost --> DeadSurvivorUnrescued : 进入灵魂状态 (尚未被救活)
    }

    Switching --> Active
    Active --> Returning : 达到 ReturnReady / 超时 / !mcancel / !mback / 回合结束 / 管理员召回
    Returning --> Restoring : 清理发光挂件 -> 接管原托管 Bot (或切入观战) -> 恢复客户端视觉
    Restoring --> Idle : 触发 Mutiny_OnEnd 并按需恢复服务器保护 ConVar
```

---

## 4. 第三方插件与多人服兼容设计

1. **多人插件兼容（5+ 幸存者）**：所有数组与遍历基于 `MAXPLAYERS + 1` 与 `MaxClients`；原角色托管通过 `player_bot_replace` 精确绑定 `Bot UserID`，动态名额随在线人数自动扩展。
2. **尸潮与物资插件兼容**：不修改 `z_common_limit`、`z_mega_mob_size` 等尸潮类 ConVar，不改动地图物资生成实体；玩家切换阵营期间原地 1:1 保留托管 Bot，避免引起人数波动误判。
3. **引擎 ConVar 引用计数管理**：仅在存在活跃反水玩家时静默调整 `sb_all_bot_game`、`allow_all_bot_survivor_team`、`director_no_human_zombies`，并在全部归位、换图或卸载插件时恢复原值。
4. **防引擎抢占 Tank**：在战役/写实生效期间通过 `L4D_OnTryOfferingTankBot` 拦截引擎自动分配逻辑（防止已存在人类特感时引擎静滞或挤掉新刷出的 AI Tank），并在 `L4D_OnSpawnTank` 及切队交接瞬间按需保障 `z_max_player_zombies` 余量。

---

## 5. 六大子模块概要

1. **主动反水（`l4d2_mutiny_voluntary.sp`）**：`!mutiny` / `!mturn` 发起主动反水，全房预警倒计时结束后进入灵魂状态；支持 `!mcancel` 取消倒计时或提前回归。
2. **坦克接管（`l4d2_mutiny_tank.sp`）**：监听 `tank_spawn`，自动跳过第三方图剧情/自定义 Boss 坦克；支持全房预警与延迟接管、长时间未命中自动交还 AI，以及 `!mpasstank` / `!mtank` 转交菜单（指定玩家 / 随机玩家 / 交给 AI，自动弹出时 5 秒无操作关闭），严格尊重个人坦克意愿。
3. **阵亡客串（`l4d2_mutiny_revenge.sp`）**：阵亡后可通过弹窗或 `!mrevenge` 客串特感，被救活前不限次数，名额空出时自动提醒等待中的阵亡玩家；若被队友误杀则记录仇人以触发复仇彩蛋。
4. **黑枪播报与统计（`l4d2_mutiny_ffking.sp`）**：实时播报友军误伤武器、部位与伤害（带短窗口合并防刷屏），支持每关与战役结局汇总，以及 `!mffstats` / `!mffrank` 随时查询。
5. **团灭甩锅大会（`l4d2_mutiny_blame.sp`）**：团灭（`mission_lost`）时自动回顾并评选各项榜单，支持 `!mblame [玩家名]` 手动查榜或互动；惊扰 Witch 仅在实际导致生还者受伤、倒地或阵亡时计入锅值。
6. **娱乐播报与战绩结算（`l4d2_mutiny_announcer.sp`）**：订阅 Core Forward 与战斗事件，负责全房播报、彩蛋提示、每关与救援结局结算及 `!mstats` 查询，并统计「秒妹高手」（全程未让任意生还者受到 Witch 伤害的击杀次数）。

---

## 6. 关键工程防护措施

- **UserID 传递**：异步 Timer 与 `RequestFrame` 均传递 `GetClientUserId(client)` 并在回调内校验有效性，避免断线重连导致的索引复用问题。
- **分帧切队与接管**：切入感染者与回归接管 Bot 均分阶段执行，避开事件钩子同帧切队引发的引擎异常。
- **穿墙发光安全清理**：特感视角的生还者穿墙发光（`prop_dynamic_ornament` + `SDKHook_SetTransmit`）在离开 Team 3 或发生 Bot 替换前先执行 `StopGlowing`、`Detach`、`ClearParent` 与 `RemoveEntity`，避免客户端残留休眠发光轮廓。
- **个人意愿双重持久化**：结合 `ClientPrefs` Cookie 与按 SteamID 索引的内存会话缓存，并在 `OnClientCookiesCached`、`OnClientAuthorized`、`OnClientPutInServer` 协同加载，避免时序竞争导致设置重置。
- **生命周期清理**：所有玩家级 Timer 句柄在断线、回归、回合结束、换图与 `OnPluginEnd` 时统一销毁，相关服务器 ConVar 还原至原始状态。
