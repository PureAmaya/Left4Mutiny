# AGENTS.md — Left4Mutiny 协作与维护指南

本文件面向协助维护 **Left4Mutiny**（L4D2 战役反水娱乐插件套件）的开发者与 AI 编程助手，用于统一代码规范、面向用户的文案风格、指令命名以及发布流程。

---

## 1. 项目结构

| 路径 | 说明 |
| :--- | :--- |
| `addons/sourcemod/scripting/include/l4d2_mutiny.inc` | 公共头文件：版本号（`L4D2_MUTINY_VERSION`）、枚举、Native 与 Forward 声明 |
| `addons/sourcemod/scripting/l4d2_mutiny_core.sp` | 核心模块：状态机、Bot 托管/归还、意愿持久化、动态名额、坦克上限、穿墙发光、安全屋召回、防出界保护、总控菜单与帮助 |
| `addons/sourcemod/scripting/l4d2_mutiny_voluntary.sp` | 存活主动反水（`!mutiny` / `!mturn` / `!mcancel`） |
| `addons/sourcemod/scripting/l4d2_mutiny_tank.sp` | 坦克接管、预警与转交菜单（`!mpasstank` / `!mtank`） |
| `addons/sourcemod/scripting/l4d2_mutiny_revenge.sp` | 阵亡客串特感与复仇彩蛋（`!mrevenge`） |
| `addons/sourcemod/scripting/l4d2_mutiny_ffking.sp` | 黑枪实时播报与战绩排行（`!mffstats` / `!mffrank`） |
| `addons/sourcemod/scripting/l4d2_mutiny_blame.sp` | 团灭甩锅大会与手动甩锅（`!mblame`） |
| `addons/sourcemod/scripting/l4d2_mutiny_announcer.sp` | 全房播报、彩蛋提示与战役战绩结算（`!mstats`，含秒妹高手统计） |
| `addons/sourcemod/translations/l4d2_mutiny.phrases.txt` | 多语言提示短语 |
| `cfg/sourcemod/l4d2_mutiny_*.cfg` | 各模块默认中文注释配置文件 |
| `scripts/compile.sh` | 一键编译全部插件至 `build/plugins/` |

---

## 2. 面向用户的表达规范

所有展示给玩家的文本——包括聊天栏消息（`PrintToChat` / `PrintToChatAll`）、屏幕提示（`PrintHintText` / `PrintCenterText`）、菜单标题与选项、`!mhelp` 与 `README.md`——应遵循以下原则：

1. **只说玩家关心的信息**：避免在游戏内提示中暴露底层机制、内部状态或实现细节（例如不写“原死亡/待救援状态保持原状”“血量与伤害已恢复原版数值”“规则：玩家数/3”“已永久保存，重启服务器生效”等）。
2. **避免泄露调试数值与魔数**：不要将 Hammer Units 距离（如 `(%.0f)`、`(%.0f/%.0f)`）或判定阈值（如 `3.5秒内被秒`）直接输出给玩家，改用自然表达（如“距离生还者过远”“瞬间被秒”）。
3. **使用玩家习惯的术语**：优先使用“复活”“返回幸存者”“功能菜单”“黑枪”“Tank / 坦克”等自然说法，避免“实体化”“部署”“黑枪(友伤)”“坦克(Tank)”等生硬或重复的括号注解。
4. **简明克制、友善表达**：聊天与 Hint 提示尽量精简为 1 句话，避免大段括号补充和刷屏；避免使用带有嘲讽、贬损、攻击性或过于绝对的措辞（如“滚回”“战犯”“冤种”“不当人”“笑死”“绝对”“杜绝”等），保持轻松友善、客观清晰的语气。

---

## 3. 指令命名规范

为避免与 L4D2 服务器常见插件（投票、传送、商店、Boss 进度等）冲突：

- **全部插件指令统一以 `m` 开头**：
  - 核心/玩家指令：`!mmenu`、`!mpref`、`!mopt`、`!mutinyopt`、`!mhelp`、`!mutinyhelp`、`!mutiny_help`、`!mstats`、`!mutiny_stats`、`!mutiny`、`!mturn`、`!mcancel`、`!mback`、`!mtank`、`!mpasstank`、`!mrevenge`、`!mffstats`、`!mffrank`、`!mblame`
  - 管理指令：`!mforceturn`、`!mforceback`、`!mtoggle`、`!mreload`（以及兼容别名 `!mutiny_force_turn`、`!mutiny_force_back`、`!mutiny_toggle`、`!mutiny_reload`）
- 任何指令增删或改名，需**同步更新**以下位置：
  1. `RegConsoleCmd` / `RegAdminCmd` 与 `FakeClientCommand`
  2. `!mmenu` 菜单文案与 `!mhelp` 帮助输出
  3. 聊天/Hint 提示与 `l4d2_mutiny.phrases.txt`
  4. `cfg/sourcemod/*.cfg`、`README.md`、`docs/ARCHITECTURE.md`

---

## 4. 核心功能与维护要点

修改代码时需注意以下关键约束，避免引入回归问题：

1. **个人意愿持久化与进服通知**：
   - `OnClientCookiesCached` 可能早于 `OnClientPutInServer` 触发，不要在 `OnClientCookiesCached` 中用 `IsClientInGame` 过滤，也不要在 `OnClientPutInServer` 中无条件将 `g_bOptIn` / `g_bOptInTank` 重置为 `true`。
   - 保持 `ClientPrefs` Cookie 持久化 + 按 SteamID 索引的内存会话缓存双重保障；玩家每次进服在聊天栏通知一次当前意愿状态（换关不重复提示）。
2. **特感视角穿墙发光（避免原地残留）**：
   - 生还者穿墙发光通过 `prop_dynamic_ornament` + `SDKHook_SetTransmit` 实现。
   - 不要先通过 `SetTransmit` 停止同步再销毁实体，否则客户端可能残留定格在原地的发光轮廓。
   - 玩家离开 Team 3 前（`ReturnClientToSurvivor`、`player_team`）应先调用 `DestroyAllSurvivorGlows()`（先置零 `m_iGlowType`、`StopGlowing`、`Detach`、`ClearParent` 再 `RemoveEntity`），并在 `player_bot_replace` / `bot_player_replace` 时及时销毁旧角色发光。
   - 仅当场上存在未处于回归流程的 Team 3 人类特感（`HasActiveTeam3MutinyHuman()`）时才刷新发光。
3. **名额、坦克上限与引擎防抢占**：
   - `GetActiveMutinyCount()` 统计**总反水人数**（含坦克），供安全屋召回、防判负、全员召回使用。
   - `GetOccupiedSlotCount()` 统计**占用特感名额的人数**，受 `l4d2_mutiny_tank_bypass_slot_limit` 控制（默认 `1`：坦克不受特感上限限制且不占名额；`0`：坦克受限且占名额）。
   - `l4d2_mutiny_tank_max_active`（默认 `1`，允许 `0`）是玩家控制坦克数量的上限，无论是否允许超过特感名额均生效，且需同时计入当前坦克与待接管倒计时中的坦克。
   - 通过 `L4D_OnTryOfferingTankBot` 拦截引擎自动接管逻辑，并在 `L4D_OnSpawnTank` 及切队交接时按需保障 `z_max_player_zombies` 余量，避免人类特感占满名额时新刷出的 Tank 被引擎静滞或挤掉。
4. **多人服与第三方图兼容**：
   - 不修改全局尸潮、普感数量、物资类 ConVar；玩家反水期间原地 1:1 保留托管 Bot。
   - 不要覆盖服主在 `cfg/sourcemod/*.cfg` 中已调整的自定义数值（如 `l4d2_mutiny_tank_min_players` 等），新增 ConVar 时仅追加对应条目。

---

## 5. 编译与打包流程

- **编译验证**：每次修改 `.sp` 或 `.inc` 后，需执行 `bash scripts/compile.sh` 并确认全部 7 个 `.smx` 无错误、无警告编译通过。
- **版本升级**：需要发布新版本时，先更新 `addons/sourcemod/scripting/include/l4d2_mutiny.inc` 中的 `L4D2_MUTINY_VERSION`，再重新编译。
- **发布包结构**（输出至 `build/`）：
  - `Left4Mutiny-vX.Y.Z.zip`（完整包）：包含 `Left4Mutiny/README.md`、`Left4Mutiny/LICENSE`、`cfg/sourcemod/l4d2_mutiny_*.cfg`、`addons/sourcemod/plugins/*.smx`、`translations/l4d2_mutiny.phrases.txt`、`scripting/`。
  - `Left4Mutiny-vX.Y.Z-nocfg.zip`（升级包）：不包含 `cfg/`，方便服主直接覆盖升级。
