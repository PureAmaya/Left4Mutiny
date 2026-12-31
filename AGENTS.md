# AGENTS.md — Left4Mutiny 协作与维护指南

本文件面向协助维护 **Left4Mutiny**（L4D2 战役反水娱乐插件套件）的开发者与 AI 编程助手，用于统一代码规范、面向用户的文案风格、指令命名、多语言与发布流程。

---

## 1. 项目结构

| 路径 | 说明 |
| :--- | :--- |
| `addons/sourcemod/scripting/include/l4d2_mutiny.inc` | 公共头文件：版本号（`L4D2_MUTINY_VERSION`）、枚举、Native/Forward 声明与三语/颜色输出封装 |
| `addons/sourcemod/scripting/l4d2_mutiny_core.sp` | 核心入口：ConVar、生命周期、事件钩子、伤害钩子、`Timer_CoreThink`，并引入下方子模块 |
| `addons/sourcemod/scripting/l4d2_mutiny_core/menus_admin.inc` | `!mhelp`、`!mpref`、`!mmenu`、管理员指令与聊天前置监听 |
| `addons/sourcemod/scripting/l4d2_mutiny_core/vote_adminmenu.inc` | 玩家投票临时开关（`!mvotemutiny`）与 SourceMod 原生 `!admin` 菜单集成 |
| `addons/sourcemod/scripting/l4d2_mutiny_core/update_check.inc` | 可选 SteamWorks GitHub Releases 新版本检测与管理员提醒 |
| `addons/sourcemod/scripting/l4d2_mutiny_core/spawn_warp.inc` | 视线/NavMesh/PVS 选点验证、灵魂态控制与远距离传送 |
| `addons/sourcemod/scripting/l4d2_mutiny_core/state_return.inc` | 核心状态机、安全回归、第一人称手臂刷新与跨关滞留自愈 |
| `addons/sourcemod/scripting/l4d2_mutiny_core/visuals_glow.inc` | 服务器防判负 ConVar 保护、特感视觉、梯子光束与生还者穿墙发光 |
| `addons/sourcemod/scripting/l4d2_mutiny_core/helpers_natives.inc` | 统计/进度/快照工具函数与全部 Native 实现 |
| `addons/sourcemod/scripting/l4d2_mutiny_voluntary.sp` | 存活主动反水（`!mutiny` / `!mturn` / `!mcancel`） |
| `addons/sourcemod/scripting/l4d2_mutiny_tank.sp` | 坦克接管、预警与转交菜单（`!mpasstank` / `!mtank`） |
| `addons/sourcemod/scripting/l4d2_mutiny_revenge.sp` | 阵亡客串特感与复仇彩蛋（`!mrevenge`） |
| `addons/sourcemod/scripting/l4d2_mutiny_ffking.sp` | 黑枪实时播报与战绩排行（`!mffstats` / `!mffrank`） |
| `addons/sourcemod/scripting/l4d2_mutiny_blame.sp` | 团灭甩锅大会与手动甩锅（`!mblame`） |
| `addons/sourcemod/scripting/l4d2_mutiny_announcer.sp` | 全房播报、彩蛋提示与战役战绩结算（`!mstats`，含秒妹高手统计） |
| `addons/sourcemod/translations/l4d2_mutiny.phrases.txt` | 完整三语（`chi` / `zho` / `en`）提示短语 |
| `cfg/sourcemod/l4d2_mutiny_*.cfg` | 各模块默认中文注释配置文件 |
| `scripts/compile.sh` | 一键编译全部插件至 `build/plugins/` |

---

## 2. 面向用户的表达与多语言规范

所有展示给玩家的文本——包括聊天栏消息、屏幕 Hint/Center 提示、菜单标题与选项、`!mhelp`、控制台表格、`README.md` 与 `README_EN.md`——应遵循以下原则：

1. **禁止硬编码玩家可见文本**：所有玩家可见文案必须放入 `addons/sourcemod/translations/l4d2_mutiny.phrases.txt`，同步维护 **简体中文 (`chi`)**、**繁体中文 (`zho`)** 与 **英文 (`en`)**，并通过 `l4d2_mutiny.inc` 提供的 `Mutiny_PrintToChatTag` / `Mutiny_PrintToChatAllTag` / `Mutiny_PrintHintText` / `Mutiny_AddMenuItemT` 按接收者客户端语言渲染。
2. **只说玩家关心的信息**：避免在游戏内提示中暴露底层机制、内部状态或实现细节（例如不写“原死亡/待救援状态保持原状”“血量与伤害已恢复原版数值”“规则：玩家数/3”等）。
3. **避免泄露调试数值与魔数**：不要将 Hammer Units 距离或内部判定阈值直接输出给玩家，改用自然表达（如“距离生还者过远”“瞬间被秒”）。
4. **使用玩家习惯的术语**：优先使用“复活”“返回幸存者”“功能菜单”“黑枪”等自然说法；所有特感名称统一使用纯英文原名（`Hunter`、`Charger`、`Jockey`、`Smoker`、`Boomer`、`Spitter`、`Tank`），不附加中文括号注解。
5. **简明克制、友善表达**：聊天与 Hint 提示尽量精简为 1 句话，避免大段括号补充和刷屏；避免使用嘲讽、贬损、攻击性或过于绝对的措辞，保持轻松友善、客观清晰的语气。

---

## 3. 指令命名规范

为避免与 L4D2 服务器常见插件（投票、传送、商店、Boss 进度等）冲突：

- **全部插件指令统一以 `m` 开头**：
  - 核心/玩家指令：`!mmenu`、`!mpref`、`!mopt`、`!mutinyopt`、`!mvotemutiny`、`!mhelp`、`!mutinyhelp`、`!mutiny_help`、`!mstats`、`!mutiny_stats`、`!mutiny`、`!mturn`、`!mcancel`、`!mback`、`!mtank`、`!mpasstank`、`!mrevenge`、`!mffstats`、`!mffrank`、`!mblame`
  - 管理指令：`!mforceturn`、`!mforceback`、`!mtoggle`、`!mreload`（以及兼容别名 `!mutiny_force_turn`、`!mutiny_force_back`、`!mutiny_toggle`、`!mutiny_reload`，同时接入 SourceMod 原生 `!admin` 菜单）
- 任何指令增删或改名，需**同步更新**以下位置：
  1. `RegConsoleCmd` 与 `FakeClientCommand` / `Listener_AdminChatSay`
  2. `!mmenu`、`!admin` 菜单文案与 `!mhelp` 帮助输出
  3. `addons/sourcemod/translations/l4d2_mutiny.phrases.txt`（`chi` / `zho` / `en`）
  4. `cfg/sourcemod/*.cfg`、`README.md`、`README_EN.md`、`docs/ARCHITECTURE.md`

---

## 4. 核心功能与维护要点

修改代码时需注意以下关键约束，避免引入回归问题：

1. **个人意愿持久化与进服通知**：
   - `OnClientCookiesCached` 可能早于 `OnClientPutInServer` 触发，不要在 `OnClientCookiesCached` 中用 `IsClientInGame` 过滤，也不要在 `OnClientPutInServer` 中无条件重置 `g_bOptIn` / `g_bOptInTank`。
   - 保持 `ClientPrefs` Cookie + SteamID 内存会话缓存双重保障；玩家每次进服在聊天栏通知一次当前意愿状态（换关不重复提示）。
2. **特感视角穿墙发光、托管武器同步与回归手臂刷新**：
   - 玩家离开 Team 3 前先调用 `DestroyAllSurvivorGlows()`（先置零 `m_iGlowType`、`StopGlowing`、`Detach`、`ClearParent` 再 `RemoveEntity`），并在 `player_bot_replace` / `bot_player_replace` 时及时销毁旧角色发光。
   - 反水生成托管 Bot 后通过 `SyncOwnedBotWeaponsFromSnapshot()` 同步原主武器（含弹夹/备弹/升级）、副武器与道具，防止第三方多人插件或引擎重置 Bot 装备。
   - 回归幸存者接管 Bot 同帧调用 `EnsureValidSurvivorCharacterImmediate()` 将从 Team 3 残留的无效 `m_survivorCharacter`（`8`）修正为真实角色编号（`0~7`），随后下一帧 `Frame_ReEquipActiveWeapon` 重装当前武器，并配合 `RefreshSurvivorViewModelArms()` 兜底确保手臂稳定显示。
   - 换关（`map_transition`）时标记仍在反水或 Team 3 的玩家，下一关加载后通过 `RecoverStrandedClientToSurvivor()` 与 `Timer_CoreThink` 自愈兜底切回幸存者。
3. **子菜单兼容性**：
   - L4D2 环境下子菜单避免启用 `menu.ExitBackButton = true`（改用普通返回菜单项），跨菜单切换使用 `0.1s` 延迟定时器避开旧菜单关闭帧冲突。
4. **名额、坦克上限与引擎防抢占**：
   - `GetActiveMutinyCount()` 统计总反水人数（含坦克）；`GetOccupiedSlotCount()` 受 `l4d2_mutiny_tank_bypass_slot_limit` 控制。
   - `l4d2_mutiny_tank_max_active`（默认 `1`，允许 `0`）始终约束玩家控制坦克数（含预警倒计时中的坦克）。
   - 通过 `L4D_OnTryOfferingTankBot` 与 `EnsureTeam3SlotHeadroom()` 防止新刷 Tank 被引擎静滞或挤掉。
5. **可选依赖保护（零硬性新增依赖）**：
   - Left 4 DHooks 1.166–1.168 新 Native（`L4D_NavArea_IsBlocked`、`L4D_IsPotentiallyVisibleToTeam`、`L4D_IsCompletelyVisibleToTeam`）、`adminmenu` 与 `SteamWorks` 更新检测均必须保持可选接入，确保旧版或无扩展环境照常加载运行。
6. **多人服与配置兼容**：
   - 不修改全局尸潮、普感数量、物资类 ConVar；不要覆盖服主在 `cfg/sourcemod/*.cfg` 中已调整的自定义数值，新增 ConVar 仅追加条目。

---

## 5. 编译与发布流程

- **编译验证**：每次修改 `.sp` 或 `.inc` 后，需执行 `bash scripts/compile.sh` 并确认全部 7 个 `.smx` 无错误、无警告编译通过。
- **版本升级**：发布新版本时，先更新 `addons/sourcemod/scripting/include/l4d2_mutiny.inc` 中的 `L4D2_MUTINY_VERSION` 与 `CHANGELOG.md`，再重新编译。
- **发布包结构**（输出至 `build/`，由 `.github/workflows/release.yml` 在推送 `v*` 标签时自动生成）：
  - `Left4Mutiny-vX.Y.Z.zip`（完整包）：根目录仅含 `Left4Mutiny/README.md`、`Left4Mutiny/README_EN.md`、`Left4Mutiny/LICENSE`、`Left4Mutiny/CHANGELOG.md` 与 `Left4Mutiny/left4dead2/`（内含 `addons/sourcemod/plugins/*.smx`、`translations/l4d2_mutiny.phrases.txt`、`scripting/`、`cfg/sourcemod/l4d2_mutiny_*.cfg`）。
  - `Left4Mutiny-vX.Y.Z-nocfg.zip`（升级包）：不包含 `left4dead2/cfg/`，方便服主直接覆盖升级。
